//! `Flamegraph`: where a program spends its time, from samples of its stack.
//!
//! `FlameFrame.fromFolded` reads the "folded" format that most profilers can
//! write, one line per stack: `main;cook;stir 42`.

const canvas = @import("canvas.zig");
const Filter = @import("../filter.zig").Filter;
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

pub const FlameFrame = struct {
    name: []const u8,
    depth: u16,
    /// Samples before it, and samples with it.
    start: u64,
    value: u64,

    fn end(self: FlameFrame) u64 {
        return self.start +| self.value;
    }

    /// The caller owns the result, whose names point into `folded`. Lines
    /// that are not in the format are left out.
    pub fn fromFolded(gpa: std.mem.Allocator, folded: []const u8) std.mem.Allocator.Error![]FlameFrame {
        const Stack = struct {
            path: []const u8,
            count: u64,

            fn lessThan(_: void, a: @This(), b: @This()) bool {
                // Name by name, so that a caller stays next to its callees.
                var x = std.mem.splitScalar(u8, a.path, ';');
                var y = std.mem.splitScalar(u8, b.path, ';');
                while (x.next()) |p| {
                    const q = y.next() orelse return false;
                    const order = std.mem.order(u8, p, q);
                    if (order != .eq) return order == .lt;
                }
                return y.next() != null;
            }
        };
        var stacks: std.ArrayList(Stack) = .empty;
        defer stacks.deinit(gpa);
        var lines = std.mem.tokenizeAny(u8, folded, "\r\n");
        while (lines.next()) |line| {
            const at = std.mem.lastIndexOfScalar(u8, line, ' ') orelse continue;
            const n = std.fmt.parseInt(u64, line[at + 1 ..], 10) catch continue;
            if (at > 0 and n > 0) try stacks.append(gpa, .{ .path = line[0..at], .count = n });
        }
        std.mem.sort(Stack, stacks.items, {}, Stack.lessThan);

        var frames: std.ArrayList(FlameFrame) = .empty;
        errdefer frames.deinit(gpa);
        var open: std.ArrayList(usize) = .empty;
        defer open.deinit(gpa);
        var before: u64 = 0;
        for (stacks.items) |stack| {
            var names = std.mem.splitScalar(u8, stack.path, ';');
            var depth: usize = 0;
            while (names.next()) |name| : (depth += 1) {
                if (depth == std.math.maxInt(u16)) break;
                if (depth < open.items.len) {
                    if (std.mem.eql(u8, frames.items[open.items[depth]].name, name)) continue;
                    open.shrinkRetainingCapacity(depth);
                }
                try open.append(gpa, frames.items.len);
                try frames.append(gpa, .{ .name = name, .depth = @intCast(depth), .start = before, .value = 0 });
            }
            open.shrinkRetainingCapacity(depth);
            for (open.items) |i| frames.items[i].value +|= stack.count;
            before +|= stack.count;
        }
        return frames.toOwnedSlice(gpa);
    }
};

