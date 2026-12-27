//! `GitGraph`: commits with the lines of their branches.

const block = @import("block.zig");
const canvas = @import("canvas.zig");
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

pub const GitCommit = struct {
    /// Any text that tells commits apart, such as the hash.
    id: []const u8,
    parents: []const []const u8 = &.{},
    summary: []const u8 = "",
    author: []const u8 = "",
    /// Branches and tags on it.
    refs: []const []const u8 = &.{},
};

pub const GitGraph = struct {
    /// Children before their parents, as `git log --topo-order` gives them.
    commits: []const GitCommit,
    selected: usize = 0,
    offset: usize = 0,
    focused: bool = false,
    symbol: []const u8 = "●",
    merge_symbol: []const u8 = "◉",
    author_width: u16 = 0,
    style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    marker_style: Style = Style.default.withFg(.yellow).withBold(),
    author_style: Style = Style.default.withDim(),

    /// Lines next to each other. Further ones are not drawn.
    pub const max_lanes = 32;
    const Mask = std.StaticBitSet(max_lanes);

    /// The commit that each lane goes down to.
    const Lanes = struct {
        wants: [max_lanes]?[]const u8 = @splat(null),

        fn find(self: *const Lanes, id: []const u8) ?usize {
            for (self.wants, 0..) |want, i| if (want) |w| if (std.mem.eql(u8, w, id)) return i;
            return null;
        }

        fn free(self: *const Lanes, not: Mask) ?usize {
            for (self.wants, 0..) |want, i| if (want == null and !not.isSet(i)) return i;
            return null;
        }

        const Row = struct {
            /// Lane of the commit.
            at: ?usize = null,
            /// Lanes with a line to the row above and the one below.
            up: Mask = .initEmpty(),
            down: Mask = .initEmpty(),
            /// Lanes with a line to the commit.
            across: Mask = .initEmpty(),
        };

        fn step(self: *Lanes, commit: GitCommit) Row {
            var row: Row = .{};
            for (self.wants, 0..) |want, i| if (want != null) row.up.set(i);
            const at = self.find(commit.id) orelse self.free(.initEmpty()) orelse {
                row.down = row.up;
                return row;
            };
            row.at = at;
            // Other branches that started at this commit end here.
            var ended: Mask = .initEmpty();
            ended.set(at);
            for (self.wants, 0..) |want, i| if (i != at) if (want) |w| if (std.mem.eql(u8, w, commit.id)) {
                self.wants[i] = null;
                ended.set(i);
                row.across.set(i);
            };
            self.wants[at] = if (commit.parents.len > 0) commit.parents[0] else null;
            for (commit.parents[@min(1, commit.parents.len)..]) |parent| {
                const lane = self.find(parent) orelse self.free(ended) orelse continue;
                self.wants[lane] = parent;
                if (lane != at) row.across.set(lane);
            }
            for (self.wants, 0..) |want, i| if (want != null) row.down.set(i);
            return row;
        }
    };

    fn view(self: *const GitGraph, area: Rect) Viewport {
        return .{ .total = self.commits.len, .height = area.height, .offset = self.offset };
    }

    /// Up, Down, paging, Home and End move. Returns whether the key was
    /// consumed.
    pub fn handleKey(self: *GitGraph, key: Key, area: Rect) bool {
        if (!self.focused or self.commits.len == 0) return false;
        self.selected = self.view(area).moved(self.selected, Viewport.Move.fromKey(key) orelse return false);
        self.offset = self.view(area).reveal(self.selected);
        return true;
    }

    /// A left press selects and the wheel scrolls. Returns whether the event
    /// was consumed.
    pub fn handleMouse(self: *GitGraph, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position())) return false;
        if (event.scrolled(self.offset, self.view(area).maxOffset())) |offset| {
            self.offset = offset;
            return true;
        }
        if (!event.isLeft(.press)) return false;
        self.selected = self.view(area).rowAt(area, event.position()) orelse return false;
        return true;
    }

    pub fn render(self: GitGraph, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const start = @min(self.offset, self.commits.len);
        const end = @min(start + area.height, self.commits.len);
        var before: Lanes = .{};
        for (self.commits[0..start]) |commit| _ = before.step(commit);
        // The text starts after the widest of the rows shown.
        var lanes = before;
        var widest: usize = 0;
        for (self.commits[start..end]) |commit| {
            const row = lanes.step(commit);
            const used = row.up.unionWith(row.down).unionWith(row.across);
            for (0..max_lanes) |i| if (used.isSet(i) or row.at == i) {
                widest = @max(widest, i + 1);
            };
        }
        const graph_width: u16 = @min(@as(u16, @intCast(widest * 2)), area.width / 2);
        lanes = before;
        for (self.commits[start..end], 0..) |commit, i| {
            const y = area.y + @as(u16, @intCast(i));
            self.renderLines(lanes.step(commit), commit.parents.len > 1, .init(area.x, y, graph_width, 1), buf);
            self.renderText(commit, self.focused and start + i == self.selected, .init(area.x + graph_width, y, area.width - graph_width, 1), buf);
        }
    }

    fn color(lane: usize) Style {
        return canvas.seriesStyle(.{}, lane);
    }

    fn renderLines(self: GitGraph, row: Lanes.Row, merges: bool, area: Rect, buf: *Buffer) void {
        var sides: [max_lanes * 2]u4 = @splat(0);
        var styles: [max_lanes * 2]Style = @splat(.{});
        for (0..max_lanes) |i| {
            if (row.up.isSet(i)) sides[i * 2] |= 1;
            if (row.down.isSet(i)) sides[i * 2] |= 4;
            styles[i * 2] = color(i);
        }
        if (row.at) |at| for (0..max_lanes) |i| {
            if (!row.across.isSet(i)) continue;
            const lo = @min(i, at) * 2;
            const hi = @max(i, at) * 2;
            for (lo + 1..hi) |x| {
                sides[x] |= 10;
                if (x % 2 == 1) styles[x] = color(i);
            }
            sides[i * 2] |= if (i > at) 8 else 2;
        };
        for (0..area.width) |x| {
            if (sides[x] != 0) _ = buf.setCell(area.x + @as(u16, @intCast(x)), area.y, block.lineTo(sides[x]), styles[x]);
        }
        if (row.at) |at| if (at * 2 < area.width) {
            _ = buf.setCell(area.x + @as(u16, @intCast(at * 2)), area.y, if (merges) self.merge_symbol else self.symbol, color(at));
        };
    }

    fn renderText(self: GitGraph, commit: GitCommit, here: bool, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const st = if (here) self.selected_style.over(self.style) else self.style;
        if (here) buf.fill(area, " ", st);
        const authors = if (self.author_width < area.width / 2) self.author_width else 0;
        const right = area.right() - authors;
        var x = area.x;
        for (commit.refs) |ref| {
            for ([_][]const u8{ "[", ref, "] " }) |part| x = buf.setString(x, area.y, part, right - x, if (here) st else self.marker_style);
        }
        (Content{ .text = commit.summary }).draw(.init(x, area.y, right - x, 1), buf, st, .left, "…");
        if (authors > 1) (Content{ .text = commit.author }).draw(.init(right + 1, area.y, authors - 1, 1), buf, if (here) st else self.author_style, .left, "…");
    }
};

