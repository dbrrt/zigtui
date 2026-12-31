//! `VectorCollectionList`: vector database namespace / collection table showing
//! vector counts, dimensions, distance metric (`cosine`/`dot`/`L2`),
//! quantization precision, and resident RAM footprint.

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

pub const DistanceMetric = enum {
    cosine,
    dot,
    l2,
};

pub const VectorCollection = struct {
    name: []const u8,
    vectors: u32,
    dimensions: u16 = 1024,
    metric: DistanceMetric = .cosine,
    quantization: []const u8 = "FP16",
    ram_mb: u32 = 0,
};

pub const VectorCollectionList = struct {
    title: []const u8 = "Vector Collections",
    collections: []const VectorCollection = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No vector collections",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    metric_info_style: Style = Style.default.withFg(.cyan),
    quant_accent_style: Style = Style.default.withFg(.magenta),
    ram_warning_style: Style = Style.default.withFg(.yellow),
    ok_success_style: Style = Style.default.withFg(.green),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalVectors(self: VectorCollectionList) u64 {
        var sum: u64 = 0;
        for (self.collections) |c| sum += c.vectors;
        return sum;
    }

    pub fn totalRamMb(self: VectorCollectionList) u64 {
        var sum: u64 = 0;
        for (self.collections) |c| sum += c.ram_mb;
        return sum;
    }

    pub fn metricName(m: DistanceMetric) []const u8 {
        return switch (m) {
            .cosine => "cos",
            .dot => "dot",
            .l2 => "L2 ",
        };
    }

    pub fn handleKey(self: *VectorCollectionList, key: Key) bool {
        const n = self.collections.len;
        if (!self.focused or n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *VectorCollectionList, event: MouseEvent, area: Rect) bool {
        const n = self.collections.len;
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
            self.selected = @min(top + (event.row - body.y), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: VectorCollectionList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.collections.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} col {d}k vec {d}MB",
                .{ n, self.totalVectors() / 1000, self.totalRamMb() },
                self.ok_success_style.over(self.style),
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const met_st = self.metric_info_style.over(self.style);
        const q_st = self.quant_accent_style.over(self.style);
        const ram_st = self.ram_warning_style.over(self.style);

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const col = self.collections[idx];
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
            rem = rows.rightFmt(rem, 4, "{d:>4}MB", .{col.ram_mb}, ram_st, buf);
            rem = rows.rightFmt(rem, 4, "{s} ", .{col.quantization}, q_st, buf);
            rem = rows.rightFmt(rem, 4, "{s} ", .{metricName(col.metric)}, met_st, buf);
            rem = rows.rightFmt(rem, 4, "{d}v/{d}d ", .{ col.vectors, col.dimensions }, meta, buf);

            rows.cut(
                rem,
                col.name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "vector collection list aggregates vector and ram totals and navigates rows" {
    var vcl: VectorCollectionList = .{
        .title = "Vector Collections",
        .collections = &.{
            .{ .name = "recipes_dense", .vectors = 42_000, .dimensions = 1024, .metric = .cosine, .quantization = "FP16", .ram_mb = 98 },
            .{ .name = "wine_notes", .vectors = 18_500, .dimensions = 768, .metric = .dot, .quantization = "INT8", .ram_mb = 21 },
            .{ .name = "pantry_skus", .vectors = 6_400, .dimensions = 384, .metric = .l2, .quantization = "PQ8", .ram_mb = 5 },
        },
    };
    try testing.expectEqual(@as(u64, 66_900), vcl.totalVectors());
    try testing.expectEqual(@as(u64, 124), vcl.totalRamMb());
    try testing.expect(vcl.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), vcl.selected);
    try testing.expect(vcl.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), vcl.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    vcl.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, vcl, "");
    try expectRender(testing.allocator, 1, 1, VectorCollectionList{}, "N");
}
