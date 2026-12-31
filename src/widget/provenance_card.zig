//! `ProvenanceCard`: SLSA build attestation inspector verifying builder ID,
//! source repository URI, commit digest, and reproducibility flag.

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

pub const SlsaLevel = enum {
    slsa_0,
    slsa_1,
    slsa_2,
    slsa_3,
    slsa_4,
};

pub const ProvenanceCard = struct {
    artifact_name: []const u8 = "app.tar.gz",
    slsa_level: SlsaLevel = .slsa_3,
    builder_id: []const u8 = "https://github.com/actions/runner",
    source_uri: []const u8 = "git+https://example.com/repo",
    commit_digest: []const u8 = "sha1:0000000",
    reproducible: bool = true,
    verified: bool = true,
    verify_requested: bool = false,
    show_digest: bool = true,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    verified_success_style: Style = Style.default.withFg(.green).withBold(),
    unverified_danger_style: Style = Style.default.withFg(.red).withBold(),
    repro_info_style: Style = Style.default.withFg(.cyan),
    warn_warning_style: Style = Style.default.withFg(.yellow),
    level_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn levelBadge(lvl: SlsaLevel) []const u8 {
        return switch (lvl) {
            .slsa_0 => "SLSA L0",
            .slsa_1 => "SLSA L1",
            .slsa_2 => "SLSA L2",
            .slsa_3 => "SLSA L3",
            .slsa_4 => "SLSA L4",
        };
    }

    pub fn takeVerify(self: *ProvenanceCard) bool {
        const v = self.verify_requested;
        self.verify_requested = false;
        return v;
    }

    pub fn handleKey(self: *ProvenanceCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('d', .{})) {
            self.show_digest = !self.show_digest;
            return true;
        }
        if (key.is(.enter) or key.matches('v', .{})) {
            self.verify_requested = true;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ProvenanceCard, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        if (event.isLeft(.press)) {
            self.verify_requested = true;
            return true;
        }
        return false;
    }

    pub fn render(self: ProvenanceCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const ver_st = if (self.verified)
            self.verified_success_style.over(self.style)
        else
            self.unverified_danger_style.over(self.style);
        const rep_st = if (self.reproducible)
            self.repro_info_style.over(self.style)
        else
            self.warn_warning_style.over(self.style);
        const lvl_st = self.level_accent_style.over(self.style);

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
                hdr = rows.right(
                    hdr,
                    if (self.verified) " [✓ ATTESTED]" else " [✕ FAILED]",
                    6,
                    ver_st,
                    buf,
                );
                hdr = rows.rightFmt(hdr, 6, " [{s}]", .{levelBadge(self.slsa_level)}, lvl_st, buf);
                var abuf: [48]u8 = undefined;
                const atxt = std.fmt.bufPrint(&abuf, "Provenance: {s}", .{self.artifact_name}) catch self.artifact_name;
                rows.cut(hdr, atxt, self.header_style.over(self.style), buf);
            }
            cur_y += 1;
        }

        if (cur_y < area.height) {
            var br = rows.rowRect(area, cur_y);
            br = rows.right(
                br,
                if (self.reproducible) " [✓ REPRO]" else " [~ NON-REPRO]",
                6,
                rep_st,
                buf,
            );
            br = rows.left(br, "  Builder: ", meta, buf);
            rows.cut(br, self.builder_id, self.label_style.over(self.style), buf);
            cur_y += 1;
        }

        if (cur_y < area.height) {
            var sr = rows.rowRect(area, cur_y);
            sr = rows.left(sr, "  Source:  ", meta, buf);
            rows.cut(sr, self.source_uri, self.label_style.over(self.style), buf);
            cur_y += 1;
        }

        if (self.show_digest and self.commit_digest.len > 0 and cur_y < area.height) {
            var dr = rows.rowRect(area, cur_y);
            dr = rows.left(dr, "  Commit:  ", meta, buf);
            rows.cut(dr, self.commit_digest, rep_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "provenance card renders SLSA level and triggers attestation check" {
    var pc: ProvenanceCard = .{
        .artifact_name = "bistro-1.4.tar.gz",
        .slsa_level = .slsa_3,
        .builder_id = "ci.bistro.dev/hermetic-v2",
        .source_uri = "git+https://bistro.dev/core@refs/tags/v1.4.0",
        .commit_digest = "sha256:94e0c81b3a72f5d1",
    };
    try testing.expectEqualStrings("SLSA L3", ProvenanceCard.levelBadge(pc.slsa_level));
    try testing.expect(pc.handleKey(.{ .code = .{ .char = 'v' } }));
    try testing.expect(pc.takeVerify());
    try testing.expect(pc.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!pc.show_digest);
    try testing.expect(pc.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 4)));
    try testing.expect(pc.takeVerify());
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 4));
    defer buf.deinit();
    pc.render(.init(0, 0, 56, 4), &buf);
    try expectRender(testing.allocator, 0, 0, pc, "");
    try expectRender(testing.allocator, 1, 1, ProvenanceCard{}, "◆");
}
