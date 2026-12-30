//! `PoolMeter`: connection pools with busy and idle slots, their limit, and
//! any callers waiting for one.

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

pub const PoolStat = struct {
    name: []const u8,
    active: u32 = 0,
    idle: u32 = 0,
    waiting: u32 = 0,
    max: u32 = 10,
    wait_ms: u64 = 0,
};

pub const PoolMeter = struct {
    pools: []const PoolStat = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    bar_width: u16 = 10,
    focused: bool = true,
    style: Style = .{},
    bar_style: Style = Style.default.withFg(.green),
    unfilled_style: Style = Style.default.withDim(),
    warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { inspect: usize, drain: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *PoolMeter) ?Request {
        return rows.take(&self.request);
    }

    /// Enter inspects a pool, and `d` asks to close its idle connections.
    pub fn handleKey(self: *PoolMeter, key: Key, area: Rect) bool {
        const n = self.pools.len;
        if (!self.focused or n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.is(.enter)) {
            self.request = .{ .inspect = at };
        } else if (key.matches('d', .{})) {
            self.request = .{ .drain = at };
        } else return rows.handleKey(self, key, n, area.height);
        return true;
    }

    /// A click selects, a double click inspects, and the wheel scrolls.
    pub fn handleMouse(self: *PoolMeter, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.pools.len);
        if (hit == .row and event.clicks == 2) self.request = .{ .inspect = hit.row };
        return hit != .none;
    }

    pub fn render(self: PoolMeter, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.pools.len == 0) return;
        buf.fill(area, " ", self.style);
        const names = rows.widest(self.pools, "name", area.width / 4);
        const bw = @min(self.bar_width, area.width / 3);
        var it = rows.visible(self, self.pools.len, area);
        while (it.next()) |row| {
            const p = self.pools[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.pools.len - 1), buf);
            const meta = self.meta_style.over(base);
            const warn = self.warning_style.over(base);
            var rest = rows.column(row.rect, p.name, names, base, buf);
            if (bw > 0 and rest.width > bw + 4) {
                const strip = rows.first(rest, bw);
                const cap = @max(@as(u64, p.max), @as(u64, p.active) +| @as(u64, p.idle), 1);
                const act: u16 = @intCast(@min(bw, (@as(u64, p.active) * bw + cap / 2) / cap));
                const idl: u16 = @intCast(@min(bw - act, (@as(u64, p.idle) * bw + cap / 2) / cap));
                buf.fill(strip, "─", self.unfilled_style.over(base));
                buf.fill(rows.first(strip, act), "█", if (p.waiting > 0) warn else self.bar_style.over(base));
                buf.fill(rows.first(rows.skip(strip, act), idl), "▒", meta);
                rest = rows.skip(rest, bw + 1);
            }
            var cnt_buf: [32]u8 = undefined;
            const counts = std.fmt.bufPrint(&cnt_buf, "{d}/{d}", .{ p.active, @max(p.max, p.active) }) catch "";
            rest = rows.column(rest, counts, 7, base, buf);
            if (p.waiting > 0) {
                var w_buf: [32]u8 = undefined;
                var msg_buf: [64]u8 = undefined;
                const msg = if (p.wait_ms > 0)
                    std.fmt.bufPrint(&msg_buf, "! {d} wait ({s})", .{ p.waiting, format.duration(p.wait_ms, &w_buf) }) catch ""
                else
                    std.fmt.bufPrint(&msg_buf, "! {d} wait", .{p.waiting}) catch "";
                rows.cut(rest, msg, warn, buf);
            } else if (p.idle > 0) {
                var idl_buf: [32]u8 = undefined;
                const msg = std.fmt.bufPrint(&idl_buf, "{d} idle", .{p.idle}) catch "";
                rows.cut(rest, msg, meta, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "active, idle and waiting connections" {
    var meter: PoolMeter = .{
        .bar_width = 10,
        .pools = &.{
            .{ .name = "orders", .active = 4, .idle = 3, .max = 10 },
            .{ .name = "reports", .active = 10, .waiting = 3, .max = 10, .wait_ms = 420 },
        },
    };
    try expectRender(testing.allocator, 44, 2, meter,
        \\orders  ████▒▒▒─── 4/10    3 idle
        \\reports ██████████ 10/10   ! 3 wait (420ms)
    );
    const area: Rect = .init(0, 0, 44, 2);
    try testing.expect(meter.handleKey(.{ .code = .{ .char = 'd' } }, area));
    try testing.expectEqual(PoolMeter.Request{ .drain = 0 }, meter.takeRequest().?);
    try expectRender(testing.allocator, 0, 0, meter, "");
    try expectRender(testing.allocator, 1, 1, meter, "");
}
