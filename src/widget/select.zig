//! `Select`: a dropdown. Closed it shows the current value; open it
//! shows a list to pick from.
//!
//! The popup has to be drawn after everything else on the frame, so
//! rendering is split: `render` draws the field in place, and
//! `renderPopup` draws the open list wherever `popupArea` puts it. Call
//! the second one last, alongside your other overlays.

const std = @import("std");
const block_mod = @import("block.zig");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const overlay = @import("overlay.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Block = block_mod.Block;
const BorderSet = block_mod.BorderSet;
const Buffer = buffer_mod.Buffer;
const Filter = @import("../filter.zig").Filter;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;
const Viewport = @import("../viewport.zig").Viewport;

pub const Select = struct {
    options: []const []const u8,
    /// The group each option is in, one entry per option. Options of one
    /// group go next to each other.
    groups: []const []const u8 = &.{},
    /// Typing narrows down the open list.
    searchable: bool = false,
    filter: Filter = .{},
    /// Index of the committed value, or null when nothing is chosen.
    selected: ?usize = null,
    /// Row the cursor sits on while the popup is open.
    highlight: usize = 0,
    open: bool = false,
    focused: bool = false,
    placeholder: []const u8 = "(none)",
    style: Style = .{},
    focused_style: Style = Style.default.withReverse(),
    placeholder_style: Style = Style.default.withDim(),
    popup_style: Style = .{},
    popup_selected_style: Style = Style.default.withReverse(),
    heading_style: Style = Style.default.withBold(),
    no_match: []const u8 = "no matches",
    borders: BorderSet = .plain,
    open_indicator: []const u8 = "▴",
    closed_indicator: []const u8 = "▾",
    /// Most rows the popup will show before it scrolls.
    max_popup_height: u16 = 6,
    /// First visible row in the popup.
    offset: usize = 0,

    /// The committed value, or null.
    pub fn value(self: Select) ?[]const u8 {
        const i = self.selected orelse return null;
        if (i >= self.options.len) return null;
        return self.options[i];
    }

    /// Opens the popup with the cursor on the current value.
    pub fn openPopup(self: *Select) void {
        self.open = true;
        self.filter.clear();
        self.highlight = self.selected orelse 0;
        self.offset = 0;
        self.scrollToHighlight();
    }

    pub fn closePopup(self: *Select) void {
        self.open = false;
    }

    fn commit(self: *Select) void {
        if (self.highlight < self.options.len and self.filter.matches(self.options[self.highlight]))
            self.selected = self.highlight;
        self.open = false;
    }

    /// A line of the popup.
    const Row = union(enum) { group: []const u8, option: usize };

    /// The options that match the filter, under their groups.
    const Rows = struct {
        select: *const Select,
        i: usize = 0,
        group: []const u8 = "",

        fn next(self: *Rows) ?Row {
            const s = self.select;
            while (self.i < s.options.len) : (self.i += 1) {
                if (!s.filter.matches(s.options[self.i])) continue;
                const group = if (self.i < s.groups.len) s.groups[self.i] else "";
                if (group.len > 0 and !std.mem.eql(u8, group, self.group)) {
                    self.group = group;
                    return .{ .group = group };
                }
                defer self.i += 1;
                return .{ .option = self.i };
            }
            return null;
        }
    };

    fn rowCount(self: *const Select) usize {
        var rows: Rows = .{ .select = self };
        var n: usize = 0;
        while (rows.next()) |_| n += 1;
        return n;
    }

    /// The popup row of an option.
    fn rowOf(self: *const Select, option: usize) ?usize {
        var rows: Rows = .{ .select = self };
        var n: usize = 0;
        while (rows.next()) |row| : (n += 1) {
            if (row == .option and row.option == option) return n;
        }
        return null;
    }

    fn scrollToHighlight(self: *Select) void {
        const row = self.rowOf(self.highlight) orelse {
            self.offset = 0;
            return;
        };
        self.offset = self.view().reveal(row);
        // The first option comes with its group.
        if (row == 1 and self.offset == 1) self.offset = 0;
    }

    fn view(self: *const Select) Viewport {
        return .{ .total = self.rowCount(), .height = self.popupRows(), .offset = self.offset };
    }

    /// Rows for options and groups, without the search line.
    fn popupRows(self: *const Select) u16 {
        return @max(1, @min(std.math.lossyCast(u16, self.rowCount()), self.max_popup_height));
    }

    fn move(self: *Select, by: Viewport.Move) void {
        // Step through the matches alone, so groups are passed over.
        var matching: usize = 0;
        var at: usize = 0;
        for (self.options, 0..) |option, i| {
            if (!self.filter.matches(option)) continue;
            if (i == self.highlight) at = matching;
            matching += 1;
        }
        if (matching == 0) return;
        var left = (Viewport{ .total = matching, .height = self.popupRows() }).moved(at, by);
        for (self.options, 0..) |option, i| {
            if (!self.filter.matches(option)) continue;
            if (left == 0) {
                self.highlight = i;
                break;
            }
            left -= 1;
        }
        self.scrollToHighlight();
    }

    /// Handles a key. Returns whether it was consumed.
    ///
    /// Closed: Enter, Space or Down opens the list. Open: Up/Down move,
    /// Enter commits, Escape cancels, and with `searchable` typing narrows
    /// the list down. Tab is never consumed, so it can always move focus —
    /// it closes the popup on the way out.
    pub fn handleKey(self: *Select, key: Key) bool {
        if (!self.focused) return false;

        if (key.is(.tab)) {
            self.open = false;
            return false;
        }

        if (!self.open) {
            if (key.is(.enter) or key.matches(' ', .{}) or key.is(.down)) {
                self.openPopup();
                return true;
            }
            return false;
        }

        if (self.searchable and self.filter.handleKey(key)) {
            if (self.highlight >= self.options.len or !self.filter.matches(self.options[self.highlight]))
                self.move(.first);
            self.scrollToHighlight();
            return true;
        }
        if (Viewport.Move.fromKey(key)) |by| {
            self.move(by);
            return true;
        }
        if (key.is(.enter) or key.matches(' ', .{})) {
            self.commit();
            return true;
        }
        if (key.is(.escape)) {
            self.open = false;
            return true;
        }
        return true; // the open popup swallows everything else
    }

    /// A left press on the field opens or closes the popup, one on an
    /// option picks it, and one anywhere else closes it. The wheel scrolls
    /// the popup. `field` is the area passed to `render`, and `popup` the
    /// one passed to `renderPopup`. Returns whether the event was consumed.
    pub fn handleMouse(self: *Select, event: MouseEvent, field: Rect, popup: Rect) bool {
        const pos = event.position();
        const on_field = pos.y == field.y and field.contains(pos);
        if (!self.open) {
            if (!event.isLeft(.press) or !on_field) return false;
            self.openPopup();
            return true;
        }
        const inner = self.listArea(popup);
        if (popup.contains(pos)) {
            if (event.scrolled(self.offset, self.rowCount() -| inner.height)) |offset| {
                self.offset = offset;
            } else if (event.isLeft(.press) and inner.contains(pos)) {
                var rows: Rows = .{ .select = self };
                for (0..self.offset + (pos.y - inner.y)) |_| _ = rows.next() orelse break;
                if (rows.next()) |row| if (row == .option) {
                    self.highlight = row.option;
                    self.commit();
                };
            }
            return true;
        }
        if (event.action == .press) self.open = false;
        return true; // like for keys, nothing gets past an open popup
    }

    /// The part of the popup with the options.
    fn listArea(self: *const Select, popup: Rect) Rect {
        var inner = (Block{ .borders = self.borders }).innerArea(popup);
        if (self.searchable and !inner.isEmpty()) {
            inner.y += 1;
            inner.height -= 1;
        }
        return inner;
    }

    /// Draws the closed field: the current value plus an indicator.
    pub fn render(self: Select, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const st = if (self.focused) self.focused_style else self.style;
        buf.fill(.init(area.x, area.y, area.width, 1), " ", st);

        // The indicator lives at the right edge, so the label stops short.
        const indicator = if (self.open) self.open_indicator else self.closed_indicator;
        const indicator_w = text.width(indicator);
        const label_room = area.width -| (indicator_w + 1);

        if (self.value()) |v| {
            _ = buf.setString(area.x, area.y, text.truncate(v, label_room), label_room, st);
        } else {
            const ph_style = if (self.focused) st else self.placeholder_style;
            _ = buf.setString(
                area.x,
                area.y,
                text.truncate(self.placeholder, label_room),
                label_room,
                ph_style,
            );
        }
        if (area.width > indicator_w)
            _ = buf.setString(area.right() - indicator_w, area.y, indicator, indicator_w, st);
    }

    /// Where the popup should go: directly below the field when there is
    /// room, otherwise above it. Returns an empty rect when closed.
    pub fn popupArea(self: Select, field: Rect, screen: Rect) Rect {
        if (!self.open or self.options.len == 0) return .{};
        const rows = self.popupRows();
        const height = rows + 2 + @intFromBool(self.searchable); // borders

        const below_y = field.bottom();
        if (below_y + height <= screen.bottom())
            return .init(field.x, below_y, field.width, height);

        // Not enough room below; place it above if that fits.
        if (field.y >= height)
            return .init(field.x, field.y - height, field.width, height);

        // Neither fits: clamp into the screen so it stays usable.
        const clamped_h = @min(height, screen.height);
        return .init(field.x, screen.bottom() -| clamped_h, field.width, clamped_h);
    }

    /// Draws the open list. Call after the rest of the frame.
    pub fn renderPopup(self: Select, area: Rect, buf: *Buffer) void {
        if (!self.open or area.isEmpty()) return;

        (overlay.Clear{ .style = self.popup_style }).render(area, buf);
        const frame = Block{ .borders = self.borders, .style = self.popup_style };
        frame.render(area, buf);

        const inner = frame.innerArea(area);
        if (inner.isEmpty()) return;

        if (self.searchable) {
            const x = buf.setString(inner.x, inner.y, "/", inner.width, self.placeholder_style.over(self.popup_style));
            _ = buf.setString(x, inner.y, self.filter.text(), inner.right() - x, self.popup_style);
        }

        const list = self.listArea(area);
        var rows: Rows = .{ .select = &self };
        for (0..self.offset) |_| _ = rows.next() orelse break;
        var y = list.y;
        while (y < list.bottom()) : (y += 1) {
            const row = rows.next() orelse {
                if (y == list.y and self.offset == 0)
                    _ = buf.setString(list.x, y, self.no_match, list.width, self.placeholder_style.over(self.popup_style));
                return;
            };
            const line: Rect = .init(list.x, y, list.width, 1);
            const label, const st = switch (row) {
                .group => |group| .{ group, self.heading_style.over(self.popup_style) },
                .option => |i| .{ self.options[i], if (i == self.highlight) self.popup_selected_style else self.popup_style },
            };
            if (row == .option and row.option == self.highlight) buf.fill(line, " ", st);
            _ = buf.setString(line.x, y, text.truncate(label, line.width), line.width, st);
        }
    }
};

const testing = std.testing;

fn sample() Select {
    return .{ .options = &.{ "red", "green", "blue" }, .focused = true };
}

test "enter opens the popup and commits a choice" {
    var select = sample();
    try testing.expect(select.value() == null);

    try testing.expect(select.handleKey(.{ .code = .enter }));
    try testing.expect(select.open);

    _ = select.handleKey(.{ .code = .down });
    _ = select.handleKey(.{ .code = .enter });
    try testing.expect(!select.open);
    try testing.expectEqualStrings("green", select.value().?);
}

test "escape cancels without changing the value" {
    var select = sample();
    select.selected = 0;

    _ = select.handleKey(.{ .code = .enter });
    _ = select.handleKey(.{ .code = .down });
    _ = select.handleKey(.{ .code = .escape });

    try testing.expect(!select.open);
    try testing.expectEqualStrings("red", select.value().?);
}

test "the highlight starts on the current value" {
    var select = sample();
    select.selected = 2;
    _ = select.handleKey(.{ .code = .enter });
    try testing.expectEqual(@as(usize, 2), select.highlight);
}

test "tab is never consumed but closes the popup" {
    var select = sample();
    _ = select.handleKey(.{ .code = .enter });
    try testing.expect(select.open);

    // Returning false lets the focus ring take the key.
    try testing.expect(!select.handleKey(.{ .code = .tab }));
    try testing.expect(!select.open);
}

test "an open popup swallows other keys" {
    var select = sample();
    _ = select.handleKey(.{ .code = .enter });
    try testing.expect(select.handleKey(.{ .code = .{ .char = 'x' } }));
}

test "a closed select ignores navigation but opens on down" {
    var select = sample();
    try testing.expect(!select.handleKey(.{ .code = .up }));
    try testing.expect(select.handleKey(.{ .code = .down }));
    try testing.expect(select.open);
}

test "the closed field shows the value and indicator" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 10, 1));
    defer buf.deinit();

    var select = Select{ .options = &.{"red"}, .selected = 0 };
    select.render(buf.area, &buf);

    try testing.expectEqualStrings("r", buf.getCell(0, 0).bytes());
    try testing.expectEqualStrings("▾", buf.getCell(9, 0).bytes());
}

