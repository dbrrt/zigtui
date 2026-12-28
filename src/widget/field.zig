//! `Field`: the label, help text and validation error around an input.
//!
//! The field never touches the input itself — it draws the chrome and
//! hands back the rectangle the input should render into:
//!
//! ```zig
//! const field = zui.Field{ .label = "Email", .error_message = self.email_error };
//! field.render(area, buf);
//! self.email.render(field.inputArea(area), buf);
//! ```

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Field = struct {
    label: []const u8 = "",
    /// Hint shown under the input while there is no error.
    help: []const u8 = "",
    /// When set, the field reads as invalid and this replaces the help.
    error_message: ?[]const u8 = null,
    /// Shown instead of the help while there is no error. The field still
    /// counts as valid.
    warning_message: ?[]const u8 = null,
    warning_style: Style = Style.default.withFg(.yellow),
    /// Characters typed so far, shown at the right under the input.
    count: ?usize = null,
    /// The most there may be. Going over it turns the count red.
    max_count: ?usize = null,
    /// Marks the label with `required_symbol`.
    required: bool = false,
    label_style: Style = .{},
    help_style: Style = Style.default.withDim(),
    error_style: Style = Style.default.withFg(.red),
    required_style: Style = Style.default.withFg(.red),
    required_symbol: []const u8 = " *",
    /// Put the label in a fixed-width gutter to the left of the input
    /// instead of on its own line above it.
    label_width: ?u16 = null,
    /// Rows the input itself occupies.
    input_height: u16 = 1,

    pub fn isValid(self: Field) bool {
        return self.error_message == null;
    }

    /// The message shown beneath the input, if any.
    fn footer(self: Field) ?struct { message: []const u8, style: Style } {
        if (self.error_message) |message| return .{ .message = message, .style = self.error_style };
        if (self.warning_message) |message| return .{ .message = message, .style = self.warning_style };
        if (self.help.len > 0) return .{ .message = self.help, .style = self.help_style };
        return null;
    }

    /// Total rows this field needs, including its input.
    pub fn height(self: Field) u16 {
        var h = self.input_height;
        if (self.label_width == null and self.label.len > 0) h +|= 1;
        if (self.footer() != null or self.count != null) h +|= 1;
        return h;
    }

    /// Where the input should render.
    pub fn inputArea(self: Field, area: Rect) Rect {
        if (self.label_width) |lw| {
            // Label to the left, input fills the rest of the same rows.
            const gutter = @min(lw +| 1, area.width);
            return .init(
                area.x + gutter,
                area.y,
                area.width - gutter,
                @min(self.input_height, area.height),
            );
        }
        const top = if (self.label.len > 0) @as(u16, 1) else 0;
        if (area.height <= top) return .{};
        return .init(area.x, area.y + top, area.width, @min(self.input_height, area.height - top));
    }

    pub fn render(self: Field, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;

        if (self.label_width) |lw| {
            self.renderLabel(.init(area.x, area.y, @min(lw, area.width), 1), buf);
        } else if (self.label.len > 0) {
            self.renderLabel(.init(area.x, area.y, area.width, 1), buf);
        }

        // The footer sits directly under the input and aligns with it,
        // so a gutter label doesn't leave the message hanging off to
        // the left of the control it describes.
        const input = self.inputArea(area);
        const footer_y = if (input.isEmpty()) area.y else input.bottom();
        if (footer_y >= area.bottom()) return;
        const x = if (input.isEmpty()) area.x else input.x;
        var room = area.right() -| x;
        if (self.count) |count| {
            var scratch: [48]u8 = undefined;
            const shown = if (self.max_count) |max|
                std.fmt.bufPrint(&scratch, "{d}/{d}", .{ count, max }) catch unreachable
            else
                std.fmt.bufPrint(&scratch, "{d}", .{count}) catch unreachable;
            const over = count > self.max_count orelse count;
            if (shown.len <= room) {
                room -= @intCast(shown.len);
                _ = buf.setString(x + room, footer_y, shown, area.right(), if (over) self.error_style else self.help_style);
                room -|= 1;
            }
        }
        if (self.footer()) |f| {
            _ = buf.setString(x, footer_y, text.truncate(f.message, room), room, f.style);
        }
    }

    fn renderLabel(self: Field, area: Rect, buf: *Buffer) void {
        if (self.label.len == 0 or area.isEmpty()) return;
        // An invalid field colors its label too, so the error is obvious
        // even when the message is scrolled off.
        const st = if (self.error_message != null) self.error_style else self.label_style;
        const x = buf.setString(
            area.x,
            area.y,
            text.truncate(self.label, area.width),
            area.width,
            st,
        );
        if (self.required)
            _ = buf.setString(x, area.y, self.required_symbol, area.right() -| x, self.required_style);
    }
};

