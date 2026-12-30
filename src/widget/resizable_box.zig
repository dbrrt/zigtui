//! `ResizableBox`: a bordered pane with draggable right/bottom edges and a
//! corner handle (`◢`), clamped between minimum and maximum dimensions.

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

pub const ResizeEdge = enum { none, right, bottom, corner };

pub const ResizableBox = struct {
    title: []const u8 = "",
    content: []const u8 = "",
    width: u16 = 24,
    height: u16 = 6,
    min_width: u16 = 6,
    max_width: u16 = 120,
    min_height: u16 = 3,
    max_height: u16 = 40,
    show_size: bool = true,
    dragging: ResizeEdge = .none,
    focused: bool = true,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    border_style: Style = Style.default.withDim(),
    handle_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    meta_style: Style = Style.default.withDim(),

    fn widthBounds(self: ResizableBox) struct { lo: u16, hi: u16 } {
        const lo = @max(@as(u16, 2), @min(self.min_width, self.max_width));
        const hi = @max(lo, self.max_width);
        return .{ .lo = lo, .hi = hi };
    }

    fn heightBounds(self: ResizableBox) struct { lo: u16, hi: u16 } {
        const lo = @max(@as(u16, 2), @min(self.min_height, self.max_height));
        const hi = @max(lo, self.max_height);
        return .{ .lo = lo, .hi = hi };
    }

    fn clampedWidth(self: ResizableBox) u16 {
        const b = self.widthBounds();
        return std.math.clamp(self.width, b.lo, b.hi);
    }

    fn clampedHeight(self: ResizableBox) u16 {
        const b = self.heightBounds();
        return std.math.clamp(self.height, b.lo, b.hi);
    }

    /// Outer rectangle occupied by the box within `area`.
    pub fn boxArea(self: ResizableBox, area: Rect) Rect {
        if (area.isEmpty()) return area;
        return .init(
            area.x,
            area.y,
            @min(area.width, self.clampedWidth()),
            @min(area.height, self.clampedHeight()),
        );
    }

    /// Content rectangle inside the 1-cell border of `boxArea(area)`.
    pub fn innerArea(self: ResizableBox, area: Rect) Rect {
        const b = self.boxArea(area);
        if (b.width <= 2 or b.height <= 2) return .init(b.x, b.y, 0, 0);
        return .init(b.x + 1, b.y + 1, b.width - 2, b.height - 2);
    }

    /// Arrow keys (or `h`/`j`/`k`/`l`) grow and shrink the pane within bounds.
    pub fn handleKey(self: *ResizableBox, key: Key, area: Rect) bool {
        if (!self.focused or area.isEmpty()) return false;
        const wb = self.widthBounds();
        const hb = self.heightBounds();
        const max_w = @max(wb.lo, @min(wb.hi, area.width));
        const max_h = @max(hb.lo, @min(hb.hi, area.height));
        const cur_w = std.math.clamp(self.width, wb.lo, max_w);
        const cur_h = std.math.clamp(self.height, hb.lo, max_h);

        if (key.is(.left) or key.matches('h', .{})) {
            self.width = @max(wb.lo, cur_w -| 1);
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.width = @min(max_w, cur_w +| 1);
            return true;
        }
        if (key.is(.up) or key.matches('k', .{})) {
            self.height = @max(hb.lo, cur_h -| 1);
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.height = @min(max_h, cur_h +| 1);
            return true;
        }
        return false;
    }

    /// Dragging the right border, bottom border, or `◢` corner resizes the box.
    pub fn handleMouse(self: *ResizableBox, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty()) return false;
        if (event.isLeft(.release)) {
            if (self.dragging != .none) {
                self.dragging = .none;
                return true;
            }
            return false;
        }

        if (event.isLeft(.press)) {
            const b = self.boxArea(area);
            if (b.isEmpty() or !b.contains(event.position())) return false;
            const on_right = event.col == b.right() - 1;
            const on_bottom = event.row == b.bottom() - 1;
            if (on_right and on_bottom) {
                self.dragging = .corner;
                return true;
            }
            if (on_right) {
                self.dragging = .right;
                return true;
            }
            if (on_bottom) {
                self.dragging = .bottom;
                return true;
            }
            return false;
        }

        if (event.isLeft(.drag) and self.dragging != .none) {
            const wb = self.widthBounds();
            const hb = self.heightBounds();
            const max_w = @max(wb.lo, @min(wb.hi, area.width));
            const max_h = @max(hb.lo, @min(hb.hi, area.height));
            if (self.dragging == .right or self.dragging == .corner) {
                const raw_w = (event.col -| area.x) +| 1;
                self.width = std.math.clamp(raw_w, wb.lo, max_w);
            }
            if (self.dragging == .bottom or self.dragging == .corner) {
                const raw_h = (event.row -| area.y) +| 1;
                self.height = std.math.clamp(raw_h, hb.lo, max_h);
            }
            return true;
        }
        return false;
    }

    pub fn render(self: ResizableBox, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const b = self.boxArea(area);
        if (b.isEmpty()) return;
        buf.fill(b, " ", self.style);

        const bdr = if (self.focused) self.border_style.over(self.style) else self.meta_style.over(self.style);
        const grip = self.handle_accent_style.over(self.style);
        const meta = self.meta_style.over(self.style);

        if (b.width == 1 or b.height == 1) {
            _ = buf.setCell(b.right() - 1, b.bottom() - 1, "◢", grip);
            return;
        }

        // Top and bottom horizontal runs.
        var x: u16 = b.x + 1;
        while (x + 1 < b.right()) : (x += 1) {
            _ = buf.setCell(x, b.y, "─", bdr);
            const bot_st = if (self.dragging == .bottom or self.dragging == .corner) grip else bdr;
            _ = buf.setCell(x, b.bottom() - 1, "─", bot_st);
        }
        // Left and right vertical runs.
        var y: u16 = b.y + 1;
        while (y + 1 < b.bottom()) : (y += 1) {
            _ = buf.setCell(b.x, y, "│", bdr);
            const right_st = if (self.dragging == .right or self.dragging == .corner) grip else bdr;
            const right_ch: []const u8 = if (y == b.y + b.height / 2) "║" else "│";
            _ = buf.setCell(b.right() - 1, y, right_ch, if (y == b.y + b.height / 2) grip else right_st);
        }

        _ = buf.setCell(b.x, b.y, "╭", bdr);
        _ = buf.setCell(b.right() - 1, b.y, "╮", bdr);
        _ = buf.setCell(b.x, b.bottom() - 1, "╰", bdr);
        _ = buf.setCell(b.right() - 1, b.bottom() - 1, "◢", grip);
        if (b.width >= 5) {
            _ = buf.setCell(b.x + b.width / 2, b.bottom() - 1, "═", grip);
        }

        var top_bar: Rect = .init(b.x + 1, b.y, b.width - 2, 1);
        if (self.show_size) {
            top_bar = rows.rightFmt(top_bar, 4, "{d}×{d}", .{ b.width, b.height }, meta, buf);
        }
        if (self.title.len > 0 and !top_bar.isEmpty()) {
            var tbuf: [96]u8 = undefined;
            const titled = std.fmt.bufPrint(&tbuf, " {s} ", .{self.title}) catch self.title;
            _ = rows.left(top_bar, titled, self.title_style.over(self.style), buf);
        }

        const inner = self.innerArea(area);
        if (!inner.isEmpty() and self.content.len > 0) {
            var lines = std.mem.splitScalar(u8, self.content, '\n');
            var r: usize = 0;
            while (r < inner.height) : (r += 1) {
                const line = lines.next() orelse break;
                rows.cut(rows.rowRect(inner, r), line, self.style, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "resizable box draws borders, handle, size badge and resizes via keyboard and mouse" {
    var box: ResizableBox = .{
        .title = "notes",
        .content = "mise en place\nstock 4L",
        .width = 20,
        .height = 4,
        .min_width = 10,
        .max_width = 24,
        .min_height = 3,
        .max_height = 6,
    };
    try expectRender(
        testing.allocator,
        22,
        5,
        box,
        \\╭ notes ───────20×4╮
        \\│mise en place     │
        \\│stock 4L          ║
        \\╰─────────═────────◢
        ,
    );
    const area: Rect = .init(0, 0, 24, 6);
    try testing.expect(box.handleKey(.{ .code = .right }, area));
    try testing.expectEqual(@as(u16, 21), box.width);
    try testing.expect(box.handleMouse(.{ .col = 20, .row = 3, .button = .left, .action = .press }, area));
    try testing.expectEqual(ResizeEdge.corner, box.dragging);
    try testing.expect(box.handleMouse(.{ .col = 14, .row = 4, .button = .left, .action = .drag }, area));
    try testing.expectEqual(@as(u16, 15), box.width);
    try testing.expectEqual(@as(u16, 5), box.height);
    try testing.expect(box.handleMouse(.{ .col = 14, .row = 4, .button = .left, .action = .release }, area));
    try testing.expectEqual(ResizeEdge.none, box.dragging);
    try expectRender(testing.allocator, 0, 0, box, "");
    try expectRender(testing.allocator, 1, 1, box, "◢");
}
