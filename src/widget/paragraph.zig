//! `Paragraph`: styled multi-line text, with optional word wrapping,
//! alignment and vertical scrolling.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Alignment = enum { left, center, right };

pub const Paragraph = struct {
    content: []const u8,
    style: Style = .{},
    alignment: Alignment = .left,
    /// Word-wrap long lines instead of clipping them.
    wrap: bool = false,
    /// First visible line, for scrolling.
    scroll: u16 = 0,

    pub fn render(self: Paragraph, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        var y = area.y;
        var skipped: u16 = 0;

        if (self.wrap) {
            var it = text.wrap(self.content, area.width);
            while (it.next()) |line| {
                if (skipped < self.scroll) {
                    skipped += 1;
                    continue;
                }
                if (y >= area.bottom()) return;
                self.renderLine(line, area, y, buf);
                y += 1;
            }
        } else {
            var it = std.mem.splitScalar(u8, self.content, '\n');
            while (it.next()) |line| {
                if (skipped < self.scroll) {
                    skipped += 1;
                    continue;
                }
                if (y >= area.bottom()) return;
                self.renderLine(text.truncate(line, area.width), area, y, buf);
                y += 1;
            }
        }
    }

    fn renderLine(self: Paragraph, line: []const u8, area: Rect, y: u16, buf: *Buffer) void {
        const w = text.width(line);
        const x = switch (self.alignment) {
            .left => area.x,
            .center => area.x + (area.width -| w) / 2,
            .right => area.x + (area.width -| w),
        };
        _ = buf.setString(x, y, line, area.width, self.style);
    }

    /// How many lines this paragraph needs at the given width. Useful
    /// for sizing a scrollbar or deciding a layout constraint.
    pub fn lineCount(self: Paragraph, width: u16) u16 {
        var n: u16 = 0;
        if (self.wrap) {
            var it = text.wrap(self.content, width);
            while (it.next()) |_| n +|= 1;
        } else {
            var it = std.mem.splitScalar(u8, self.content, '\n');
            while (it.next()) |_| n +|= 1;
        }
        return n;
    }
};

test "paragraph splits on newlines" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 10, 3));
    defer buf.deinit();

    const p = Paragraph{ .content = "one\ntwo" };
    p.render(buf.area, &buf);
    try std.testing.expectEqualStrings("o", buf.getCell(0, 0).bytes());
    try std.testing.expectEqualStrings("t", buf.getCell(0, 1).bytes());
}

test "paragraph wraps at the area width" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 10, 3));
    defer buf.deinit();

    const p = Paragraph{ .content = "the quick brown fox", .wrap = true };
    p.render(buf.area, &buf);

    // "the quick" then "brown fox".
    try std.testing.expectEqualStrings("t", buf.getCell(0, 0).bytes());
    try std.testing.expectEqualStrings("b", buf.getCell(0, 1).bytes());
    try std.testing.expectEqual(@as(u16, 2), p.lineCount(10));
}

test "paragraph scroll skips leading lines" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 10, 2));
    defer buf.deinit();

    const p = Paragraph{ .content = "a\nb\nc", .scroll = 1 };
    p.render(buf.area, &buf);
    try std.testing.expectEqualStrings("b", buf.getCell(0, 0).bytes());
    try std.testing.expectEqualStrings("c", buf.getCell(0, 1).bytes());
}

test "right alignment accounts for wide characters" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 6, 1));
    defer buf.deinit();

    // "世界" is 4 columns wide, so it starts at column 2 of 6.
    const p = Paragraph{ .content = "世界", .alignment = .right };
    p.render(buf.area, &buf);
    try std.testing.expectEqualStrings("世", buf.getCell(2, 0).bytes());
}
