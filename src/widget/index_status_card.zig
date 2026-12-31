//! `IndexStatusCard`: vector-embedding index summary displaying document and
//! vector counts, embedding dimensionality, HNSW graph build bar, and staleness.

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

pub const IndexBuildState = enum {
    ready,
    building,
    stale,
    error_state,
};

pub const IndexStatusCard = struct {
    title: []const u8 = "Vector Index",
    index_name: []const u8 = "corpus_v1",
    model_name: []const u8 = "embed-3-large",
    doc_count: u32 = 0,
    vector_count: u32 = 0,
    dimensions: u16 = 1536,
    hnsw_progress: f64 = 1.0,
    stale_minutes: u32 = 0,
    state: IndexBuildState = .ready,
    selected_metric: usize = 0,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ready_success_style: Style = Style.default.withFg(.green).withBold(),
    build_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    stale_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    err_danger_style: Style = Style.default.withFg(.red).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn cleanProg(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0.0, 1.0) else 0.0;
    }

    pub fn stateBadge(st: IndexBuildState) []const u8 {
        return switch (st) {
            .ready => "✓ READY",
            .building => "▸ BUILDING",
            .stale => "~ STALE",
            .error_state => "✕ ERROR",
        };
    }

    fn stateStyle(self: IndexStatusCard) Style {
        return switch (self.state) {
            .ready => self.ready_success_style.over(self.style),
            .building => self.build_accent_style.over(self.style),
            .stale => self.stale_warning_style.over(self.style),
            .error_state => self.err_danger_style.over(self.style),
        };
    }

    pub fn handleKey(self: *IndexStatusCard, key: Key) bool {
        if (!self.focused) return false;
        const cur: usize = @min(self.selected_metric, 3);
        if (key.is(.up) or key.is(.left) or key.matches('k', .{}) or key.matches('h', .{})) {
            self.selected_metric = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.is(.right) or key.matches('j', .{}) or key.matches('l', .{})) {
            self.selected_metric = @min(cur + 1, 3);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *IndexStatusCard, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        const cur: usize = @min(self.selected_metric, 3);
        if (event.action == .scroll_up) {
            self.selected_metric = cur -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected_metric = @min(cur + 1, 3);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const list_area = rows.below(body, 1);
            if (list_area.contains(event.position())) {
                self.selected_metric = @min(@as(usize, event.row - list_area.y), 3);
                return true;
            }
        }
        return false;
    }

    pub fn render(self: IndexStatusCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const st_style = self.stateStyle();
        const prog = cleanProg(self.hnsw_progress);
        const pct: u32 = @intFromFloat(@round(prog * 100.0));

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "[{s}]", .{stateBadge(self.state)}, st_style, buf);
            var tbuf: [56]u8 = undefined;
            const full_t = std.fmt.bufPrint(&tbuf, "{s}: {s}", .{ self.title, self.index_name }) catch self.title;
            rows.cut(hdr, full_t, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        // Row 0 of body: HNSW build progress bar.
        var r0 = rows.rowRect(body, 0);
        if (!has_hdr) {
            r0 = rows.rightFmt(r0, 4, " [{s}]", .{stateBadge(self.state)}, st_style, buf);
        }
        r0 = rows.rightFmt(r0, 4, " HNSW {d}%", .{pct}, st_style, buf);
        if (r0.width > 0) {
            const trk_st = self.track_style.over(self.style);
            const filled: u16 = @intFromFloat(@round(prog * @as(f64, @floatFromInt(r0.width))));
            var c: u16 = 0;
            while (c < r0.width) : (c += 1) {
                _ = buf.setCell(
                    r0.x + c,
                    r0.y,
                    if (c < filled) "█" else "░",
                    if (c < filled) st_style else trk_st,
                );
            }
            if (!has_hdr and self.focused) {
                _ = buf.setCell(r0.x, r0.y, "◆", self.selected_style.over(self.style));
            }
        }

        const list_area = rows.below(body, 1);
        if (list_area.isEmpty()) return;

        const sel: usize = @min(self.selected_metric, 3);
        const vis: usize = list_area.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const keys = [4][]const u8{ "Documents", "Vectors", "Embedding", "Freshness" };

        var r: u16 = 0;
        while (r < list_area.height and top + r < 4) : (r += 1) {
            const idx = top + r;
            const is_sel = (idx == sel) and self.focused;
            const y = list_area.y + r;

            _ = buf.setCell(
                list_area.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (list_area.width <= 2) continue;

            var rem: Rect = .init(list_area.x + 2, y, list_area.width - 2, 1);
            var vbuf: [48]u8 = undefined;
            const val_txt = switch (idx) {
                0 => std.fmt.bufPrint(&vbuf, "{d} docs", .{self.doc_count}) catch "",
                1 => std.fmt.bufPrint(&vbuf, "{d} vecs", .{self.vector_count}) catch "",
                2 => std.fmt.bufPrint(&vbuf, "{d}d ({s})", .{ self.dimensions, self.model_name }) catch self.model_name,
                else => if (self.stale_minutes == 0) "live (0m lag)" else std.fmt.bufPrint(&vbuf, "{d}m lag", .{self.stale_minutes}) catch "",
            };
            const val_st = if (idx == 3 and self.stale_minutes > 30)
                self.stale_warning_style.over(self.style)
            else
                self.build_accent_style.over(self.style);
            rem = rows.right(rem, val_txt, 8, val_st, buf);
            rows.cut(
                rem,
                keys[idx],
                if (is_sel) self.selected_style.over(self.style) else if (idx == 2) meta else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "index status card renders hnsw build bar and navigates index metrics" {
    var isc: IndexStatusCard = .{
        .title = "Recipe Vector Index",
        .index_name = "cookbook_hnsw",
        .model_name = "bge-m3",
        .doc_count = 4_820,
        .vector_count = 28_940,
        .dimensions = 1024,
        .hnsw_progress = 0.88,
        .stale_minutes = 4,
        .state = .building,
    };
    try testing.expect(isc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), isc.selected_metric);
    try testing.expect(isc.handleMouse(.{ .col = 8, .row = 4, .button = .left, .action = .press }, .init(0, 0, 50, 6)));
    try testing.expectEqual(@as(usize, 2), isc.selected_metric);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 50, 6));
    defer buf.deinit();
    isc.render(.init(0, 0, 50, 6), &buf);
    try expectRender(testing.allocator, 0, 0, isc, "");
    try expectRender(testing.allocator, 1, 1, IndexStatusCard{}, "◆");
}
