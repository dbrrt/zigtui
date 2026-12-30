//! `BisectLog`: `git bisect` session steps with remaining commit estimate,
//! verdict badges (`good`, `bad`, `skip`, `test`), and action requests.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const BisectVerdict = enum { good, bad, skip, current };

pub const BisectAction = enum { good, bad, skip, reset, inspect };

pub const BisectStep = struct {
    hash: []const u8,
    verdict: BisectVerdict = .good,
    subject: []const u8 = "",
    author: []const u8 = "",
};

pub const BisectLog = struct {
    steps: []const BisectStep = &.{},
    remaining_commits: u32 = 0,
    show_header: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No bisect session",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    good_success_style: Style = Style.default.withFg(.green),
    bad_danger_style: Style = Style.default.withFg(.red).withBold(),
    skip_warning_style: Style = Style.default.withFg(.yellow),
    current_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = struct { action: BisectAction, index: usize };

    /// Pending bisect action (`good`, `bad`, `skip`, `reset`, `inspect`), once.
    pub fn takeRequest(self: *BisectLog) ?Request {
        return rows.take(&self.request);
    }

    /// Approximate binary-search steps remaining for `remaining_commits`.
    pub fn estimatedSteps(self: BisectLog) u8 {
        if (self.remaining_commits == 0) return 0;
        return @intCast(32 - @clz(self.remaining_commits));
    }

    fn bodyArea(self: BisectLog, area: Rect) Rect {
        return rows.below(area, @intFromBool(self.show_header and area.height > 1));
    }

    /// `g`, `b`, `s`, `R` and Enter request bisect actions on the selected step.
    pub fn handleKey(self: *BisectLog, key: Key, area: Rect) bool {
        if (!self.focused or self.steps.len == 0) return false;
        const cur = @min(self.selected, self.steps.len - 1);
        const act: ?BisectAction = if (key.matches('g', .{}))
            .good
        else if (key.matches('b', .{}))
            .bad
        else if (key.matches('s', .{}))
            .skip
        else if (key.matches('R', .{ .shift = true }) or key.matches('r', .{}))
            .reset
        else if (key.is(.enter))
            .inspect
        else
            null;
        if (act) |a| {
            self.request = .{ .action = a, .index = cur };
            return true;
        }
        return rows.handleKey(self, key, self.steps.len, self.bodyArea(area).height);
    }

    pub fn handleMouse(self: *BisectLog, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, self.bodyArea(area), self.steps.len);
        if (hit == .row and event.clicks == 2) {
            self.request = .{ .action = .inspect, .index = hit.row };
        }
        return hit != .none;
    }

    pub fn render(self: BisectLog, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.show_header and area.height > 1) {
            var good_n: usize = 0;
            var bad_n: usize = 0;
            var skip_n: usize = 0;
            for (self.steps) |st| switch (st.verdict) {
                .good => good_n += 1,
                .bad => bad_n += 1,
                .skip => skip_n += 1,
                .current => {},
            };
            var head = rows.rowRect(area, 0);
            head = rows.rightFmt(head, 8, "{d}g {d}b {d}s", .{ good_n, bad_n, skip_n }, meta, buf);
            head = rows.left(head, "bisect ", self.header_style.over(self.style), buf);
            _ = rows.leftFmt(
                head,
                "· {d} left (~{d} steps)",
                .{ self.remaining_commits, self.estimatedSteps() },
                meta,
                buf,
            );
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;
        if (self.steps.len == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        var it = rows.visible(self, self.steps.len, body);
        while (it.next()) |row| {
            const step = self.steps[row.index];
            const current = row.index == @min(self.selected, self.steps.len - 1);
            const base = rows.start(self, row.rect, current, buf);
            const row_meta = self.meta_style.over(base);

            const tag, const tag_st = switch (step.verdict) {
                .good => .{ "✓ good", self.good_success_style.over(base) },
                .bad => .{ "✗ bad ", self.bad_danger_style.over(base) },
                .skip => .{ "~ skip", self.skip_warning_style.over(base) },
                .current => .{ "▸ test", self.current_accent_style.over(base) },
            };

            var rest = rows.column(row.rect, tag, 6, tag_st, buf);
            rest = rows.column(rest, step.hash, 7, row_meta, buf);
            if (step.author.len > 0) rest = rows.right(rest, step.author, 10, row_meta, buf);
            rows.cut(rest, step.subject, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "bisect log header estimate, verdicts and action keys" {
    var log: BisectLog = .{
        .remaining_commits = 7,
        .steps = &.{
            .{ .hash = "a1b2c3d", .verdict = .bad, .subject = "refactor broth timer", .author = "ken" },
            .{ .hash = "9f8e7d6", .verdict = .good, .subject = "tag v1.4 menu", .author = "mio" },
            .{ .hash = "5c4b3a2", .verdict = .current, .subject = "batch ticket queue" },
        },
    };
    try testing.expectEqual(@as(u8, 3), log.estimatedSteps());
    try expectRender(testing.allocator, 50, 4, log,
        \\bisect · 7 left (~3 steps)                1g 1b 0s
        \\✗ bad  a1b2c3d refactor broth timer            ken
        \\✓ good 9f8e7d6 tag v1.4 menu                   mio
        \\▸ test 5c4b3a2 batch ticket queue
    );
    const area: Rect = .init(0, 0, 50, 4);
    try testing.expect(log.handleKey(.{ .code = .{ .char = 'g' } }, area));
    const req = log.takeRequest().?;
    try testing.expectEqual(BisectAction.good, req.action);
    try testing.expectEqual(@as(usize, 0), req.index);
    try expectRender(testing.allocator, 0, 0, log, "");
    try expectRender(testing.allocator, 1, 1, BisectLog{}, "N");
}
