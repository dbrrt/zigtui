//! `Clear` and `Dialog`: drawing on top of an already-composed frame.
//!
//! Widgets draw in call order, so an overlay is just something rendered
//! last. `Clear` wipes whatever is underneath so the popup does not show
//! through; `geometry.centered` gives you the rectangle to put it in.

const std = @import("std");
const block_mod = @import("block.zig");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const Paragraph = @import("paragraph.zig").Paragraph;
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Block = block_mod.Block;
const BorderSet = block_mod.BorderSet;
const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;
const Viewport = @import("../viewport.zig").Viewport;

/// Blanks a region. Render this before a popup so the content beneath
/// does not bleed through the gaps.
pub const Clear = struct {
    style: Style = .{},
    /// Keep the text and only tone it down. Use it on the whole screen,
    /// under a dialog.
    dim: bool = false,
    dim_style: Style = Style.default.withDim(),

    pub fn render(self: Clear, area: Rect, buf: *Buffer) void {
        if (self.dim) buf.restyle(area, self.dim_style) else buf.fill(area, " ", self.style);
    }
};

/// A modal box: a cleared, bordered panel with a message and a row of
/// buttons. Render it last, over the rest of the frame.
pub const Dialog = struct {
    title: []const u8 = "",
    message: []const u8 = "",
    buttons: []const []const u8 = &.{"OK"},
    selected: usize = 0,
    borders: BorderSet = .double,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    message_style: Style = .{},
    button_style: Style = .{},
    selected_button_style: Style = Style.default.withReverse(),
    /// Wrap the message to the dialog's width.
    wrap: bool = true,
    /// Rows to keep free under the message for a widget of your own. Draw it
    /// in `bodyArea`.
    body_height: u16 = 0,
    /// First visible line of a message that is too long.
    scroll: u16 = 0,

    /// A centered area on `screen` that fits the content, at most
    /// `max_width` wide.
    pub fn place(self: Dialog, screen: Rect, max_width: u16) Rect {
        var w = text.width(self.title) +| 2;
        var lines = std.mem.splitScalar(u8, self.message, '\n');
        while (lines.next()) |line| w = @max(w, text.width(line));
        w = @max(w, self.buttonsWidth());
        const width = @min(w +| 4, max_width, screen.width);
        const rows = self.messageLines(width -| 4) +| self.body_height +| self.buttonRows() +| 2;
        return geometry.centered(screen, width, rows);
    }

    fn buttonRows(self: Dialog) u16 {
        return if (self.buttons.len > 0) 2 else 0;
    }

    /// The rows for your own widget.
    pub fn bodyArea(self: Dialog, area: Rect) Rect {
        const inner = self.contentArea(area);
        const h = @min(self.body_height, inner.height);
        return .init(inner.x, inner.bottom() - h, inner.width, h);
    }

    /// Inside the border and above the buttons.
    fn contentArea(self: Dialog, area: Rect) Rect {
        const inner = (Block{}).innerArea(area);
        const buttons = if (inner.height > 1) self.buttonRows() else 0;
        const side: u16 = if (inner.width > 4) 1 else 0;
        return .init(inner.x + side, inner.y, inner.width - 2 * side, inner.height -| buttons);
    }

    fn messageArea(self: Dialog, area: Rect) Rect {
        var content = self.contentArea(area);
        content.height -|= self.body_height;
        return content;
    }

    /// Left, Right and Tab go through the buttons. Up and Down scroll a
    /// message that is too long. Enter and Escape are for the caller.
    /// Returns whether the key was consumed. `area` is the one passed to
    /// `render`.
    pub fn handleKey(self: *Dialog, key: Key, area: Rect) bool {
        switch (key.code) {
            .left => self.selectPrevious(),
            .right => self.selectNext(),
            .tab => if (key.mods.shift) self.selectPrevious() else self.selectNext(),
            .up, .down, .page_up, .page_down => {
                const message = self.messageArea(area);
                const view: Viewport = .{ .total = self.messageLines(message.width), .height = message.height };
                const move = Viewport.Move.fromKey(key) orelse return false;
                self.scroll = @intCast(@min(view.moved(self.scroll, move), view.maxOffset()));
            },
            else => return false,
        }
        return true;
    }

    pub fn selectNext(self: *Dialog) void {
        if (self.buttons.len == 0) return;
        self.selected = (self.selected % self.buttons.len + 1) % self.buttons.len;
    }

    pub fn selectPrevious(self: *Dialog) void {
        if (self.buttons.len == 0) return;
        self.selected = if (self.selected == 0) self.buttons.len - 1 else self.selected - 1;
    }

    /// The label of the selected button, for acting on Enter.
    pub fn selectedButton(self: Dialog) ?[]const u8 {
        if (self.selected >= self.buttons.len) return null;
        return self.buttons[self.selected];
    }

    pub fn render(self: Dialog, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;

        (Clear{ .style = self.style }).render(area, buf);
        const frame = Block{
            .title = self.title,
            .borders = self.borders,
            .style = self.style,
            .title_style = self.title_style,
            .title_alignment = .center,
        };
        frame.render(area, buf);

        const inner = frame.innerArea(area);
        if (inner.isEmpty()) return;

        self.renderMessage(self.messageArea(area), buf);
        if (self.buttons.len > 0 and inner.height > 1)
            self.renderButtons(Rect.init(inner.x, inner.bottom() - 1, inner.width, 1), buf);
    }

    /// Lines the message will occupy at this width.
    fn messageLines(self: Dialog, width: u16) u16 {
        if (self.message.len == 0) return 0;
        return self.paragraph().lineCount(width);
    }

    fn paragraph(self: Dialog) Paragraph {
        return .{ .content = self.message, .wrap = self.wrap, .alignment = .center, .style = self.message_style };
    }

    fn renderMessage(self: Dialog, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.message.len == 0) return;
        const lines = self.messageLines(area.width);
        var p = self.paragraph();
        p.scroll = @min(self.scroll, lines -| area.height);
        // Center the message vertically in the space it has.
        const top = (area.height -| lines) / 2;
        p.render(.init(area.x, area.y + top, area.width, area.height - top), buf);
        if (p.scroll > 0) _ = buf.setString(area.right(), area.y, "↑", 1, self.message_style);
        if (p.scroll + area.height < lines) _ = buf.setString(area.right(), area.bottom() - 1, "↓", 1, self.message_style);
    }

    /// Column of the first button when the row is centered.
    fn buttonsLeft(self: Dialog, area: Rect) u16 {
        return area.x + (area.width -| self.buttonsWidth()) / 2;
    }

    fn buttonsWidth(self: Dialog) u16 {
        var total: u16 = 0;
        for (self.buttons) |label| total +|= buttonWidth(label) +| 1;
        return total -| 1;
    }

    /// Selects the button the left button was released on and returns
    /// true. Treat that like Enter: act on `selectedButton`. `area` is the
    /// one passed to `render`.
    pub fn handleMouse(self: *Dialog, event: MouseEvent, area: Rect) bool {
        if (!event.isLeft(.release)) return false;
        const inner = (Block{}).innerArea(area);
        if (inner.height < 2 or event.row != inner.bottom() - 1) return false;
        var x = self.buttonsLeft(inner);
        for (self.buttons, 0..) |label, i| {
            const w = buttonWidth(label);
            if (x + w > inner.right()) return false;
            if (event.col >= x and event.col < x + w) {
                self.selected = i;
                return true;
            }
            x += w + 1;
        }
        return false;
    }

    fn renderButtons(self: Dialog, area: Rect, buf: *Buffer) void {
        // Each button renders as "[ Label ]".
        var x = self.buttonsLeft(area);
        for (self.buttons, 0..) |label, i| {
            const w = buttonWidth(label);
            if (x + w > area.right()) break;
            const st = if (i == self.selected) self.selected_button_style else self.button_style;
            var cx = buf.setString(x, area.y, "[ ", w, st);
            cx = buf.setString(cx, area.y, label, area.right() -| cx, st);
            _ = buf.setString(cx, area.y, " ]", area.right() -| cx, st);
            x += w + 1;
        }
    }

    fn buttonWidth(label: []const u8) u16 {
        return text.width(label) + 4; // "[ " and " ]"
    }
};

