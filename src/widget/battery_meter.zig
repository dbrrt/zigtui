//! `BatteryMeter`: how full a battery is, whether it charges, and how long it
//! takes to be full or empty. One row, or three with a frame.

const std = @import("std");
const bars = @import("../bars.zig");
const buffer_mod = @import("../buffer.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const BatteryMeter = struct {
    /// From 0 to 1.
    level: f64 = 0,
    state: enum { discharging, charging, full, idle } = .discharging,
    /// Until it is empty, or full while it charges.
    remaining_ms: ?u64 = null,
    /// Positive or negative, in watts.
    watts: ?f64 = null,
    low_from: f64 = 0.2,
    style: Style = .{},
    ok_style: Style = Style.default.withFg(.green),
    low_style: Style = Style.default.withFg(.red),
    border_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),

    fn part(self: BatteryMeter) f64 {
        return if (self.level > 0) @min(self.level, 1) else 0;
    }

    pub fn render(self: BatteryMeter, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const low = self.part() <= self.low_from and self.state == .discharging;
        const st = (if (low) self.low_style else self.ok_style).over(self.style);
        const border = self.border_style.over(self.style);
        const framed = area.height >= 3 and area.width >= 12;
        const width = @min(area.width / 2, 16);
        var beside: Rect = undefined;
        if (framed) {
            const box: Rect = .init(area.x, area.y, width, 3);
            _ = rows.left(rows.first(rows.rowRect(box, 0), 1), "╭", border, buf);
            buf.fill(.init(box.x + 1, box.y, width - 2, 1), "─", border);
            _ = buf.setString(box.right() - 1, box.y, "╮", 1, border);
            _ = buf.setString(box.x, box.y + 1, "│", 1, border);
            _ = buf.setString(box.right() - 1, box.y + 1, "├", 1, border);
            _ = buf.setString(box.x, box.y + 2, "╰", 1, border);
            buf.fill(.init(box.x + 1, box.y + 2, width - 2, 1), "─", border);
            _ = buf.setString(box.right() - 1, box.y + 2, "╯", 1, border);
            self.drawFill(.init(box.x + 1, box.y + 1, width - 2, 1), st, buf);
            beside = rows.skip(rows.rowRect(area, 1), width + 1);
        } else {
            const cells = @min(area.width, 5);
            self.drawFill(rows.first(rows.rowRect(area, 0), cells), st, buf);
            beside = rows.skip(rows.rowRect(area, 0), cells + 1);
        }
        const sign: []const u8 = if (low) "! " else switch (self.state) {
            .charging => "▲ ",
            .discharging => "▼ ",
            .full, .idle => "• ",
        };
        const number = rows.leftFmt(rows.left(beside, sign, st, buf), "{d:.0}%", .{self.part() * 100}, st.withBold(), buf);
        var a: [32]u8 = undefined;
        const word: []const u8 = switch (self.state) {
            .charging => " to full",
            .discharging => " left",
            .full => "full",
            .idle => "not charging",
        };
        const time = if (framed) rows.skip(rows.rowRect(area, 2), width + 1) else rows.skip(number, 1);
        var rest = time;
        if (self.state == .charging or self.state == .discharging) {
            if (self.remaining_ms) |ms| rest = rows.left(rows.left(rest, format.duration(ms, &a), self.style, buf), word, self.meta_style.over(self.style), buf);
        } else rest = rows.left(rest, word, self.meta_style.over(self.style), buf);
        if (!framed) return;
        const watts = self.watts orelse return;
        _ = rows.leftFmt(rows.skip(number, 2), "{d:.1} W", .{std.math.clamp(watts, -1e6, 1e6)}, self.meta_style.over(self.style), buf);
    }

    fn drawFill(self: BatteryMeter, lane: Rect, st: Style, buf: *Buffer) void {
        const cells: f64 = @floatFromInt(@as(u32, lane.width) * 8);
        buf.fill(lane, "·", self.border_style.over(self.style));
        const n: u32 = @intFromFloat(@round(self.part() * cells));
        if (n > 0) bars.draw(buf, lane, .right, 0, n, st);
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "in one row and with a frame" {
    const battery: BatteryMeter = .{ .level = 0.5, .remaining_ms = 7_200_000 };
    try expectRender(testing.allocator, 24, 1, battery, "██▌·· ▼ 50% 2h 00m left");
    try expectRender(testing.allocator, 20, 3, BatteryMeter{ .level = 0.1, .remaining_ms = 60_000 },
        \\╭────────╮
        \\│▊·······├ ! 10%
        \\╰────────╯ 1m 00s le
    );
}
