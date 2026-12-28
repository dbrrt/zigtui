//! `Kanban`: cards in columns, moved by keys or by dragging.

const Block = @import("block.zig").Block;
const moveItem = @import("../viewport.zig").moveItem;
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

pub const KanbanCard = struct {
    title: []const u8,
    /// A second line.
    detail: []const u8 = "",
    /// Index of the column it is in.
    column: usize = 0,
    /// Free for callers, to tell cards apart after they moved.
    id: u32 = 0,
    style: Style = .{},
};

pub const Kanban = struct {
    columns: []const []const u8,
    /// All cards, in the order they have within their column. Moving a card
    /// changes this slice.
    cards: []KanbanCard,
    /// Index into `cards`.
    selected: usize = 0,
    /// Column of the cursor. It can be one without cards.
    column: usize = 0,
    /// First card shown in each column, for the first ones.
    offsets: [max_columns]usize = @splat(0),
    /// The card under the pointer is being dragged.
    dragging: bool = false,
    focused: bool = false,
    title_style: Style = Style.default.withBold(),
    detail_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),
    focused_border_style: Style = .{},
    selected_style: Style = Style.default.withReverse(),

    pub const max_columns = 16;
    /// Rows of a card, with its border.
    const card_height = 4;

    fn columnCount(self: *const Kanban) usize {
        return @min(self.columns.len, max_columns);
    }

    pub fn countIn(self: *const Kanban, column: usize) usize {
        var n: usize = 0;
        for (self.cards) |card| n += @intFromBool(card.column == column);
        return n;
    }

    /// The card at a place in a column, as an index into `cards`.
    fn cardAt(self: *const Kanban, column: usize, place: usize) ?usize {
        var left = place;
        for (self.cards, 0..) |card, i| {
            if (card.column != column) continue;
            if (left == 0) return i;
            left -= 1;
        }
        return null;
    }

    fn placeOf(self: *const Kanban, card: usize) usize {
        var n: usize = 0;
        for (self.cards[0..card]) |other| n += @intFromBool(other.column == self.cards[card].column);
        return n;
    }

    /// The card the cursor is on.
    pub fn current(self: *const Kanban) ?usize {
        if (self.selected >= self.cards.len or self.cards[self.selected].column != self.column) return null;
        return self.selected;
    }

    fn goTo(self: *Kanban, column: usize, place: usize) void {
        self.column = column;
        const n = self.countIn(column);
        if (n > 0) self.selected = self.cardAt(column, @min(place, n - 1)).?;
    }

    /// Puts a card at a place in a column, and selects it.
    pub fn moveCard(self: *Kanban, card: usize, column: usize, place: usize) void {
        if (card >= self.cards.len or column >= self.columnCount()) return;
        // Take it out first, so that the places are those without it.
        self.cards[card].column = std.math.maxInt(usize);
        var to = self.cards.len - 1;
        if (self.cardAt(column, place)) |next| to = if (next > card) next - 1 else next;
        moveItem(KanbanCard, self.cards, card, to);
        self.cards[to].column = column;
        self.selected = to;
        self.column = column;
    }

    /// Arrows go from card to card, and with Shift they take the card along.
    /// H, J, K and L do the same as Shift with the arrows. Returns whether
    /// the key was consumed.
    pub fn handleKey(self: *Kanban, key: Key, area: Rect) bool {
        if (!self.focused or self.columnCount() == 0 or key.mods.ctrl or key.mods.alt) return false;
        var code = key.code;
        var carry = key.mods.shift;
        if (code == .char) {
            carry = true;
            code = switch (code.char) {
                'H' => .left,
                'J' => .down,
                'K' => .up,
                'L' => .right,
                else => return false,
            };
        }
        const last = self.columnCount() - 1;
        const card = self.current();
        const place = if (card) |i| self.placeOf(i) else 0;
        const column = switch (code) {
            .left => @min(self.column -| 1, last),
            .right => @min(self.column +| 1, last),
            .up, .down, .home, .end => self.column,
            else => return false,
        };
        const to = switch (code) {
            .up => place -| 1,
            .down => place + 1,
            .home => 0,
            .end => self.countIn(column),
            else => place,
        };
        if (!carry) {
            self.goTo(column, to);
        } else if (card) |i| {
            if (column != self.column or to < self.countIn(column) or code == .end) self.moveCard(i, column, to);
        }
        self.scrollToSelected(area);
        return true;
    }

    fn columnArea(self: *const Kanban, column: usize, area: Rect) Rect {
        var slots: [max_columns]Rect = undefined;
        const constraints: [max_columns]geometry.Constraint = @splat(.fill);
        return geometry.splitInto(&slots, area, .horizontal, constraints[0..self.columnCount()], .{ .gap = 1 })[column];
    }

    /// Cards that fit under the title.
    fn visible(area: Rect) usize {
        return (area.height -| 1) / card_height;
    }

    /// Scrolls so that the current card is visible.
    pub fn scrollToSelected(self: *Kanban, area: Rect) void {
        const card = self.current() orelse return;
        if (self.column >= self.columnCount()) return;
        const place = self.placeOf(card);
        const offset = &self.offsets[self.column];
        const n = @max(visible(area), 1);
        if (place < offset.*) offset.* = place;
        if (place >= offset.* +| n) offset.* = place + 1 - n;
    }

    /// A left press selects a card, and dragging it moves it. The wheel
    /// scrolls a column. Returns whether the event was consumed.
    pub fn handleMouse(self: *Kanban, event: MouseEvent, area: Rect) bool {
        if (self.dragging and event.isLeft(.release)) {
            self.dragging = false;
            return true;
        }
        if (!area.contains(event.position())) return false;
        const column = for (0..self.columnCount()) |i| {
            if (self.columnArea(i, area).contains(event.position())) break i;
        } else return false;
        const n = self.countIn(column);
        if (event.scrolled(self.offsets[column], n -| visible(area))) |offset| {
            self.offsets[column] = offset;
            return true;
        }
        const place = self.offsets[column] +| (event.row - area.y -| 1) / card_height;
        if (event.isLeft(.press)) {
            self.column = column;
            if (event.row == area.y or place >= n) return true;
            self.selected = self.cardAt(column, place).?;
            self.dragging = true;
            return true;
        }
        if (!self.dragging or !event.isLeft(.drag)) return false;
        const card = self.current() orelse return true;
        if (column != self.column or place != self.placeOf(card)) self.moveCard(card, column, place);
        return true;
    }

    pub fn render(self: Kanban, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        for (0..self.columnCount()) |column| {
            const lane = self.columnArea(column, area);
            if (lane.isEmpty()) continue;
            const n = self.countIn(column);
            var scratch: [24]u8 = undefined;
            const shown = std.fmt.bufPrint(&scratch, "{d}", .{n}) catch unreachable;
            const w = @min(text.width(shown), lane.width);
            const empty_cursor = self.focused and column == self.column and self.current() == null;
            const st = if (empty_cursor) self.selected_style else self.title_style;
            (Content{ .text = self.columns[column] }).draw(.init(lane.x, lane.y, lane.width - w -| 1, 1), buf, st, .left, "…");
            _ = buf.setString(lane.right() - w, lane.y, shown, w, self.detail_style);

            for (0..visible(area)) |i| {
                const place = self.offsets[column] +| i;
                const card = self.cardAt(column, place) orelse break;
                const box: Rect = .init(lane.x, lane.y + 1 + @as(u16, @intCast(i * card_height)), lane.width, card_height);
                self.renderCard(card, box, buf);
            }
        }
    }

    fn renderCard(self: Kanban, index: usize, box: Rect, buf: *Buffer) void {
        const card = self.cards[index];
        const here = self.focused and self.current() == index;
        const block: Block = .{ .borders = if (here and self.dragging) .double else .rounded, .style = if (here) self.focused_border_style else self.border_style };
        block.render(box, buf);
        const inner = block.innerArea(box);
        if (inner.isEmpty()) return;
        const st = if (here) self.selected_style.over(card.style) else card.style;
        const top: Rect = .init(inner.x, inner.y, inner.width, 1);
        if (here) buf.fill(top, " ", st);
        (Content{ .text = card.title }).draw(top, buf, st, .left, "…");
        if (inner.height > 1) (Content{ .text = card.detail }).draw(.init(inner.x, inner.y + 1, inner.width, 1), buf, self.detail_style, .left, "…");
    }
};

