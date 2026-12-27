//! `KeyValues`: labels and their values, one pair per row, with the values
//! aligned.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
const Paragraph = @import("paragraph.zig").Paragraph;
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const KeyValue = struct {
    label: []const u8,
    value: []const u8,
};

pub const KeyValues = struct {
    entries: []const KeyValue,
    label_style: Style = Style.default.withBold(),
    value_style: Style = .{},
    /// Written straight after each label.
    separator: []const u8 = ":",
    /// Continue long values on further rows instead of cutting them.
    wrap: bool = false,

    /// Columns needed to show every pair in full.
    pub fn width(self: KeyValues) u16 {
        var values: u16 = 0;
        for (self.entries) |entry| values = @max(values, text.width(entry.value));
        return self.valueOffset() +| values;
    }

    /// Rows needed at this width.
    pub fn height(self: KeyValues, max_width: u16) u16 {
        const room = max_width -| self.valueOffset();
        if (!self.wrap or room == 0) return std.math.lossyCast(u16, self.entries.len);
        var rows: u16 = 0;
        for (self.entries) |entry| rows +|= @max(1, valueOf(entry).lineCount(room));
        return rows;
    }

    fn valueOf(entry: KeyValue) Paragraph {
        return .{ .content = entry.value, .wrap = true };
    }

    pub fn render(self: KeyValues, area: Rect, buf: *Buffer) void {
        const offset = self.valueOffset();
        var y = area.y;
        for (self.entries) |entry| {
            if (y >= area.bottom()) return;
            const x = buf.setString(area.x, y, entry.label, area.width, self.label_style);
            _ = buf.setString(x, y, self.separator, area.right() -| x, self.label_style);
            var rows: u16 = 1;
            if (offset < area.width) {
                const room = area.width - offset;
                if (self.wrap) {
                    var value = valueOf(entry);
                    value.style = self.value_style;
                    value.render(.init(area.x + offset, y, room, area.bottom() - y), buf);
                    rows = @max(1, value.lineCount(room));
                } else _ = buf.setString(area.x + offset, y, entry.value, room, self.value_style);
            }
            y +|= rows;
        }
    }

    fn valueOffset(self: KeyValues) u16 {
        var labels: u16 = 0;
        for (self.entries) |entry| labels = @max(labels, text.width(entry.label));
        return labels +| text.width(self.separator) +| 1;
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

const sample: KeyValues = .{ .entries = &.{
    .{ .label = "Context", .value = "staging" },
    .{ .label = "User", .value = "admin" },
} };

test "key values align and clip" {
    try expectRender(testing.allocator, 20, 2, sample,
        \\Context: staging
        \\User:    admin
    );
    try testing.expectEqual(16, sample.width());
    try expectRender(testing.allocator, 12, 1, sample, "Context: sta");
    try expectRender(testing.allocator, 4, 1, sample, "Cont");
}

test "long values wrap under themselves" {
    const pairs: KeyValues = .{ .entries = &.{ .{ .label = "note", .value = "no egg please" }, .{ .label = "for", .value = "two" } }, .wrap = true };
    try @import("../testing.zig").expectRender(std.testing.allocator, 13, 4, pairs, "note: no egg\n      please\nfor:  two");
    try std.testing.expectEqual(3, pairs.height(13));
}
