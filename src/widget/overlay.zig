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
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Block = block_mod.Block;
const BorderSet = block_mod.BorderSet;
const Buffer = buffer_mod.Buffer;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

/// Blanks a region. Render this before a popup so the content beneath
/// does not bleed through the gaps.
pub const Clear = struct {
    style: Style = .{},

    pub fn render(self: Clear, area: Rect, buf: *Buffer) void {
        buf.fill(area, " ", self.style);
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

    pub fn selectNext(self: *Dialog) void {
        if (self.buttons.len == 0) return;
        self.selected = (self.selected + 1) % self.buttons.len;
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

        // Reserve the last row for buttons when there are any.
        const button_rows: u16 = if (self.buttons.len > 0 and inner.height > 1) 2 else 0;
        const body = Rect.init(inner.x, inner.y, inner.width, inner.height - button_rows);
        self.renderMessage(body, buf);

        if (button_rows > 0)
            self.renderButtons(Rect.init(inner.x, inner.bottom() - 1, inner.width, 1), buf);
    }

    /// Lines the message will occupy at this width.
    fn messageLines(self: Dialog, width: u16) u16 {
        var n: u16 = 0;
        if (self.wrap) {
            var it = text.wrap(self.message, width);
            while (it.next()) |_| n +|= 1;
        } else {
            var it = std.mem.splitScalar(u8, self.message, '\n');
            while (it.next()) |_| n +|= 1;
        }
        return n;
    }

    fn renderMessage(self: Dialog, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.message.len == 0) return;

        // Center the message block vertically in the space it has.
        const lines = self.messageLines(area.width);
        var y = area.y + (area.height -| lines) / 2;

        if (self.wrap) {
            var it = text.wrap(self.message, area.width);
            while (it.next()) |line| {
                if (y >= area.bottom()) return;
                self.centerLine(line, area, y, buf);
                y += 1;
            }
        } else {
            var it = std.mem.splitScalar(u8, self.message, '\n');
            while (it.next()) |line| {
                if (y >= area.bottom()) return;
                self.centerLine(text.truncate(line, area.width), area, y, buf);
                y += 1;
            }
        }
    }

    fn centerLine(self: Dialog, line: []const u8, area: Rect, y: u16, buf: *Buffer) void {
        const x = area.x + (area.width -| text.width(line)) / 2;
        _ = buf.setString(x, y, line, area.width, self.message_style);
    }

    /// Column of the first button when the row is centered.
    fn buttonsLeft(self: Dialog, area: Rect) u16 {
        var total: u16 = 0;
        for (self.buttons) |label| total += buttonWidth(label) + 1;
        total -|= 1;
        return area.x + (area.width -| total) / 2;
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
