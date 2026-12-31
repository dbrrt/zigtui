//! `KeyringBrowser`: SSH, OpenPGP, and `age` cryptographic keys inventory showing
//! algorithm (`Ed25519`/`RSA4096`), fingerprint suffix, expiry label, and trust tier.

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

pub const KeyTrustLevel = enum {
    ultimate_trust,
    marginal_trust,
    expired_or_revoked,
};

pub const KeyringItemRow = struct {
    identity_label: []const u8,
    algo_tag: []const u8 = "Ed25519",
    fingerprint_short: []const u8,
    expiry_label: []const u8 = "2027-04",
    trust: KeyTrustLevel = .ultimate_trust,
};

pub const KeyringBrowser = struct {
    vault_title: []const u8 = "Keyring: ~/.gnupg + ssh-agent",
    keys: []const KeyringItemRow = &.{},
    selected: usize = 0,
    export_requested: ?usize = null,
    show_fingerprints: bool = true,
    show_expiry: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No cryptographic keys in keyring",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ultimate_success_style: Style = Style.default.withFg(.green).withBold(),
    marginal_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    revoked_danger_style: Style = Style.default.withFg(.red).withBold(),
    algo_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn trustBadge(tr: KeyTrustLevel) []const u8 {
        return switch (tr) {
            .ultimate_trust => "✓ULT ",
            .marginal_trust => "~MRG ",
            .expired_or_revoked => "✕EXP ",
        };
    }

    pub fn invalidKeyCount(self: KeyringBrowser) usize {
        var count: usize = 0;
        for (self.keys) |ky| {
            if (ky.trust == .expired_or_revoked) count += 1;
        }
        return count;
    }

    pub fn takeExport(self: *KeyringBrowser) ?usize {
        const req = self.export_requested;
        self.export_requested = null;
        return req;
    }

    pub fn handleKey(self: *KeyringBrowser, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('f', .{})) {
            self.show_fingerprints = !self.show_fingerprints;
            return true;
        }
        if (key.matches('e', .{})) {
            self.show_expiry = !self.show_expiry;
            return true;
        }
        const n = self.keys.len;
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
            self.export_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *KeyringBrowser, event: MouseEvent, area: Rect) bool {
        const n = self.keys.len;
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
            if (next == cur) self.export_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: KeyringBrowser, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.keys.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ult_st = self.ultimate_success_style.over(self.style);
        const mrg_st = self.marginal_warning_style.over(self.style);
        const rev_st = self.revoked_danger_style.over(self.style);
        const alg_st = self.algo_info_style.over(self.style);
        const bad_cnt = self.invalidKeyCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} keys | {d} exp",
                .{ n, bad_cnt },
                if (bad_cnt > 0) rev_st else ult_st,
                buf,
            );
            rows.cut(hdr, self.vault_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const ky = self.keys[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const tr_st = switch (ky.trust) {
                .ultimate_trust => ult_st,
                .marginal_trust => mrg_st,
                .expired_or_revoked => rev_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_expiry and ky.expiry_label.len > 0) {
                rem = rows.rightFmt(rem, 6, " {s}", .{ky.expiry_label}, meta, buf);
            }
            if (self.show_fingerprints and ky.fingerprint_short.len > 0) {
                rem = rows.rightFmt(rem, 6, " :{s}", .{ky.fingerprint_short}, meta, buf);
            }
            rem = rows.rightFmt(rem, 6, " [{s}]", .{ky.algo_tag}, alg_st, buf);

            rem = rows.left(rem, trustBadge(ky.trust), tr_st, buf);
            rows.cut(
                rem,
                ky.identity_label,
                if (is_sel)
                    self.selected_style.over(self.style)
                else if (ky.trust == .expired_or_revoked)
                    meta
                else
                    self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "keyring browser counts expired keys and toggles fingerprints and expiry" {
    var kb: KeyringBrowser = .{
        .keys = &.{
            .{ .identity_label = "chef@bistro.paris", .algo_tag = "Ed25519", .fingerprint_short = "9F4A12", .expiry_label = "2027-09", .trust = .ultimate_trust },
            .{ .identity_label = "deploy-2023", .algo_tag = "RSA4096", .fingerprint_short = "C01E88", .expiry_label = "2024-01", .trust = .expired_or_revoked },
        },
    };
    try testing.expectEqual(@as(usize, 1), kb.invalidKeyCount());
    try testing.expect(kb.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), kb.selected);
    try testing.expect(kb.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), kb.takeExport());
    try testing.expect(kb.handleKey(.{ .code = .{ .char = 'f' } }));
    try testing.expect(!kb.show_fingerprints);
    try testing.expect(kb.handleKey(.{ .code = .{ .char = 'e' } }));
    try testing.expect(!kb.show_expiry);
    try testing.expect(kb.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), kb.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    kb.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, kb, "");
    try expectRender(testing.allocator, 1, 1, KeyringBrowser{}, "N");
}
