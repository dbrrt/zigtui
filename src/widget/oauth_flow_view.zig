//! `OauthFlowView`: step-by-step OAuth 2.1 / OIDC PKCE handshake debugger
//! tracing `/authorize`, PKCE `S256` challenge, `/token` exchange, and JWT claims.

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

pub const OauthStepStatus = enum {
    verified_ok,
    in_flight,
    rejected_error,
};

pub const OauthFlowStepRow = struct {
    step_name: []const u8,
    claim_or_param: []const u8,
    latency_ms: u16 = 12,
    status: OauthStepStatus = .verified_ok,
};

pub const OauthFlowView = struct {
    flow_title: []const u8 = "OIDC PKCE (S256): staff-sso",
    granted_scopes: []const u8 = "openid pos:shift cellar:read",
    steps: []const OauthFlowStepRow = &.{},
    selected: usize = 0,
    replay_requested: ?usize = null,
    show_scopes: bool = true,
    show_latencies: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No OAuth2 / OIDC handshake steps",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ok_success_style: Style = Style.default.withFg(.green).withBold(),
    pending_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    error_danger_style: Style = Style.default.withFg(.red).withBold(),
    claim_info_style: Style = Style.default.withFg(.cyan),
    scope_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn statusGlyph(st: OauthStepStatus) []const u8 {
        return switch (st) {
            .verified_ok => "✓OK  ",
            .in_flight => "~WAIT",
            .rejected_error => "✕ERR ",
        };
    }

    pub fn failedStepCount(self: OauthFlowView) usize {
        var count: usize = 0;
        for (self.steps) |st| {
            if (st.status == .rejected_error) count += 1;
        }
        return count;
    }

    pub fn takeReplay(self: *OauthFlowView) ?usize {
        const req = self.replay_requested;
        self.replay_requested = null;
        return req;
    }

    pub fn handleKey(self: *OauthFlowView, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('s', .{})) {
            self.show_scopes = !self.show_scopes;
            return true;
        }
        if (key.matches('l', .{})) {
            self.show_latencies = !self.show_latencies;
            return true;
        }
        const n = self.steps.len;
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
            self.replay_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *OauthFlowView, event: MouseEvent, area: Rect) bool {
        const n = self.steps.len;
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
            if (next == cur) self.replay_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: OauthFlowView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.steps.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.ok_success_style.over(self.style);
        const wrn_st = self.pending_warning_style.over(self.style);
        const err_st = self.error_danger_style.over(self.style);
        const clm_st = self.claim_info_style.over(self.style);
        const scp_st = self.scope_accent_style.over(self.style);
        const errs = self.failedStepCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            if (self.show_scopes and self.granted_scopes.len > 0) {
                hdr = rows.rightFmt(hdr, 6, " [{s}]", .{self.granted_scopes}, scp_st, buf);
            } else {
                hdr = rows.rightFmt(
                    hdr,
                    6,
                    "{d} steps | {d} err",
                    .{ n, errs },
                    if (errs > 0) err_st else ok_st,
                    buf,
                );
            }
            rows.cut(hdr, self.flow_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const st = self.steps[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const s_st = switch (st.status) {
                .verified_ok => ok_st,
                .in_flight => wrn_st,
                .rejected_error => err_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_latencies) {
                rem = rows.rightFmt(rem, 6, " {d}ms", .{st.latency_ms}, meta, buf);
            }
            rem = rows.rightFmt(rem, 6, " {s}", .{st.claim_or_param}, clm_st, buf);

            var pbuf: [20]u8 = undefined;
            const ptxt = std.fmt.bufPrint(&pbuf, "{d}.{s} ", .{ idx + 1, statusGlyph(st.status) }) catch "";
            rem = rows.left(rem, ptxt, s_st, buf);

            rows.cut(
                rem,
                st.step_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "oauth flow view counts rejected steps and toggles scopes and latencies" {
    var ofv: OauthFlowView = .{
        .steps = &.{
            .{ .step_name = "GET /authorize", .claim_or_param = "pkce=S256", .latency_ms = 18, .status = .verified_ok },
            .{ .step_name = "POST /token", .claim_or_param = "invalid_verifier", .latency_ms = 31, .status = .rejected_error },
        },
    };
    try testing.expectEqual(@as(usize, 1), ofv.failedStepCount());
    try testing.expect(ofv.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ofv.selected);
    try testing.expect(ofv.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), ofv.takeReplay());
    try testing.expect(ofv.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!ofv.show_scopes);
    try testing.expect(ofv.handleKey(.{ .code = .{ .char = 'l' } }));
    try testing.expect(!ofv.show_latencies);
    try testing.expect(ofv.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ofv.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ofv.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ofv, "");
    try expectRender(testing.allocator, 1, 1, OauthFlowView{}, "N");
}