test "branches split and merge" {
    const testing = std.testing;
    var graph: GitGraph = .{ .commits = &.{
        .{ .id = "7", .parents = &.{ "5", "6" }, .summary = "Merge soups", .refs = &.{"main"} },
        .{ .id = "6", .parents = &.{"4"}, .summary = "Add ramen" },
        .{ .id = "5", .parents = &.{"3"}, .summary = "Fix prices" },
        .{ .id = "4", .parents = &.{"3"}, .summary = "Add broth" },
        .{ .id = "3", .parents = &.{ "2", "x" }, .summary = "Merge" },
        .{ .id = "x", .summary = "Old" },
        .{ .id = "2", .summary = "Start" },
    }, .focused = true };
    try @import("../testing.zig").expectRender(testing.allocator, 24, 7, graph,
        \\◉─╮   [main] Merge soups
        \\│ ●   Add ramen
        \\● │   Fix prices
        \\│ ●   Add broth
        \\◉─┴─╮ Merge
        \\│   ● Old
        \\●     Start
    );
    const area: Rect = .init(0, 0, 24, 3);
    _ = graph.handleKey(.{ .code = .end }, area);
    try testing.expectEqual(4, graph.offset);
    try testing.expect(graph.handleMouse(.{ .col = 5, .row = 0, .button = .left, .action = .press }, area));
    try testing.expectEqual(4, graph.selected);
    for (0..10) |w| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), 3));
        defer buf.deinit();
        graph.author_width = @intCast(w / 3);
        graph.render(buf.area, &buf);
    }
}
