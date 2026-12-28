//! `KeyHints`: the key/description footer most TUIs carry.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const rich = @import("../rich.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Hint = struct {
    key: []const u8,
    description: []const u8,
};

pub const KeyHints = struct {
    hints: []const Hint,
    style: Style = .{},
    key_style: Style = Style.default.withBold(),
    description_style: Style = Style.default.withDim(),
    separator: []const u8 = " · ",
    /// Between a key and its description.
    key_separator: []const u8 = " ",
    alignment: rich.Alignment = .left,

    /// Total columns needed to render every hint.
    pub fn width(self: KeyHints) u16 {
        var w: u16 = 0;
        for (self.hints, 0..) |hint, i| {
            if (i > 0) w += text.width(self.separator);
            w += text.width(hint.key) + text.width(self.key_separator) + text.width(hint.description);
        }
        return w;
    }

    pub fn render(self: KeyHints, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.hints.len == 0) return;

        const total = self.width();
        var x = switch (self.alignment) {
            .left => area.x,
            .center => area.x + (area.width -| total) / 2,
            .right => area.x + (area.width -| total),
        };

        for (self.hints, 0..) |hint, i| {
            if (x >= area.right()) break;

            // Drop a hint entirely rather than cutting it mid-word — and
            // count the separator, so a dropped hint leaves no dangling
            // separator behind it.
            const sep_width = if (i > 0) text.width(self.separator) else 0;
            const needed = sep_width + text.width(hint.key) + text.width(self.key_separator) +
                text.width(hint.description);
            if (x + needed > area.right()) break;

            if (i > 0) x = buf.setString(x, area.y, self.separator, area.right() -| x, self.style);
            x = buf.setString(x, area.y, hint.key, area.right() -| x, self.key_style);
            x = buf.setString(x, area.y, self.key_separator, area.right() -| x, self.style);
            x = buf.setString(x, area.y, hint.description, area.right() -| x, self.description_style);
        }
    }
};

const testing = std.testing;

fn rowString(buf: *const Buffer, y: u16, out: []u8) []const u8 {
    var len: usize = 0;
    var x: u16 = 0;
    while (x < buf.area.width) : (x += 1) {
        const bytes = buf.getCell(x, y).bytes();
        @memcpy(out[len..][0..bytes.len], bytes);
        len += bytes.len;
    }
    return std.mem.trimEnd(u8, out[0..len], " ");
}

test "hints render as key and description pairs" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 30, 1));
    defer buf.deinit();

    (KeyHints{ .hints = &.{
        .{ .key = "q", .description = "quit" },
        .{ .key = "?", .description = "help" },
    } }).render(buf.area, &buf);

    var out: [128]u8 = undefined;
    try testing.expectEqualStrings("q quit · ? help", rowString(&buf, 0, &out));
}

test "keys and descriptions are styled differently" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 20, 1));
    defer buf.deinit();

    (KeyHints{ .hints = &.{.{ .key = "q", .description = "quit" }} }).render(buf.area, &buf);

    try testing.expect(buf.getCell(0, 0).style.mods.bold);
    try testing.expect(buf.getCell(2, 0).style.mods.dim);
}

test "hints that do not fit are dropped whole" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 10, 1));
    defer buf.deinit();

    (KeyHints{ .hints = &.{
        .{ .key = "a", .description = "first" },
        .{ .key = "b", .description = "second" },
    } }).render(buf.area, &buf);

    var out: [128]u8 = undefined;
    // Only the first pair fits; the second is not half-rendered.
    try testing.expectEqualStrings("a first", rowString(&buf, 0, &out));
}

test "centering accounts for the total width" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 12, 1));
    defer buf.deinit();

    const hints = KeyHints{
        .hints = &.{.{ .key = "q", .description = "quit" }},
        .alignment = .center,
    };
    try testing.expectEqual(@as(u16, 6), hints.width());
    hints.render(buf.area, &buf);
    try testing.expectEqualStrings("q", buf.getCell(3, 0).bytes());
}
