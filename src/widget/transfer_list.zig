//! `TransferList`: items on the left that can be moved to the right, and
//! back.

const Block = @import("block.zig").Block;
const BorderSet = @import("block.zig").BorderSet;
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

pub const TransferList = struct {
    items: []const []const u8,
    /// Which items are on the right, one flag per item, owned by the caller.
    chosen: []bool,
    side: Side = .left,
    /// Row of the cursor and first visible row, for each side.
    cursors: [2]usize = .{ 0, 0 },
    offsets: [2]usize = .{ 0, 0 },
    focused: bool = false,
    titles: [2][]const u8 = .{ "Available", "Chosen" },
    borders: BorderSet = .plain,
    style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    border_style: Style = Style.default.withDim(),
    focused_border_style: Style = .{},

    pub const Side = enum { left, right };

    fn isOn(self: *const TransferList, i: usize, side: Side) bool {
        return (i < self.chosen.len and self.chosen[i]) == (side == .right);
    }

    pub fn count(self: *const TransferList, side: Side) usize {
        var n: usize = 0;
        for (0..self.items.len) |i| n += @intFromBool(self.isOn(i, side));
        return n;
    }

    /// The item at a row of one side.
    fn itemAt(self: *const TransferList, side: Side, row: usize) ?usize {
        var left = row;
        for (0..self.items.len) |i| {
            if (!self.isOn(i, side)) continue;
            if (left == 0) return i;
            left -= 1;
        }
        return null;
    }

    /// Moves the item under the cursor to the other side.
    pub fn transfer(self: *TransferList) void {
        const s = @intFromEnum(self.side);
        const i = self.itemAt(self.side, self.cursors[s]) orelse return;
        if (i >= self.chosen.len) return;
        self.chosen[i] = self.side == .left;
        self.cursors[s] = @min(self.cursors[s], self.count(self.side) -| 1);
    }

    /// Moves everything to one side.
    pub fn transferAll(self: *TransferList, to: Side) void {
        @memset(self.chosen, to == .right);
        self.cursors = .{ 0, 0 };
        self.offsets = .{ 0, 0 };
    }

    fn boxes(area: Rect) [2]Rect {
        return geometry.areas(2, area, .horizontal, .{ .fill, .fill }, .{ .gap = 1 });
    }

    fn view(self: *const TransferList, side: Side, area: Rect) Viewport {
        const s = @intFromEnum(side);
        return .{
            .total = self.count(side),
            .height = (Block{}).innerArea(boxes(area)[s]).height,
            .offset = self.offsets[s],
        };
    }

    /// Up, Down and paging move, Left and Right change sides. Enter or Space
    /// moves the item across, and a moves all of them. Returns whether the
    /// key was consumed. `area` is the one passed to `render`.
    pub fn handleKey(self: *TransferList, key: Key, area: Rect) bool {
        if (!self.focused or key.mods.ctrl or key.mods.alt) return false;
        if (key.is(.left)) {
            self.side = .left;
        } else if (key.is(.right)) {
            self.side = .right;
        } else if (key.is(.enter) or key.matches(' ', .{})) {
            self.transfer();
        } else if (key.matches('a', .{})) {
            self.transferAll(if (self.side == .left) .right else .left);
        } else {
            const s = @intFromEnum(self.side);
            self.cursors[s] = self.view(self.side, area).moved(self.cursors[s], Viewport.Move.fromKey(key) orelse return false);
        }
        self.scroll(area);
        return true;
    }

    fn scroll(self: *TransferList, area: Rect) void {
        for ([_]Side{ .left, .right }, 0..) |side, s| {
            const window = self.view(side, area);
            self.offsets[s] = @min(window.reveal(self.cursors[s]), window.maxOffset());
        }
    }

    /// A left press goes to an item, a second one on it moves it across, and
    /// the wheel scrolls. Returns whether the event was consumed.
    pub fn handleMouse(self: *TransferList, event: MouseEvent, area: Rect) bool {
        for (boxes(area), [_]Side{ .left, .right }, 0..) |box, side, s| {
            if (!box.contains(event.position())) continue;
            const window = self.view(side, area);
            if (event.scrolled(self.offsets[s], window.maxOffset())) |offset| {
                self.offsets[s] = offset;
                return true;
            }
            if (!event.isLeft(.press)) return false;
            const again = self.side == side;
            self.side = side;
            const row = window.rowAt((Block{}).innerArea(box), event.position()) orelse return true;
            if (again and row == self.cursors[s]) {
                self.transfer();
                self.scroll(area);
            } else self.cursors[s] = row;
            return true;
        }
        return false;
    }

    pub fn render(self: TransferList, area: Rect, buf: *Buffer) void {
        for (boxes(area), [_]Side{ .left, .right }, 0..) |box, side, s| {
            const active = self.focused and self.side == side;
            var scratch: [24]u8 = undefined;
            const n = std.fmt.bufPrint(&scratch, " {d} ", .{self.count(side)}) catch unreachable;
            const block: Block = .{
                .title = self.titles[s],
                .titles = &.{.{ .content = .{ .text = n }, .alignment = .right }},
                .borders = self.borders,
                .style = if (active) self.focused_border_style else self.border_style,
            };
            block.render(box, buf);
            const inner = block.innerArea(box);
            for (0..inner.height) |i| {
                const row = self.offsets[s] + i;
                const item = self.itemAt(side, row) orelse break;
                const line: Rect = .init(inner.x, inner.y + @as(u16, @intCast(i)), inner.width, 1);
                const st = if (active and row == self.cursors[s]) self.selected_style else self.style;
                buf.fill(line, " ", st);
                (Content{ .text = self.items[item] }).draw(line, buf, st, .left, "…");
            }
        }
    }
};

test "items move across and back" {
    const testing = std.testing;
    var chosen: [4]bool = @splat(false);
    var list: TransferList = .{ .items = &.{ "egg", "nori", "corn", "miso" }, .chosen = &chosen, .focused = true };
    const area: Rect = .init(0, 0, 35, 4);
    for ([_]Key.Code{ .down, .enter, .enter }) |code| try testing.expect(list.handleKey(.{ .code = code }, area));
    try @import("../testing.zig").expectRender(testing.allocator, 35, 4, list,
        \\┌Available─── 2 ┐ ┌Chosen────── 2 ┐
        \\│egg            │ │nori           │
        \\│miso           │ │corn           │
        \\└───────────────┘ └───────────────┘
    );
    _ = list.handleKey(.{ .code = .right }, area);
    _ = list.handleKey(.{ .code = .{ .char = ' ' } }, area);
    try testing.expectEqualSlices(bool, &.{ false, false, true, false }, &chosen);
    const press: MouseEvent = .{ .col = 3, .row = 2, .button = .left, .action = .press };
    try testing.expect(list.handleMouse(press, area));
    try testing.expect(!chosen[1]);
    _ = list.handleMouse(press, area);
    try testing.expectEqual(2, list.count(.right));
    _ = list.handleKey(.{ .code = .{ .char = 'a' } }, area);
    try testing.expectEqual(0, list.count(.left));
    _ = list.handleKey(.{ .code = .enter }, .{});
}
