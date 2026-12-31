//! `NetworkPolicyMap`: pod-selector ingress/egress allow matrix verifying
//! permitted port paths between workload tiers.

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

pub const PolicyVerdictCell = enum {
    allow,
    deny,
    log_only,
};

pub const PolicyPathRule = struct {
    source_tier: []const u8,
    dest_tier: []const u8,
    port_proto: []const u8 = "443/tcp",
    direction: []const u8 = "ING",
    verdict: PolicyVerdictCell = .allow,
};

pub const NetworkPolicyMap = struct {
    namespace_title: []const u8 = "NetworkPolicy Paths",
    rules: []const PolicyPathRule = &.{},
    selected: usize = 0,
    verify_requested: ?usize = null,
    show_ports: bool = true,
    show_directions: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No NetworkPolicy paths",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    allow_success_style: Style = Style.default.withFg(.green).withBold(),
    deny_danger_style: Style = Style.default.withFg(.red).withBold(),
    log_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    port_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn verdictBadge(v: PolicyVerdictCell) []const u8 {
        return switch (v) {
            .allow => "[✓ALLOW] ",
            .deny => "[✕DENY]  ",
            .log_only => "[~AUDIT] ",
        };
    }

    pub fn deniedCount(self: NetworkPolicyMap) usize {
        var count: usize = 0;
        for (self.rules) |rl| {
            if (rl.verdict == .deny) count += 1;
        }
        return count;
    }

    pub fn takeVerify(self: *NetworkPolicyMap) ?usize {
        const v = self.verify_requested;
        self.verify_requested = null;
        return v;
    }

    pub fn handleKey(self: *NetworkPolicyMap, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('p', .{})) {
            self.show_ports = !self.show_ports;
            return true;
        }
        if (key.matches('d', .{})) {
            self.show_directions = !self.show_directions;
            return true;
        }
        const n = self.rules.len;
        if (n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (key.is(.enter)) {
            self.verify_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *NetworkPolicyMap, event: MouseEvent, area: Rect) bool {
        const n = self.rules.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (event.action == .scroll_up) {
            self.selected = cur -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.verify_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: NetworkPolicyMap, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.rules.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const alw_st = self.allow_success_style.over(self.style);
        const dny_st = self.deny_danger_style.over(self.style);
        const log_st = self.log_warning_style.over(self.style);
        const prt_st = self.port_info_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} paths · {d} deny",
                .{ n, self.deniedCount() },
                prt_st,
                buf,
            );
            rows.cut(hdr, self.namespace_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const rl = self.rules[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const v_st = switch (rl.verdict) {
                .allow => alw_st,
                .deny => dny_st,
                .log_only => log_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_ports) {
                rem = rows.rightFmt(rem, 6, " :{s}", .{rl.port_proto}, prt_st, buf);
            }
            if (self.show_directions) {
                rem = rows.rightFmt(rem, 6, " [{s}]", .{rl.direction}, meta, buf);
            }

            rem = rows.left(rem, verdictBadge(rl.verdict), v_st, buf);
            var pbuf: [48]u8 = undefined;
            const ptxt = std.fmt.bufPrint(&pbuf, "{s} -> {s}", .{ rl.source_tier, rl.dest_tier }) catch rl.source_tier;
            rows.cut(
                rem,
                ptxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "network policy map counts denied paths and toggles port and direction badges" {
    var np: NetworkPolicyMap = .{
        .namespace_title = "NetPol: bistro-orders",
        .rules = &.{
            .{ .source_tier = "pos-edge", .dest_tier = "order-api", .port_proto = "8443/tcp", .direction = "ING", .verdict = .allow },
            .{ .source_tier = "pos-edge", .dest_tier = "pg-pantry", .port_proto = "5432/tcp", .direction = "EGR", .verdict = .deny },
        },
    };
    try testing.expectEqual(@as(usize, 1), np.deniedCount());
    try testing.expect(np.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), np.selected);
    try testing.expect(np.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), np.takeVerify());
    try testing.expect(np.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!np.show_ports);
    try testing.expect(np.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!np.show_directions);
    try testing.expect(np.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), np.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    np.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, np, "");
    try expectRender(testing.allocator, 1, 1, NetworkPolicyMap{}, "N");
}
