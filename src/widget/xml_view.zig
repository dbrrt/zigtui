//! `XmlView`: collapsible XML and HTML element tree with inline attributes,
//! text content, and an element path bar.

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

pub const XmlNode = struct {
    tag: []const u8,
    attrs: []const u8 = "",
    text: []const u8 = "",
    depth: u8 = 0,
};

pub const XmlView = struct {
    nodes: []const XmlNode = &.{},
    /// Optional caller-owned fold flags indexed by node index.
    folded: []bool = &.{},
    show_path: bool = true,
    show_attrs: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No XML elements",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    tag_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    attr_warning_style: Style = Style.default.withFg(.yellow),
    text_success_style: Style = Style.default.withFg(.green),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Node index chosen with Enter or double-click, once.
    pub fn takePicked(self: *XmlView) ?usize {
        return rows.take(&self.picked);
    }

    fn hasChildren(self: XmlView, idx: usize) bool {
        return idx + 1 < self.nodes.len and self.nodes[idx + 1].depth > self.nodes[idx].depth;
    }

    fn isNodeFolded(self: XmlView, idx: usize) bool {
        return idx < self.folded.len and self.folded[idx];
    }

    fn collectVisible(self: XmlView, out: []usize) []usize {
        var count: usize = 0;
        var skip_above: ?u8 = null;
        for (self.nodes, 0..) |node, i| {
            if (skip_above) |d| {
                if (node.depth > d) continue;
                skip_above = null;
            }
            if (count < out.len) {
                out[count] = i;
                count += 1;
            }
            if (self.isNodeFolded(i) and self.hasChildren(i)) {
                skip_above = node.depth;
            }
        }
        return out[0..count];
    }

    fn bodyArea(self: XmlView, area: Rect) Rect {
        return rows.below(area, @intFromBool(self.show_path and area.height > 1));
    }

    fn setFold(self: *XmlView, node_idx: usize, to: ?bool) bool {
        if (node_idx >= self.folded.len or !self.hasChildren(node_idx)) return false;
        self.folded[node_idx] = to orelse !self.folded[node_idx];
        return true;
    }

    /// Up/Down navigates elements; Left/Right/Space folds; Enter picks.
    pub fn handleKey(self: *XmlView, key: Key, area: Rect) bool {
        var vis_buf: [256]usize = undefined;
        const vis = self.collectVisible(&vis_buf);
        if (!self.focused or vis.len == 0) return false;
        const cur = @min(self.selected, vis.len - 1);
        const node_idx = vis[cur];

        if (key.is(.enter)) {
            self.picked = node_idx;
            return true;
        }
        if (key.matches(' ', .{})) {
            return self.setFold(node_idx, null);
        }
        if (key.is(.left) or key.matches('h', .{})) {
            return self.setFold(node_idx, true);
        }
        if (key.is(.right) or key.matches('l', .{})) {
            return self.setFold(node_idx, false);
        }
        return rows.handleKey(self, key, vis.len, self.bodyArea(area).height);
    }

    pub fn handleMouse(self: *XmlView, event: MouseEvent, area: Rect) bool {
        var vis_buf: [256]usize = undefined;
        const vis = self.collectVisible(&vis_buf);
        const hit = rows.handleMouse(self, event, self.bodyArea(area), vis.len);
        if (hit == .row) {
            const node_idx = vis[hit.row];
            if (event.clicks == 2) {
                if (!self.setFold(node_idx, null)) self.picked = node_idx;
            }
        }
        return hit != .none;
    }

    fn drawPath(self: XmlView, row: Rect, target_idx: usize, buf: *Buffer) void {
        const meta = self.meta_style.over(self.style);
        const hdr_st = self.header_style.over(self.style);
        var ancestors: [16][]const u8 = undefined;
        var count: usize = 0;

        var cur_depth = self.nodes[target_idx].depth;
        ancestors[0] = self.nodes[target_idx].tag;
        count = 1;
        var i = target_idx;
        while (i > 0 and cur_depth > 0 and count < ancestors.len) {
            i -= 1;
            if (self.nodes[i].depth < cur_depth) {
                cur_depth = self.nodes[i].depth;
                ancestors[count] = self.nodes[i].tag;
                count += 1;
            }
        }

        var r = rows.left(row, "/", meta, buf);
        var k = count;
        while (k > 0 and !r.isEmpty()) {
            k -= 1;
            const st = if (k == 0) self.tag_accent_style.over(self.style) else hdr_st;
            r = rows.left(r, ancestors[k], st, buf);
            if (k > 0) r = rows.left(r, "/", meta, buf);
        }
    }

    pub fn render(self: XmlView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        var vis_buf: [256]usize = undefined;
        const vis = self.collectVisible(&vis_buf);
        if (vis.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const cur = @min(self.selected, vis.len - 1);
        if (self.show_path and area.height > 1) {
            self.drawPath(rows.rowRect(area, 0), vis[cur], buf);
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;

        var it = rows.visible(self, vis.len, body);
        while (it.next()) |row| {
            const node_idx = vis[row.index];
            const node = self.nodes[node_idx];
            const current = row.index == cur;
            const base = rows.start(self, row.rect, current, buf);
            const row_meta = self.meta_style.over(base);
            const tag_st = self.tag_accent_style.over(base);

            const indent: usize = @as(usize, @min(node.depth, 6)) * 2;
            var rest = rows.skip(row.rect, indent);

            const has_kids = self.hasChildren(node_idx);
            const folded = self.isNodeFolded(node_idx);
            const glyph: []const u8 = if (has_kids) (if (folded) "▸ " else "▾ ") else "  ";
            rest = rows.left(rest, glyph, row_meta, buf);

            rest = rows.left(rest, "<", row_meta, buf);
            rest = rows.left(rest, node.tag, tag_st, buf);
            if (self.show_attrs and node.attrs.len > 0) {
                rest = rows.left(rest, " ", row_meta, buf);
                rest = rows.left(rest, node.attrs, self.attr_warning_style.over(base), buf);
            }

            if (!has_kids and node.text.len == 0) {
                _ = rows.left(rest, "/>", row_meta, buf);
            } else {
                rest = rows.left(rest, ">", row_meta, buf);
                if (folded) {
                    _ = rows.left(rest, "…", row_meta, buf);
                } else if (node.text.len > 0) {
                    rest = rows.left(rest, node.text, self.text_success_style.over(base), buf);
                    if (rest.width >= node.tag.len + 3) {
                        rest = rows.left(rest, "</", row_meta, buf);
                        rest = rows.left(rest, node.tag, tag_st, buf);
                        _ = rows.left(rest, ">", row_meta, buf);
                    }
                }
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "xml view renders element path bar, inline attributes, text and folding" {
    var folded = [_]bool{ false, false, false, false };
    var xv: XmlView = .{
        .selected = 2,
        .folded = &folded,
        .nodes = &.{
            .{ .tag = "menu", .attrs = "season=\"autumn\"", .depth = 0 },
            .{ .tag = "course", .attrs = "id=\"1\"", .depth = 1 },
            .{ .tag = "dish", .text = "Matsutake Broth", .depth = 2 },
            .{ .tag = "allergen", .attrs = "code=\"soy\"", .depth = 2 },
        },
    };
    try expectRender(
        testing.allocator,
        42,
        5,
        xv,
        \\/menu/course/dish
        \\▾ <menu season="autumn">
        \\  ▾ <course id="1">
        \\      <dish>Matsutake Broth</dish>
        \\      <allergen code="soy"/>
        ,
    );
    const area: Rect = .init(0, 0, 42, 5);
    xv.selected = 1;
    try testing.expect(xv.handleKey(.{ .code = .{ .char = ' ' } }, area));
    try testing.expect(folded[1]);
    try expectRender(testing.allocator, 0, 0, xv, "");
    try expectRender(testing.allocator, 1, 1, XmlView{}, "N");
}
