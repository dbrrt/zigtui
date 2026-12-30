//! `ConnectionList`: open sockets, which program has them, and what goes
//! through them.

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

pub const Connection = struct {
    protocol: []const u8 = "tcp",
    local: []const u8,
    /// Empty while it listens.
    remote: []const u8 = "",
    state: enum { listening, connecting, open, closing } = .open,
    process: []const u8 = "",
    /// Bytes per second.
    sent: u64 = 0,
    received: u64 = 0,
};

pub const ConnectionList = struct {
    connections: []const Connection = &.{},
    selected: usize = 0,
    offset: usize = 0,
    /// The one to close.
    closing: ?usize = null,
    focused: bool = true,
    style: Style = .{},
    open_style: Style = Style.default.withFg(.green),
    listening_style: Style = Style.default.withFg(.blue),
    changing_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeClosing(self: *ConnectionList) ?usize {
        return rows.take(&self.closing);
    }

    /// `x` asks to close a connection.
    pub fn handleKey(self: *ConnectionList, key: Key, area: Rect) bool {
        const n = self.connections.len;
        if (!self.focused or n == 0) return false;
        if (!key.matches('x', .{})) return rows.handleKey(self, key, n, area.height);
        self.closing = @min(self.selected, n - 1);
        return true;
    }

    /// A click selects, and the wheel scrolls.
    pub fn handleMouse(self: *ConnectionList, event: MouseEvent, area: Rect) bool {
        return rows.handleMouse(self, event, area, self.connections.len) != .none;
    }

    pub fn render(self: ConnectionList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.connections.len == 0) return;
        buf.fill(area, " ", self.style);
        const protocols = rows.widest(self.connections, "protocol", 5);
        const locals = rows.widest(self.connections, "local", area.width / 4);
        const processes = rows.widest(self.connections, "process", area.width / 5);
        var it = rows.visible(self, self.connections.len, area);
        while (it.next()) |row| {
            const c = self.connections[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.connections.len - 1), buf);
            const meta = self.meta_style.over(base);
            const symbol: []const u8, const st = switch (c.state) {
                .listening => .{ "◉", self.listening_style },
                .connecting => .{ "◐", self.changing_style },
                .open => .{ "●", self.open_style },
                .closing => .{ "○", self.changing_style },
            };
            var rest = rows.skip(rows.left(row.rect, symbol, st.over(base), buf), 1);
            rest = rows.column(rest, c.process, processes, base, buf);
            rest = rows.column(rest, c.protocol, protocols, meta, buf);
            rest = rows.column(rest, c.local, locals, base, buf);
            if (rest.width >= 34) {
                const tail = rows.skip(rest, rest.width - 17);
                rest = rows.first(rest, rest.width - 18);
                rate(rows.first(tail, 8), "↓", c.received, base, meta, buf);
                rate(rows.skip(tail, 9), "↑", c.sent, base, meta, buf);
            }
            if (c.state == .listening) {
                rows.cut(rest, "listening", self.listening_style.over(base), buf);
            } else rows.cut(rows.left(rest, "→ ", meta, buf), c.remote, base, buf);
        }
    }

    fn rate(row: Rect, arrow: []const u8, bytes: u64, base: Style, meta: Style, buf: *Buffer) void {
        if (bytes == 0) return;
        var a: [32]u8 = undefined;
        const rest = rows.left(row, arrow, meta, buf);
        _ = rows.number(rest, format.compact(@floatFromInt(bytes), &a), rest.width, base, buf);
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "a listener and an open connection" {
    var list: ConnectionList = .{ .selected = 1, .connections = &.{
        .{ .local = "*:80", .state = .listening, .process = "menu" },
        .{ .local = ":80", .remote = "10.0.0.7:5123", .process = "menu", .sent = 1200 },
    } };
    try expectRender(testing.allocator, 52, 2, list,
        \\◉ menu tcp *:80 listening
        \\● menu tcp :80  → 10.0.0.7:5123             ↑   1.2k
    );
    _ = list.handleKey(.{ .code = .{ .char = 'x' } }, .init(0, 0, 52, 2));
    try testing.expectEqual(1, list.takeClosing());
}