test "the placeholder shows when nothing is selected" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 10, 1));
    defer buf.deinit();

    (Select{ .options = &.{"red"}, .placeholder = "pick" }).render(buf.area, &buf);
    try testing.expectEqualStrings("p", buf.getCell(0, 0).bytes());
    try testing.expect(buf.getCell(0, 0).style.mods.dim);
}

test "the popup drops below the field when there is room" {
    var select = sample();
    select.openPopup();

    const field = Rect.init(2, 1, 10, 1);
    const screen = Rect.init(0, 0, 20, 20);
    const popup = select.popupArea(field, screen);

    try testing.expectEqual(@as(u16, 2), popup.y); // just under the field
    try testing.expectEqual(@as(u16, 5), popup.height); // 3 options + borders
}

test "the popup flips above the field when it would overflow" {
    var select = sample();
    select.openPopup();

    // Field near the bottom: 5 rows do not fit below.
    const field = Rect.init(0, 16, 10, 1);
    const screen = Rect.init(0, 0, 20, 18);
    const popup = select.popupArea(field, screen);

    try testing.expectEqual(@as(u16, 11), popup.y);
    try testing.expect(popup.bottom() <= field.y);
}

test "the popup lists options and marks the highlight" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 12, 5));
    defer buf.deinit();

    var select = sample();
    select.openPopup();
    _ = select.handleKey(.{ .code = .down });
    select.renderPopup(buf.area, &buf);

    try testing.expectEqualStrings("r", buf.getCell(1, 1).bytes());
    try testing.expectEqualStrings("g", buf.getCell(1, 2).bytes());
    try testing.expect(buf.getCell(1, 2).style.mods.reverse);
    try testing.expect(!buf.getCell(1, 1).style.mods.reverse);
}