const testing = std.testing;

test "a labeled field puts the input on the next row" {
    const field = Field{ .label = "Name" };
    const area = Rect.init(0, 0, 20, 3);

    try testing.expectEqual(Rect.init(0, 1, 20, 1), field.inputArea(area));
    try testing.expectEqual(@as(u16, 2), field.height());
}

test "a gutter label puts the input beside it" {
    const field = Field{ .label = "Name", .label_width = 8 };
    const area = Rect.init(0, 0, 20, 2);

    try testing.expectEqual(Rect.init(9, 0, 11, 1), field.inputArea(area));
    // No row is spent on the label.
    try testing.expectEqual(@as(u16, 1), field.height());
}

test "help text is rendered under the input" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 20, 3));
    defer buf.deinit();

    const field = Field{ .label = "Age", .help = "years" };
    field.render(buf.area, &buf);

    try testing.expectEqualStrings("A", buf.getCell(0, 0).bytes());
    try testing.expectEqualStrings("y", buf.getCell(0, 2).bytes());
    try testing.expect(buf.getCell(0, 2).style.mods.dim);
    try testing.expectEqual(@as(u16, 3), field.height());
}

test "an error replaces the help text and colors the label" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 20, 3));
    defer buf.deinit();

    const field = Field{ .label = "Age", .help = "years", .error_message = "too young" };
    try testing.expect(!field.isValid());
    field.render(buf.area, &buf);

    try testing.expectEqualStrings("t", buf.getCell(0, 2).bytes());
    try testing.expect(buf.getCell(0, 2).style.fg.eql(.red));
    try testing.expect(buf.getCell(0, 0).style.fg.eql(.red));
}

test "required fields are marked" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 20, 2));
    defer buf.deinit();

    (Field{ .label = "Email", .required = true }).render(buf.area, &buf);
    try testing.expectEqualStrings("*", buf.getCell(6, 0).bytes());
    try testing.expect(buf.getCell(6, 0).style.fg.eql(.red));
}

test "a multi-row input reserves its height" {
    const field = Field{ .label = "Notes", .input_height = 4, .help = "optional" };
    try testing.expectEqual(@as(u16, 6), field.height());
    try testing.expectEqual(Rect.init(0, 1, 20, 4), field.inputArea(.init(0, 0, 20, 6)));
}

test "a field squeezed into one row still yields a usable input area" {
    const field = Field{ .label = "x" };
    const input = field.inputArea(.init(0, 0, 10, 1));
    try testing.expect(input.isEmpty());
}

test "a gutter field aligns its error under the input" {
    var buf = try Buffer.init(testing.allocator, Rect.init(0, 0, 24, 2));
    defer buf.deinit();

    const field = Field{
        .label = "Name",
        .label_width = 8,
        .error_message = "Required",
    };
    field.render(buf.area, &buf);

    // Label in the gutter, message starting under the input at x=9.
    try testing.expectEqualStrings("N", buf.getCell(0, 0).bytes());
    try testing.expectEqualStrings(" ", buf.getCell(0, 1).bytes());
    try testing.expectEqualStrings("R", buf.getCell(9, 1).bytes());
}

test "a count and a warning share the row under the input" {
    const expectRender = @import("../testing.zig").expectRender;
    var field: Field = .{ .label = "Note", .help = "short", .warning_message = "Almost full", .count = 38, .max_count = 40 };
    try expectRender(testing.allocator, 20, 3, field, "Note\n\nAlmost full    38/40");
    try testing.expect(field.isValid());
    try testing.expectEqual(3, field.height());
    field.error_message = "Far too long for this";
    field.count = 41;
    try expectRender(testing.allocator, 20, 3, field, "Note\n\nFar too long f 41/40");
}
