//! `DockLayout`: panes that can be split, stacked as tabs, moved by their
//! tab, and saved.
//!
//! A pane is a number, which is also its place in `titles`:
//!
//! ```zig
//! var dock: zui.DockLayout = .init(&.{ "Files", "Editor", "Log" }, 0);
//! dock.add(1, 0, .right);
//! dock.add(2, 1, .below);
//! dock.render(area, buf);
//! if (dock.paneArea(1, area)) |inside| self.editor.render(inside, buf);
//! ```

const SplitPane = @import("split_pane.zig").SplitPane;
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

pub const DockLayout = struct {
    titles: []const []const u8,
    nodes: [max_nodes]Node = @splat(.free),
    /// The pane that has the focus.
    active: usize = 0,
    /// The divider being moved, and the tab.
    resizing: ?usize = null,
    dragging: ?usize = null,
    pointer: geometry.Position = .{ .x = 0, .y = 0 },
    style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    active_style: Style = Style.default.withBold(),
    border_style: Style = Style.default.withDim(),
    marker_style: Style = Style.default.withBg(.blue),

    pub const max_panes = 16;
    const max_nodes = max_panes * 2 - 1;

    /// Where a pane goes, seen from another one.
    pub const Side = enum { tab, left, right, above, below };

    const Stack = struct {
        panes: [max_panes]u8 = undefined,
        len: usize = 0,
        shown: usize = 0,

        fn find(self: *const Stack, pane: usize) ?usize {
            for (self.panes[0..self.len], 0..) |p, i| if (p == pane) return i;
            return null;
        }
    };

    /// The first one is the root.
    const Node = union(enum) {
        free,
        stack: Stack,
        split: struct { pane: SplitPane, first: u8, second: u8 },
    };

    /// Starts with one pane.
    pub fn init(titles: []const []const u8, pane: usize) DockLayout {
        var self: DockLayout = .{ .titles = titles, .active = pane };
        self.nodes[0] = .{ .stack = .{} };
        push(&self.nodes[0].stack, pane);
        return self;
    }

    fn push(stack: *Stack, pane: usize) void {
        stack.panes[stack.len] = @intCast(pane);
        stack.shown = stack.len;
        stack.len += 1;
    }

    fn stackOf(self: *const DockLayout, pane: usize) ?usize {
        for (self.nodes, 0..) |node, i| if (node == .stack and node.stack.find(pane) != null) return i;
        return null;
    }

    pub fn contains(self: *const DockLayout, pane: usize) bool {
        return self.stackOf(pane) != null;
    }

    fn take(self: *DockLayout, node: Node) ?u8 {
        for (&self.nodes, 0..) |*slot, i| if (slot.* == .free) {
            slot.* = node;
            return @intCast(i);
        };
        return null;
    }

    /// Puts a pane next to `target`, or behind the same tabs. One that is
    /// already there moves. It gets the focus. Does nothing without a target,
    /// or with more than `max_panes`.
    pub fn add(self: *DockLayout, pane: usize, target: usize, side: Side) void {
        if (pane >= @min(self.titles.len, max_panes)) return;
        if (pane == target) return self.focus(pane);
        if (self.stackOf(target) == null) return;
        self.remove(pane);
        const at = self.stackOf(target).?;
        if (side == .tab) {
            push(&self.nodes[at].stack, pane);
        } else {
            var stack: Stack = .{};
            push(&stack, pane);
            // The number of panes is limited, so there is room for these.
            const old = self.take(self.nodes[at]) orelse return;
            const new = self.take(.{ .stack = stack }) orelse return;
            const before = side == .left or side == .above;
            self.nodes[at] = .{ .split = .{
                .pane = .{ .direction = if (side == .left or side == .right) .horizontal else .vertical, .min_first = 3, .min_second = 3 },
                .first = if (before) new else old,
                .second = if (before) old else new,
            } };
        }
        self.active = pane;
    }

    /// Takes a pane away. The last one stays.
    pub fn remove(self: *DockLayout, pane: usize) void {
        const at = self.stackOf(pane) orelse return;
        const stack = &self.nodes[at].stack;
        if (at == 0 and stack.len == 1) return;
        const i = stack.find(pane).?;
        std.mem.copyForwards(u8, stack.panes[i..], stack.panes[i + 1 .. stack.len]);
        stack.len -= 1;
        if (stack.shown > i or stack.shown == stack.len) stack.shown -|= 1;
        var next = at;
        if (stack.len == 0) {
            // What was beside it takes the whole place.
            for (self.nodes, 0..) |node, p| {
                if (node != .split or (node.split.first != at and node.split.second != at)) continue;
                const other = if (node.split.first == at) node.split.second else node.split.first;
                self.nodes[p] = self.nodes[other];
                self.nodes[other] = .free;
                self.nodes[at] = .free;
                next = p;
                break;
            }
        }
        if (self.active != pane) return;
        while (self.nodes[next] == .split) next = self.nodes[next].split.first;
        self.active = self.nodes[next].stack.panes[self.nodes[next].stack.shown];
    }

    /// Gives a pane the focus, and brings its tab to the front.
    pub fn focus(self: *DockLayout, pane: usize) void {
        const at = self.stackOf(pane) orelse return;
        self.nodes[at].stack.shown = self.nodes[at].stack.find(pane).?;
        self.active = pane;
    }

    /// Goes through the nodes with their areas, outermost first.
    const Walk = struct {
        dock: *const DockLayout,
        pending: [max_nodes]struct { node: u8, area: Rect } = undefined,
        len: usize = 1,

        fn init(dock: *const DockLayout, area: Rect) Walk {
            var self: Walk = .{ .dock = dock };
            self.pending[0] = .{ .node = 0, .area = area };
            return self;
        }

        fn next(self: *Walk) ?struct { usize, Rect } {
            if (self.len == 0) return null;
            self.len -= 1;
            const at = self.pending[self.len];
            const node = &self.dock.nodes[at.node];
            if (node.* == .split) {
                const panes = node.split.pane.panes(at.area);
                self.pending[self.len] = .{ .node = node.split.second, .area = panes.second };
                self.pending[self.len + 1] = .{ .node = node.split.first, .area = panes.first };
                self.len += 2;
            }
            return .{ at.node, at.area };
        }
    };

    fn below(area: Rect) Rect {
        const used = @min(area.height, 1);
        return .init(area.x, area.y + used, area.width, area.height - used);
    }

    /// Where to draw a pane, under its tab. Null when another tab covers it.
    pub fn paneArea(self: *const DockLayout, pane: usize, area: Rect) ?Rect {
        const at = self.stackOf(pane) orelse return null;
        const stack = &self.nodes[at].stack;
        if (stack.panes[stack.shown] != pane) return null;
        var walk: Walk = .init(self, area);
        while (walk.next()) |item| if (item[0] == at) return below(item[1]);
        return null;
    }

    fn tabWidth(self: *const DockLayout, pane: usize) u16 {
        return text.width(self.titles[pane]) +| 2;
    }

    /// The tab at a column of the row that starts at `area.x`.
    fn tabAt(self: *const DockLayout, stack: *const Stack, area: Rect, col: u16) ?usize {
        var x = area.x;
        for (stack.panes[0..stack.len]) |pane| {
            const end = x +| self.tabWidth(pane);
            if (col >= x and col < end) return pane;
            x = end +| 1;
        }
        return null;
    }

    /// Alt with an arrow goes to the pane on that side, and Ctrl+PageUp and
    /// Ctrl+PageDown go through the tabs. Returns whether the key was
    /// consumed. `area` is the one passed to `render`.
    pub fn handleKey(self: *DockLayout, key: Key, area: Rect) bool {
        const at = self.stackOf(self.active) orelse return false;
        const stack = &self.nodes[at].stack;
        if (key.mods.ctrl and !key.mods.alt and (key.is(.page_up) or key.is(.page_down))) {
            stack.shown = (stack.shown + if (key.is(.page_up)) stack.len - 1 else 1) % stack.len;
            self.active = stack.panes[stack.shown];
            return true;
        }
        if (!key.mods.alt or key.mods.ctrl) return false;
        const from = self.paneArea(self.active, area) orelse return false;
        const cx = @as(i32, from.x) + from.width / 2;
        const cy = @as(i32, from.y) + from.height / 2;
        var best: ?usize = null;
        var nearest: i32 = std.math.maxInt(i32);
        var walk: Walk = .init(self, area);
        while (walk.next()) |item| {
            if (self.nodes[item[0]] != .stack or item[0] == at) continue;
            const to = below(item[1]);
            const fits = switch (key.code) {
                .left => to.right() <= from.x,
                .right => to.x >= from.right(),
                .up => to.bottom() <= from.y,
                .down => to.y >= from.bottom(),
                else => return false,
            };
            if (!fits) continue;
            const dx = @as(i32, to.x) + to.width / 2 - cx;
            const dy = @as(i32, to.y) + to.height / 2 - cy;
            // Straight ahead is nearer than the same way to the side.
            const across = key.is(.up) or key.is(.down);
            const distance: i32 = @intCast(if (across) @abs(dy) + 2 * @abs(dx) else @abs(dx) + 2 * @abs(dy));
            if (distance >= nearest) continue;
            nearest = distance;
            const other = &self.nodes[item[0]].stack;
            best = other.panes[other.shown];
        }
        if (best) |pane| self.active = pane;
        return key.is(.left) or key.is(.right) or key.is(.up) or key.is(.down);
    }

    const Drop = struct { target: usize, side: Side, area: Rect };

    /// What letting go of the tab here would do.
    fn dropAt(self: *const DockLayout, pos: geometry.Position, area: Rect) ?Drop {
        const pane = self.dragging orelse return null;
        var walk: Walk = .init(self, area);
        while (walk.next()) |item| {
            if (self.nodes[item[0]] != .stack or !item[1].contains(pos)) continue;
            const stack = &self.nodes[item[0]].stack;
            const box = item[1];
            var side: Side = .tab;
            if (pos.y > box.y) {
                const x = pos.x - box.x;
                const y = pos.y - box.y;
                if (x < box.width / 4) side = .left else if (x >= box.width - box.width / 4) side = .right else if (y < box.height / 4 + 1) side = .above else if (y >= box.height - box.height / 4) side = .below;
            }
            // Beside itself only makes sense when it leaves others behind.
            const target = for (stack.panes[0..stack.len]) |p| {
                if (p != pane) break p;
            } else return null;
            const half_w = box.width / 2;
            const half_h = box.height / 2;
            return .{ .target = target, .side = side, .area = switch (side) {
                .tab => box,
                .left => .init(box.x, box.y, half_w, box.height),
                .right => .init(box.right() - half_w, box.y, half_w, box.height),
                .above => .init(box.x, box.y, box.width, half_h),
                .below => .init(box.x, box.bottom() - half_h, box.width, half_h),
            } };
        }
        return null;
    }

    /// A press on a tab or in a pane gives it the focus. Dividers and tabs
    /// can be dragged. Returns whether the event was consumed: a press in a
    /// pane is not, so pass it on to what is there.
    pub fn handleMouse(self: *DockLayout, event: MouseEvent, area: Rect) bool {
        const pos = event.position();
        self.pointer = pos;
        if (self.dragging) |pane| {
            if (event.isLeft(.drag)) return true;
            if (event.isLeft(.release)) if (self.dropAt(pos, area)) |drop| self.add(pane, drop.target, drop.side);
            self.dragging = null;
            return event.isLeft(.release);
        }
        var walk: Walk = .init(self, area);
        while (walk.next()) |item| {
            switch (self.nodes[item[0]]) {
                .free => {},
                .split => |*split| {
                    if (self.resizing != null and self.resizing != item[0]) continue;
                    if (!split.pane.handleMouse(event, item[1])) continue;
                    self.resizing = if (split.pane.dragging) item[0] else null;
                    return true;
                },
                .stack => |*stack| {
                    if (self.resizing != null or !item[1].contains(pos) or event.action != .press) continue;
                    if (event.row > item[1].y) {
                        self.active = stack.panes[stack.shown];
                        return false;
                    }
                    const pane = self.tabAt(stack, item[1], event.col) orelse return true;
                    self.focus(pane);
                    if (event.button == .left) self.dragging = pane;
                    return true;
                },
            }
        }
        if (event.action != .drag) self.resizing = null;
        return false;
    }

    /// Draws the tabs and the dividers. Draw the panes after it, and then
    /// `renderDrop`.
    pub fn render(self: DockLayout, area: Rect, buf: *Buffer) void {
        var walk: Walk = .init(&self, area);
        while (walk.next()) |item| switch (self.nodes[item[0]]) {
            .free => {},
            .split => |split| {
                var pane = split.pane;
                pane.style = self.border_style;
                pane.render(item[1], buf);
            },
            .stack => |*stack| {
                const box = item[1];
                if (box.isEmpty()) continue;
                buf.fill(.init(box.x, box.y, box.width, 1), "─", self.border_style);
                var x = box.x;
                for (stack.panes[0..stack.len], 0..) |pane, i| {
                    if (x >= box.right()) break;
                    const st = if (i != stack.shown) self.style else if (pane == self.active) self.selected_style.over(self.style) else self.active_style.over(self.style);
                    const w = @min(self.tabWidth(pane), box.right() - x);
                    buf.fill(.init(x, box.y, w, 1), " ", st);
                    if (w > 1) (Content{ .text = self.titles[pane] }).draw(.init(x + 1, box.y, w - 1, 1), buf, st, .left, "…");
                    x += w + 1;
                }
            },
        };
    }

    /// Shows where the tab being dragged would go.
    pub fn renderDrop(self: DockLayout, area: Rect, buf: *Buffer) void {
        const drop = self.dropAt(self.pointer, area) orelse return;
        buf.restyle(drop.area, self.marker_style);
    }

    /// Writes the arrangement as text, for `load`: `h500([0*],[1,2*])` has
    /// pane 0 at the left with half of the width, and at the right the tabs 1
    /// and 2, of which 2 is shown.
    pub fn save(self: *const DockLayout, w: *std.Io.Writer) std.Io.Writer.Error!void {
        try self.saveNode(0, w);
    }

    fn saveNode(self: *const DockLayout, i: usize, w: *std.Io.Writer) std.Io.Writer.Error!void {
        switch (self.nodes[i]) {
            .free => {},
            .split => |split| {
                const share: u16 = @intFromFloat(@round(std.math.clamp(split.pane.ratio, 0, 1) * 1000));
                try w.print("{c}{d}(", .{ @as(u8, if (split.pane.direction == .horizontal) 'h' else 'v'), share });
                try self.saveNode(split.first, w);
                try w.writeByte(',');
                try self.saveNode(split.second, w);
                try w.writeByte(')');
            },
            .stack => |stack| {
                try w.writeByte('[');
                for (stack.panes[0..stack.len], 0..) |pane, k| {
                    if (k > 0) try w.writeByte(',');
                    try w.print("{d}", .{pane});
                    if (k == stack.shown) try w.writeByte('*');
                }
                try w.writeByte(']');
            },
        }
    }

    /// Takes an arrangement that `save` wrote. Changes nothing when it is
    /// damaged or names a pane that does not exist.
    pub fn load(self: *DockLayout, saved: []const u8) error{InvalidLayout}!void {
        var out = self.*;
        out.nodes = @splat(.free);
        out.resizing = null;
        out.dragging = null;
        out.nodes[0] = .{ .stack = .{} };
        var reader: Reader = .{ .bytes = saved };
        try out.loadNode(0, &reader, 0);
        if (reader.i != saved.len) return error.InvalidLayout;
        if (!out.contains(out.active)) {
            var at: usize = 0;
            while (out.nodes[at] == .split) at = out.nodes[at].split.first;
            out.active = out.nodes[at].stack.panes[out.nodes[at].stack.shown];
        } else out.focus(out.active);
        self.* = out;
    }

    const Reader = struct {
        bytes: []const u8,
        i: usize = 0,

        fn take(self: *Reader, wanted: u8) bool {
            const found = self.i < self.bytes.len and self.bytes[self.i] == wanted;
            if (found) self.i += 1;
            return found;
        }

        fn number(self: *Reader) error{InvalidLayout}!u16 {
            const start = self.i;
            while (self.i < self.bytes.len and std.ascii.isDigit(self.bytes[self.i])) self.i += 1;
            return std.fmt.parseInt(u16, self.bytes[start..self.i], 10) catch error.InvalidLayout;
        }
    };

    fn loadNode(self: *DockLayout, at: usize, reader: *Reader, depth: usize) error{InvalidLayout}!void {
        if (depth > max_panes) return error.InvalidLayout;
        if (reader.take('[')) {
            while (true) {
                const pane = try reader.number();
                if (pane >= @min(self.titles.len, max_panes) or self.contains(pane)) return error.InvalidLayout;
                const stack = &self.nodes[at].stack;
                const shown = stack.shown;
                push(stack, pane);
                if (!reader.take('*')) stack.shown = shown;
                if (!reader.take(',')) break;
            }
            return if (reader.take(']')) {} else error.InvalidLayout;
        }
        const across = reader.take('h');
        if (!across and !reader.take('v')) return error.InvalidLayout;
        const share = try reader.number();
        if (share > 1000 or !reader.take('(')) return error.InvalidLayout;
        const first = self.take(.{ .stack = .{} }) orelse return error.InvalidLayout;
        const second = self.take(.{ .stack = .{} }) orelse return error.InvalidLayout;
        try self.loadNode(first, reader, depth + 1);
        if (!reader.take(',')) return error.InvalidLayout;
        try self.loadNode(second, reader, depth + 1);
        if (!reader.take(')')) return error.InvalidLayout;
        self.nodes[at] = .{ .split = .{
            .pane = .{ .direction = if (across) .horizontal else .vertical, .ratio = @as(f32, @floatFromInt(share)) / 1000, .min_first = 3, .min_second = 3 },
            .first = first,
            .second = second,
        } };
    }
};