test "cards move by key and by dragging" {
    const testing = std.testing;
    var cards = [_]KanbanCard{
        .{ .title = "Ramen", .detail = "table 4", .id = 1 }, .{ .title = "Tea", .id = 2 },
        .{ .title = "Tacos", .column = 1, .id = 3 },         .{ .title = "Pho", .id = 4 },
    };
    var board: Kanban = .{ .columns = &.{ "New", "Cooking", "Done" }, .cards = &cards, .focused = true };
    const area: Rect = .init(0, 0, 32, 9);
    try @import("../testing.zig").expectRender(testing.allocator, 32, 5, board,
        \\New      3 Cooking  1 Done     0
        \\╭────────╮ ╭────────╮
        \\│Ramen   │ │Tacos   │
        \\│table 4 │ │        │
        \\╰────────╯ ╰────────╯
    );
    try testing.expect(board.handleKey(.{ .code = .down, .mods = .{ .shift = true } }, area));
    try testing.expectEqual(1, board.placeOf(board.current().?));
    try testing.expectEqual(1, cards[board.selected].id);
    _ = board.handleKey(.{ .code = .{ .char = 'L' } }, area);
    try testing.expectEqual(2, board.countIn(1));
    try testing.expectEqual(1, cards[board.current().?].id);
    try testing.expectEqual(1, board.placeOf(board.current().?));
    _ = board.handleKey(.{ .code = .right }, area);
    try testing.expectEqual(null, board.current());
    try testing.expect(!board.handleKey(.{ .code = .{ .char = 'x' } }, area));

    // Drag "Tea" to the empty column.
    try testing.expect(board.handleMouse(.{ .col = 2, .row = 2, .button = .left, .action = .press }, area));
    try testing.expect(board.handleMouse(.{ .col = 25, .row = 3, .button = .left, .action = .drag }, area));
    try testing.expect(board.handleMouse(.{ .col = 25, .row = 3, .button = .left, .action = .release }, area));
    try testing.expectEqual(1, board.countIn(2));
    try testing.expectEqual(2, cards[board.current().?].id);
    try testing.expectEqual(4, cards.len);
}
