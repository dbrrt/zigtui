//! `SbomBrowser`: software bill-of-materials (`SPDX`/`CycloneDX`) component
//! tree with PURL, supplier, and cryptographic hash columns.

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

pub const SbomFormat = enum {
    cyclonedx,
    spdx,
};

pub const SbomComponent = struct {
    purl: []const u8,
    supplier: []const u8 = "",
    sha256: []const u8 = "",
    depth: u8 = 0,
};

pub const SbomBrowser = struct {
    title: []const u8 = "SBOM Components",
    format: SbomFormat = .cyclonedx,
    spec_version: []const u8 = "1.6",
    components: []const SbomComponent = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_hashes: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No SBOM components indexed",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    spec_success_style: Style = Style.default.withFg(.green).withBold(),
    supplier_info_style: Style = Style.default.withFg(.cyan),
    tree_accent_style: Style = Style.default.withFg(.magenta),
    hash_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn formatLabel(f: SbomFormat) []const u8 {
        return switch (f) {
            .cyclonedx => "CycloneDX",
            .spdx => "SPDX",
        };
    }

    pub fn takeInspect(self: *SbomBrowser) ?usize {
        const i = self.inspect_requested;
        self.inspect_requested = null;
        return i;
    }

    pub fn handleKey(self: *SbomBrowser, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('h', .{})) {
            self.show_hashes = !self.show_hashes;
            return true;
        }
        const n = self.components.len;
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
        if (key.is(.enter) or key.matches('i', .{})) {
            self.inspect_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *SbomBrowser, event: MouseEvent, area: Rect) bool {
        const n = self.components.len;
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
            if (next == cur) self.inspect_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: SbomBrowser, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.components.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const spc_st = self.spec_success_style.over(self.style);
        const sup_st = self.supplier_info_style.over(self.style);
        const tre_st = self.tree_accent_style.over(self.style);
        const hsh_st = self.hash_muted_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "[{s} {s}] {d} pkgs",
                .{ formatLabel(self.format), self.spec_version, n },
                spc_st,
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
            const comp = self.components[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_hashes and comp.sha256.len > 0) {
                rem = rows.rightFmt(rem, 4, " #{s}", .{comp.sha256}, hsh_st, buf);
            }
            if (comp.supplier.len > 0) {
                rem = rows.rightFmt(rem, 4, " [{s}]", .{comp.supplier}, sup_st, buf);
            }

            const indent: u16 = @min(@as(u16, @min(comp.depth, 4)) * 2, rem.width);
            if (indent > 0) {
                rem = .init(rem.x + indent, y, rem.width - indent, 1);
            }
            rem = rows.left(rem, if (comp.depth == 0) "▸ " else "└ ", tre_st, buf);
            rows.cut(
                rem,
                comp.purl,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "sbom browser renders component hierarchy and toggles hash column" {
    var sb: SbomBrowser = .{
        .format = .cyclonedx,
        .components = &.{
            .{ .purl = "pkg:zig/bistro@1.4.0", .supplier = "bistro", .sha256 = "a8c412f", .depth = 0 },
            .{ .purl = "pkg:zig/zspice@0.9.2", .supplier = "cellar", .sha256 = "e91b03d", .depth = 1 },
        },
    };
    try testing.expect(sb.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), sb.selected);
    try testing.expect(sb.handleKey(.{ .code = .{ .char = 'i' } }));
    try testing.expectEqual(@as(?usize, 1), sb.takeInspect());
    try testing.expect(sb.handleKey(.{ .code = .{ .char = 'h' } }));
    try testing.expect(!sb.show_hashes);
    try testing.expect(sb.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), sb.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    sb.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, sb, "");
    try expectRender(testing.allocator, 1, 1, SbomBrowser{}, "N");
}