test "a long option list scrolls in the popup" {
    var select = Select{
        .options = &.{ "a", "b", "c", "d", "e", "f", "g", "h" },
        .focused = true,
        .max_popup_height = 3,
    };
    select.openPopup();
    _ = select.handleKey(.{ .code = .end });
    try testing.expectEqual(@as(usize, 7), select.highlight);
    try testing.expectEqual(@as(usize, 5), select.offset);
}

test "a closed select has no popup area" {
    const select = Select{ .options = &.{"a"} };
    try testing.expect(select.popupArea(.init(0, 0, 5, 1), .init(0, 0, 20, 20)).isEmpty());
}

const food = [_][]const u8{ "Ramen", "Pasta", "Pho", "Tea", "Wine" };
const food_groups = [_][]const u8{ "Mains", "Mains", "Mains", "Drinks", "Drinks" };

test "typing narrows the open list and enter picks a match" {
    var select: Select = .{ .options = &food, .groups = &food_groups, .searchable = true, .focused = true };
    const screen: Rect = .init(0, 0, 12, 12);
    _ = select.handleKey(.{ .code = .enter });
    for ("P") |c| try testing.expect(select.handleKey(.{ .code = .{ .char = c } }));
    try testing.expectEqual(1, select.highlight);

    var buf = try Buffer.init(testing.allocator, .init(0, 0, 12, 7));
    defer buf.deinit();
    select.renderPopup(select.popupArea(.init(0, 0, 12, 1), screen), &buf);
    const shown = try @import("../testing.zig").dump(testing.allocator, &buf);
    defer testing.allocator.free(shown);
    try testing.expect(std.mem.indexOf(u8, shown, "│/P        │") != null);
    try testing.expect(std.mem.indexOf(u8, shown, "│Mains     │\n│Pasta     │\n│Pho       │\n└") != null);

    _ = select.handleKey(.{ .code = .down });
    _ = select.handleKey(.{ .code = .enter });
    try testing.expectEqualStrings("Pho", select.value().?);

    _ = select.handleKey(.{ .code = .enter });
    for ("zz") |c| _ = select.handleKey(.{ .code = .{ .char = c } });
    _ = select.handleKey(.{ .code = .enter });
    try testing.expectEqualStrings("Pho", select.value().?);
    try testing.expect(!select.open);
}

test "the mouse opens, picks, and closes" {
    var select: Select = .{ .options = &food, .groups = &food_groups, .max_popup_height = 4 };
    const field: Rect = .init(0, 0, 12, 1);
    var press: MouseEvent = .{ .col = 3, .row = 0, .button = .left, .action = .press };
    try testing.expect(select.handleMouse(press, field, .{}));
    const popup = select.popupArea(field, .init(0, 0, 12, 12));
    try testing.expectEqual(6, popup.height);

    press.row = 2; // the first group
    try testing.expect(select.handleMouse(press, field, popup));
    try testing.expect(select.open);
    try testing.expect(select.handleMouse(.{ .col = 3, .row = 3, .button = .none, .action = .scroll_down }, field, popup));
    try testing.expectEqual(3, select.offset);
    press.row = 4; // under Pho and the second group
    _ = select.handleMouse(press, field, popup);
    try testing.expectEqualStrings("Tea", select.value().?);
    try testing.expect(!select.open);
    select.openPopup();
    press.row = 11;
    try testing.expect(select.handleMouse(press, field, popup));
    try testing.expect(!select.open);
    try testing.expect(!select.handleMouse(press, field, popup));
}
