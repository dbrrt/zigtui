//! `Carousel`: paged slides with a title, wrapped or multi-line body, optional
//! tag, and dot indicators navigated by keyboard or mouse.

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

pub const CarouselSlide = struct {
    title: []const u8,
    body: []const u8 = "",
    tag: []const u8 = "",
};

pub const Carousel = struct {
    slides: []const CarouselSlide = &.{},
    selected: usize = 0,
    wrap_around: bool = true,
    show_dots: bool = true,
    show_counter: bool = true,
    empty_text: []const u8 = "No slides",
    focused: bool = true,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    tag_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    dot_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Left/Right pages between slides; Home/End jumps to first or last.
    pub fn handleKey(self: *Carousel, key: Key) bool {
        const n = self.slides.len;
        if (!self.focused or n == 0) return false;
        const cur = @min(self.selected, n - 1);
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected = if (cur > 0) cur - 1 else if (self.wrap_around) n - 1 else 0;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selected = if (cur + 1 < n) cur + 1 else if (self.wrap_around) 0 else n - 1;
            return true;
        }
        if (key.is(.home)) {
            self.selected = 0;
            return true;
        }
        if (key.is(.end)) {
            self.selected = n - 1;
            return true;
        }
        return false;
    }

    /// Clicking the left arrow, right arrow, or bottom dots changes slides.
    pub fn handleMouse(self: *Carousel, event: MouseEvent, area: Rect) bool {
        const n = self.slides.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur = @min(self.selected, n - 1);
        if (event.action == .scroll_up) {
            self.selected = if (cur > 0) cur - 1 else if (self.wrap_around) n - 1 else 0;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected = if (cur + 1 < n) cur + 1 else if (self.wrap_around) 0 else n - 1;
            return true;
        }
        if (!event.isLeft(.press)) return false;

        if (self.show_dots and area.height >= 2 and event.row == area.bottom() - 1) {
            const dots_shown = @min(n, @as(usize, area.width / 2));
            if (dots_shown > 0 and event.col >= area.x) {
                const rel = (event.col - area.x) / 2;
                if (rel < dots_shown) {
                    self.selected = rel;
                    return true;
                }
            }
        }
        if (event.col < area.x +| (area.width / 2)) {
            self.selected = if (cur > 0) cur - 1 else if (self.wrap_around) n - 1 else 0;
        } else {
            self.selected = if (cur + 1 < n) cur + 1 else if (self.wrap_around) 0 else n - 1;
        }
        return true;
    }

    pub fn render(self: Carousel, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.slides.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const n = self.slides.len;
        const cur = @min(self.selected, n - 1);
        const slide = self.slides[cur];

        // Header row: nav arrows, title, optional tag.
        var hdr = rows.rowRect(area, 0);
        const nav_st = if (self.focused) self.selected_style.over(self.style) else meta;
        const left_glyph: []const u8 = if (cur > 0 or self.wrap_around) "‹" else "·";
        const right_glyph: []const u8 = if (cur + 1 < n or self.wrap_around) "›" else "·";
        if (hdr.width >= 4) {
            hdr = rows.left(hdr, left_glyph, nav_st, buf);
            hdr = rows.skip(hdr, 1);
            _ = buf.setString(hdr.right() - 1, hdr.y, right_glyph, 1, nav_st);
            hdr = rows.first(hdr, hdr.width - 2);
        }
        if (slide.tag.len > 0) {
            hdr = rows.rightFmt(hdr, 6, "[{s}]", .{slide.tag}, self.tag_accent_style.over(self.style), buf);
        }
        rows.cut(hdr, slide.title, self.title_style.over(self.style), buf);

        if (area.height == 1) return;

        const has_footer = (self.show_dots or self.show_counter) and area.height >= 2;
        const body_rows: usize = area.height - 1 - @intFromBool(has_footer);

        var lines = std.mem.splitScalar(u8, slide.body, '\n');
        var r_idx: usize = 0;
        while (r_idx < body_rows) : (r_idx += 1) {
            const line = lines.next() orelse break;
            rows.cut(rows.rowRect(area, 1 + r_idx), line, self.style, buf);
        }

        if (has_footer) {
            var foot = rows.rowRect(area, area.height - 1);
            if (self.show_counter) {
                foot = rows.rightFmt(foot, 2, "{d}/{d}", .{ cur + 1, n }, meta, buf);
            }
            if (self.show_dots) {
                const max_dots = @min(n, @as(usize, @max(@as(u16, 1), foot.width / 2)));
                var i: usize = 0;
                while (i < max_dots and !foot.isEmpty()) : (i += 1) {
                    const glyph: []const u8 = if (i == cur) "● " else "○ ";
                    const st = if (i == cur) self.dot_accent_style.over(self.style) else meta;
                    foot = rows.left(foot, glyph, st, buf);
                }
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "carousel renders active slide, tag, dots and counter and pages" {
    var c: Carousel = .{
        .slides = &.{
            .{ .title = "Wood Oven", .tag = "HOT", .body = "Deck at 430C\n90s bake time" },
            .{ .title = "Cold Ferment", .tag = "72H", .body = "Sourdough poolish" },
        },
    };
    try expectRender(
        testing.allocator,
        30,
        4,
        c,
        \\‹ Wood Oven            [HOT] ›
        \\Deck at 430C
        \\90s bake time
        \\● ○                        1/2
        ,
    );
    try testing.expect(c.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), c.selected);
    try testing.expect(c.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 0), c.selected);
    try expectRender(testing.allocator, 0, 0, c, "");
    try expectRender(testing.allocator, 1, 1, Carousel{}, "N");
}
