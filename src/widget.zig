//! Built-in widgets. A widget is anything with
//! `render(self, area: Rect, buf: *Buffer) void` — these are just the
//! ones the library ships with.

const std = @import("std");
const buffer_mod = @import("buffer.zig");
const geometry = @import("geometry.zig");
const style_mod = @import("style.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

/// Line-drawing character sets for `Block` borders.
pub const BorderSet = struct {
    top_left: []const u8,
    top_right: []const u8,
    bottom_left: []const u8,
    bottom_right: []const u8,
    horizontal: []const u8,
    vertical: []const u8,

    pub const plain: BorderSet = .{
        .top_left = "┌",
        .top_right = "┐",
        .bottom_left = "└",
        .bottom_right = "┘",
        .horizontal = "─",
        .vertical = "│",
    };

    pub const rounded: BorderSet = .{
        .top_left = "╭",
        .top_right = "╮",
        .bottom_left = "╰",
        .bottom_right = "╯",
        .horizontal = "─",
        .vertical = "│",
    };

    pub const double: BorderSet = .{
        .top_left = "╔",
        .top_right = "╗",
        .bottom_left = "╚",
        .bottom_right = "╝",
        .horizontal = "═",
        .vertical = "║",
    };

    pub const thick: BorderSet = .{
        .top_left = "┏",
        .top_right = "┓",
        .bottom_left = "┗",
        .bottom_right = "┛",
        .horizontal = "━",
        .vertical = "┃",
    };
};

/// A bordered box with an optional title. Usually wraps other widgets:
/// render the block, then render content into `block.innerArea(area)`.
pub const Block = struct {
    title: []const u8 = "",
    borders: BorderSet = .plain,
    style: Style = .{},
    title_style: Style = .{},

    pub fn render(self: Block, area: Rect, buf: *Buffer) void {
        if (area.width < 2 or area.height < 2) return;

        const left = area.x;
        const top = area.y;
        const r = area.right() - 1;
        const b = area.bottom() - 1;

        buf.setCell(left, top, self.borders.top_left, self.style);
        buf.setCell(r, top, self.borders.top_right, self.style);
        buf.setCell(left, b, self.borders.bottom_left, self.style);
        buf.setCell(r, b, self.borders.bottom_right, self.style);

        var x = left + 1;
        while (x < r) : (x += 1) {
            buf.setCell(x, top, self.borders.horizontal, self.style);
            buf.setCell(x, b, self.borders.horizontal, self.style);
        }
        var y = top + 1;
        while (y < b) : (y += 1) {
            buf.setCell(left, y, self.borders.vertical, self.style);
            buf.setCell(r, y, self.borders.vertical, self.style);
        }

        if (self.title.len > 0 and area.width > 4) {
            _ = buf.setString(left + 2, top, self.title, area.width - 4, self.title_style);
        }
    }

    /// The area inside the borders, where content should be rendered.
    pub fn innerArea(self: Block, area: Rect) Rect {
        _ = self;
        return area.inner(.uniform(1));
    }
};

pub const Alignment = enum { left, center, right };

/// Multi-line styled text. Lines are split on `\n`; each line is clipped
/// to the area (no wrapping yet).
pub const Paragraph = struct {
    text: []const u8,
    style: Style = .{},
    alignment: Alignment = .left,

    pub fn render(self: Paragraph, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        var lines = std.mem.splitScalar(u8, self.text, '\n');
        var y = area.y;
        while (lines.next()) |line| {
            if (y >= area.bottom()) break;
            const width = displayWidth(line);
            const x = switch (self.alignment) {
                .left => area.x,
                .center => area.x + (area.width -| width) / 2,
                .right => area.x + (area.width -| width),
            };
            _ = buf.setString(x, y, line, area.width, self.style);
            y += 1;
        }
    }
};

/// A vertical list with an optional highlighted selection.
pub const List = struct {
    items: []const []const u8,
    /// Index of the selected item, or null for no selection.
    selected: ?usize = null,
    style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    /// Prefix rendered in front of the selected item.
    highlight_symbol: []const u8 = "> ",
    /// First visible item (for scrolling).
    offset: usize = 0,

    pub fn render(self: List, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const symbol_width: u16 = @intCast(displayWidth(self.highlight_symbol));

        var y = area.y;
        var i = self.offset;
        while (i < self.items.len and y < area.bottom()) : ({
            i += 1;
            y += 1;
        }) {
            const is_selected = self.selected == i;
            const st = if (is_selected) self.selected_style else self.style;
            var x = area.x;
            if (is_selected) {
                x = buf.setString(x, y, self.highlight_symbol, symbol_width, st);
            } else {
                x += symbol_width;
            }
            _ = buf.setString(x, y, self.items[i], area.width -| symbol_width, st);
        }
    }

    /// Adjusts `offset` so `selected` is visible within `height` rows.
    /// Call before rendering when the selection moved.
    pub fn scrollToSelected(self: *List, height: u16) void {
        const sel = self.selected orelse return;
        if (sel < self.offset) {
            self.offset = sel;
        } else if (sel >= self.offset + height) {
            self.offset = sel - height + 1;
        }
    }
};

/// A horizontal progress bar.
pub const Gauge = struct {
    /// Progress ratio in [0, 1].
    ratio: f32,
    style: Style = .{},
    filled_style: Style = Style.default.withReverse(),
    label: []const u8 = "",

    pub fn render(self: Gauge, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const clamped = std.math.clamp(self.ratio, 0.0, 1.0);
        const filled: u16 = @intFromFloat(@as(f32, @floatFromInt(area.width)) * clamped);
        const y = area.y + area.height / 2;

        var x = area.x;
        while (x < area.right()) : (x += 1) {
            const st = if (x - area.x < filled) self.filled_style else self.style;
            buf.setCell(x, y, " ", st);
        }
        if (self.label.len > 0) {
            const lx = area.x + (area.width -| @as(u16, @intCast(displayWidth(self.label)))) / 2;
            var i: usize = 0;
            var cx = lx;
            var iter = std.unicode.Utf8View.initUnchecked(self.label).iterator();
            while (iter.nextCodepointSlice()) |cp| : (i += 1) {
                if (cx >= area.right()) break;
                const st = if (cx - area.x < filled) self.filled_style else self.style;
                buf.setCell(cx, y, cp, st);
                cx += 1;
            }
        }
    }
};

/// Number of terminal columns the string occupies, assuming every
/// codepoint is one column wide (wide-glyph support is future work).
fn displayWidth(text: []const u8) u16 {
    return @intCast(std.unicode.utf8CountCodepoints(text) catch text.len);
}

test "block renders borders and title" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 10, 4));
    defer buf.deinit();

    const block = Block{ .title = "Hi", .borders = .rounded };
    block.render(buf.area, &buf);

    try std.testing.expectEqualStrings("╭", buf.getCell(0, 0).bytes());
    try std.testing.expectEqualStrings("╯", buf.getCell(9, 3).bytes());
    try std.testing.expectEqualStrings("H", buf.getCell(2, 0).bytes());
    try std.testing.expectEqual(Rect.init(1, 1, 8, 2), block.innerArea(buf.area));
}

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

test "gauge fills proportionally" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 10, 1));
    defer buf.deinit();

    const gauge = Gauge{ .ratio = 0.5 };
    gauge.render(buf.area, &buf);

    try std.testing.expect(buf.getCell(4, 0).style.mods.reverse);
    try std.testing.expect(!buf.getCell(5, 0).style.mods.reverse);
}
