//! `List`: a vertical list with selection and scrolling.
//!
//! Give it plain strings in `items`, or `entries` for styled and multi-line
//! items, headings and separators, or a `source` that makes each row when it
//! is needed.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");
const viewport = @import("../viewport.zig");

const Buffer = buffer_mod.Buffer;
const Content = rich.Content;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;
const Viewport = viewport.Viewport;

/// One row of a `List`. It may be several lines high.
pub const ListEntry = struct {
    content: Content = .{ .text = "" },
    /// Further lines under the first.
    more: []const rich.Line = &.{},
    kind: enum { item, heading, separator } = .item,
    /// Shown, but passed over by the selection.
    disabled: bool = false,

    fn selectable(self: ListEntry) bool {
        return self.kind == .item and !self.disabled;
    }

    fn height(self: ListEntry) u16 {
        return std.math.lossyCast(u16, 1 + self.more.len);
    }
};

/// Makes entries on demand, so a long list costs only what is on screen.
pub const ListSource = struct {
    context: *const anyopaque,
    count: usize,
    /// The entry at an index. Text can be formatted into `scratch`, which
    /// is valid until the next call.
    entryAt: *const fn (context: *const anyopaque, index: usize, scratch: []u8) ListEntry,
};

pub const List = struct {
    items: []const []const u8 = &.{},
    /// Used instead of `items` when not empty.
    entries: []const ListEntry = &.{},
    /// Used instead of both.
    source: ?ListSource = null,
    /// Index of the selected item, or null for no selection.
    selected: ?usize = null,
    /// Whether `handleKey` reacts.
    focused: bool = true,
    /// Letters and digits jump to the next item starting with them.
    type_to_jump: bool = false,
    style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    heading_style: Style = Style.default.withBold(),
    disabled_style: Style = Style.default.withDim(),
    /// Rendered in front of the selected item; blank space of the same
    /// width is reserved in front of the others so text stays aligned.
    highlight_symbol: []const u8 = "> ",
    separator_symbol: []const u8 = "─",
    /// Marks an item that was cut.
    ellipsis: []const u8 = "",
    /// First visible item, for scrolling.
    offset: usize = 0,
    /// Rows Page Up and Page Down move by. `scrollToSelected` keeps it at
    /// the height of the list.
    page: u16 = 10,

    pub fn count(self: List) usize {
        if (self.source) |source| return source.count;
        return if (self.entries.len > 0) self.entries.len else self.items.len;
    }

    fn entry(self: List, i: usize, scratch: []u8) ListEntry {
        if (self.source) |source| return source.entryAt(source.context, i, scratch);
        return if (self.entries.len > 0) self.entries[i] else .{ .content = .{ .text = self.items[i] } };
    }

    fn selectable(self: List, i: usize) bool {
        if (self.source == null and self.entries.len == 0) return true;
        var scratch: [512]u8 = undefined;
        return self.entry(i, &scratch).selectable();
    }

    /// For the scrolling of rows of different heights.
    pub fn heightOf(self: List, i: usize) u16 {
        if (self.source == null and self.entries.len == 0) return 1;
        var scratch: [512]u8 = undefined;
        return self.entry(i, &scratch).height();
    }

    pub fn render(self: List, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const symbol_width = @min(text.width(self.highlight_symbol), area.width);
        const total = self.count();

        var y = area.y;
        var i = self.offset;
        while (i < total and y < area.bottom()) : (i += 1) {
            var scratch: [512]u8 = undefined;
            const item = self.entry(i, &scratch);
            const height = @min(item.height(), area.bottom() - y);
            const is_selected = self.selected == i;
            const st = if (is_selected)
                self.selected_style
            else if (item.kind == .heading)
                self.heading_style
            else if (item.disabled or item.kind == .separator)
                self.disabled_style
            else
                self.style;

            if (item.kind == .separator) {
                buf.fill(.init(area.x, y, area.width, 1), self.separator_symbol, st);
                y += height;
                continue;
            }

            // Paint the whole row so the selection highlight spans it.
            if (is_selected) buf.fill(.init(area.x, y, area.width, height), " ", st);
            if (is_selected) _ = buf.setString(area.x, y, self.highlight_symbol, symbol_width, st);

            // A heading stands out by starting at the edge.
            const indent = if (item.kind == .heading) 0 else symbol_width;
            for (0..height) |line| {
                const content: Content = if (line == 0) item.content else .{ .line = item.more[line - 1] };
                const row: Rect = .init(area.x + indent, y + @as(u16, @intCast(line)), area.width - indent, 1);
                content.draw(row, buf, st, .left, self.ellipsis);
            }
            y += height;
        }
    }

    /// Adjusts `offset` so `selected` is visible within `height` rows.
    /// Call before rendering when the selection has moved.
    pub fn scrollToSelected(self: *List, height: u16) void {
        self.page = @max(height, 1);
        const sel = self.selected orelse return;
        if (sel >= self.count()) return;
        self.offset = viewport.revealUneven(self.*, sel, height, self.offset);
        // Show the heading an item comes first under.
        if (sel > 0 and self.offset == sel and height > self.heightOf(sel) and !self.selectable(sel - 1))
            self.offset = sel - 1;
    }

    /// Arrows, Page Up and Down, Home and End move the selection. Returns
    /// whether the key was consumed.
    pub fn handleKey(self: *List, key: Key) bool {
        if (!self.focused) return false;
        if (Viewport.Move.fromKey(key)) |move| {
            self.moveSelection(move);
            return true;
        }
        if (self.type_to_jump and key.code == .char and !key.mods.ctrl and !key.mods.alt)
            return self.jumpTo(key.code.char);
        return false;
    }

    /// A left press selects the item under it, and the wheel scrolls.
    /// Returns whether the event was consumed. `area` is the one passed to
    /// `render`.
    ///
    /// The wheel moves `offset` and leaves the selection alone, so call
    /// `scrollToSelected` when a key moves the selection, not every frame.
    pub fn handleMouse(self: *List, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position())) return false;
        if (event.scrolled(self.offset, viewport.unevenMaxOffset(self.*, self.count(), area.height))) |offset| {
            self.offset = offset;
            return true;
        }
        if (!event.isLeft(.press)) return false;
        const row = viewport.unevenRowAt(self.*, self.count(), self.offset, event.row - area.y) orelse return false;
        if (!self.selectable(row)) return false;
        self.selected = row;
        return true;
    }

    pub fn moveSelection(self: *List, move: Viewport.Move) void {
        const total = self.count();
        if (total == 0) return;
        const view: Viewport = .{ .total = total, .height = self.page };
        const backwards = move == .up or move == .page_up or move == .last;
        const to = if (self.selected) |sel| view.moved(sel, move) else if (move == .last) total - 1 else 0;
        // Passing over headings goes on in the same direction, and turns
        // back at the end.
        self.selected = self.nearest(to, backwards) orelse self.nearest(to, !backwards) orelse return;
    }

    fn nearest(self: List, from: usize, backwards: bool) ?usize {
        var i = from;
        while (!self.selectable(i)) {
            if (backwards) {
                if (i == 0) return null;
                i -= 1;
            } else {
                i += 1;
                if (i >= self.count()) return null;
            }
        }
        return i;
    }

    /// Selects the next item starting with `char`, in either case. Goes
    /// round to the start. Returns whether there is one.
    pub fn jumpTo(self: *List, char: u21) bool {
        const total = self.count();
        const first = if (self.selected) |sel| sel + 1 else 0;
        for (0..total) |step| {
            const i = (first + step) % total;
            var scratch: [512]u8 = undefined;
            const item = self.entry(i, &scratch);
            if (!item.selectable()) continue;
            var storage: [1]rich.Span = undefined;
            for (item.content.toLine(&storage).spans) |span| {
                var it = text.graphemes(span.text);
                const g = it.next() orelse continue;
                if (lower(g.cp) != lower(char)) break;
                self.selected = i;
                return true;
            }
        }
        return false;
    }

    fn lower(cp: u21) u21 {
        return if (cp < 0x80) std.ascii.toLower(@intCast(cp)) else cp;
    }

    /// Moves the selection down one item, stopping at the end.
    pub fn selectNext(self: *List) void {
        self.moveSelection(.down);
    }

    /// Moves the selection up one item, stopping at the start.
    pub fn selectPrevious(self: *List) void {
        self.moveSelection(.up);
    }
};

