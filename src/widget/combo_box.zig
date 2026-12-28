//! `ComboBox`: free text with a list of suggestions that match it.
//!
//! It edits a `TextInput` from your model. Like `Select`, it draws in two
//! parts: `render` the field, and `renderPopup` last, over the rest.

const Block = @import("block.zig").Block;
const BorderSet = @import("block.zig").BorderSet;
const placeBeside = @import("popover.zig").placeBeside;
const TextInput = @import("text_input.zig").TextInput;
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

pub const ComboBox = struct {
    input: *TextInput,
    options: []const []const u8,
    is_open: bool = false,
    /// The suggestion the cursor is on, counted among those that match. Null
    /// while it is in the text.
    highlight: ?usize = null,
    offset: usize = 0,
    focused: bool = false,
    max_popup_height: u16 = 6,
    borders: BorderSet = .plain,
    popup_style: Style = .{},
    popup_selected_style: Style = Style.default.withReverse(),
    match_style: Style = Style.default.withBold(),
    arrow_style: Style = Style.default.withDim(),

    fn matches(self: *const ComboBox, option: []const u8) bool {
        return std.ascii.indexOfIgnoreCase(option, self.input.text()) != null;
    }

    /// The option at a place among the matching ones.
    fn matchAt(self: *const ComboBox, index: usize) ?[]const u8 {
        var left = index;
        for (self.options) |option| {
            if (!self.matches(option)) continue;
            if (left == 0) return option;
            left -= 1;
        }
        return null;
    }

    pub fn matchCount(self: *const ComboBox) usize {
        var n: usize = 0;
        for (self.options) |option| n += @intFromBool(self.matches(option));
        return n;
    }

    /// Whether the text is one of the options.
    pub fn isOption(self: *const ComboBox) bool {
        for (self.options) |option| if (std.mem.eql(u8, option, self.input.text())) return true;
        return false;
    }

    fn view(self: *const ComboBox) Viewport {
        const total = self.matchCount();
        return .{ .total = total, .height = @min(std.math.lossyCast(u16, total), self.max_popup_height), .offset = self.offset };
    }

    fn take(self: *ComboBox, index: usize) !void {
        const option = self.matchAt(index) orelse return;
        try self.input.setText(option);
        self.close();
    }

    pub fn close(self: *ComboBox) void {
        self.is_open = false;
        self.highlight = null;
        self.offset = 0;
    }

    /// Typing edits the text and opens the list. Down goes into it, Enter
    /// takes the suggestion under the cursor, Escape closes it. Returns
    /// whether the key was consumed. Enter on the text itself is not, so it
    /// can submit.
    pub fn handleKey(self: *ComboBox, key: Key) !bool {
        if (!self.focused) return false;
        if (key.is(.tab)) {
            self.close();
            return false;
        }
        if (key.is(.down)) {
            const total = self.matchCount();
            self.is_open = total > 0;
            if (total > 0) self.highlight = if (self.highlight) |i| @min(i +| 1, total - 1) else 0;
            self.offset = self.view().reveal(self.highlight orelse 0);
            return true;
        }
        if (self.is_open) {
            if (key.is(.escape)) {
                self.close();
                return true;
            }
            if (self.highlight) |i| {
                if (key.is(.up)) {
                    self.highlight = if (i > 0) i - 1 else null;
                    self.offset = self.view().reveal(self.highlight orelse 0);
                    return true;
                }
                if (key.is(.enter)) {
                    try self.take(i);
                    return true;
                }
            }
        }
        self.input.focused = true;
        const before = std.hash.Wyhash.hash(0, self.input.text());
        const consumed = try self.input.handleKey(key);
        if (std.hash.Wyhash.hash(0, self.input.text()) != before) {
            self.close();
            self.is_open = self.matchCount() > 0 and !self.isOption();
        }
        return consumed;
    }

    /// A press in the field moves the cursor, or on the arrow opens the
    /// list. One on a suggestion takes it, and one elsewhere closes the
    /// list. `field` and `popup` are the areas passed to `render` and
    /// `renderPopup`. Returns whether the event was consumed.
    pub fn handleMouse(self: *ComboBox, event: MouseEvent, field: Rect, popup: Rect) !bool {
        const pos = event.position();
        if (self.is_open and popup.contains(pos)) {
            const inner = (Block{ .borders = self.borders }).innerArea(popup);
            var window = self.view();
            window.height = inner.height;
            if (event.scrolled(self.offset, window.maxOffset())) |offset| {
                self.offset = offset;
            } else if (event.isLeft(.press)) {
                if (window.rowAt(inner, pos)) |row| try self.take(row);
            }
            return true;
        }
        if (event.isLeft(.press) and field.contains(pos) and pos.y == field.y and pos.x + 1 == field.right()) {
            if (self.is_open) self.close() else self.is_open = self.matchCount() > 0;
            return true;
        }
        if (self.input.handleMouse(event, inputArea(field))) return true;
        if (!self.is_open or event.action != .press) return false;
        self.close();
        return true;
    }

    /// The part of the field with the text.
    fn inputArea(area: Rect) Rect {
        return .init(area.x, area.y, area.width -| 2, @min(area.height, 1));
    }

    pub fn cursorPosition(self: *const ComboBox, area: Rect) ?geometry.Position {
        if (!self.focused) return null;
        return self.input.cursorPosition(inputArea(area));
    }

    pub fn render(self: ComboBox, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        self.input.focused = self.focused;
        self.input.scrollToCursor(inputArea(area).width);
        self.input.render(inputArea(area), buf);
        _ = buf.setCell(area.right() - 1, area.y, if (self.is_open) "▴" else "▾", self.arrow_style);
    }

    /// Where the list goes, under the field or above it. Empty when closed.
    pub fn popupArea(self: ComboBox, field: Rect, screen: Rect) Rect {
        const rows = self.view().height;
        if (!self.is_open or rows == 0) return .{};
        return placeBeside(field, screen, .{ .width = field.width, .height = rows + 2 }, .below, .left);
    }

    /// Draws the list. Call it after the rest of the frame.
    pub fn renderPopup(self: ComboBox, area: Rect, buf: *Buffer) void {
        if (!self.is_open or area.isEmpty()) return;
        buf.fill(area, " ", self.popup_style);
        const frame: Block = .{ .borders = self.borders, .style = self.popup_style };
        frame.render(area, buf);
        const inner = frame.innerArea(area);
        for (0..inner.height) |i| {
            const index = self.offset +| i;
            const option = self.matchAt(index) orelse return;
            const y = inner.y + @as(u16, @intCast(i));
            const st = if (index == self.highlight) self.popup_selected_style else self.popup_style;
            if (index == self.highlight) buf.fill(.init(inner.x, y, inner.width, 1), " ", st);
            const typed = self.input.text();
            const at = std.ascii.indexOfIgnoreCase(option, typed) orelse 0;
            const parts = [_][]const u8{ option[0..at], option[at..][0..typed.len], option[at + typed.len ..] };
            var x = inner.x;
            for (parts, 0..) |part, n| x = buf.setString(x, y, part, inner.right() - x, if (n == 1) self.match_style.over(st) else st);
        }
    }
};

