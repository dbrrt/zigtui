//! `KeyValues`: labels and their values, one pair per row, with the values
//! aligned.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const geometry = @import("../geometry.zig");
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

    /// Columns needed to show every pair in full.
    pub fn width(self: KeyValues) u16 {
        var values: u16 = 0;
        for (self.entries) |entry| values = @max(values, text.width(entry.value));
        return self.valueOffset() +| values;
    }

    pub fn render(self: KeyValues, area: Rect, buf: *Buffer) void {
        const offset = self.valueOffset();
        for (self.entries, 0..) |entry, i| {
            if (i >= area.height) return;
            const y = area.y + @as(u16, @intCast(i));
            const x = buf.setString(area.x, y, entry.label, area.width, self.label_style);
            _ = buf.setString(x, y, self.separator, area.right() -| x, self.label_style);
            if (offset >= area.width) continue;
            _ = buf.setString(area.x + offset, y, entry.value, area.width - offset, self.value_style);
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
