//! `CodeView`: source code in color, with line numbers and marked lines.

const syntax = @import("../syntax.zig");
const Viewport = @import("../viewport.zig").Viewport;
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

pub const CodeView = struct {
    content: []const u8,
    /// Null draws it in one color. See `syntax.Language.named`.
    language: ?*const syntax.Language = null,
    colors: syntax.Colors = .{},
    line_numbers: bool = true,
    /// Number of the first line, for an excerpt.
    first_line: usize = 1,
    /// Signs next to lines. Lines are numbered as on screen.
    markers: []const CodeMarker = &.{},
    /// Lines to stand out, from and to, as numbered on screen.
    highlighted: ?[2]usize = null,
    /// First visible line, counted from zero, and column.
    scroll: usize = 0,
    scroll_x: usize = 0,
    tab_width: u16 = 4,
    focused: bool = true,
    style: Style = .{},
    gutter_style: Style = Style.default.withDim(),
    highlighted_line_style: Style = Style.default.withBold(),

    pub fn lineCount(self: CodeView) usize {
        const body = std.mem.trimEnd(u8, self.content, "\n");
        return if (self.content.len == 0) 0 else std.mem.count(u8, body, "\n") + 1;
    }

    fn numberWidth(self: CodeView) u16 {
        return if (self.line_numbers) @intCast(std.fmt.count("{d}", .{self.first_line +| self.lineCount()})) else 0;
    }

    fn gutter(self: CodeView, area: Rect) u16 {
        const signs: u16 = if (self.markers.len > 0) 2 else 0;
        const numbers = if (self.line_numbers) self.numberWidth() + 1 else 0;
        return if (signs + numbers < area.width) signs + numbers else 0;
    }

    fn view(self: CodeView, area: Rect) Viewport {
        return .{ .total = self.lineCount(), .height = area.height, .offset = self.scroll };
    }

    /// Scrolls so that a line, as numbered on screen, is in the middle.
    pub fn show(self: *CodeView, line: usize, area: Rect) void {
        self.scroll = @min(line -| self.first_line -| area.height / 2, self.view(area).maxOffset());
    }

    /// The number of the line at a position.
    pub fn lineAt(self: CodeView, pos: geometry.Position, area: Rect) ?usize {
        return self.first_line +| (self.view(area).rowAt(area, pos) orelse return null);
    }

    /// Up, Down, paging, Home and End scroll, and Left and Right go
    /// sideways. Returns whether the key was consumed.
    pub fn handleKey(self: *CodeView, key: Key, area: Rect) bool {
        if (!self.focused or key.mods.ctrl or key.mods.alt) return false;
        if (key.is(.left)) {
            self.scroll_x -|= self.tab_width;
        } else if (key.is(.right)) {
            self.scroll_x +|= self.tab_width;
        } else self.scroll = self.view(area).scrolled(Viewport.Move.fromKey(key) orelse return false);
        return true;
    }

    /// The wheel scrolls. Returns whether the event was consumed.
    pub fn handleMouse(self: *CodeView, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position())) return false;
        self.scroll = event.scrolled(self.scroll, self.view(area).maxOffset()) orelse return false;
        return true;
    }

    pub fn render(self: CodeView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.content.len == 0) return;
        const gutter_width = self.gutter(area);
        const total = self.lineCount();
        const first = @min(self.scroll, total - 1);
        var lines = std.mem.splitScalar(u8, self.content, '\n');
        for (0..first) |_| _ = lines.next();
        const above = self.content[0..(lines.index orelse self.content.len) -| 1];
        var state = if (first > 0) syntax.stateAfter(self.language, above) else 0;

        for (first..@min(first + area.height, total), 0..) |i, row| {
            const line = lines.next() orelse return;
            const number = self.first_line +| i;
            const y = area.y + @as(u16, @intCast(row));
            const lit = if (self.highlighted) |range| number >= range[0] and number <= range[1] else false;
            const base = if (lit) self.highlighted_line_style.over(self.style) else self.style;
            if (lit) buf.fill(.init(area.x, y, area.width, 1), " ", base);
            if (gutter_width > 0) self.renderGutter(.init(area.x, y, gutter_width, 1), number, lit, buf);
            syntax.draw(buf, .init(area.x + gutter_width, y, area.width - gutter_width, 1), line, &state, .{
                .language = self.language,
                .colors = self.colors,
                .style = base,
                .skip = self.scroll_x,
                .tab_width = self.tab_width,
            });
        }
    }

    fn renderGutter(self: CodeView, area: Rect, number: usize, lit: bool, buf: *Buffer) void {
        var x = area.x;
        if (self.markers.len > 0) {
            for (self.markers) |marker| {
                if (marker.line == number) _ = buf.setString(x, area.y, marker.symbol, 2, marker.style);
            }
            x += 2;
        }
        if (!self.line_numbers) return;
        var digits: [20]u8 = undefined;
        const shown = std.fmt.bufPrint(&digits, "{d}", .{number}) catch unreachable;
        const st = if (lit) self.highlighted_line_style.over(self.gutter_style) else self.gutter_style;
        _ = buf.setString(area.right() - 1 -| @as(u16, @intCast(shown.len)), area.y, shown, area.width, st);
    }
};

pub const CodeMarker = struct {
    line: usize,
    symbol: []const u8 = "●",
    style: Style = .{},
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "code with numbers, a marker and scrolling" {
    var code: CodeView = .{ .content = "fn a() void {\n\tb();\n}\n", .language = &syntax.zig, .first_line = 9, .markers = &.{.{ .line = 10 }}, .highlighted = .{ 10, 10 } };
    try testing.expectEqual(3, code.lineCount());
    try expectRender(testing.allocator, 14, 4, code, "   9 fn a() vo\n● 10     b();\n  11 }");
    const area: Rect = .init(0, 0, 14, 2);
    try testing.expect(code.handleKey(.{ .code = .end }, area));
    try testing.expectEqual(1, code.scroll);
    _ = code.handleKey(.{ .code = .right }, area);
    try expectRender(testing.allocator, 14, 2, code, "● 10 b();\n  11");
    try testing.expectEqual(11, code.lineAt(.{ .x = 3, .y = 1 }, area));
    code.show(9, area);
    try testing.expectEqual(0, code.scroll);
    try expectRender(testing.allocator, 2, 1, code, "()");
}

test "a string that starts above the window keeps its color" {
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 6, 1));
    defer buf.deinit();
    (CodeView{ .content = "echo \"a\nb\" c", .language = &syntax.shell, .line_numbers = false, .scroll = 1 }).render(buf.area, &buf);
    try testing.expectEqual((syntax.Colors{}).string, buf.getCell(0, 0).style);
    try testing.expectEqual(Style.default, buf.getCell(3, 0).style);
}