pub const Flamegraph = struct {
    /// Each caller before its callees.
    frames: []const FlameFrame,
    selected: usize = 0,
    /// The frame that takes the whole width.
    zoomed: ?usize = null,
    /// First depth shown.
    offset: usize = 0,
    /// Marks the frames whose name contains it. `/` starts typing.
    filter: Filter = .{},
    typing: bool = false,
    focused: bool = false,
    label_style: Style = Style.default.withFg(.black),
    selected_style: Style = Style.default.withReverse().withBold(),
    match_style: Style = Style.default.withFg(.black).withBg(.magenta),
    detail_style: Style = Style.default.withDim(),
    colors: []const style_mod.Color = &.{ .rgbOf(245, 158, 66), .rgbOf(240, 120, 60), .rgbOf(250, 190, 80), .rgbOf(230, 95, 70), .rgbOf(245, 210, 110) },

    fn window(self: *const Flamegraph) [2]u64 {
        if (self.zoomed) |i| if (i < self.frames.len) return .{ self.frames[i].start, @max(self.frames[i].value, 1) };
        var end: u64 = 1;
        for (self.frames) |frame| end = @max(end, frame.end());
        return .{ 0, end };
    }

    fn maxDepth(self: *const Flamegraph) usize {
        var depth: usize = 0;
        for (self.frames) |frame| depth = @max(depth, @as(usize, frame.depth) + 1);
        return depth;
    }

    fn body(area: Rect) Rect {
        return .init(area.x, area.y, area.width, area.height - @intFromBool(area.height > 1));
    }

    /// Empty when it is out of view or too narrow to see.
    fn frameArea(self: *const Flamegraph, i: usize, view: [2]u64, area: Rect) Rect {
        const frame = self.frames[i];
        const inside = body(area);
        if (frame.depth < self.offset or frame.depth - self.offset >= inside.height) return .{};
        const from = @max(frame.start, view[0]) - view[0];
        const to = @min(frame.end() -| view[0], view[1]);
        if (to <= from) return .{};
        const x0: u16 = @intCast(@as(u128, from) * inside.width / view[1]);
        const x1: u16 = @intCast(@as(u128, to) * inside.width / view[1]);
        return .init(inside.x + x0, inside.y + @as(u16, @intCast(frame.depth - self.offset)), x1 - x0, 1);
    }

    fn parentOf(self: *const Flamegraph, i: usize) ?usize {
        var k = i;
        while (k > 0) {
            k -= 1;
            if (self.frames[k].depth < self.frames[i].depth) return k;
        }
        return null;
    }

    fn sibling(self: *const Flamegraph, i: usize, forward: bool) ?usize {
        var k = i;
        while (if (forward) k + 1 < self.frames.len else k > 0) {
            k = if (forward) k + 1 else k - 1;
            if (self.frames[k].depth == self.frames[i].depth) return k;
            if (self.frames[k].depth < self.frames[i].depth) return null;
        }
        return null;
    }

    fn matches(self: *const Flamegraph, i: usize) bool {
        return self.filter.len > 0 and self.filter.matches(self.frames[i].name);
    }

    /// Up goes to the caller, Down to a callee, and Left and Right to the
    /// ones beside it. Enter zooms in and Escape out. `/` searches, and n
    /// goes to the next match. Returns whether the key was consumed.
    pub fn handleKey(self: *Flamegraph, key: Key, area: Rect) bool {
        if (!self.focused or self.frames.len == 0) return false;
        if (self.typing) {
            if (key.is(.enter) or key.is(.escape)) {
                self.typing = false;
                if (key.is(.escape)) self.filter.clear();
                return true;
            }
            return self.filter.handleKey(key);
        }
        if (key.mods.ctrl or key.mods.alt) return false;
        const at = @min(self.selected, self.frames.len - 1);
        switch (key.code) {
            .up => self.selected = self.parentOf(at) orelse at,
            .down => if (at + 1 < self.frames.len and self.frames[at + 1].depth > self.frames[at].depth) {
                self.selected = at + 1;
            },
            .left => self.selected = self.sibling(at, false) orelse at,
            .right => self.selected = self.sibling(at, true) orelse at,
            .enter => self.zoomed = at,
            .escape => {
                if (self.zoomed == null and self.filter.len == 0) return false;
                if (self.zoomed == null) self.filter.clear();
                self.zoomed = null;
            },
            .char => |c| switch (c) {
                '/' => self.typing = true,
                'n' => for (1..self.frames.len + 1) |k| {
                    const i = (at + k) % self.frames.len;
                    if (!self.matches(i)) continue;
                    self.selected = i;
                    break;
                },
                else => return false,
            },
            else => return false,
        }
        self.reveal(area);
        return true;
    }

    fn reveal(self: *Flamegraph, area: Rect) void {
        const frame = self.frames[@min(self.selected, self.frames.len - 1)];
        self.offset = (Viewport{ .total = self.maxDepth(), .height = body(area).height, .offset = self.offset }).reveal(frame.depth);
        // Out of the zoomed part, so show all again.
        const view = self.window();
        if (frame.start < view[0] and frame.end() <= view[0] or frame.start >= view[0] +| view[1]) self.zoomed = null;
    }

    /// A left press selects, and a second one zooms. The wheel scrolls.
    /// Returns whether the event was consumed.
    pub fn handleMouse(self: *Flamegraph, event: MouseEvent, area: Rect) bool {
        if (!body(area).contains(event.position())) return false;
        const view: Viewport = .{ .total = self.maxDepth(), .height = body(area).height, .offset = self.offset };
        if (event.scrolled(self.offset, view.maxOffset())) |offset| {
            self.offset = offset;
            return true;
        }
        if (!event.isLeft(.press)) return false;
        const range = self.window();
        for (0..self.frames.len) |i| {
            if (!self.frameArea(i, range, area).contains(event.position())) continue;
            if (self.selected == i) self.zoomed = i;
            self.selected = i;
            return true;
        }
        return false;
    }

    pub fn render(self: Flamegraph, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.frames.len == 0) return;
        const view = self.window();
        for (self.frames, 0..) |frame, i| {
            const cell = self.frameArea(i, view, area);
            if (cell.isEmpty()) continue;
            const hash = std.hash.Wyhash.hash(frame.depth, frame.name);
            var st = self.label_style;
            if (self.colors.len > 0) st = st.withBg(self.colors[hash % self.colors.len]);
            if (self.matches(i)) st = self.match_style;
            if (self.focused and i == self.selected) st = self.selected_style.over(st);
            buf.fill(cell, " ", st);
            // The first cell stays blank, to tell neighbors apart.
            if (cell.width > 2) (Content{ .text = frame.name }).draw(.init(cell.x + 1, cell.y, cell.width - 1, 1), buf, st, .left, "…");
        }
        if (area.height < 2) return;
        const line: Rect = .init(area.x, area.bottom() - 1, area.width, 1);
        if (self.typing) {
            const x = buf.setString(line.x, line.y, "/", line.width, self.detail_style);
            _ = buf.setString(x, line.y, self.filter.text(), line.right() - x, .{});
            return;
        }
        if (self.selected >= self.frames.len) return;
        const frame = self.frames[self.selected];
        var end: u64 = 1;
        for (self.frames) |other| end = @max(end, other.end());
        var scratch: [64]u8 = undefined;
        const share = @as(f64, @floatFromInt(frame.value)) / @as(f64, @floatFromInt(end)) * 100;
        const numbers = std.fmt.bufPrint(&scratch, " {d} ({d:.1}%)", .{ frame.value, share }) catch unreachable;
        const name = text.truncate(frame.name, line.width -| @as(u16, @intCast(numbers.len)));
        const x = buf.setString(line.x, line.y, name, line.width, .{});
        _ = buf.setString(x, line.y, numbers, line.right() - x, self.detail_style);
    }
};

