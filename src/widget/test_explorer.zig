//! `TestExplorer`: suites of tests with how each went, and the message of the
//! selected failure below.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const TestCase = struct {
    name: []const u8,
    state: State = .waiting,
    elapsed_ms: ?u64 = null,
    message: []const u8 = "",

    pub const State = enum {
        waiting,
        running,
        passed,
        failed,
        skipped,

        fn symbol(self: State) []const u8 {
            return switch (self) {
                .waiting => "○",
                .running => "◐",
                .passed => "✓",
                .failed => "✗",
                .skipped => "⊘",
            };
        }
    };
};

pub const TestSuite = struct { name: []const u8, items: []const TestCase = &.{} };

pub const TestExplorer = struct {
    suites: []const TestSuite = &.{},
    /// Which suites are folded, in memory of the caller.
    folded: []bool = &.{},
    /// Counted in rows, with a heading for each suite.
    selected: usize = 0,
    offset: usize = 0,
    /// The suite, and the test unless all of it is meant.
    run: ?rows.Place = null,
    focused: bool = true,
    style: Style = .{},
    suite_style: Style = Style.default.withBold(),
    passed_style: Style = Style.default.withFg(.green),
    failed_style: Style = Style.default.withFg(.red),
    running_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// What to run, once.
    pub fn takeRun(self: *TestExplorer) ?rows.Place {
        return rows.take(&self.run);
    }

    fn total(self: TestExplorer) usize {
        return rows.groupedTotal(self.suites, self.folded);
    }

    fn message(self: TestExplorer) []const u8 {
        const place = rows.placeAt(self.suites, self.folded, @min(self.selected, self.total() -| 1)) orelse return "";
        return self.suites[place.group].items[place.item orelse return ""].message;
    }

    fn list(self: TestExplorer, area: Rect) Rect {
        const lines: u16 = if (self.message().len > 0 and area.height >= 6) 3 else 0;
        return .init(area.x, area.y, area.width, area.height - lines);
    }

    /// Enter runs a test or a suite, Left and Right fold, and `n` goes to the
    /// next failure.
    pub fn handleKey(self: *TestExplorer, key: Key, area: Rect) bool {
        const n = self.total();
        if (!self.focused or n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.is(.enter)) {
            self.run = rows.placeAt(self.suites, self.folded, at);
        } else if (key.matches('n', .{})) {
            for (1..n + 1) |step| {
                const row = (at + step) % n;
                const place = rows.placeAt(self.suites, self.folded, row).?;
                if (self.suites[place.group].items.len == 0 or place.item == null) continue;
                if (self.suites[place.group].items[place.item.?].state != .failed) continue;
                self.selected = row;
                self.offset = rows.viewport(self, n, self.list(area).height).reveal(row);
                return true;
            }
            return false;
        } else if (key.is(.left) or key.is(.right)) {
            return rows.fold(self, self.suites, self.folded, at, key.is(.left), self.list(area).height);
        } else return rows.handleKey(self, key, n, self.list(area).height);
        return true;
    }

    /// A click selects, or folds on a suite, and a double click runs a test.
    pub fn handleMouse(self: *TestExplorer, event: MouseEvent, area: Rect) bool {
        const inside = self.list(area);
        switch (rows.handleMouse(self, event, inside, self.total())) {
            .none => return false,
            .scrolled => {},
            .row => |row| {
                const place = rows.placeAt(self.suites, self.folded, row).?;
                if (place.item == null) {
                    _ = rows.fold(self, self.suites, self.folded, row, null, inside.height);
                } else if (event.clicks == 2) self.run = place;
            },
        }
        return true;
    }

    fn stateStyle(self: TestExplorer, state: TestCase.State) Style {
        return switch (state) {
            .passed => self.passed_style,
            .failed => self.failed_style,
            .running => self.running_style,
            .waiting, .skipped => self.meta_style,
        };
    }

    pub fn render(self: TestExplorer, area: Rect, buf: *Buffer) void {
        const n = self.total();
        if (area.isEmpty() or n == 0) return;
        buf.fill(area, " ", self.style);
        const inside = self.list(area);
        var scratch: [32]u8 = undefined;
        var it = rows.visible(self, n, inside);
        while (it.next()) |row| {
            const place = rows.placeAt(self.suites, self.folded, row.index).?;
            const base = rows.start(self, row.rect, row.index == @min(self.selected, n - 1), buf);
            const suite = self.suites[place.group];
            if (place.item) |i| {
                const case = suite.items[i];
                const st = self.stateStyle(case.state).over(base);
                var rest = rows.left(rows.skip(row.rect, 2), case.state.symbol(), st, buf);
                if (case.elapsed_ms) |ms| rest = rows.right(rest, format.duration(ms, &scratch), 10, self.meta_style.over(base), buf);
                rows.cut(rows.skip(rest, 1), case.name, base, buf);
                continue;
            }
            var passed: usize = 0;
            var failed: usize = 0;
            for (suite.items) |case| {
                passed += @intFromBool(case.state == .passed);
                failed += @intFromBool(case.state == .failed);
            }
            var rest = rows.left(row.rect, if (rows.isFolded(self.folded, place.group)) "▸ " else "▾ ", base, buf);
            if (failed > 0) rest = rows.rightFmt(rest, 8, "✗ {d}", .{failed}, self.failed_style.over(base), buf);
            rest = rows.rightFmt(rest, 8, "{d}/{d}", .{ passed, suite.items.len }, self.meta_style.over(base), buf);
            rows.cut(rest, suite.name, self.suite_style.over(base), buf);
        }
        if (inside.height == area.height) return;
        const below = rows.below(area, inside.height);
        buf.fill(rows.rowRect(below, 0), "─", self.meta_style.over(self.style));
        (rich.Content{ .text = self.message() }).drawWrapped(rows.below(below, 1), buf, self.failed_style.over(self.style), .left);
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "going to failures" {
    var folded = [_]bool{ false, false };
    var explorer: TestExplorer = .{ .folded = &folded, .suites = &.{
        .{ .name = "soup", .items = &.{ .{ .name = "is hot", .state = .passed, .elapsed_ms = 12 }, .{ .name = "is served", .state = .failed, .message = "table 4 got tea" } } },
        .{ .name = "tea", .items = &.{.{ .name = "steeps" }} },
    } };
    const area: Rect = .init(0, 0, 24, 8);
    try testing.expect(explorer.handleKey(.{ .code = .{ .char = 'n' } }, area));
    try testing.expectEqual(2, explorer.selected);
    try expectRender(testing.allocator, 24, 8, explorer,
        \\▾ soup           1/2 ✗ 1
        \\  ✓ is hot          12ms
        \\  ✗ is served
        \\▾ tea                0/1
        \\  ○ steeps
        \\────────────────────────
        \\table 4 got tea
    );
    _ = explorer.handleKey(.{ .code = .enter }, area);
    try testing.expectEqual(rows.Place{ .group = 0, .item = 1 }, explorer.takeRun().?);
}
