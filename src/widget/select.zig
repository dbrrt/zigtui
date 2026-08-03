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
const Key = event_mod.Key;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Select = struct {
    options: []const []const u8,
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
        self.highlight = self.selected orelse 0;
        self.scrollToHighlight();
    }

    pub fn closePopup(self: *Select) void {
        self.open = false;
    }

    fn commit(self: *Select) void {
        if (self.highlight < self.options.len) self.selected = self.highlight;
        self.open = false;
    }

    fn scrollToHighlight(self: *Select) void {
        const height = self.popupRows();
        if (height == 0) return;
        if (self.highlight < self.offset) {
            self.offset = self.highlight;
        } else if (self.highlight >= self.offset + height) {
            self.offset = self.highlight - height + 1;
        }
    }

    fn popupRows(self: Select) u16 {
        return @min(@as(u16, @intCast(@min(self.options.len, 255))), self.max_popup_height);
    }

    /// Handles a key. Returns whether it was consumed.
    ///
    /// Closed: Enter, Space or Down opens the list. Open: Up/Down move,
    /// Enter commits, Escape cancels. Tab is never consumed, so it can
    /// always move focus — it closes the popup on the way out.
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

        if (key.is(.up)) {
            self.highlight -|= 1;
            self.scrollToHighlight();
            return true;
        }
        if (key.is(.down)) {
            if (self.options.len > 0)
                self.highlight = @min(self.highlight + 1, self.options.len - 1);
            self.scrollToHighlight();
            return true;
        }
        if (key.is(.home)) {
            self.highlight = 0;
            self.scrollToHighlight();
            return true;
        }
        if (key.is(.end)) {
            if (self.options.len > 0) self.highlight = self.options.len - 1;
            self.scrollToHighlight();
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
        const height = rows + 2; // borders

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

        var y = inner.y;
        var i = self.offset;
        while (i < self.options.len and y < inner.bottom()) : ({
            i += 1;
            y += 1;
        }) {
            const on_cursor = i == self.highlight;
            const st = if (on_cursor) self.popup_selected_style else self.popup_style;
            if (on_cursor) buf.fill(.init(inner.x, y, inner.width, 1), " ", st);
            _ = buf.setString(
                inner.x,
                y,
                text.truncate(self.options[i], inner.width),
                inner.width,
                st,
            );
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
