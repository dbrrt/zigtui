//! `KeyMenu`: key bindings laid out in aligned columns, as in the k9s
//! header. Fills top to bottom, then left to right. For a single footer
//! line use `KeyHints`.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const key_hints = @import("key_hints.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Hint = key_hints.Hint;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const KeyMenu = struct {
    hints: []const Hint,
    key_style: Style = Style.default.withBold(),
    description_style: Style = Style.default.withDim(),
    open: []const u8 = "<",
    close: []const u8 = ">",
    /// Blank columns between menu columns.
    column_gap: u16 = 3,

    /// Columns needed to show every hint in `height` rows.
    pub fn width(self: KeyMenu, height: u16) u16 {
        if (height == 0) return 0;
        var total: u16 = 0;
        var start: usize = 0;
        while (start < self.hints.len) : (start += height) {
            if (start > 0) total +|= self.column_gap;
            total +|= self.measure(self.column(start, height)).total();
        }
        return total;
    }

    /// A column that does not fit is dropped rather than cut mid-word.
    pub fn render(self: KeyMenu, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        var x = area.x;
        var start: usize = 0;
        while (start < self.hints.len) : (start += area.height) {
            const hints = self.column(start, area.height);
            const size = self.measure(hints);
            if (size.total() > area.right() -| x) return;
            for (hints, 0..) |hint, row| {
                const y = area.y + @as(u16, @intCast(row));
                var cx = buf.setString(x, y, self.open, size.key, self.key_style);
                cx = buf.setString(cx, y, hint.key, size.key, self.key_style);
                _ = buf.setString(cx, y, self.close, size.key, self.key_style);
                _ = buf.setString(x + size.key + 1, y, hint.description, size.description, self.description_style);
            }
            x +|= size.total() +| self.column_gap;
        }
    }

    fn column(self: KeyMenu, start: usize, height: u16) []const Hint {
        return self.hints[start..@min(start + height, self.hints.len)];
    }

    const Measure = struct {
        key: u16 = 0,
        description: u16 = 0,

        fn total(self: Measure) u16 {
            return self.key +| 1 +| self.description;
        }
    };

    fn measure(self: KeyMenu, hints: []const Hint) Measure {
        const brackets = text.width(self.open) + text.width(self.close);
        var m: Measure = .{};
        for (hints) |hint| {
            m.key = @max(m.key, text.width(hint.key) +| brackets);
            m.description = @max(m.description, text.width(hint.description));
        }
        return m;
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

const sample: KeyMenu = .{ .hints = &.{
    .{ .key = "n", .description = "New" },
    .{ .key = "enter", .description = "View" },
    .{ .key = "s", .description = "Send" },
} };

test "key menu fills columns top to bottom and aligns descriptions" {
    try expectRender(testing.allocator, 30, 2, sample,
        \\<n>     New    <s> Send
        \\<enter> View
    );
    try testing.expectEqual(23, sample.width(2));
}

test "key menu drops a column that does not fit" {
    try expectRender(testing.allocator, 22, 2, sample,
        \\<n>     New
        \\<enter> View
    );
    try testing.expectEqual(0, sample.width(0));
}
