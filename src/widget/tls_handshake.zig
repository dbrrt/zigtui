//! `TlsHandshake`: stepwise TLS negotiation view displaying protocol version,
//! cipher suite, ALPN choice, certificate chain expiry, and phase timings.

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

pub const HandshakeStepState = enum { done, active, failed, pending };

pub const HandshakeStep = struct {
    phase: []const u8,
    detail: []const u8 = "",
    offset_ms: u32 = 0,
    state: HandshakeStepState = .done,
};

pub const TlsHandshake = struct {
    host: []const u8 = "",
    version: []const u8 = "TLS 1.3",
    cipher: []const u8 = "TLS_AES_256_GCM_SHA384",
    alpn: []const u8 = "h2",
    cert_chain: []const u8 = "",
    cert_days_left: i32 = 90,
    verified: bool = true,
    steps: []const HandshakeStep = &.{},
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No handshake steps",
    focused: bool = true,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    proto_accent_style: Style = Style.default.withFg(.cyan),
    ok_success_style: Style = Style.default.withFg(.green),
    warn_warning_style: Style = Style.default.withFg(.yellow),
    err_danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Step index picked with Enter or double-click, once.
    pub fn takePicked(self: *TlsHandshake) ?usize {
        return rows.take(&self.picked);
    }

    fn headerRows(self: TlsHandshake, area: Rect) usize {
        if (area.height <= 1) return 0;
        if (self.cert_chain.len > 0 and area.height > 2) return 2;
        return 1;
    }

    fn bodyArea(self: TlsHandshake, area: Rect) Rect {
        return rows.below(area, self.headerRows(area));
    }

    pub fn handleKey(self: *TlsHandshake, key: Key, area: Rect) bool {
        return rows.pickKey(self, key, "picked", self.steps.len, self.bodyArea(area).height);
    }

    pub fn handleMouse(self: *TlsHandshake, event: MouseEvent, area: Rect) bool {
        return rows.pickMouse(self, event, "picked", self.bodyArea(area), self.steps.len);
    }

    pub fn render(self: TlsHandshake, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const ok_st = self.ok_success_style.over(self.style);
        const warn_st = self.warn_warning_style.over(self.style);
        const err_st = self.err_danger_style.over(self.style);
        const accent = self.proto_accent_style.over(self.style);

        const hdr_n = self.headerRows(area);
        if (hdr_n >= 1) {
            var r0 = rows.rowRect(area, 0);
            const badge_sym: []const u8 = if (self.verified) "✓ " else "✗ ";
            r0 = rows.left(r0, badge_sym, if (self.verified) ok_st else err_st, buf);
            r0 = rows.leftFmt(r0, "{s} ", .{self.version}, accent, buf);
            if (self.alpn.len > 0) {
                r0 = rows.rightFmt(r0, 6, "alpn:{s}", .{self.alpn}, accent, buf);
            }
            if (self.cipher.len > 0) {
                r0 = rows.right(r0, self.cipher, 8, meta, buf);
            }
            rows.cut(r0, self.host, self.title_style.over(self.style), buf);
        }

        if (hdr_n >= 2) {
            var r1 = rows.rowRect(area, 1);
            r1 = rows.left(r1, "chain ", meta, buf);
            const days = std.math.clamp(self.cert_days_left, -9999, 99999);
            const dst = if (days <= 0) err_st else if (days < 14) warn_st else ok_st;
            r1 = rows.rightFmt(r1, 8, "{d}d", .{days}, dst, buf);
            rows.cut(r1, self.cert_chain, meta, buf);
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;
        if (self.steps.len == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        const sel = @min(self.selected, self.steps.len - 1);
        var it = rows.visible(self, self.steps.len, body);
        while (it.next()) |row| {
            const stp = self.steps[row.index];
            const current = row.index == sel;
            const base = rows.start(self, row.rect, current, buf);
            const row_meta = self.meta_style.over(base);

            const sym: []const u8 = switch (stp.state) {
                .done => "✓ ",
                .active => "● ",
                .failed => "✗ ",
                .pending => "○ ",
            };
            const sst = switch (stp.state) {
                .done => self.ok_success_style.over(base),
                .active => self.proto_accent_style.over(base),
                .failed => self.err_danger_style.over(base),
                .pending => row_meta,
            };

            var rest = rows.left(row.rect, sym, sst, buf);
            rest = rows.rightFmt(rest, 8, "+{d}ms", .{@min(stp.offset_ms, 999_999)}, row_meta, buf);
            rest = rows.left(rest, stp.phase, self.title_style.over(base), buf);
            if (stp.detail.len > 0 and rest.width > 2) {
                rest = rows.left(rest, "  ", row_meta, buf);
                rows.cut(rest, stp.detail, row_meta, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "tls handshake renders version, cipher, alpn, cert chain and negotiation steps" {
    var th: TlsHandshake = .{
        .host = "api.pos.local",
        .version = "TLS 1.3",
        .cipher = "AES_256_GCM",
        .alpn = "h2",
        .cert_chain = "Root CA › *.pos.local",
        .cert_days_left = 64,
        .steps = &.{
            .{ .phase = "ClientHello", .detail = "SNI api.pos.local", .offset_ms = 0 },
            .{ .phase = "ServerHello", .detail = "x25519 key share", .offset_ms = 8 },
            .{ .phase = "Finished", .detail = "1-RTT ready", .offset_ms = 14 },
        },
    };
    try expectRender(
        testing.allocator,
        52,
        5,
        th,
        \\✓ TLS 1.3 api.pos.local          AES_256_GCM alpn:h2
        \\chain Root CA › *.pos.local                      64d
        \\✓ ClientHello  SNI api.pos.local                +0ms
        \\✓ ServerHello  x25519 key share                 +8ms
        \\✓ Finished  1-RTT ready                        +14ms
        ,
    );
    const area: Rect = .init(0, 0, 52, 5);
    try testing.expect(th.handleKey(.{ .code = .down }, area));
    try testing.expect(th.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(usize, 1), th.takePicked().?);
    try expectRender(testing.allocator, 0, 0, th, "");
    try expectRender(testing.allocator, 1, 1, TlsHandshake{}, "N");
}
