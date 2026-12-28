//! `DatePicker`: a date that is typed, or picked from a calendar.
//!
//! Like `Select`, it draws in two parts: `render` the field, and
//! `renderPopup` last, over the rest.

const Block = @import("block.zig").Block;
const BorderSet = @import("block.zig").BorderSet;
const Calendar = @import("calendar.zig").Calendar;
const Date = @import("../date.zig").Date;
const MaskedInput = @import("masked_input.zig").MaskedInput;
const placeBeside = @import("popover.zig").placeBeside;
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

pub const DatePicker = struct {
    /// Its limits, names and styles apply to the popup. The cursor is where
    /// it opens as long as there is no date.
    calendar: Calendar,
    input: MaskedInput = .{ .pattern = "####-##-##" },
    is_open: bool = false,
    focused: bool = false,
    borders: BorderSet = .rounded,
    popup_style: Style = .{},
    arrow_style: Style = Style.default.withDim(),
    /// A date that does not exist or is not allowed.
    error_style: Style = Style.default.withFg(.red),

    /// The date, or null while it is not a whole and allowed one.
    pub fn value(self: *const DatePicker) ?Date {
        var out: [MaskedInput.max_len]u8 = undefined;
        if (!self.input.isComplete()) return null;
        const date = Date.parse(self.input.value(&out)) orelse return null;
        if (self.calendar.min) |min| if (date.order(min) == .lt) return null;
        if (self.calendar.max) |max| if (date.order(max) == .gt) return null;
        return date;
    }

    pub fn setValue(self: *DatePicker, date: ?Date) void {
        self.input.clear();
        var out: [16]u8 = undefined;
        if (date) |d| self.input.setText(d.write(&out));
    }

    /// Whether something is typed that is not a date.
    pub fn isInvalid(self: *const DatePicker) bool {
        return self.input.isComplete() and self.value() == null;
    }

    fn open(self: *DatePicker) void {
        self.calendar.selected = self.value();
        if (self.calendar.selected) |date| self.calendar.cursor = date;
        self.is_open = true;
    }

    fn take(self: *DatePicker) void {
        self.setValue(self.calendar.selected);
        self.is_open = false;
    }

    /// Digits type the date, and Down opens the calendar. There, Enter takes
    /// a day and Escape closes. Returns whether the key was consumed.
    pub fn handleKey(self: *DatePicker, key: Key) bool {
        if (!self.focused) return false;
        if (self.is_open) {
            if (key.is(.escape)) {
                self.is_open = false;
                return true;
            }
            self.calendar.focused = true;
            const before = self.calendar.cursor;
            if (self.calendar.handleKey(key)) {
                if (before.eql(self.calendar.cursor) and (key.is(.enter) or key.code == .char)) self.take();
                return true;
            }
            self.is_open = false;
        } else if (key.is(.down)) {
            self.open();
            return true;
        }
        self.input.focused = true;
        return self.input.handleKey(key);
    }

    /// A press on the arrow opens the calendar, one on a day takes it, and
    /// one elsewhere closes it. `field` and `popup` are the areas passed to
    /// `render` and `renderPopup`. Returns whether the event was consumed.
    pub fn handleMouse(self: *DatePicker, event: MouseEvent, field: Rect, popup: Rect) bool {
        const pos = event.position();
        if (self.is_open and popup.contains(pos)) {
            const inner = (Block{ .borders = self.borders }).innerArea(popup);
            const consumed = self.calendar.handleMouse(event, inner);
            // A press on a day, not on the arrows above.
            if (consumed and event.isLeft(.press) and event.row > inner.y and self.calendar.selected != null and self.calendar.selected.?.eql(self.calendar.cursor)) {
                self.take();
            }
            return true;
        }
        if (event.isLeft(.press) and field.contains(pos) and pos.y == field.y and pos.x == self.arrowColumn(field)) {
            if (self.is_open) self.is_open = false else self.open();
            return true;
        }
        if (self.input.handleMouse(event, field)) return true;
        if (!self.is_open or event.action != .press) return false;
        self.is_open = false;
        return true;
    }

    fn arrowColumn(self: *const DatePicker, field: Rect) u16 {
        return @min(field.x +| @as(u16, @intCast(self.input.pattern.len + 1)), field.right() -| 1);
    }

    pub fn cursorPosition(self: *const DatePicker, area: Rect) ?geometry.Position {
        if (!self.focused or self.is_open or area.isEmpty()) return null;
        var input = self.input;
        input.focused = true;
        return input.cursorPosition(area);
    }

    pub fn render(self: DatePicker, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        var input = self.input;
        if (self.isInvalid()) input.style = self.error_style.over(input.style);
        input.render(area, buf);
        _ = buf.setCell(self.arrowColumn(area), area.y, if (self.is_open) "▴" else "▾", self.arrow_style);
    }

    /// Where the calendar goes. Empty when it is closed.
    pub fn popupArea(self: DatePicker, field: Rect, screen: Rect) Rect {
        if (!self.is_open) return .{};
        return placeBeside(field, screen, .{ .width = Calendar.width + 2, .height = Calendar.height + 2 }, .below, .left);
    }

    /// Draws the calendar. Call it after the rest of the frame.
    pub fn renderPopup(self: DatePicker, area: Rect, buf: *Buffer) void {
        if (!self.is_open or area.isEmpty()) return;
        buf.fill(area, " ", self.popup_style);
        const frame: Block = .{ .borders = self.borders, .style = self.popup_style };
        frame.render(area, buf);
        var calendar = self.calendar;
        calendar.focused = self.focused;
        calendar.render(frame.innerArea(area), buf);
    }
};

test "a date is typed or picked" {
    const testing = std.testing;
    var picker: DatePicker = .{ .calendar = .{ .cursor = .init(2027, 3, 10), .min = .init(2020, 1, 1) }, .focused = true };
    for ("2027-02-30") |c| _ = picker.handleKey(.{ .code = .{ .char = c } });
    try testing.expect(picker.isInvalid());
    _ = picker.handleKey(.{ .code = .backspace });
    _ = picker.handleKey(.{ .code = .backspace });
    for ("14") |c| _ = picker.handleKey(.{ .code = .{ .char = c } });
    try testing.expectEqual(Date.init(2027, 2, 14), picker.value().?);
    for ([_]Key.Code{ .down, .right, .enter }) |code| try testing.expect(picker.handleKey(.{ .code = code }));
    try testing.expect(!picker.is_open);
    try testing.expectEqual(Date.init(2027, 2, 15), picker.value().?);
    try @import("../testing.zig").expectRender(testing.allocator, 14, 1, picker, "2027-02-15 ▾");
    try testing.expect(!picker.handleKey(.{ .code = .enter }));

    const field: Rect = .init(0, 0, 14, 1);
    try testing.expect(picker.handleMouse(.{ .col = 11, .row = 0, .button = .left, .action = .press }, field, .{}));
    const popup = picker.popupArea(field, .init(0, 0, 40, 20));
    try testing.expectEqual(Rect.init(0, 1, 22, 10), popup);
    _ = picker.handleMouse(.{ .col = 20, .row = 2, .button = .left, .action = .press }, field, popup);
    try testing.expect(picker.is_open);
    _ = picker.handleMouse(.{ .col = 1, .row = 4, .button = .left, .action = .press }, field, popup);
    try testing.expectEqual(Date.init(2027, 3, 1), picker.value().?);
    picker.setValue(.init(2019, 1, 1));
    try testing.expectEqual(null, picker.value());
}
