//! `PortList`: local listening TCP and UDP ports with bind address, owning
//! process, PID, optional tunnel target, and keys to inspect or terminate.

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

pub const ListeningPort = struct {
    port: u16,
    protocol: enum { tcp, udp } = .tcp,
    bind: []const u8 = "127.0.0.1",
    exposed: bool = false,
    process: []const u8 = "",
    pid: u32 = 0,
    forwarded: []const u8 = "",
};

pub const PortList = struct {
    ports: []const ListeningPort = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No listening ports",
    focused: bool = true,
    style: Style = .{},
    local_style: Style = Style.default.withFg(.green),
    exposed_style: Style = Style.default.withFg(.yellow),
    port_style: Style = Style.default.withFg(.cyan).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { inspect: usize, kill: usize, forward: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *PortList) ?Request {
        return rows.take(&self.request);
    }

    /// Enter inspects a listener, `k` asks to stop its process, and `f` asks
    /// to forward the port.
    pub fn handleKey(self: *PortList, key: Key, area: Rect) bool {
        const n = self.ports.len;
        if (!self.focused or n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.is(.enter)) {
            self.request = .{ .inspect = at };
        } else if (key.matches('k', .{})) {
            self.request = .{ .kill = at };
        } else if (key.matches('f', .{})) {
            self.request = .{ .forward = at };
        } else return rows.handleKey(self, key, n, area.height);
        return true;
    }

    /// A click selects, a double click inspects, and the wheel scrolls.
    pub fn handleMouse(self: *PortList, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.ports.len);
        if (hit == .row and event.clicks == 2) self.request = .{ .inspect = hit.row };
        return hit != .none;
    }

    pub fn render(self: PortList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.ports.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }
        const binds = rows.widest(self.ports, "bind", 15);
        var it = rows.visible(self, self.ports.len, area);
        while (it.next()) |row| {
            const item = self.ports[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.ports.len - 1), buf);
            const meta = self.meta_style.over(base);
            const mark, const mark_st = if (item.exposed)
                .{ "◎ ", self.exposed_style.over(base) }
            else
                .{ "● ", self.local_style.over(base) };

            var port_buf: [16]u8 = undefined;
            const port_str = std.fmt.bufPrint(&port_buf, ":{d}", .{item.port}) catch "";
            const proto_str = switch (item.protocol) {
                .tcp => "tcp",
                .udp => "udp",
            };

            var rest = rows.left(row.rect, mark, mark_st, buf);
            rest = rows.column(rest, port_str, 6, self.port_style.over(base), buf);
            rest = rows.column(rest, proto_str, 3, meta, buf);
            rest = rows.column(rest, item.bind, binds, meta, buf);
            if (item.pid > 0) rest = rows.rightFmt(rest, 6, "pid {d}", .{item.pid}, meta, buf);
            if (item.forwarded.len > 0) rest = rows.rightFmt(rest, 8, "→ {s}", .{item.forwarded}, self.port_style.over(base), buf);
            rows.cut(rest, item.process, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "listening ports, exposure glyph and kill requests" {
    var list: PortList = .{ .ports = &.{
        .{ .port = 3000, .protocol = .tcp, .bind = "0.0.0.0", .exposed = true, .process = "menu-web", .pid = 4120, .forwarded = "80" },
        .{ .port = 5432, .protocol = .tcp, .bind = "127.0.0.1", .process = "postgres", .pid = 884 },
    } };
    try expectRender(testing.allocator, 48, 2, list,
        \\◎ :3000  tcp 0.0.0.0   menu-web    → 80 pid 4120
        \\● :5432  tcp 127.0.0.1 postgres          pid 884
    );
    const area: Rect = .init(0, 0, 48, 2);
    try testing.expect(list.handleKey(.{ .code = .{ .char = 'k' } }, area));
    try testing.expectEqual(PortList.Request{ .kill = 0 }, list.takeRequest().?);
    try expectRender(testing.allocator, 0, 0, list, "");
    try expectRender(testing.allocator, 1, 1, PortList{}, "N");
}
