//! `DependencyTree`: transitive package dependency tree flagging duplicate
//! versions, optional features, and overridden local paths.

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

pub const DepNode = struct {
    name: []const u8,
    version: []const u8,
    depth: u8 = 0,
    features: []const u8 = "",
    duplicate: bool = false,
    optional: bool = false,
    path_override: []const u8 = "",
};

pub const DependencyTree = struct {
    title: []const u8 = "Dependency Tree",
    nodes: []const DepNode = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_features: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No package dependencies",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pkg_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    ver_info_style: Style = Style.default.withFg(.blue),
    dup_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    override_success_style: Style = Style.default.withFg(.green),
    feat_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn duplicateCount(self: DependencyTree) usize {
        var count: usize = 0;
        for (self.nodes) |nd| {
            if (nd.duplicate) count += 1;
        }
        return count;
    }

    pub fn takeInspect(self: *DependencyTree) ?usize {
        const i = self.inspect_requested;
        self.inspect_requested = null;
        return i;
    }

    pub fn handleKey(self: *DependencyTree, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('f', .{})) {
            self.show_features = !self.show_features;
            return true;
        }
        const n = self.nodes.len;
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

    pub fn handleMouse(self: *DependencyTree, event: MouseEvent, area: Rect) bool {
        const n = self.nodes.len;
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

    pub fn render(self: DependencyTree, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.nodes.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const pkg_st = self.pkg_accent_style.over(self.style);
        const ver_st = self.ver_info_style.over(self.style);
        const dup_st = self.dup_warning_style.over(self.style);
        const ovr_st = self.override_success_style.over(self.style);
        const fea_st = self.feat_muted_style.over(self.style);

        const dups = self.duplicateCount();
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} pkgs ({d} dup)",
                .{ n, dups },
                if (dups > 0) dup_st else ovr_st,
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
            const nd = self.nodes[idx];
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
            if (nd.duplicate) {
                rem = rows.right(rem, " [DUP]", 4, dup_st, buf);
            } else if (nd.optional) {
                rem = rows.right(rem, " [OPT]", 4, meta, buf);
            }

            const d: u16 = @min(@as(u16, nd.depth), 5);
            var step: u16 = 0;
            while (step < d and rem.width > 2) : (step += 1) {
                rem = rows.left(rem, if (step + 1 == d) "├─" else "│ ", meta, buf);
            }

            rem = rows.left(
                rem,
                nd.name,
                if (is_sel) self.selected_style.over(self.style) else pkg_st,
                buf,
            );

            var vbuf: [24]u8 = undefined;
            const vtxt = std.fmt.bufPrint(&vbuf, " v{s}", .{nd.version}) catch "";
            rem = rows.left(rem, vtxt, ver_st, buf);

            if (nd.path_override.len > 0) {
                var pbuf: [32]u8 = undefined;
                const ptxt = std.fmt.bufPrint(&pbuf, " @{s}", .{nd.path_override}) catch "";
                rem = rows.left(rem, ptxt, ovr_st, buf);
            }

            if (self.show_features and nd.features.len > 0) {
                var fbuf: [32]u8 = undefined;
                const ftxt = std.fmt.bufPrint(&fbuf, " +{s}", .{nd.features}) catch "";
                rows.cut(rem, ftxt, fea_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "dependency tree counts duplicate versions and toggles feature tags" {
    var dt: DependencyTree = .{
        .nodes = &.{
            .{ .name = "bistro-app", .version = "1.4.0", .depth = 0, .features = "tui,tls" },
            .{ .name = "pantry-io", .version = "0.8.2", .depth = 1, .path_override = "../pantry" },
            .{ .name = "spice-hash", .version = "0.3.1", .depth = 2, .duplicate = true },
        },
    };
    try testing.expectEqual(@as(usize, 1), dt.duplicateCount());
    try testing.expect(dt.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), dt.selected);
    try testing.expect(dt.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), dt.takeInspect());
    try testing.expect(dt.handleKey(.{ .code = .{ .char = 'f' } }));
    try testing.expect(!dt.show_features);
    try testing.expect(dt.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), dt.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    dt.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, dt, "");
    try expectRender(testing.allocator, 1, 1, DependencyTree{}, "N");
}
