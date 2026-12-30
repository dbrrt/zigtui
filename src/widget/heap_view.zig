//! `HeapView`: live heap allocation types with byte footprint, object count,
//! growth delta, and keys to inspect a site or request garbage collection.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const HeapSite = struct {
    type_name: []const u8,
    live_bytes: u64 = 0,
    live_count: u64 = 0,
    delta_bytes: i64 = 0,
};

pub const HeapView = struct {
    sites: []const HeapSite = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No live allocations",
    focused: bool = true,
    style: Style = .{},
    bar_style: Style = Style.default.withFg(.cyan),
    growth_style: Style = Style.default.withFg(.yellow),
    shrink_style: Style = Style.default.withFg(.green),
    track_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { inspect: usize, collect_garbage };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *HeapView) ?Request {
        return rows.take(&self.request);
    }

    /// Saturating sum of live bytes across all sites.
    pub fn totalBytes(self: HeapView) u64 {
        var sum: u64 = 0;
        for (self.sites) |site| sum +|= site.live_bytes;
        return sum;
    }

    /// Enter inspects an allocation site, and `g` requests garbage collection
    /// or a fresh heap snapshot.
    pub fn handleKey(self: *HeapView, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.matches('g', .{})) {
            self.request = .collect_garbage;
            return true;
        }
        const n = self.sites.len;
        if (n == 0) return false;
        if (key.is(.enter)) {
            self.request = .{ .inspect = @min(self.selected, n - 1) };
            return true;
        }
        return rows.handleKey(self, key, n, area.height);
    }

    /// A click selects, a double click inspects, and the wheel scrolls.
    pub fn handleMouse(self: *HeapView, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.sites.len);
        if (hit == .row and event.clicks == 2) self.request = .{ .inspect = hit.row };
        return hit != .none;
    }

    pub fn render(self: HeapView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.sites.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }
        var total: u128 = 0;
        for (self.sites) |site| total += site.live_bytes;
        const names = rows.widest(self.sites, "type_name", area.width / 3);

        var it = rows.visible(self, self.sites.len, area);
        while (it.next()) |row| {
            const site = self.sites[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.sites.len - 1), buf);
            const meta = self.meta_style.over(base);

            var sz_buf: [32]u8 = undefined;
            var cnt_buf: [32]u8 = undefined;
            var rest = rows.column(row.rect, site.type_name, names, base, buf);
            rest = rows.number(rest, format.size(site.live_bytes, &sz_buf), 7, base, buf);
            rest = rows.number(rest, format.compact(@floatFromInt(site.live_count), &cnt_buf), 4, meta, buf);

            if (site.delta_bytes != 0) {
                var d_sz: [32]u8 = undefined;
                var d_tag: [40]u8 = undefined;
                const sign = if (site.delta_bytes > 0) "+" else "-";
                const tag = std.fmt.bufPrint(&d_tag, "{s}{s}", .{ sign, format.size(@abs(site.delta_bytes), &d_sz) }) catch "";
                const st = (if (site.delta_bytes > 0) self.growth_style else self.shrink_style).over(base);
                rest = rows.right(rest, tag, 4, st, buf);
            }
            if (rest.isEmpty()) continue;
            const share = if (total > 0) @as(f64, @floatFromInt(site.live_bytes)) / @as(f64, @floatFromInt(total)) else 0;
            rows.bar(rest, share, self.bar_style.over(base), self.track_style.over(base), buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "heap allocation footprints, deltas and gc key" {
    var heap: HeapView = .{ .sites = &.{
        .{ .type_name = "OrderLine", .live_bytes = 8 * 1024 * 1024, .live_count = 1_200, .delta_bytes = 1024 * 1024 },
        .{ .type_name = "MenuPhoto", .live_bytes = 2 * 1024 * 1024, .live_count = 32, .delta_bytes = -512 * 1024 },
    } };
    try testing.expectEqual(@as(u64, 10 * 1024 * 1024), heap.totalBytes());
    try expectRender(testing.allocator, 42, 2, heap,
        \\OrderLine 8.0 MiB 1.2k ━━━━━━━━── +1.0 MiB
        \\MenuPhoto 2.0 MiB   32 ━━──────── -512 KiB
    );
    const area: Rect = .init(0, 0, 42, 2);
    try testing.expect(heap.handleKey(.{ .code = .{ .char = 'g' } }, area));
    try testing.expectEqual(HeapView.Request.collect_garbage, heap.takeRequest().?);
    try expectRender(testing.allocator, 0, 0, heap, "");
    try expectRender(testing.allocator, 1, 1, HeapView{}, "N");
}
