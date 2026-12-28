//! `TraceWaterfall`: the spans of a trace below each other, on one time
//! axis.

const bars = @import("../bars.zig");
const canvas = @import("canvas.zig");
const format = @import("../format.zig");
const Viewport = @import("../viewport.zig").Viewport;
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

pub const TraceSpan = struct {
    name: []const u8,
    /// Microseconds since the start of the trace.
    start: u64,
    duration: u64,
    /// How many spans it is within.
    depth: u16 = 0,
    failed: bool = false,
    /// Shown at the bottom when it is selected.
    detail: []const u8 = "",
    style: Style = .{},
};

pub const TraceWaterfall = struct {
    /// In the order to show them, each after the one it is in.
    spans: []const TraceSpan,
    selected: usize = 0,
    offset: usize = 0,
    focused: bool = false,
    name_width: u16 = 22,
    indent: u16 = 1,
    /// Rows for the detail of the selected span.
    detail_height: u16 = 1,
    name_style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    value_style: Style = Style.default.withDim(),
    error_style: Style = Style.default.withFg(.red),
    detail_style: Style = Style.default.withDim(),
    header_style: Style = Style.default.withDim(),

    /// When the last span ends.
    pub fn total(self: *const TraceWaterfall) u64 {
        var end: u64 = 0;
        for (self.spans) |span| end = @max(end, span.start +| span.duration);
        return end;
    }

    fn body(self: *const TraceWaterfall, area: Rect) Rect {
        const top: u16 = @intFromBool(area.height > 2);
        const below = if (area.height > self.detail_height +| 3) self.detail_height else 0;
        return .init(area.x, area.y + top, area.width, area.height - top - below);
    }

    fn view(self: *const TraceWaterfall, area: Rect) Viewport {
        return .{ .total = self.spans.len, .height = self.body(area).height, .offset = self.offset };
    }

    /// Up, Down, paging, Home and End move, and Left goes to the span around
    /// this one. Returns whether the key was consumed.
    pub fn handleKey(self: *TraceWaterfall, key: Key, area: Rect) bool {
        if (!self.focused or self.spans.len == 0 or key.mods.ctrl or key.mods.alt) return false;
        if (key.is(.left)) {
            const at = @min(self.selected, self.spans.len - 1);
            var i = at;
            while (i > 0 and self.spans[i].depth >= self.spans[at].depth) i -= 1;
            if (self.spans[i].depth < self.spans[at].depth) self.selected = i;
        } else self.selected = self.view(area).moved(self.selected, Viewport.Move.fromKey(key) orelse return false);
        self.offset = self.view(area).reveal(self.selected);
        return true;
    }

    /// A left press selects and the wheel scrolls. Returns whether the event
    /// was consumed.
    pub fn handleMouse(self: *TraceWaterfall, event: MouseEvent, area: Rect) bool {
        const inside = self.body(area);
        if (!inside.contains(event.position())) return false;
        if (event.scrolled(self.offset, self.view(area).maxOffset())) |offset| {
            self.offset = offset;
            return true;
        }
        if (!event.isLeft(.press)) return false;
        self.selected = self.view(area).rowAt(inside, event.position()) orelse return false;
        return true;
    }

    /// `850µs`, `1.2ms`, or as `format.duration` from 10 ms on.
    fn writeDuration(us: u64, out: []u8) []const u8 {
        if (us < 1000) return std.fmt.bufPrint(out, "{d}µs", .{us}) catch unreachable;
        if (us < 10_000) return std.fmt.bufPrint(out, "{d}.{d}ms", .{ us / 1000, us / 100 % 10 }) catch unreachable;
        return format.duration(us / 1000, out);
    }

    pub fn render(self: TraceWaterfall, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.spans.len == 0) return;
        const inside = self.body(area);
        const names = @min(self.name_width, area.width / 2);
        const lane: Rect = .init(area.x + names, inside.y, area.width - names, inside.height);
        const all = @max(self.total(), 1);
        var scratch: [32]u8 = undefined;
        if (inside.y > area.y) {
            const head: Rect = .init(lane.x, area.y, lane.width, 1);
            (Content{ .text = "0" }).draw(head, buf, self.header_style, .left, "");
            (Content{ .text = writeDuration(all / 2, &scratch) }).draw(head, buf, self.header_style, .center, "");
            (Content{ .text = writeDuration(all, &scratch) }).draw(head, buf, self.header_style, .right, "");
        }
        for (0..inside.height) |row| {
            const i = self.offset +| row;
            if (i >= self.spans.len) break;
            self.renderSpan(i, names, .init(lane.x, inside.y + @as(u16, @intCast(row)), lane.width, 1), all, area, buf);
        }
        if (inside.bottom() == area.bottom() or self.selected >= self.spans.len) return;
        const detail: Rect = .init(area.x, inside.bottom(), area.width, area.bottom() - inside.bottom());
        (Content{ .text = self.spans[self.selected].detail }).drawWrapped(detail, buf, self.detail_style, .left);
    }

    fn renderSpan(self: TraceWaterfall, i: usize, names: u16, lane: Rect, all: u64, area: Rect, buf: *Buffer) void {
        const span = self.spans[i];
        const here = self.focused and i == self.selected;
        var name: Rect = .init(area.x, lane.y, names -| 1, 1);
        const base = if (span.failed) self.error_style.over(self.name_style) else self.name_style;
        const st = if (here) self.selected_style.over(base) else base;
        if (here) buf.fill(name, " ", st);
        const shift = @min(span.depth *| self.indent, name.width / 2);
        name.x += shift;
        name.width -= shift;
        (Content{ .text = span.name }).draw(name, buf, st, .left, "…");

        const eighths = @as(u32, lane.width) * 8;
        const from = bars.scale(span.start, all, eighths);
        // Something always shows, however short.
        const to = @max(bars.scale(span.start +| span.duration, all, eighths), @min(from + 1, eighths));
        const color = if (span.failed) self.error_style else canvas.seriesStyle(span.style, span.depth);
        bars.draw(buf, lane, .right, @min(from, to - @min(to, 1)), to, color);

        var scratch: [32]u8 = undefined;
        const time = writeDuration(span.duration, &scratch);
        const w = text.width(time) + 1;
        const after = lane.x + @as(u16, @intCast((to + 7) / 8));
        const before = lane.x + @as(u16, @intCast(from / 8));
        if (after + w <= lane.right()) {
            _ = buf.setString(after + 1, lane.y, time, w, self.value_style);
        } else if (before >= lane.x + w) _ = buf.setString(before - w, lane.y, time, w - 1, self.value_style);
    }
};