test "folded stacks become frames, and can be searched and zoomed" {
    const testing = std.testing;
    const frames = try FlameFrame.fromFolded(testing.allocator, "main;cook;stir 6\nmain;serve 2\nbad line\nmain;cook 2\nmain;cook-book 2\n");
    defer testing.allocator.free(frames);
    const expected = [_]FlameFrame{
        .{ .name = "main", .depth = 0, .start = 0, .value = 12 },
        .{ .name = "cook", .depth = 1, .start = 0, .value = 8 },
        .{ .name = "stir", .depth = 2, .start = 2, .value = 6 },
        .{ .name = "cook-book", .depth = 1, .start = 8, .value = 2 },
        .{ .name = "serve", .depth = 1, .start = 10, .value = 2 },
    };
    try testing.expectEqual(expected.len, frames.len);
    for (expected, frames) |a, b| {
        try testing.expectEqualStrings(a.name, b.name);
        try testing.expectEqual([3]u64{ a.depth, a.start, a.value }, [3]u64{ b.depth, b.start, b.value });
    }
    var graph: Flamegraph = .{ .frames = frames, .focused = true };
    const area: Rect = .init(0, 0, 24, 4);
    const expectRender = @import("../testing.zig").expectRender;
    try expectRender(testing.allocator, 24, 4, graph, " main\n cook            co… se…\n     stir\nmain 12 (100.0%)");
    for ([_]Key.Code{ .down, .right, .right, .right }) |code| try testing.expect(graph.handleKey(.{ .code = code }, area));
    try testing.expectEqual(4, graph.selected);
    for ([_]Key.Code{ .{ .char = '/' }, .{ .char = 't' }, .{ .char = 'i' }, .enter, .{ .char = 'n' }, .enter }) |code| _ = graph.handleKey(.{ .code = code }, area);
    try testing.expectEqual(2, graph.selected);
    try expectRender(testing.allocator, 24, 4, graph, " main\n cook\n stir\nstir 6 (50.0%)");
    _ = graph.handleKey(.{ .code = .escape }, area);
    try testing.expect(graph.handleMouse(.{ .col = 21, .row = 1, .button = .left, .action = .press }, area));
    try testing.expectEqual(4, graph.selected);
}
