//! `QuotaBars`: how much of something is used and how much is reserved, up
//! to a limit.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Quota = struct {
    name: []const u8,
    used: f64 = 0,
    /// More than is used, or used without being reserved.
    reserved: f64 = 0,
    limit: f64 = 0,
    unit: []const u8 = "",
};

pub const QuotaBars = struct {
    quotas: []const Quota = &.{},
    offset: usize = 0,
    /// From this part on it is nearly used up.
    warn_from: f64 = 0.8,
    focused: bool = false,
    style: Style = .{},
    used_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red),
    reserved_style: Style = Style.default.withFg(.blue),
    track_style: Style = Style.default.withDim(),

    /// The arrow and paging keys scroll.
    pub fn handleKey(self: *QuotaBars, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        const move = rows.Viewport.Move.fromKey(key) orelse return false;
        const v = rows.viewport(self, self.quotas.len, area.height);
        if (v.maxOffset() == 0) return false;
        self.offset = v.scrolled(move);
        return true;
    }

    /// The wheel scrolls.
    pub fn handleMouse(self: *QuotaBars, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position())) return false;
        const v = rows.viewport(self, self.quotas.len, area.height);
        self.offset = event.scrolled(v.offset, v.maxOffset()) orelse return false;
        return true;
    }

    fn part(value: f64, limit: f64) f64 {
        const p = value / limit;
        return if (p >= 0) p else 0;
    }

    pub fn render(self: QuotaBars, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.quotas.len == 0) return;
        buf.fill(area, " ", self.style);
        const names = rows.widest(self.quotas, "name", area.width / 3);
        var it = rows.visible(self, self.quotas.len, area);
        while (it.next()) |row| {
            const quota = self.quotas[row.index];
            const used = part(quota.used, quota.limit);
            const st = (if (used >= 1) self.danger_style else if (used >= self.warn_from) self.warning_style else self.used_style).over(self.style);
            var a: [32]u8 = undefined;
            var b: [32]u8 = undefined;
            var rest = rows.column(row.rect, quota.name, names, self.style, buf);
            const numbers = @min(rest.width / 2, 20);
            const label = rows.skip(rest, rest.width - numbers);
            const tail = rows.leftFmt(label, "{s}/{s}", .{ format.compact(quota.used, &a), format.compact(quota.limit, &b) }, st, buf);
            _ = rows.left(rows.skip(tail, 1), quota.unit, self.track_style.over(self.style), buf);
            rest = rows.first(rest, rest.width - numbers -| 1);
            // What is reserved is behind what is used.
            rows.bar(rest, part(quota.reserved, quota.limit), self.reserved_style.over(self.style), self.track_style.over(self.style), buf);
            const cells: u16 = @intFromFloat(@round(@min(used, 1) * @as(f64, @floatFromInt(rest.width))));
            buf.fill(rows.first(rest, cells), "█", st);
            if (used > 1 and !rest.isEmpty()) _ = buf.setString(rest.right() - 1, rest.y, "▶", 1, st);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "used, reserved and over the limit" {
    const quotas: QuotaBars = .{ .quotas = &.{
        .{ .name = "plates", .used = 40, .reserved = 80, .limit = 100 },
        .{ .name = "gas", .used = 12, .limit = 10, .unit = "l" },
        .{ .name = "none" },
    } };
    try expectRender(testing.allocator, 30, 3, quotas,
        \\plates ████━━━━━── 40/100
        \\gas    ██████████▶ 12/10 l
        \\none   ─────────── 0/0
    );
}
