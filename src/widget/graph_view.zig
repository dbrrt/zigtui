//! `GraphView`: boxes with arrows between them, laid out in layers.

const block = @import("block.zig");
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

pub const GraphNode = struct { label: []const u8, style: Style = .{} };

/// Indexes of two nodes.
pub const GraphEdge = struct { from: usize, to: usize };

pub const GraphView = struct {
    nodes: []const GraphNode,
    edges: []const GraphEdge,
    selected: usize = 0,
    /// Cells hidden at the left and at the top.
    offset_x: usize = 0,
    offset_y: usize = 0,
    focused: bool = false,
    border_style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    line_style: Style = Style.default.withDim(),

    /// More than this are left out.
    pub const max_nodes = 64;
    pub const max_edges = 128;
    /// Nodes, and the places where edges pass a layer.
    const max_items = 256;
    const max_segments = 384;
    const box_height = 3;
    const gap = 2;

    const Item = struct {
        layer: u16,
        width: i32,
        /// Order within the layer.
        place: f32 = 0,
        x: i32 = 0,
        /// The row of the gap below where its lines turn.
        track: ?u16 = null,
        lo: i32 = 0,
        hi: i32 = 0,
        /// The one item its lines go to.
        only: ?u16 = null,

        fn center(self: Item) i32 {
            return self.x + @divFloor(self.width, 2);
        }
    };

    const Segment = struct {
        from: u16,
        to: u16,
        arrow_down: bool = false,
        arrow_up: bool = false,
    };

    const Layout = struct {
        items: [max_items]Item = undefined,
        n: usize = 0,
        n_nodes: usize = 0,
        segments: [max_segments]Segment = undefined,
        n_segments: usize = 0,
        layers: usize = 0,
        /// Items by layer and place, and where each layer starts.
        list: [max_items]u16 = undefined,
        starts: [max_nodes + 1]usize = undefined,
        tops: [max_nodes + 1]i32 = undefined,
        width: i32 = 0,
        height: i32 = 0,

        fn layer(self: *Layout, l: usize) []u16 {
            return self.list[self.starts[l]..self.starts[l + 1]];
        }
    };

    fn arrange(self: *const GraphView, out: *Layout) void {
        out.* = .{};
        const n = @min(self.nodes.len, max_nodes);
        const edges = self.edges[0..@min(self.edges.len, max_edges)];
        out.n_nodes = n;
        out.n = n;
        if (n == 0) return;

        // An edge that closes a circle is laid out the other way round.
        var turned: [max_edges]bool = @splat(false);
        var state: [max_nodes]enum { new, open, done } = @splat(.new);
        for (0..n) |start| {
            if (state[start] != .new) continue;
            var path: [max_nodes]u16 = undefined;
            var next_edge: [max_nodes]usize = @splat(0);
            var depth: usize = 1;
            path[0] = @intCast(start);
            state[start] = .open;
            while (depth > 0) {
                const node = path[depth - 1];
                const e = next_edge[node];
                if (e == edges.len) {
                    state[node] = .done;
                    depth -= 1;
                    continue;
                }
                next_edge[node] += 1;
                if (edges[e].from != node or edges[e].to >= n or edges[e].to == node) continue;
                const to = edges[e].to;
                if (state[to] == .open) turned[e] = true;
                if (state[to] != .new) continue;
                state[to] = .open;
                path[depth] = @intCast(to);
                depth += 1;
            }
        }

        var rank: [max_nodes]u16 = @splat(0);
        for (0..n) |_| {
            for (edges, 0..) |edge, e| {
                if (edge.from >= n or edge.to >= n or edge.from == edge.to) continue;
                const a, const b = if (turned[e]) .{ edge.to, edge.from } else .{ edge.from, edge.to };
                rank[b] = @max(rank[b], @min(rank[a] + 1, max_nodes - 1));
            }
        }
        for (0..n) |i| {
            out.items[i] = .{ .layer = rank[i], .width = @as(i32, text.width(self.nodes[i].label)) + 4, .place = @floatFromInt(i) };
            out.layers = @max(out.layers, @as(usize, rank[i]) + 1);
        }
        for (edges, 0..) |edge, e| {
            if (edge.from >= n or edge.to >= n or edge.from == edge.to) continue;
            const a, const b = if (turned[e]) .{ edge.to, edge.from } else .{ edge.from, edge.to };
            const steps = rank[b] - rank[a];
            if (out.n + steps - 1 > max_items or out.n_segments + steps > max_segments) continue;
            var last: u16 = @intCast(a);
            for (1..steps + 1) |k| {
                const to: u16 = if (k == steps) @intCast(b) else blk: {
                    out.items[out.n] = .{ .layer = rank[a] + @as(u16, @intCast(k)), .width = 1, .place = out.items[a].place };
                    out.n += 1;
                    break :blk @intCast(out.n - 1);
                };
                out.segments[out.n_segments] = .{ .from = last, .to = to, .arrow_down = k == steps and !turned[e], .arrow_up = k == 1 and turned[e] };
                out.n_segments += 1;
                last = to;
            }
        }
        place(out);
    }

    fn place(out: *Layout) void {
        // Collect the layers.
        var at: usize = 0;
        for (0..out.layers) |l| {
            out.starts[l] = at;
            for (0..out.n) |i| if (out.items[i].layer == l) {
                out.list[at] = @intCast(i);
                at += 1;
            };
        }
        out.starts[out.layers] = at;

        // Put each item near the middle of those it is linked to, going down
        // and up in turn. This takes out most crossings.
        for (0..6) |sweep| {
            const down = sweep % 2 == 0;
            for (0..out.layers) |k| {
                const l = if (down) k else out.layers - 1 - k;
                for (out.layer(l)) |i| {
                    if (average(out, i, down, true)) |mean| out.items[i].place = mean;
                }
                std.mem.sort(u16, out.layer(l), out, struct {
                    fn lessThan(o: *Layout, a: u16, b: u16) bool {
                        return o.items[a].place < o.items[b].place;
                    }
                }.lessThan);
                for (out.layer(l), 0..) |i, p| out.items[i].place = @floatFromInt(p);
            }
        }
        // The same for the columns, without passing each other.
        for (0..5) |sweep| {
            const down = sweep % 2 == 0;
            for (0..out.layers) |k| {
                const l = if (down) k else out.layers - 1 - k;
                const row = out.layer(l);
                var end: i32 = std.math.minInt(i32) / 2;
                if (sweep == 0 and l == 0) end = -gap;
                var moved: i32 = 0;
                for (row) |i| {
                    const item = &out.items[i];
                    var x = item.x;
                    if (average(out, i, down, false)) |mean| x = @as(i32, @intFromFloat(@round(mean))) - @divFloor(item.width, 2);
                    item.x = @max(x, end + gap);
                    moved += item.x - x;
                    end = item.x + item.width;
                }
                // Items were only pushed to the right. Share that out.
                const back = @divFloor(moved, @as(i32, @intCast(row.len)));
                for (row) |i| out.items[i].x -= back;
            }
        }
        var left: i32 = std.math.maxInt(i32);
        for (out.items[0..out.n]) |item| left = @min(left, item.x);
        for (out.items[0..out.n]) |*item| {
            item.x -= left;
            out.width = @max(out.width, item.x + item.width);
        }

        // Rows between the layers, one for each line that has to turn.
        var top: i32 = 0;
        for (0..out.layers) |l| {
            out.tops[l] = top;
            var tracks: u16 = 0;
            const row = out.layer(l);
            for (row, 0..) |i, k| {
                const item = &out.items[i];
                item.lo = item.center();
                item.hi = item.lo;
                var links: usize = 0;
                for (out.segments[0..out.n_segments]) |segment| if (segment.from == i) {
                    links += 1;
                    item.only = if (links == 1) segment.to else null;
                    item.lo = @min(item.lo, out.items[segment.to].center());
                    item.hi = @max(item.hi, out.items[segment.to].center());
                };
                if (item.lo == item.hi) continue;
                var track: u16 = 0;
                search: while (true) : (track += 1) {
                    for (row[0..k]) |other| {
                        const o = out.items[other];
                        // Lines to the same place may share a row.
                        if (item.only != null and o.only == item.only) continue;
                        if (o.track == track and o.lo <= item.hi and item.lo <= o.hi) continue :search;
                    }
                    break;
                }
                item.track = track;
                tracks = @max(tracks, track + 1);
            }
            top += box_height + if (l + 1 < out.layers) @as(i32, tracks) + 2 else 0;
        }
        out.tops[out.layers] = top;
        out.height = top;
    }

    /// Mean place, or column, of the items linked to one in the layer above
    /// or below.
    fn average(out: *const Layout, i: u16, above: bool, places: bool) ?f32 {
        var sum: f32 = 0;
        var n: f32 = 0;
        for (out.segments[0..out.n_segments]) |segment| {
            const other = if (above and segment.to == i) segment.from else if (!above and segment.from == i) segment.to else continue;
            sum += if (places) out.items[other].place else @floatFromInt(out.items[other].center());
            n += 1;
        }
        return if (n == 0) null else sum / n;
    }

    /// Up and Down follow an edge, and Left and Right go to the next node in
    /// the layer. Returns whether the key was consumed.
    pub fn handleKey(self: *GraphView, key: Key, area: Rect) bool {
        if (!self.focused or key.mods.ctrl or key.mods.alt) return false;
        var layout: Layout = undefined;
        self.arrange(&layout);
        if (self.selected >= layout.n_nodes) return false;
        const from = layout.items[self.selected];
        var best: ?usize = null;
        for (layout.items[0..layout.n_nodes], 0..) |item, i| {
            if (i == self.selected) continue;
            const fits = switch (key.code) {
                .up => item.layer < from.layer and self.linked(i, self.selected),
                .down => item.layer > from.layer and self.linked(i, self.selected),
                .left => item.layer == from.layer and item.x < from.x,
                .right => item.layer == from.layer and item.x > from.x,
                else => return false,
            };
            if (!fits) continue;
            if (best) |b| if (@abs(item.center() - from.center()) >= @abs(layout.items[b].center() - from.center())) continue;
            best = i;
        }
        self.selected = best orelse return true;
        const item = layout.items[self.selected];
        self.offset_x = shifted(self.offset_x, item.x, item.width, area.width, layout.width);
        self.offset_y = shifted(self.offset_y, layout.tops[item.layer], box_height, area.height, layout.height);
        return true;
    }

    fn linked(self: *const GraphView, a: usize, b: usize) bool {
        for (self.edges) |edge| if ((edge.from == a and edge.to == b) or (edge.from == b and edge.to == a)) return true;
        return false;
    }

    /// An offset as a place in the graph, which is never that large.
    fn cells(offset: usize) i32 {
        return @intCast(@min(offset, 1 << 30));
    }

    /// The offset that brings a range into view.
    fn shifted(offset: usize, start: i32, length: i32, size: u16, all: i32) usize {
        var out = cells(offset);
        if (start + length > out + size) out = start + length - size;
        if (start < out) out = start;
        return @intCast(std.math.clamp(out, 0, @max(all - size, 0)));
    }

    /// A left press selects, and the wheel scrolls. Returns whether the event
    /// was consumed.
    pub fn handleMouse(self: *GraphView, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position())) return false;
        var layout: Layout = undefined;
        self.arrange(&layout);
        if (event.scrolled(self.offset_y, @intCast(@max(layout.height - area.height, 0)))) |offset| {
            self.offset_y = offset;
            return true;
        }
        if (!event.isLeft(.press)) return false;
        const x = @as(i32, event.col - area.x) + cells(self.offset_x);
        const y = @as(i32, event.row - area.y) + cells(self.offset_y);
        for (layout.items[0..layout.n_nodes], 0..) |item, i| {
            const top = layout.tops[item.layer];
            if (x < item.x or x >= item.x + item.width or y < top or y >= top + box_height) continue;
            self.selected = i;
            return true;
        }
        return false;
    }

    /// Puts cells by their place in the whole graph.
    const Pen = struct {
        buf: *Buffer,
        area: Rect,
        dx: i32,
        dy: i32,

        fn cell(self: Pen, x: i32, y: i32, symbol: []const u8, style: Style) void {
            const at = self.position(x, y) orelse return;
            _ = self.buf.setCell(at.x, at.y, symbol, style);
        }

        fn position(self: Pen, x: i32, y: i32) ?geometry.Position {
            const cx = x - self.dx;
            const cy = y - self.dy;
            if (cx < 0 or cy < 0 or cx >= self.area.width or cy >= self.area.height) return null;
            return .{ .x = self.area.x + @as(u16, @intCast(cx)), .y = self.area.y + @as(u16, @intCast(cy)) };
        }

        fn line(self: Pen, x: i32, y: i32, sides: u4, style: Style) void {
            const at = self.position(x, y) orelse return;
            _ = self.buf.setCell(at.x, at.y, block.joinLines(self.buf.getCell(at.x, at.y).bytes(), block.lineTo(sides)), style);
        }
    };

    pub fn render(self: GraphView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.nodes.len == 0) return;
        var layout: Layout = undefined;
        self.arrange(&layout);
        const pen: Pen = .{ .buf = buf, .area = area, .dx = @intCast(@min(self.offset_x, 1 << 30)), .dy = @intCast(@min(self.offset_y, 1 << 30)) };

        for (layout.items[layout.n_nodes..layout.n]) |item| {
            for (0..box_height) |k| pen.line(item.x, layout.tops[item.layer] + @as(i32, @intCast(k)), 5, self.line_style);
        }
        for (layout.items[0..layout.n_nodes], self.nodes[0..layout.n_nodes], 0..) |item, node, i| {
            const top = layout.tops[item.layer];
            const st = node.style.over(self.border_style);
            const right = item.x + item.width - 1;
            for (0..@intCast(item.width - 2)) |k| for ([_]i32{ top, top + 2 }) |y| pen.cell(item.x + 1 + @as(i32, @intCast(k)), y, "─", st);
            for ([_]i32{ item.x, right, item.x, right }, [_]i32{ top, top, top + 2, top + 2 }, [_]u4{ 6, 12, 3, 9 }) |x, y, sides| pen.cell(x, y, block.lineTo(sides), st);
            pen.cell(item.x, top + 1, "│", st);
            pen.cell(right, top + 1, "│", st);
            const inner = if (self.focused and i == self.selected) self.selected_style.over(node.style) else node.style;
            for (0..@intCast(item.width - 2)) |k| pen.cell(item.x + 1 + @as(i32, @intCast(k)), top + 1, " ", inner);
            var x = item.x + 2;
            var it = text.graphemes(node.label);
            while (it.next()) |g| {
                if (g.width == 0) continue;
                pen.cell(x, top + 1, g.bytes, inner);
                x += g.width;
            }
        }
        for (layout.segments[0..layout.n_segments]) |segment| self.renderSegment(&layout, segment, pen);
        // Arrows last, over lines that share their cell.
        for (layout.segments[0..layout.n_segments]) |segment| {
            const from = layout.items[segment.from];
            const to = layout.items[segment.to];
            if (segment.arrow_down) pen.cell(to.center(), layout.tops[to.layer] - 1, "▼", self.line_style);
            if (segment.arrow_up) pen.cell(from.center(), layout.tops[from.layer] + box_height, "▲", self.line_style);
        }
    }

    fn renderSegment(self: GraphView, layout: *const Layout, segment: Segment, pen: Pen) void {
        const from = layout.items[segment.from];
        const to = layout.items[segment.to];
        const a = from.center();
        const b = to.center();
        const top = layout.tops[from.layer] + box_height;
        const end = layout.tops[to.layer];
        if (segment.from < layout.n_nodes) {
            if (pen.position(a, top - 1)) |at| pen.cell(a, top - 1, "┬", pen.buf.getCell(at.x, at.y).style);
        }
        const turn = top + 1 + @as(i32, from.track orelse 0);
        var y = top;
        while (y < end) : (y += 1) {
            if (a == b) {
                pen.line(a, y, 5, self.line_style);
            } else if (y != turn) {
                pen.line(if (y < turn) a else b, y, 5, self.line_style);
            } else {
                pen.line(a, y, if (b > a) 3 else 9, self.line_style);
                pen.line(b, y, if (b > a) 12 else 6, self.line_style);
                var x = @min(a, b) + 1;
                while (x < @max(a, b)) : (x += 1) pen.line(x, y, 10, self.line_style);
            }
        }
    }
};

