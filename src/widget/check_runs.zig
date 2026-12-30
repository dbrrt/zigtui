//! `CheckRuns`: the checks of a commit, those that need a look first, with a
//! summary on top.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const CheckRun = struct {
    name: []const u8,
    state: State = .queued,
    /// What it says, such as the number of failed tests.
    note: []const u8 = "",
    elapsed_ms: ?u64 = null,
    required: bool = false,

    /// In the order they are shown.
    pub const State = enum {
        failed,
        running,
        queued,
        passed,
        skipped,

        fn symbol(self: State) []const u8 {
            return switch (self) {
                .failed => "✗",
                .running => "◐",
                .queued => "○",
                .passed => "✓",
                .skipped => "⊘",
            };
        }
    };
};

pub const CheckRuns = struct {
    checks: []const CheckRun = &.{},
    /// Counted in the order on screen, see `checkAt`.
    selected: usize = 0,
    offset: usize = 0,
    /// Index into `checks`.
    opened: ?usize = null,
    show_summary: bool = true,
    focused: bool = true,
    style: Style = .{},
    failed_style: Style = Style.default.withFg(.red),
    running_style: Style = Style.default.withFg(.yellow),
    passed_style: Style = Style.default.withFg(.green),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// The check whose log to show, once.
    pub fn takeOpened(self: *CheckRuns) ?usize {
        defer self.opened = null;
        return self.opened;
    }

    pub fn count(self: CheckRuns, state: CheckRun.State) usize {
        var n: usize = 0;
        for (self.checks) |check| n += @intFromBool(check.state == state);
        return n;
    }

    /// The index in `checks` of a row.
    pub fn checkAt(self: CheckRuns, row: usize) ?usize {
        var left = row;
        for (std.enums.values(CheckRun.State)) |state| {
            for (self.checks, 0..) |check, i| if (check.state == state) {
                if (left == 0) return i;
                left -= 1;
            };
        }
        return null;
    }

    fn list(self: CheckRuns, area: Rect) Rect {
        return rows.below(area, @intFromBool(self.show_summary and area.height > 1));
    }

    /// The arrow and paging keys move, and Enter opens a check.
    pub fn handleKey(self: *CheckRuns, key: Key, area: Rect) bool {
        if (!self.focused or self.checks.len == 0) return false;
        if (!key.is(.enter)) return rows.handleKey(self, key, self.checks.len, self.list(area).height);
        self.opened = self.checkAt(@min(self.selected, self.checks.len - 1));
        return true;
    }

    /// A click selects, a double click opens, and the wheel scrolls.
    pub fn handleMouse(self: *CheckRuns, event: MouseEvent, area: Rect) bool {
        switch (rows.handleMouse(self, event, self.list(area), self.checks.len)) {
            .none => return false,
            .scrolled => {},
            .row => |row| if (event.clicks == 2) {
                self.opened = self.checkAt(row);
            },
        }
        return true;
    }

    fn stateStyle(self: CheckRuns, state: CheckRun.State) Style {
        return switch (state) {
            .failed => self.failed_style,
            .running => self.running_style,
            .passed => self.passed_style,
            .queued, .skipped => self.meta_style,
        };
    }

    pub fn render(self: CheckRuns, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.checks.len == 0) return;
        buf.fill(area, " ", self.style);
        const inside = self.list(area);
        if (inside.height < area.height) {
            var rest = rows.rowRect(area, 0);
            for (std.enums.values(CheckRun.State)) |state| {
                const n = self.count(state);
                if (n == 0) continue;
                rest = rows.leftFmt(rest, "{d} {s}", .{ n, @tagName(state) }, self.stateStyle(state).over(self.style), buf);
                rest = rows.skip(rest, 2);
            }
        }
        const names = @min(rows.widest(self.checks, "name", 40), area.width / 2);
        var it = rows.visible(self, self.checks.len, inside);
        while (it.next()) |row| {
            const check = self.checks[self.checkAt(row.index).?];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.checks.len - 1), buf);
            const st = self.stateStyle(check.state).over(base);
            var rest = rows.left(row.rect, check.state.symbol(), st, buf);
            rest = rows.column(rows.skip(rest, 1), check.name, names, base, buf);
            if (check.elapsed_ms) |ms| {
                var scratch: [32]u8 = undefined;
                rest = rows.right(rest, format.duration(ms, &scratch), 0, self.meta_style.over(base), buf);
            }
            // A check that can be ignored does not hold up the merge.
            if (check.required) rest = rows.right(rest, "required", @min(text.width(check.note), 12), self.meta_style.over(base), buf);
            rows.cut(rest, check.note, if (check.state == .failed) st else self.meta_style.over(base), buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "what failed is on top" {
    var runs: CheckRuns = .{ .checks = &.{
        .{ .name = "build", .state = .passed, .elapsed_ms = 62_000 },
        .{ .name = "lint", .state = .queued },
        .{ .name = "test", .state = .failed, .note = "2 failed" },
    } };
    try expectRender(testing.allocator, 34, 4, runs,
        \\1 failed  1 queued  1 passed
        \\✗ test  2 failed
        \\○ lint
        \\✓ build                     1m 02s
    );
    const area: Rect = .init(0, 0, 34, 4);
    _ = runs.handleKey(.{ .code = .enter }, area);
    try testing.expectEqual(2, runs.takeOpened());
    try testing.expect(runs.handleMouse(.{ .col = 3, .row = 3, .button = .left, .action = .press, .clicks = 2 }, area));
    try testing.expectEqual(0, runs.takeOpened());
}
