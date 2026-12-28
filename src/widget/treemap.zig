//! `Treemap`: rectangles that divide up an area by value.

const canvas = @import("canvas.zig");
const format = @import("../format.zig");
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Content = rich.Content;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const TreemapItem = struct {
    label: []const u8 = "",
    /// Items at 0 or below are not drawn.
    value: f64,
    /// Shown under the label. Defaults to the value.
    detail: ?[]const u8 = null,
    /// Without a background it gets a color by its index.
    style: Style = .{},
};

pub const Treemap = struct {
    /// Best sorted, the largest first.
    items: []const TreemapItem,
    selected: usize = 0,
    focused: bool = false,
    label_style: Style = Style.default.withFg(.black),
    selected_style: Style = Style.default.withReverse().withBold(),

    fn weight(item: TreemapItem) f64 {
        return if (std.math.isFinite(item.value)) @max(item.value, 0) else 0;
    }

    /// Lays out the items in strips, each along the shorter side of what is
    /// left, and as many to a strip as keeps them closest to squares. That is
    /// the method of Bruls, Huizing and van Wijk. Distances are in columns,
    /// with a row counting as two.
    const Layout = struct {
        items: []const TreemapItem,
        area: Rect,
        x: f64 = 0,
        y: f64 = 0,
        w: f64,
        h: f64,
        /// Sum of the items not laid out yet.
        left: f64 = 0,
        i: usize = 0,
        strip_end: usize = 0,
        strip_sum: f64 = 0,
        /// Part of the strip used so far.
        along: f64 = 0,

        fn init(items: []const TreemapItem, area: Rect) Layout {
            var self: Layout = .{ .items = items, .area = area, .w = @floatFromInt(area.width), .h = @floatFromInt(@as(u32, area.height) * 2) };
            for (items) |item| self.left += weight(item);
            return self;
        }

        fn next(self: *Layout) ?struct { usize, Rect } {
            if (self.i == self.strip_end) self.startStrip();
            while (self.i < self.items.len and weight(self.items[self.i]) == 0) {
                self.i += 1;
                if (self.i >= self.strip_end) self.startStrip();
            }
            if (self.i >= self.items.len or self.left <= 0) return null;
            defer self.i += 1;
            const share = weight(self.items[self.i]) / self.strip_sum;
            const thick = self.strip_sum / self.left;
            defer self.along += share;
            const part: [4]f64 = if (self.w >= self.h)
                .{ self.x, self.y + self.along * self.h, self.w * thick, share * self.h }
            else
                .{ self.x + self.along * self.w, self.y, share * self.w, self.h * thick };
            return .{ self.i, self.toCells(part) };
        }

        fn startStrip(self: *Layout) void {
            if (self.strip_sum > 0) {
                const thick = self.strip_sum / self.left;
                if (self.w >= self.h) {
                    self.x += self.w * thick;
                    self.w -= self.w * thick;
                } else {
                    self.y += self.h * thick;
                    self.h -= self.h * thick;
                }
                self.left -= self.strip_sum;
            }
            self.along = 0;
            self.strip_sum = 0;
            self.strip_end = self.i;
            const short = @min(self.w, self.h);
            const scale = self.w * self.h / self.left;
            var best = std.math.inf(f64);
            var smallest = std.math.inf(f64);
            var largest: f64 = 0;
            for (self.items[self.i..]) |item| {
                const v = weight(item);
                if (v > 0) {
                    smallest = @min(smallest, v);
                    largest = @max(largest, v);
                    const sum = (self.strip_sum + v) * scale;
                    const worst = @max(short * short * largest * scale / (sum * sum), sum * sum / (short * short * smallest * scale));
                    if (worst > best) return;
                    best = worst;
                }
                self.strip_sum += v;
                self.strip_end += 1;
            }
        }

        fn toCells(self: Layout, part: [4]f64) Rect {
            const x0 = edge(part[0], self.area.width);
            const x1 = edge(part[0] + part[2], self.area.width);
            const y0 = edge(part[1] / 2, self.area.height);
            const y1 = edge((part[1] + part[3]) / 2, self.area.height);
            return .init(self.area.x + x0, self.area.y + y0, x1 -| x0, y1 -| y0);
        }

        fn edge(v: f64, end: u16) u16 {
            return @intFromFloat(@round(std.math.clamp(v, 0, @as(f64, @floatFromInt(end)))));
        }
    };

    /// Where an item is drawn. Empty when it is too small to show.
    pub fn itemArea(self: Treemap, index: usize, area: Rect) Rect {
        var layout: Layout = .init(self.items, area);
        while (layout.next()) |entry| if (entry[0] == index) return entry[1];
        return .{};
    }

    /// Left and Right go through the items, Home and End to the ends.
    /// Returns whether the key was consumed.
    pub fn handleKey(self: *Treemap, key: Key) bool {
        if (!self.focused or self.items.len == 0 or key.mods.ctrl or key.mods.alt) return false;
        const last = self.items.len - 1;
        self.selected = switch (key.code) {
            .left, .up => self.selected -| 1,
            .right, .down => @min(self.selected +| 1, last),
            .home => 0,
            .end => last,
            else => return false,
        };
        return true;
    }

    /// A left press selects. Returns whether the event was consumed.
    pub fn handleMouse(self: *Treemap, event: MouseEvent, area: Rect) bool {
        if (!event.isLeft(.press)) return false;
        var layout: Layout = .init(self.items, area);
        while (layout.next()) |entry| {
            if (!entry[1].contains(event.position())) continue;
            self.selected = entry[0];
            return true;
        }
        return false;
    }

    pub fn render(self: Treemap, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        var layout: Layout = .init(self.items, area);
        while (layout.next()) |entry| {
            const i, const box = entry;
            if (box.isEmpty()) continue;
            const item = self.items[i];
            var st = item.style;
            if (st.bg.eql(.default)) st = self.label_style.over(st).withBg(canvas.series_colors[i % canvas.series_colors.len]);
            const here = self.focused and i == self.selected;
            buf.fill(box, " ", st);
            const top = if (here) self.selected_style.over(st) else st;
            if (here) buf.fill(.init(box.x, box.y, box.width, 1), " ", top);
            (Content{ .text = item.label }).draw(.init(box.x, box.y, box.width, 1), buf, top, .left, "…");
            if (box.height < 2) continue;
            var scratch: [32]u8 = undefined;
            const detail = item.detail orelse format.compact(item.value, &scratch);
            (Content{ .text = detail }).draw(.init(box.x, box.y + 1, box.width, 1), buf, st, .left, "…");
        }
    }
};

