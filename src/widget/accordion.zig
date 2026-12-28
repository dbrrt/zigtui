//! `Accordion`: headings one below the other, with the body of the open ones
//! between them.
//!
//! Render each body into `bodyArea`, which is empty for closed sections.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Content = rich.Content;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const AccordionSection = struct {
    title: Content,
    /// Height of the body. `.fill` shares what the headings leave.
    height: geometry.Constraint = .fill,
};

pub const Accordion = struct {
    sections: []const AccordionSection,
    /// Which sections are open, one flag per section, owned by the caller.
    open: []bool,
    /// Section the keys act on.
    cursor: usize = 0,
    /// Allow more than one to be open.
    multiple: bool = false,
    focused: bool = false,
    style: Style = Style.default.withBold(),
    focused_style: Style = Style.default.withReverse(),
    expanded_symbol: []const u8 = "▾ ",
    collapsed_symbol: []const u8 = "▸ ",
    /// Columns the bodies are moved to the right.
    indent: u16 = 2,

    /// Sections past this many are not drawn.
    pub const max_sections = 64;

    pub fn isOpen(self: Accordion, i: usize) bool {
        return i < self.open.len and self.open[i];
    }

    pub fn toggle(self: *Accordion, i: usize) void {
        if (i >= self.open.len) return;
        const opened = !self.open[i];
        if (!self.multiple) @memset(self.open, false);
        self.open[i] = opened;
    }

    /// Rows of each body.
    fn heights(self: Accordion, area: Rect, out: *[max_sections]u16) []u16 {
        const n = @min(self.sections.len, max_sections);
        var constraints: [max_sections]geometry.Constraint = undefined;
        for (self.sections[0..n], constraints[0..n], 0..) |section, *c, i|
            c.* = if (self.isOpen(i)) section.height else .{ .length = 0 };
        geometry.solve(out[0..n], area.height -| @as(u16, @intCast(n)), constraints[0..n], false);
        return out[0..n];
    }

    /// The row of a heading, which may be below the area.
    fn headingRow(self: Accordion, i: usize, area: Rect) u32 {
        var storage: [max_sections]u16 = undefined;
        var y: u32 = area.y;
        for (self.heights(area, &storage)[0..i]) |h| y += @as(u32, h) + 1;
        return y;
    }

    pub fn bodyArea(self: Accordion, i: usize, area: Rect) Rect {
        if (!self.isOpen(i) or i >= @min(self.sections.len, max_sections)) return .{};
        var storage: [max_sections]u16 = undefined;
        const h = self.heights(area, &storage)[i];
        const y = self.headingRow(i, area) + 1;
        if (h == 0 or y >= area.bottom()) return .{};
        const indent = @min(self.indent, area.width);
        const top: u16 = @intCast(y);
        return .init(area.x + indent, top, area.width - indent, @min(h, area.bottom() - top));
    }

    /// Up and Down go through the headings. Enter and Space toggle, Right
    /// opens and Left closes. Returns whether the key was consumed.
    pub fn handleKey(self: *Accordion, key: Key) bool {
        if (!self.focused or self.sections.len == 0) return false;
        switch (key.code) {
            .up => self.cursor -|= 1,
            .down => self.cursor = @min(self.cursor +| 1, self.sections.len - 1),
            .home => self.cursor = 0,
            .end => self.cursor = self.sections.len - 1,
            .right => if (!self.isOpen(self.cursor)) self.toggle(self.cursor),
            .left => if (self.isOpen(self.cursor)) self.toggle(self.cursor),
            .enter => self.toggle(self.cursor),
            else => {
                if (!key.matches(' ', .{})) return false;
                self.toggle(self.cursor);
            },
        }
        return true;
    }

    /// A left press on a heading toggles it. Returns whether the event was
    /// consumed. `area` is the one passed to `render`.
    pub fn handleMouse(self: *Accordion, event: MouseEvent, area: Rect) bool {
        if (!event.isLeft(.press) or !area.contains(event.position())) return false;
        for (0..@min(self.sections.len, max_sections)) |i| {
            if (self.headingRow(i, area) != event.row) continue;
            self.cursor = i;
            self.toggle(i);
            return true;
        }
        return false;
    }

    /// Draws the headings only.
    pub fn render(self: Accordion, area: Rect, buf: *Buffer) void {
        for (self.sections[0..@min(self.sections.len, max_sections)], 0..) |section, i| {
            const y = self.headingRow(i, area);
            if (y >= area.bottom()) return;
            const row: Rect = .init(area.x, @intCast(y), area.width, 1);
            const on_cursor = self.focused and i == self.cursor;
            const st = if (on_cursor) self.focused_style else self.style;
            if (on_cursor) buf.fill(row, " ", st);
            const x = buf.setString(row.x, row.y, if (self.isOpen(i)) self.expanded_symbol else self.collapsed_symbol, row.width, st);
            section.title.draw(.init(x, row.y, row.right() - x, 1), buf, st, .left, "…");
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "one section opens at a time and fills the rest" {
    var open: [3]bool = .{ true, false, false };
    var accordion: Accordion = .{ .sections = &.{ .{ .title = .{ .text = "One" } }, .{ .title = .{ .text = "Two" }, .height = .{ .length = 1 } }, .{ .title = .{ .text = "Three" } } }, .open = &open, .focused = true };
    const area: Rect = .init(0, 0, 8, 6);
    try expectRender(testing.allocator, 8, 6, accordion, "▾ One\n\n\n\n▸ Two\n▸ Three");
    try testing.expectEqual(Rect.init(2, 1, 6, 3), accordion.bodyArea(0, area));
    try testing.expect(accordion.handleMouse(.{ .col = 1, .row = 4, .button = .left, .action = .press }, area));
    try expectRender(testing.allocator, 8, 6, accordion, "▸ One\n▾ Two\n\n▸ Three");
    try testing.expectEqual(1, accordion.bodyArea(1, area).height);
    accordion.multiple = true;
    _ = accordion.handleKey(.{ .code = .down });
    _ = accordion.handleKey(.{ .code = .enter });
    try testing.expectEqualSlices(bool, &.{ false, true, true }, &open);
    try testing.expectEqual(Rect.init(2, 4, 6, 2), accordion.bodyArea(2, area));
    try testing.expect(accordion.bodyArea(2, .init(0, 0, 8, 2)).isEmpty());
}