const testing = std.testing;

fn expectLayout(dock: *const DockLayout, expected: []const u8) !void {
    var out: [256]u8 = undefined;
    var w: std.Io.Writer = .fixed(&out);
    try dock.save(&w);
    try testing.expectEqualStrings(expected, w.buffered());
}

test "panes split, stack, move and go" {
    var dock: DockLayout = .init(&.{ "Files", "Edit", "Log" }, 0);
    dock.add(1, 0, .right);
    dock.add(2, 1, .below);
    try expectLayout(&dock, "h500([0*],v500([1*],[2*]))");
    const area: Rect = .init(0, 0, 21, 7);
    try @import("../testing.zig").expectRender(testing.allocator, 21, 7, dock,
        \\ Files ───│ Edit ────
        \\          │
        \\          │
        \\          │──────────
        \\          │ Log ─────
        \\          │
        \\          │
    );
    try testing.expectEqual(Rect.init(11, 1, 10, 2), dock.paneArea(1, area).?);
    try testing.expect(dock.handleKey(.{ .code = .left, .mods = .{ .alt = true } }, area));
    try testing.expectEqual(0, dock.active);
    dock.add(2, 0, .tab);
    try expectLayout(&dock, "h500([0,2*],[1*])");
    try testing.expectEqual(null, dock.paneArea(0, area));
    try testing.expect(dock.handleKey(.{ .code = .page_down, .mods = .{ .ctrl = true } }, area));
    try testing.expectEqual(0, dock.active);
    dock.remove(1);
    try expectLayout(&dock, "[0*,2]");
    dock.remove(0);
    dock.remove(2);
    try expectLayout(&dock, "[2*]");
}