const testing = std.testing;

test "typing narrows the list and Enter takes a suggestion" {
    var input: TextInput = .init(testing.allocator);
    defer input.deinit();
    var combo: ComboBox = .{ .input = &input, .options = &.{ "Ramen", "Pasta", "Tacos", "Pad thai" }, .focused = true };
    for ("pa") |c| try testing.expect(try combo.handleKey(.{ .code = .{ .char = c } }));
    try testing.expect(combo.is_open);
    try testing.expectEqual(2, combo.matchCount());
    try testing.expect(!try combo.handleKey(.{ .code = .enter }));
    _ = try combo.handleKey(.{ .code = .down });
    _ = try combo.handleKey(.{ .code = .down });
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 12, 5));
    defer buf.deinit();
    const field: Rect = .init(0, 0, 12, 1);
    const popup = combo.popupArea(field, buf.area);
    try testing.expectEqual(Rect.init(0, 1, 12, 4), popup);
    combo.render(field, &buf);
    combo.renderPopup(popup, &buf);
    try testing.expectEqualStrings("▴", buf.getCell(11, 0).bytes());
    try testing.expect(buf.getCell(1, 3).style.mods.reverse);
    try testing.expect(try combo.handleKey(.{ .code = .enter }));
    try testing.expectEqualStrings("Pad thai", input.text());
    try testing.expect(!combo.is_open and combo.isOption());
    _ = try combo.handleKey(.{ .code = .backspace });
    try testing.expect(combo.is_open);
    try testing.expect(try combo.handleKey(.{ .code = .escape }));
    try testing.expect(!combo.is_open);
}

test "the mouse opens the list and picks from it" {
    var input: TextInput = .init(testing.allocator);
    defer input.deinit();
    var combo: ComboBox = .{ .input = &input, .options = &.{ "Ramen", "Pasta" }, .focused = true };
    const field: Rect = .init(0, 0, 12, 1);
    try testing.expect(try combo.handleMouse(.{ .col = 11, .row = 0, .button = .left, .action = .press }, field, .{}));
    const popup = combo.popupArea(field, .init(0, 0, 12, 5));
    try testing.expect(try combo.handleMouse(.{ .col = 3, .row = 3, .button = .left, .action = .press }, field, popup));
    try testing.expectEqualStrings("Pasta", input.text());
    try testing.expect(!try combo.handleMouse(.{ .col = 3, .row = 3, .button = .left, .action = .press }, field, .{}));
}