test "items fill the area without overlapping" {
    const testing = std.testing;
    var map: Treemap = .{ .items = &.{ .{ .label = "a", .value = 6 }, .{ .label = "b", .value = 6 }, .{ .label = "c", .value = 4 }, .{ .value = 0 }, .{ .label = "d", .value = 3 }, .{ .label = "e", .value = 2 }, .{ .label = "f", .value = 2 }, .{ .label = "g", .value = 1 } }, .focused = true };
    const area: Rect = .init(1, 1, 24, 8);
    var seen: [24 * 8]u8 = @splat(0);
    for (0..map.items.len) |i| {
        const box = map.itemArea(i, area);
        if (i == 3) try testing.expect(box.isEmpty());
        for (box.y..box.bottom()) |y| for (box.x..box.right()) |x| {
            seen[(y - 1) * 24 + x - 1] += 1;
        };
        // The size follows the value, give or take an edge that was rounded.
        const cells = @as(f64, @floatFromInt(box.area()));
        try testing.expect(@abs(cells - map.items[i].value * 8) <= 8);
    }
    for (seen) |n| try testing.expectEqual(1, n);
    try testing.expect(map.handleMouse(.{ .col = 24, .row = 8, .button = .left, .action = .press }, area));
    try testing.expect(map.selected > 3);
    _ = map.handleKey(.{ .code = .home });
    try testing.expectEqual(0, map.selected);
    for (0..9) |w| for (0..5) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        map.render(buf.area, &buf);
    };
}