const testing = std.testing;

test "clear blanks what was underneath" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 6, 2));
    defer buf.deinit();

    _ = buf.setString(0, 0, "abcdef", 6, .{});
    (Clear{}).render(Rect.init(1, 0, 3, 1), &buf);

    try testing.expectEqualStrings("a", buf.getCell(0, 0).bytes());
    try testing.expectEqualStrings(" ", buf.getCell(1, 0).bytes());
    try testing.expectEqualStrings(" ", buf.getCell(3, 0).bytes());
    try testing.expectEqualStrings("e", buf.getCell(4, 0).bytes());
}

test "dialog draws a frame, message and buttons" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 20, 6));
    defer buf.deinit();

    (Dialog{
        .title = "Quit",
        .message = "Are you sure?",
        .buttons = &.{ "Yes", "No" },
    }).render(buf.area, &buf);

    try testing.expectEqualStrings("╔", buf.getCell(0, 0).bytes());
    // Title is centered on the top border.
    try testing.expectEqualStrings("Q", buf.getCell(8, 0).bytes());
    // Message is centered on the first body row: 18 inner columns, a
    // 13-column message, so it starts 2 columns past the border.
    try testing.expectEqualStrings("A", buf.getCell(3, 1).bytes());
    // Buttons live on the last inner row.
    try testing.expectEqualStrings("[", buf.getCell(3, 4).bytes());
}

