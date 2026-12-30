//! `OutlineView`: document heading tree with depth bars, section line sizes,
//! and an active-section indicator.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const OutlineHeading = struct {
    title: []const u8,
    /// Heading level (`1` for `#`, `2` for `##`, etc.).
    level: u8 = 1,
    line: u32 = 1,
    lines_count: u32 = 0,
    active: bool = false,
};

pub const OutlineView = struct {
    headings: []const OutlineHeading = &.{},
    show_lines: bool = true,
    show_sizes: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No headings",
    focused: bool = true,
    style: Style = .{},
    top_heading_style: Style = Style.default.withBold(),
    active_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    guide_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Heading index jumped to with Enter or double-click, once.
    pub fn takePicked(self: *OutlineView) ?usize {
        return rows.take(&self.picked);
    }

    pub fn handleKey(self: *OutlineView, key: Key, area: Rect) bool {
        return rows.pickKey(self, key, "picked", self.headings.len, area.height);
    }

    pub fn handleMouse(self: *OutlineView, event: MouseEvent, area: Rect) bool {
        return rows.pickMouse(self, event, "picked", area, self.headings.len);
    }

    pub fn render(self: OutlineView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.headings.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }

        var it = rows.visible(self, self.headings.len, area);
        while (it.next()) |row| {
            const h = self.headings[row.index];
            const current = row.index == @min(self.selected, self.headings.len - 1);
            const base = rows.start(self, row.rect, current, buf);
            const meta = self.meta_style.over(base);
            const guide = self.guide_style.over(base);

            const marker: []const u8 = if (h.active) "▸ " else "  ";
            const marker_st = if (h.active) self.active_accent_style.over(base) else meta;
            var rest = rows.left(row.rect, marker, marker_st, buf);

            const depth: usize = @min(@as(usize, @max(h.level, 1) - 1), 5);
            var d: usize = 0;
            while (d < depth and rest.width > 6) : (d += 1) {
                rest = rows.left(rest, "│ ", guide, buf);
            }

            if (self.show_lines) {
                rest = rows.rightFmt(rest, 8, "L{d}", .{h.line}, meta, buf);
            }
            if (self.show_sizes and h.lines_count > 0) {
                rest = rows.rightFmt(rest, 10, "{d}L", .{h.lines_count}, meta, buf);
            }

            const title_st = if (h.active)
                self.active_accent_style.over(base)
            else if (h.level <= 1)
                self.top_heading_style.over(base)
            else
                base;
            rows.cut(rest, h.title, title_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "outline view renders nested headings, active marker and line numbers" {
    var outline: OutlineView = .{
        .headings = &.{
            .{ .title = "House Manual", .level = 1, .line = 1, .lines_count = 12 },
            .{ .title = "Prep Station", .level = 2, .line = 13, .lines_count = 28, .active = true },
            .{ .title = "Knife Care", .level = 3, .line = 41, .lines_count = 15 },
        },
    };
    try expectRender(
        testing.allocator,
        30,
        3,
        outline,
        \\  House Manual          12L L1
        \\▸ │ Prep Station       28L L13
        \\  │ │ Knife Care       15L L41
        ,
    );
    const area: Rect = .init(0, 0, 30, 3);
    try testing.expect(outline.handleKey(.{ .code = .down }, area));
    try testing.expect(outline.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(usize, 1), outline.takePicked().?);
    try expectRender(testing.allocator, 0, 0, outline, "");
    try expectRender(testing.allocator, 1, 1, OutlineView{}, "N");
}
