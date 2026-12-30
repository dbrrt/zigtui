//! `FeatureFlagList`: flags that are on for some of the users, with a bar to
//! set for how many.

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

pub const FeatureFlag = struct {
    name: []const u8,
    enabled: bool = false,
    /// Who sees it while it is on.
    percent: u8 = 100,
    note: []const u8 = "",
};

pub const FeatureFlagList = struct {
    /// Changed in place.
    flags: []FeatureFlag = &.{},
    selected: usize = 0,
    offset: usize = 0,
    changed: ?usize = null,
    /// Percent to go up or down by with one key.
    step: u8 = 5,
    bar_width: u16 = 12,
    focused: bool = true,
    style: Style = .{},
    on_style: Style = Style.default.withFg(.green),
    off_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// The flag that was changed, once.
    pub fn takeChanged(self: *FeatureFlagList) ?usize {
        return rows.take(&self.changed);
    }

    /// Space turns a flag on or off, and Left and Right change for how many.
    pub fn handleKey(self: *FeatureFlagList, key: Key, area: Rect) bool {
        const n = self.flags.len;
        if (!self.focused or n == 0) return false;
        const at = @min(self.selected, n - 1);
        const flag = &self.flags[at];
        const was = flag.*;
        if (key.matches(' ', .{})) {
            flag.enabled = !flag.enabled;
        } else if (key.is(.left)) {
            flag.percent -|= self.step;
        } else if (key.is(.right)) {
            flag.percent = @min(flag.percent +| self.step, 100);
        } else return rows.handleKey(self, key, n, area.height);
        if (was.enabled != flag.enabled or was.percent != flag.percent) self.changed = at;
        return true;
    }

    fn bar(self: FeatureFlagList, row: Rect) Rect {
        const width = @min(self.bar_width, row.width / 3);
        return rows.first(rows.skip(row, row.width - width), width);
    }

    /// A click on the sign turns a flag on or off, and one on the bar sets
    /// for how many.
    pub fn handleMouse(self: *FeatureFlagList, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.flags.len);
        if (hit == .none) return false;
        if (hit != .row) return true;
        const flag = &self.flags[hit.row];
        const strip = self.bar(.init(area.x, event.row, area.width, 1));
        if (event.col < area.x + 3) {
            flag.enabled = !flag.enabled;
        } else if (strip.contains(event.position())) {
            flag.percent = @intCast((@as(u32, event.col - strip.x) + 1) * 100 / strip.width);
        } else return true;
        self.changed = hit.row;
        return true;
    }

    pub fn render(self: FeatureFlagList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.flags.len == 0) return;
        buf.fill(area, " ", self.style);
        const names = rows.widest(self.flags, "name", area.width / 2);
        var it = rows.visible(self, self.flags.len, area);
        while (it.next()) |row| {
            const flag = self.flags[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.flags.len - 1), buf);
            const st = (if (flag.enabled) self.on_style else self.off_style).over(base);
            const strip = self.bar(row.rect);
            var rest = rows.first(row.rect, row.rect.width -| (strip.width + 1));
            rows.bar(strip, @as(f64, @floatFromInt(flag.percent)) / 100, st, self.off_style.over(base), buf);
            rest = rows.left(rest, if (flag.enabled) "◉  " else "○  ", st, buf);
            rest = rows.rightFmt(rest, 6, "{d: >3}%", .{@min(flag.percent, 100)}, st, buf);
            rest = rows.column(rest, flag.name, names, if (flag.enabled) base else self.off_style.over(base), buf);
            rows.cut(rest, flag.note, self.off_style.over(base), buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "turning on, and for how many" {
    var flags = [_]FeatureFlag{ .{ .name = "cold soup", .percent = 50 }, .{ .name = "robots", .enabled = true } };
    var list: FeatureFlagList = .{ .flags = &flags, .bar_width = 10 };
    const area: Rect = .init(0, 0, 32, 2);
    _ = list.handleKey(.{ .code = .{ .char = ' ' } }, area);
    try testing.expectEqual(0, list.takeChanged());
    try expectRender(testing.allocator, 32, 2, list,
        \\◉  cold soup      50% ━━━━━─────
        \\◉  robots        100% ━━━━━━━━━━
    );
    _ = list.handleMouse(.{ .col = 24, .row = 1, .button = .left, .action = .press }, area);
    try testing.expectEqual(30, flags[1].percent);
    try testing.expectEqual(1, list.takeChanged());
}
