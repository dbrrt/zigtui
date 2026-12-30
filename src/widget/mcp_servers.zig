//! `McpServers`: Model Context Protocol servers with their transport, exposed
//! tools, ping time, and Space to turn each one on or off.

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

pub const McpServer = struct {
    name: []const u8,
    transport: enum { stdio, sse, http } = .stdio,
    status: enum { connected, starting, failed } = .connected,
    tools: u32 = 0,
    resources: u32 = 0,
    latency_ms: u64 = 0,
    detail: []const u8 = "",
};

pub const McpServers = struct {
    servers: []const McpServer = &.{},
    /// Which servers are enabled; all of them when empty.
    enabled: []bool = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    success_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red),
    accent_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { inspect: usize, reconnect: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *McpServers) ?Request {
        return rows.take(&self.request);
    }

    fn isOn(self: McpServers, i: usize) bool {
        if (self.enabled.len == 0) return true;
        return i < self.enabled.len and self.enabled[i];
    }

    /// Tools exposed across enabled, connected servers.
    pub fn activeTools(self: McpServers) u64 {
        var sum: u64 = 0;
        for (self.servers, 0..) |srv, i| {
            if (self.isOn(i) and srv.status == .connected) sum +|= srv.tools;
        }
        return sum;
    }

    /// Space enables or disables a server, `r` asks to reconnect, and Enter
    /// inspects its tools.
    pub fn handleKey(self: *McpServers, key: Key, area: Rect) bool {
        const n = self.servers.len;
        if (!self.focused or n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.matches(' ', .{})) {
            if (at >= self.enabled.len) return false;
            self.enabled[at] = !self.enabled[at];
        } else if (key.matches('r', .{})) {
            self.request = .{ .reconnect = at };
        } else if (key.is(.enter)) {
            self.request = .{ .inspect = at };
        } else return rows.handleKey(self, key, n, area.height);
        return true;
    }

    /// Clicking the leading mark toggles a server, a double click inspects it,
    /// and the wheel scrolls.
    pub fn handleMouse(self: *McpServers, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.servers.len);
        if (hit == .row) {
            if (event.col < area.x +| 2 and hit.row < self.enabled.len) {
                self.enabled[hit.row] = !self.enabled[hit.row];
            } else if (event.clicks == 2) {
                self.request = .{ .inspect = hit.row };
            }
        }
        return hit != .none;
    }

    pub fn render(self: McpServers, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.servers.len == 0) return;
        buf.fill(area, " ", self.style);
        const names = rows.widest(self.servers, "name", area.width / 3);
        var it = rows.visible(self, self.servers.len, area);
        while (it.next()) |row| {
            const srv = self.servers[row.index];
            const on = self.isOn(row.index);
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.servers.len - 1), buf);
            const meta = self.meta_style.over(base);
            const dot, const dot_st = if (!on)
                .{ "○ ", meta }
            else switch (srv.status) {
                .connected => .{ "● ", self.success_style.over(base) },
                .starting => .{ "◐ ", self.warning_style.over(base) },
                .failed => .{ "✗ ", self.danger_style.over(base) },
            };
            const transport = switch (srv.transport) {
                .stdio => "stdio",
                .sse => "sse",
                .http => "http",
            };
            var rest = rows.left(row.rect, dot, dot_st, buf);
            rest = rows.column(rest, srv.name, names, if (on) base else meta, buf);
            rest = rows.column(rest, transport, 5, meta, buf);
            if (on and srv.status == .connected and srv.latency_ms > 0) {
                var lat_buf: [32]u8 = undefined;
                rest = rows.right(rest, format.duration(srv.latency_ms, &lat_buf), 8, meta, buf);
            }
            if (srv.resources > 0) {
                rest = rows.rightFmt(rest, 6, "{d}t {d}r", .{ srv.tools, srv.resources }, if (on) self.accent_style.over(base) else meta, buf);
            } else if (srv.tools > 0) {
                rest = rows.rightFmt(rest, 6, "{d}t", .{srv.tools}, if (on) self.accent_style.over(base) else meta, buf);
            }
            const note = if (!on) "off" else srv.detail;
            rows.cut(rest, note, if (on and srv.status == .failed) self.danger_style.over(base) else meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "mcp server states, tool total and toggling" {
    var enabled = [_]bool{ true, true, false };
    var mcp: McpServers = .{
        .enabled = &enabled,
        .servers = &.{
            .{ .name = "kitchen-db", .transport = .stdio, .tools = 9, .resources = 3, .latency_ms = 14 },
            .{ .name = "supplier", .transport = .http, .status = .failed, .tools = 4, .detail = "502 bad gateway" },
            .{ .name = "recipes", .transport = .sse, .tools = 6 },
        },
    };
    try testing.expectEqual(@as(u64, 9), mcp.activeTools());
    try expectRender(testing.allocator, 52, 3, mcp,
        \\● kitchen-db stdio                        9t 3r 14ms
        \\✗ supplier   http  502 bad gateway                4t
        \\○ recipes    sse   off                            6t
    );
    const area: Rect = .init(0, 0, 52, 3);
    try testing.expect(mcp.handleKey(.{ .code = .{ .char = ' ' } }, area));
    try testing.expectEqual(@as(u64, 0), mcp.activeTools());
    try testing.expect(mcp.handleKey(.{ .code = .down }, area));
    try testing.expect(mcp.handleKey(.{ .code = .{ .char = 'r' } }, area));
    try testing.expectEqual(McpServers.Request{ .reconnect = 1 }, mcp.takeRequest().?);
    try expectRender(testing.allocator, 0, 0, mcp, "");
    try expectRender(testing.allocator, 1, 1, mcp, "○");
}