test "the selected button is highlighted" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 20, 5));
    defer buf.deinit();

    var dialog = Dialog{ .message = "hi", .buttons = &.{ "Yes", "No" }, .selected = 1 };
    dialog.render(buf.area, &buf);

    // Find the two button openings and check which one is reversed.
    var first: ?u16 = null;
    var second: ?u16 = null;
    var x: u16 = 0;
    while (x < 20) : (x += 1) {
        if (std.mem.eql(u8, buf.getCell(x, 3).bytes(), "[")) {
            if (first == null) first = x else second = x;
        }
    }
    try testing.expect(!buf.getCell(first.?, 3).style.mods.reverse);
    try testing.expect(buf.getCell(second.?, 3).style.mods.reverse);
}

test "button selection wraps" {
    var dialog = Dialog{ .buttons = &.{ "a", "b" } };
    try testing.expectEqualStrings("a", dialog.selectedButton().?);
    dialog.selectPrevious();
    try testing.expectEqualStrings("b", dialog.selectedButton().?);
    dialog.selectNext();
    try testing.expectEqualStrings("a", dialog.selectedButton().?);
}

/// True if any cell in the row between the borders holds text.
fn rowHasText(buf: *const Buffer, y: u16) bool {
    var x: u16 = 1;
    while (x + 1 < buf.area.width) : (x += 1) {
        if (!std.mem.eql(u8, buf.getCell(x, y).bytes(), " ")) return true;
    }
    return false;
}

test "a short message is centered vertically" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 20, 9));
    defer buf.deinit();

    (Dialog{ .message = "hi", .buttons = &.{"OK"} }).render(buf.area, &buf);

    // Inner height 7, less 2 button rows, leaves 5 body rows starting at
    // y=1; a single line lands two rows into that.
    try testing.expectEqualStrings("h", buf.getCell(9, 3).bytes());
}

test "a long message wraps inside the dialog" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 14, 7));
    defer buf.deinit();

    (Dialog{
        .message = "this message is definitely too long for one line",
        .buttons = &.{},
    }).render(buf.area, &buf);

    // The message occupies several centered rows rather than one clipped
    // one, so it cannot be asserted at a fixed column.
    try testing.expect(rowHasText(&buf, 1));
    try testing.expect(rowHasText(&buf, 2));
    try testing.expect(rowHasText(&buf, 3));
}

test "a dialog in a tiny area does not crash" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 3, 2));
    defer buf.deinit();
    (Dialog{ .title = "x", .message = "y", .buttons = &.{"OK"} }).render(buf.area, &buf);
}

test "releasing on a button selects the one drawn there" {
    var dialog = Dialog{ .message = "hi", .buttons = &.{ "Yes", "No" } };
    const area = Rect.init(3, 1, 20, 5);
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 30, 8));
    defer buf.deinit();

    var hits: usize = 0;
    var y: u16 = 0;
    while (y < 8) : (y += 1) {
        var x: u16 = 0;
        while (x < 30) : (x += 1) {
            if (!dialog.handleMouse(.{ .col = x, .row = y, .button = .left, .action = .release }, area))
                continue;
            hits += 1;
            buf.reset();
            dialog.render(area, &buf);
            try testing.expect(buf.getCell(x, y).style.mods.reverse);
        }
    }
    try testing.expectEqual(@as(usize, 7 + 6), hits); // "[ Yes ]" and "[ No ]"
}

const expectRender = @import("../testing.zig").expectRender;

test "a dialog sizes itself and leaves room for a body" {
    const dialog: Dialog = .{ .title = "Rename", .message = "New name for this order?", .buttons = &.{ "OK", "Cancel" }, .body_height = 1, .borders = .plain };
    const area = dialog.place(.init(0, 0, 40, 12), 24);
    try testing.expectEqual(Rect.init(8, 2, 24, 7), area);
    try testing.expectEqual(Rect.init(10, 5, 20, 1), dialog.bodyArea(area));
    try expectRender(testing.allocator, 24, 7, dialog,
        \\┌────────Rename────────┐
        \\│  New name for this   │
        \\│        order?        │
        \\│                      │
        \\│                      │
        \\│  [ OK ] [ Cancel ]   │
        \\└──────────────────────┘
    );
}

test "a long message scrolls to its end and no further" {
    var dialog: Dialog = .{ .message = "1\n2\n3\n4\n5", .borders = .plain };
    const area: Rect = .init(0, 0, 12, 7);
    for (0..9) |_| try testing.expect(dialog.handleKey(.{ .code = .down }, area));
    try testing.expectEqual(2, dialog.scroll);
    try expectRender(testing.allocator, 12, 7, dialog, "┌──────────┐\n│    3    ↑│\n│    4     │\n│    5     │\n│          │\n│  [ OK ]  │\n└──────────┘");
    try testing.expect(!dialog.handleKey(.{ .code = .enter }, area));
}

test "a dimmed backdrop keeps its text" {
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 3, 1));
    defer buf.deinit();
    _ = buf.setString(0, 0, "abc", 3, Style.default.withFg(.red));
    (Clear{ .dim = true }).render(buf.area, &buf);
    try testing.expectEqualStrings("b", buf.getCell(1, 0).bytes());
    try testing.expect(buf.getCell(1, 0).style.mods.dim);
    try testing.expect(buf.getCell(1, 0).style.fg.eql(.red));
}