test "spans on one axis" {
    const testing = std.testing;
    var trace: TraceWaterfall = .{
        .spans = &.{
            .{ .name = "GET /menu", .start = 0, .duration = 16_000 },
            .{ .name = "auth", .start = 0, .duration = 4_000, .depth = 1 },
            .{ .name = "query", .start = 4_000, .duration = 8_000, .depth = 1, .detail = "select * from menu" },
            .{ .name = "read", .start = 8_000, .duration = 800, .depth = 2, .failed = true },
        },
        .name_width = 10,
        .focused = true,
        .selected = 2,
    };
    const area: Rect = .init(0, 0, 26, 6);
    try @import("../testing.zig").expectRender(testing.allocator, 26, 6, trace,
        \\          0    8.0ms  16ms
        \\GET /menu ████████████████
        \\ auth     ████ 4.0ms
        \\ query        ████████
        \\  read            ▊ 800µs
        \\select * from menu
    );
    _ = trace.handleKey(.{ .code = .down }, area);
    _ = trace.handleKey(.{ .code = .left }, area);
    try testing.expectEqual(2, trace.selected);
    _ = trace.handleKey(.{ .code = .left }, area);
    try testing.expectEqual(0, trace.selected);
    for (0..12) |w| for (0..7) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        trace.render(buf.area, &buf);
    };
}
