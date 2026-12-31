//! `SignatureCard`: GPG, SSH, and Sigstore commit/tag verification card
//! displaying signer identity, key fingerprint, and trust level.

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

pub const SigScheme = enum {
    ssh,
    gpg,
    sigstore,
};

pub const SigTrustState = enum {
    verified,
    unverified_key,
    bad_signature,
    unsigned,
};

pub const SignatureCard = struct {
    ref_name: []const u8 = "HEAD",
    scheme: SigScheme = .ssh,
    trust: SigTrustState = .verified,
    signer: []const u8 = "signer@example.com",
    fingerprint: []const u8 = "SHA256:0000",
    timestamp: []const u8 = "",
    verify_requested: bool = false,
    show_fingerprint: bool = true,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    good_success_style: Style = Style.default.withFg(.green).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    bad_danger_style: Style = Style.default.withFg(.red).withBold(),
    key_info_style: Style = Style.default.withFg(.cyan),
    scheme_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn isTrusted(self: SignatureCard) bool {
        return self.trust == .verified;
    }

    pub fn takeVerify(self: *SignatureCard) bool {
        const v = self.verify_requested;
        self.verify_requested = false;
        return v;
    }

    pub fn schemeLabel(s: SigScheme) []const u8 {
        return switch (s) {
            .ssh => "SSH-ED25519",
            .gpg => "OpenPGP",
            .sigstore => "Sigstore/Fulcio",
        };
    }

    pub fn trustBadge(t: SigTrustState) []const u8 {
        return switch (t) {
            .verified => "✓ VERIFIED",
            .unverified_key => "! UNKNOWN KEY",
            .bad_signature => "✕ BAD SIG",
            .unsigned => "· UNSIGNED",
        };
    }

    pub fn handleKey(self: *SignatureCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('f', .{})) {
            self.show_fingerprint = !self.show_fingerprint;
            return true;
        }
        if (key.is(.enter) or key.matches('v', .{})) {
            self.verify_requested = true;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *SignatureCard, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        if (event.isLeft(.press)) {
            self.verify_requested = true;
            return true;
        }
        return false;
    }

    pub fn render(self: SignatureCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const t_st = switch (self.trust) {
            .verified => self.good_success_style.over(self.style),
            .unverified_key => self.warn_warning_style.over(self.style),
            .bad_signature, .unsigned => self.bad_danger_style.over(self.style),
        };
        const key_st = self.key_info_style.over(self.style);
        const sch_st = self.scheme_accent_style.over(self.style);

        var cur_y: u16 = 0;
        if (self.show_header and cur_y < area.height) {
            var hdr = rows.rowRect(area, cur_y);
            _ = buf.setCell(
                hdr.x,
                hdr.y,
                if (self.focused) "◆" else " ",
                if (self.focused) self.selected_style.over(self.style) else self.style,
            );
            if (hdr.width > 2) {
                hdr = .init(hdr.x + 2, hdr.y, hdr.width - 2, 1);
                hdr = rows.rightFmt(hdr, 6, "[{s}]", .{trustBadge(self.trust)}, t_st, buf);
                var rbuf: [48]u8 = undefined;
                const rtxt = std.fmt.bufPrint(&rbuf, "Signature: {s}", .{self.ref_name}) catch self.ref_name;
                rows.cut(hdr, rtxt, self.header_style.over(self.style), buf);
            }
            cur_y += 1;
        }

        if (cur_y < area.height) {
            var sr = rows.rowRect(area, cur_y);
            if (self.timestamp.len > 0) {
                sr = rows.rightFmt(sr, 6, " {s}", .{self.timestamp}, meta, buf);
            }
            sr = rows.left(sr, "  Signer: ", meta, buf);
            sr = rows.left(sr, self.signer, self.label_style.over(self.style), buf);
            sr = rows.left(sr, " via ", meta, buf);
            rows.cut(sr, schemeLabel(self.scheme), sch_st, buf);
            cur_y += 1;
        }

        if (self.show_fingerprint and self.fingerprint.len > 0 and cur_y < area.height) {
            var fr = rows.rowRect(area, cur_y);
            fr = rows.left(fr, "  Key ID: ", meta, buf);
            rows.cut(fr, self.fingerprint, key_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "signature card displays cryptographic trust state and triggers re-verification" {
    var sc: SignatureCard = .{
        .ref_name = "tag/v1.4.0",
        .scheme = .ssh,
        .trust = .verified,
        .signer = "Auguste <auguste@bistro.dev>",
        .fingerprint = "SHA256:k8Lp9xR4vN2mQ7z",
        .timestamp = "2026-04-17",
    };
    try testing.expect(sc.isTrusted());
    try testing.expect(sc.handleKey(.{ .code = .{ .char = 'v' } }));
    try testing.expect(sc.takeVerify());
    try testing.expect(sc.handleKey(.{ .code = .{ .char = 'f' } }));
    try testing.expect(!sc.show_fingerprint);
    try testing.expect(sc.handleMouse(.{ .col = 4, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 4)));
    try testing.expect(sc.takeVerify());
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 4));
    defer buf.deinit();
    sc.render(.init(0, 0, 56, 4), &buf);
    try expectRender(testing.allocator, 0, 0, sc, "");
    try expectRender(testing.allocator, 1, 1, SignatureCard{}, "◆");
}
