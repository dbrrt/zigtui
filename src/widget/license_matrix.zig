//! `LicenseMatrix`: dependency license inventory (`MIT`, `Apache-2.0`,
//! `MPL-2.0`, `GPL-3.0`) checking compatibility against workspace policy.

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

pub const PolicyVerdict = enum {
    allowed,
    review,
    denied,
};

pub const PackageLicense = struct {
    package: []const u8,
    spdx: []const u8,
    verdict: PolicyVerdict = .allowed,
    copyleft: bool = false,
    attribution_ok: bool = true,
};

pub const LicenseMatrix = struct {
    title: []const u8 = "License Policy",
    policy_name: []const u8 = "permissive",
    packages: []const PackageLicense = &.{},
    selected: usize = 0,
    waive_requested: ?usize = null,
    show_copyleft: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No dependency licenses scanned",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    allow_success_style: Style = Style.default.withFg(.green).withBold(),
    review_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    deny_danger_style: Style = Style.default.withFg(.red).withBold(),
    spdx_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn deniedCount(self: LicenseMatrix) usize {
        var count: usize = 0;
        for (self.packages) |pk| {
            if (pk.verdict == .denied) count += 1;
        }
        return count;
    }

    pub fn takeWaive(self: *LicenseMatrix) ?usize {
        const w = self.waive_requested;
        self.waive_requested = null;
        return w;
    }

    pub fn verdictTag(v: PolicyVerdict) []const u8 {
        return switch (v) {
            .allowed => "✓ ALLOW",
            .review => "! REVW ",
            .denied => "✕ DENY ",
        };
    }

    pub fn handleKey(self: *LicenseMatrix, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('c', .{})) {
            self.show_copyleft = !self.show_copyleft;
            return true;
        }
        const n = self.packages.len;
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
        if (key.is(.enter) or key.matches('w', .{})) {
            self.waive_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *LicenseMatrix, event: MouseEvent, area: Rect) bool {
        const n = self.packages.len;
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
            if (next == cur) self.waive_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: LicenseMatrix, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.packages.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const alw_st = self.allow_success_style.over(self.style);
        const rev_st = self.review_warning_style.over(self.style);
        const den_st = self.deny_danger_style.over(self.style);
        const spx_st = self.spdx_info_style.over(self.style);

        const den = self.deniedCount();
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "[{s}] {d} denied",
                .{ self.policy_name, den },
                if (den > 0) den_st else alw_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const pk = self.packages[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const v_st = switch (pk.verdict) {
                .allowed => alw_st,
                .review => rev_st,
                .denied => den_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_copyleft) {
                rem = rows.right(
                    rem,
                    if (pk.copyleft) " copyleft" else " permissv",
                    4,
                    if (pk.copyleft) rev_st else meta,
                    buf,
                );
            }

            var vbuf: [16]u8 = undefined;
            const vtxt = std.fmt.bufPrint(&vbuf, "[{s}] ", .{verdictTag(pk.verdict)}) catch "";
            rem = rows.left(rem, vtxt, v_st, buf);

            var pbuf: [24]u8 = undefined;
            const ptxt = std.fmt.bufPrint(&pbuf, "{s:<14} ", .{pk.package}) catch pk.package;
            rem = rows.left(
                rem,
                ptxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            rows.cut(rem, pk.spdx, spx_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "license matrix checks SPDX policy verdicts and requests waivers" {
    var lm: LicenseMatrix = .{
        .packages = &.{
            .{ .package = "pantry-io", .spdx = "MIT", .verdict = .allowed },
            .{ .package = "saffron-xml", .spdx = "MPL-2.0", .verdict = .review, .copyleft = true },
            .{ .package = "gastro- solver", .spdx = "GPL-3.0-only", .verdict = .denied, .copyleft = true },
        },
    };
    try testing.expectEqual(@as(usize, 1), lm.deniedCount());
    try testing.expect(lm.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), lm.selected);
    try testing.expect(lm.handleKey(.{ .code = .{ .char = 'w' } }));
    try testing.expectEqual(@as(?usize, 1), lm.takeWaive());
    try testing.expect(lm.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!lm.show_copyleft);
    try testing.expect(lm.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), lm.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    lm.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, lm, "");
    try expectRender(testing.allocator, 1, 1, LicenseMatrix{}, "N");
}
