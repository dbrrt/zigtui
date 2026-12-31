//! `MeshMtlsMatrix`: service-to-service mTLS identity matrix verifying SPIFFE
//! principal pairs, ALPN wire protocol, X.509 SVID TTL, and RBAC policy verdict.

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

pub const MtlsPolicyVerdict = enum {
    strict_mtls,
    permissive_plaintext,
    denied_rbac,
};

pub const SpiffeEdgeRow = struct {
    caller_spiffe: []const u8,
    callee_spiffe: []const u8,
    wire_proto: []const u8 = "h2/mTLS",
    cert_ttl_label: []const u8 = "19h",
    verdict: MtlsPolicyVerdict = .strict_mtls,
};

pub const MeshMtlsMatrix = struct {
    mesh_title: []const u8 = "SPIFFE mTLS Mesh: bistro.ns",
    edges: []const SpiffeEdgeRow = &.{},
    selected: usize = 0,
    audit_requested: ?usize = null,
    show_proto: bool = true,
    show_cert_ttl: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No SPIFFE mTLS peer edges",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    strict_success_style: Style = Style.default.withFg(.green).withBold(),
    permissive_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    denied_danger_style: Style = Style.default.withFg(.red).withBold(),
    proto_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn verdictBadge(v: MtlsPolicyVerdict) []const u8 {
        return switch (v) {
            .strict_mtls => "✓mTLS ",
            .permissive_plaintext => "~PERM ",
            .denied_rbac => "✕DENY ",
        };
    }

    pub fn nonStrictCount(self: MeshMtlsMatrix) usize {
        var count: usize = 0;
        for (self.edges) |ed| {
            if (ed.verdict != .strict_mtls) count += 1;
        }
        return count;
    }

    pub fn takeAudit(self: *MeshMtlsMatrix) ?usize {
        const req = self.audit_requested;
        self.audit_requested = null;
        return req;
    }

    pub fn handleKey(self: *MeshMtlsMatrix, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('p', .{})) {
            self.show_proto = !self.show_proto;
            return true;
        }
        if (key.matches('t', .{})) {
            self.show_cert_ttl = !self.show_cert_ttl;
            return true;
        }
        const n = self.edges.len;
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
            self.audit_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *MeshMtlsMatrix, event: MouseEvent, area: Rect) bool {
        const n = self.edges.len;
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
            if (next == cur) self.audit_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: MeshMtlsMatrix, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.edges.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.strict_success_style.over(self.style);
        const prm_st = self.permissive_warning_style.over(self.style);
        const den_st = self.denied_danger_style.over(self.style);
        const prt_st = self.proto_info_style.over(self.style);
        const alerts = self.nonStrictCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} strict",
                .{ n -| alerts, n },
                if (alerts > 0) prm_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.mesh_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const ed = self.edges[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const v_st = switch (ed.verdict) {
                .strict_mtls => ok_st,
                .permissive_plaintext => prm_st,
                .denied_rbac => den_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_cert_ttl) {
                rem = rows.rightFmt(rem, 6, " svid:{s}", .{ed.cert_ttl_label}, meta, buf);
            }
            if (self.show_proto) {
                rem = rows.rightFmt(rem, 6, " {s}", .{ed.wire_proto}, prt_st, buf);
            }

            rem = rows.left(rem, verdictBadge(ed.verdict), v_st, buf);
            var pair_buf: [56]u8 = undefined;
            const pair_txt = std.fmt.bufPrint(&pair_buf, "{s}->{s}", .{ ed.caller_spiffe, ed.callee_spiffe }) catch ed.caller_spiffe;
            rows.cut(
                rem,
                pair_txt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "mesh mtls matrix counts non-strict edges and toggles proto and svid ttl" {
    var mm: MeshMtlsMatrix = .{
        .edges = &.{
            .{ .caller_spiffe = "pos-gw", .callee_spiffe = "orders", .wire_proto = "h2/mTLS", .cert_ttl_label = "18h", .verdict = .strict_mtls },
            .{ .caller_spiffe = "guest-web", .callee_spiffe = "billing", .wire_proto = "h2c", .cert_ttl_label = "0h", .verdict = .denied_rbac },
        },
    };
    try testing.expectEqual(@as(usize, 1), mm.nonStrictCount());
    try testing.expect(mm.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), mm.selected);
    try testing.expect(mm.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), mm.takeAudit());
    try testing.expect(mm.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!mm.show_proto);
    try testing.expect(mm.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!mm.show_cert_ttl);
    try testing.expect(mm.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), mm.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    mm.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, mm, "");
    try expectRender(testing.allocator, 1, 1, MeshMtlsMatrix{}, "N");
}