test "a graph in layers" {
    const testing = std.testing;
    const expectRender = @import("../testing.zig").expectRender;
    var graph: GraphView = .{
        .nodes = &.{ .{ .label = "shop" }, .{ .label = "chop" }, .{ .label = "boil" }, .{ .label = "serve" } },
        .edges = &.{ .{ .from = 0, .to = 1 }, .{ .from = 0, .to = 2 }, .{ .from = 1, .to = 3 }, .{ .from = 2, .to = 3 }, .{ .from = 9, .to = 0 }, .{ .from = 1, .to = 1 } },
        .focused = true,
    };
    try expectRender(testing.allocator, 20, 15, graph,
        \\     ╭──────╮
        \\     │ shop │
        \\     ╰───┬──╯
        \\         │
        \\    ╭────┴────╮
        \\    ▼         ▼
        \\╭──────╮  ╭──────╮
        \\│ chop │  │ boil │
        \\╰───┬──╯  ╰───┬──╯
        \\    │         │
        \\    ╰────┬────╯
        \\         ▼
        \\     ╭───────╮
        \\     │ serve │
        \\     ╰───────╯
    );
    const area: Rect = .init(0, 0, 12, 6);
    for ([_]Key.Code{ .down, .right, .down }) |code| try testing.expect(graph.handleKey(.{ .code = code }, area));
    try testing.expectEqual(3, graph.selected);
    try testing.expect(graph.offset_y > 0);

    // Circles and long edges are fine too.
    graph.edges = &.{ .{ .from = 0, .to = 1 }, .{ .from = 1, .to = 2 }, .{ .from = 2, .to = 3 }, .{ .from = 3, .to = 0 }, .{ .from = 0, .to = 3 } };
    for (0..24) |w| for (0..12) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        graph.offset_x = w % 5;
        graph.offset_y = h;
        graph.render(buf.area, &buf);
    };
    // As many as it can take, and more.
    var nodes: [80]GraphNode = @splat(.{ .label = "n" });
    var edges: [200]GraphEdge = undefined;
    for (&edges, 0..) |*edge, i| edge.* = .{ .from = i * 7 % 80, .to = i * 13 % 71 };
    const big: GraphView = .{ .nodes = &nodes, .edges = &edges };
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 80, 40));
    defer buf.deinit();
    big.render(buf.area, &buf);
}
