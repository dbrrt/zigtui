//! `BundleInspector`: offline `.bundle` archive card listing prerequisite
//! commits, contained refs, and pack byte size.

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

pub const BundleRefEntry = struct {
    ref_name: []const u8,
    oid: []const u8,
};

pub const BundleInspector = struct {
    bundle_path: []const u8 = "release.bundle",
    format_version: []const u8 = "v3",
    pack_size_kb: u32 = 0,
    prereq_base: []const u8 = "",
    refs: []const BundleRefEntry = &.{},
    selected: usize = 0,
    unbundle_requested: ?usize = null,
    show_prerequisites: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "Empty bundle archive",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ref_success_style: Style = Style.default.withFg(.green).withBold(),
    prereq_warning_style: Style = Style.default.withFg(.yellow),
    oid_info_style: Style = Style.default.withFg(.cyan),
    size_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeUnbundle(self: *BundleInspector) ?usize {
        const u = self.unbundle_requested;
        self.unbundle_requested = null;
        return u;
    }

    pub fn handleKey(self: *BundleInspector, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('p', .{})) {
            self.show_prerequisites = !self.show_prerequisites;
            return true;
        }
        const n = self.refs.len;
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
        if (key.is(.enter) or key.matches('u', .{})) {
            self.unbundle_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *BundleInspector, event: MouseEvent, area: Rect) bool {
        const n = self.refs.len;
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
            const has_pre = self.show_prerequisites and self.prereq_base.len > 0 and area.height > @as(u16, @intFromBool(has_hdr)) + 1;
            const top_rows: u16 = @as(u16, @intFromBool(has_hdr)) + @as(u16, @intFromBool(has_pre));
            const body = rows.below(area, top_rows);
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.unbundle_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: BundleInspector, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.refs.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ref_st = self.ref_success_style.over(self.style);
        const pre_st = self.prereq_warning_style.over(self.style);
        const oid_st = self.oid_info_style.over(self.style);
        const siz_st = self.size_accent_style.over(self.style);

        var cur_y: u16 = 0;
        if (self.show_header and area.height > 1) {
            var hdr = rows.rowRect(area, cur_y);
            hdr = rows.rightFmt(
                hdr,
                6,
                "[{s}] {d} refs · {d}KB",
                .{ self.format_version, n, self.pack_size_kb },
                siz_st,
                buf,
            );
            rows.cut(hdr, self.bundle_path, self.header_style.over(self.style), buf);
            cur_y += 1;
        }

        if (self.show_prerequisites and self.prereq_base.len > 0 and cur_y + 1 < area.height) {
            var pr = rows.rowRect(area, cur_y);
            pr = rows.left(pr, "  Requires: ^", meta, buf);
            rows.cut(pr, self.prereq_base, pre_st, buf);
            cur_y += 1;
        }

        const body = rows.below(area, cur_y);
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const rf = self.refs[idx];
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
            rem = rows.rightFmt(rem, 4, " @{s}", .{rf.oid}, oid_st, buf);
            rem = rows.left(rem, "▸ ", ref_st, buf);
            rows.cut(
                rem,
                rf.ref_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "bundle inspector renders prerequisite commit and selects contained refs" {
    var bi: BundleInspector = .{
        .bundle_path = "bistro-offline.bundle",
        .pack_size_kb = 1480,
        .prereq_base = "a81c4e9 (tag/v1.3.0)",
        .refs = &.{
            .{ .ref_name = "refs/heads/main", .oid = "94e0c81" },
            .{ .ref_name = "refs/tags/v1.4.0", .oid = "3b72f5d" },
        },
    };
    try testing.expect(bi.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), bi.selected);
    try testing.expect(bi.handleKey(.{ .code = .{ .char = 'u' } }));
    try testing.expectEqual(@as(?usize, 1), bi.takeUnbundle());
    try testing.expect(bi.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!bi.show_prerequisites);
    try testing.expect(bi.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), bi.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    bi.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, bi, "");
    try expectRender(testing.allocator, 1, 1, BundleInspector{}, "E");
}
