//! `NetworkInterfaces`: network links with their state, IP address, live
//! receive and transmit rates, and error counts.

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

pub const NetInterface = struct {
    name: []const u8,
    kind: enum { eth, wifi, vpn, loop } = .eth,
    state: enum { up, down, dormant } = .up,
    address: []const u8 = "",
    rx_bytes_per_s: u64 = 0,
    tx_bytes_per_s: u64 = 0,
    errors: u64 = 0,
};

pub const NetworkInterfaces = struct {
    interfaces: []const NetInterface = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    up_style: Style = Style.default.withFg(.green),
    rx_style: Style = Style.default.withFg(.cyan),
    tx_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { inspect: usize, toggle: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *NetworkInterfaces) ?Request {
        return rows.take(&self.request);
    }

    /// Enter inspects an interface, and Space brings it up or down.
    pub fn handleKey(self: *NetworkInterfaces, key: Key, area: Rect) bool {
        const n = self.interfaces.len;
        if (!self.focused or n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.is(.enter)) {
            self.request = .{ .inspect = at };
        } else if (key.matches(' ', .{})) {
            self.request = .{ .toggle = at };
        } else return rows.handleKey(self, key, n, area.height);
        return true;
    }

    /// A click selects, a double click inspects, and the wheel scrolls.
    pub fn handleMouse(self: *NetworkInterfaces, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.interfaces.len);
        if (hit == .row and event.clicks == 2) self.request = .{ .inspect = hit.row };
        return hit != .none;
    }

    pub fn render(self: NetworkInterfaces, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.interfaces.len == 0) return;
        buf.fill(area, " ", self.style);
        const names = rows.widest(self.interfaces, "name", 10);
        var it = rows.visible(self, self.interfaces.len, area);
        while (it.next()) |row| {
            const nic = self.interfaces[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.interfaces.len - 1), buf);
            const meta = self.meta_style.over(base);
            const dot, const dot_st = switch (nic.state) {
                .up => .{ "● ", self.up_style.over(base) },
                .dormant => .{ "◐ ", self.tx_style.over(base) },
                .down => .{ "○ ", meta },
            };
            const kind_str = switch (nic.kind) {
                .eth => "eth",
                .wifi => "wifi",
                .vpn => "vpn",
                .loop => "loop",
            };
            var rest = rows.left(row.rect, dot, dot_st, buf);
            rest = rows.column(rest, nic.name, names, if (nic.state == .down) meta else base, buf);
            rest = rows.column(rest, kind_str, 4, meta, buf);
            if (nic.errors > 0) {
                var err_buf: [32]u8 = undefined;
                var tag_buf: [40]u8 = undefined;
                const tag = std.fmt.bufPrint(&tag_buf, "{s}e", .{format.compact(@floatFromInt(nic.errors), &err_buf)}) catch "";
                rest = rows.right(rest, tag, 6, self.danger_style.over(base), buf);
            }
            if (nic.state == .down) {
                rest = rows.right(rest, "down", 4, meta, buf);
            } else {
                var tx_buf: [32]u8 = undefined;
                var tx_rate: [40]u8 = undefined;
                const tx = std.fmt.bufPrint(&tx_rate, "↑{s}/s", .{format.size(nic.tx_bytes_per_s, &tx_buf)}) catch "";
                rest = rows.right(rest, tx, 8, self.tx_style.over(base), buf);

                var rx_buf: [32]u8 = undefined;
                var rx_rate: [40]u8 = undefined;
                const rx = std.fmt.bufPrint(&rx_rate, "↓{s}/s", .{format.size(nic.rx_bytes_per_s, &rx_buf)}) catch "";
                rest = rows.right(rest, rx, 8, self.rx_style.over(base), buf);
            }
            rows.cut(rest, nic.address, meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "network interfaces, throughput rates and down links" {
    var nics: NetworkInterfaces = .{ .interfaces = &.{
        .{ .name = "en0", .kind = .wifi, .address = "10.0.0.14/24", .rx_bytes_per_s = 1_572_864, .tx_bytes_per_s = 262_144 },
        .{ .name = "wg0", .kind = .vpn, .address = "100.64.0.2/32", .rx_bytes_per_s = 12_288, .tx_bytes_per_s = 4_096, .errors = 2 },
        .{ .name = "en1", .kind = .eth, .state = .down },
    } };
    try expectRender(testing.allocator, 54, 3, nics,
        \\● en0 wifi 10.0.0.14/24          ↓1.5 MiB/s ↑256 KiB/s
        \\● wg0 vpn  100.64.0.2/32       ↓12 KiB/s ↑4.0 KiB/s 2e
        \\○ en1 eth                                         down
    );
    const area: Rect = .init(0, 0, 54, 3);
    try testing.expect(nics.handleKey(.{ .code = .{ .char = ' ' } }, area));
    try testing.expectEqual(NetworkInterfaces.Request{ .toggle = 0 }, nics.takeRequest().?);
    try expectRender(testing.allocator, 0, 0, nics, "");
    try expectRender(testing.allocator, 1, 1, nics, "●");
}