test "tabs and dividers are dragged" {
    var dock: DockLayout = .init(&.{ "Files", "Edit" }, 0);
    dock.add(1, 0, .tab);
    const area: Rect = .init(0, 0, 21, 8);
    const event = struct {
        fn at(col: u16, row: u16, action: MouseEvent.Action) MouseEvent {
            return .{ .col = col, .row = row, .button = .left, .action = action };
        }
    }.at;
    try testing.expect(dock.handleMouse(event(9, 0, .press), area));
    try testing.expect(dock.handleMouse(event(20, 4, .drag), area));
    try testing.expect(dock.handleMouse(event(20, 4, .release), area));
    try expectLayout(&dock, "h500([0*],[1*])");
    try testing.expect(dock.handleMouse(event(10, 3, .press), area));
    try testing.expect(dock.handleMouse(event(5, 3, .drag), area));
    try testing.expect(dock.handleMouse(event(5, 3, .release), area));
    try expectLayout(&dock, "h250([0*],[1*])");
    try testing.expect(!dock.handleMouse(event(2, 3, .press), area));
    try testing.expectEqual(0, dock.active);
}

test "a saved arrangement comes back, and a damaged one does not" {
    var dock: DockLayout = .init(&.{ "a", "b", "c", "d" }, 3);
    try dock.load("v300([2,0*],h1000([1*],[3*]))");
    try expectLayout(&dock, "v300([2,0*],h1000([1*],[3*]))");
    for ([_][]const u8{ "", "[", "[]", "[9*]", "[1,1]", "h500([1])", "h1001([1],[2])", "[1]x", "h500([1],[2]", "v(" ++ "h1(" ** 40 }) |bad| {
        try testing.expectError(error.InvalidLayout, dock.load(bad));
        try expectLayout(&dock, "v300([2,0*],h1000([1*],[3*]))");
    }
    var prng: std.Random.DefaultPrng = .init(3);
    const random = prng.random();
    for (0..4000) |_| {
        const pane = random.uintLessThan(usize, 4);
        const area: Rect = .init(0, 0, random.uintAtMost(u16, 30), random.uintAtMost(u16, 12));
        if (random.boolean()) dock.add(pane, random.uintLessThan(usize, 4), random.enumValue(DockLayout.Side)) else dock.remove(pane);
        _ = dock.handleMouse(.{ .col = random.uintAtMost(u16, 30), .row = random.uintAtMost(u16, 12), .button = .left, .action = random.enumValue(MouseEvent.Action) }, area);
        try testing.expect(dock.contains(dock.active));
        var used: usize = 0;
        for (dock.nodes) |node| used += @intFromBool(node != .free);
        try testing.expect(used <= 7);
        var buf = try Buffer.init(testing.allocator, area);
        defer buf.deinit();
        dock.render(area, &buf);
        dock.renderDrop(area, &buf);
    }
}