test "list highlights selection" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 10, 3));
    defer buf.deinit();

    const list = List{ .items = &.{ "one", "two", "three" }, .selected = 1 };
    list.render(buf.area, &buf);

    try std.testing.expectEqualStrings(">", buf.getCell(0, 1).bytes());
    try std.testing.expectEqualStrings("t", buf.getCell(2, 1).bytes());
    try std.testing.expect(buf.getCell(2, 1).style.mods.reverse);
    try std.testing.expect(!buf.getCell(2, 0).style.mods.reverse);
}

test "selection movement clamps at both ends" {
    var list = List{ .items = &.{ "a", "b" }, .selected = 0 };
    list.selectPrevious();
    try std.testing.expectEqual(@as(?usize, 0), list.selected);
    list.selectNext();
    list.selectNext();
    try std.testing.expectEqual(@as(?usize, 1), list.selected);
}

test "scrolling keeps the selection visible" {
    var list = List{ .items = &.{ "a", "b", "c", "d", "e" }, .selected = 4 };
    list.scrollToSelected(2);
    try std.testing.expectEqual(@as(usize, 3), list.offset);

    list.selected = 0;
    list.scrollToSelected(2);
    try std.testing.expectEqual(@as(usize, 0), list.offset);
}

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

const menu = [_]ListEntry{
    .{ .content = .{ .text = "Mains" }, .kind = .heading },
    .{ .content = .{ .text = "Ramen" }, .more = &.{.{ .spans = &.{.{ .text = "pork, egg" }} }} },
    .{ .content = .{ .text = "Pasta" }, .disabled = true },
    .{ .kind = .separator },
    .{ .content = .{ .text = "Tea" } },
};

test "entries draw headings, extra lines and separators" {
    const list: List = .{ .entries = &menu, .selected = 1 };
    try expectRender(testing.allocator, 12, 7, list,
        \\Mains
        \\> Ramen
        \\  pork, egg
        \\  Pasta
        \\────────────
        \\  Tea
    );
}

test "the selection passes over what cannot be selected" {
    var list: List = .{ .entries = &menu };
    try testing.expect(list.handleKey(.{ .code = .down }));
    try testing.expectEqual(1, list.selected);
    _ = list.handleKey(.{ .code = .down });
    try testing.expectEqual(4, list.selected);
    _ = list.handleKey(.{ .code = .down });
    try testing.expectEqual(4, list.selected);
    _ = list.handleKey(.{ .code = .home });
    try testing.expectEqual(1, list.selected);
    _ = list.handleKey(.{ .code = .up });
    try testing.expectEqual(1, list.selected);

    var nothing: List = .{ .entries = menu[2..4] };
    _ = nothing.handleKey(.{ .code = .down });
    try testing.expectEqual(null, nothing.selected);
    list.focused = false;
    try testing.expect(!list.handleKey(.{ .code = .down }));
}

test "clicks and the wheel count lines, not items" {
    var list: List = .{ .entries = &menu };
    const area: Rect = .init(1, 1, 10, 4);
    const at = struct {
        fn press(row: u16) MouseEvent {
            return .{ .col = 2, .row = row, .button = .left, .action = .press };
        }
    };
    try testing.expect(!list.handleMouse(at.press(1), area)); // the heading
    try testing.expect(list.handleMouse(at.press(3), area)); // second line of Ramen
    try testing.expectEqual(1, list.selected);
    try testing.expect(!list.handleMouse(at.press(4), area)); // disabled
    try testing.expect(list.handleMouse(.{ .col = 2, .row = 1, .button = .none, .action = .scroll_down }, area));
    try testing.expectEqual(2, list.offset);
}

test "typing jumps through the matches" {
    var list: List = .{ .items = &.{ "Tacos", "Pho", "tea", "Pasta" }, .type_to_jump = true };
    const t: Key = .{ .code = .{ .char = 't' } };
    try testing.expect(list.handleKey(t));
    try testing.expectEqual(0, list.selected);
    _ = list.handleKey(t);
    try testing.expectEqual(2, list.selected);
    _ = list.handleKey(t);
    try testing.expectEqual(0, list.selected);
    try testing.expect(!list.handleKey(.{ .code = .{ .char = 'x' } }));
}

test "a million rows cost a screenful" {
    const Numbers = struct {
        var calls: usize = 0;
        fn at(_: *const anyopaque, i: usize, scratch: []u8) ListEntry {
            calls += 1;
            return .{ .content = .{ .text = std.fmt.bufPrint(scratch, "row {d}", .{i}) catch "" } };
        }
    };
    var list: List = .{ .source = .{ .context = undefined, .count = 1_000_000, .entryAt = Numbers.at }, .selected = 0 };
    _ = list.handleKey(.{ .code = .end });
    list.scrollToSelected(3);
    try expectRender(testing.allocator, 14, 3, list, "  row 999997\n  row 999998\n> row 999999");
    try testing.expect(Numbers.calls < 40);
}
