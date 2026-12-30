//! `CitationList`: numbered sources behind an answer, with a preview of the
//! selected one and Enter or a click to open it.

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

pub const Citation = struct {
    title: []const u8,
    /// Where it came from, such as `src/orders.zig:42` or a host name.
    source: []const u8 = "",
    /// Quoted excerpt shown when selected.
    snippet: []const u8 = "",
};

pub const CitationList = struct {
    items: []const Citation = &.{},
    selected: usize = 0,
    offset: usize = 0,
    activated: ?usize = null,
    show_snippet: bool = true,
    focused: bool = false,
    style: Style = .{},
    key_style: Style = Style.default.withFg(.cyan).withBold(),
    title_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    quote_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Returns the index that was opened, once.
    pub fn takeActivated(self: *CitationList) ?usize {
        defer self.activated = null;
        return self.activated;
    }

    fn current(self: *const CitationList) usize {
        return @min(self.selected, self.items.len -| 1);
    }

    fn hasPreview(self: *const CitationList) bool {
        if (!self.show_snippet or self.items.len == 0) return false;
        return self.items[self.current()].snippet.len > 0;
    }

    fn listHeight(self: *const CitationList, height: u16) u16 {
        if (!self.hasPreview() or height <= 1) return height;
        return height - 1;
    }

    fn view(self: *const CitationList, height: u16) Viewport {
        const lh = self.listHeight(height);
        return .{ .total = self.items.len, .height = lh, .offset = @min(self.offset, self.items.len -| lh) };
    }

    /// Arrow/page keys move, `1`–`9` jump and activate, and Enter activates
    /// the selected source.
    pub fn handleKey(self: *CitationList, key: Key, area: Rect) bool {
        if (!self.focused or self.items.len == 0) return false;
        if (key.is(.enter)) {
            self.activated = self.current();
            return true;
        }
        switch (key.code) {
            .char => |c| if (c >= '1' and c <= '9' and !key.mods.ctrl and !key.mods.alt) {
                const idx: usize = @intCast(c - '1');
                if (idx >= self.items.len) return false;
                self.selected = idx;
                self.offset = self.view(area.height).reveal(idx);
                self.activated = idx;
                return true;
            },
            else => {},
        }
        const move = Viewport.Move.fromKey(key) orelse return false;
        const v = self.view(area.height);
        self.selected = v.moved(self.current(), move);
        self.offset = self.view(area.height).reveal(self.selected);
        return true;
    }

    /// A click selects a citation (a second click or double click opens it),
    /// and the wheel scrolls.
    pub fn handleMouse(self: *CitationList, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position()) or self.items.len == 0) return false;
        const v = self.view(area.height);
        if (event.scrolled(v.offset, v.maxOffset())) |to| {
            self.offset = to;
            return true;
        }
        if (!event.isLeft(.press)) return false;
        const rel = event.row - area.y;
        const cur = self.current();
        const offset = v.offset;
        const preview_below = self.hasPreview() and area.height > 1 and cur >= offset and cur < offset + v.height;
        const sel_screen: u16 = if (preview_below) @intCast(cur - offset) else area.height;
        if (preview_below and rel == sel_screen + 1) {
            self.activated = cur;
            return true;
        }
        const adjusted = if (preview_below and rel > sel_screen + 1) rel - 1 else rel;
        const idx = offset + adjusted;
        if (idx >= self.items.len) return false;
        if (idx == cur or event.clicks >= 2) self.activated = idx;
        self.selected = idx;
        return true;
    }

    pub fn render(self: CitationList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.items.len == 0) return;

        const cur = self.current();
        const v = self.view(area.height);
        const offset = v.offset;

        var y = area.y;
        var idx = offset;
        while (idx < self.items.len and y < area.bottom()) : (idx += 1) {
            const is_sel = idx == cur;
            self.renderCitation(idx, is_sel, .init(area.x, y, area.width, 1), buf);
            y += 1;
            if (is_sel and self.hasPreview() and y < area.bottom()) {
                self.renderSnippet(self.items[idx].snippet, .init(area.x, y, area.width, 1), buf);
                y += 1;
            }
        }
    }

    fn renderCitation(self: *const CitationList, index: usize, is_selected: bool, row: Rect, buf: *Buffer) void {
        const item = self.items[index];
        const base = if (is_selected and self.focused) self.selected_style.over(self.style) else self.style;
        buf.fill(row, " ", base);

        var num_buf: [24]u8 = undefined;
        const tag = std.fmt.bufPrint(&num_buf, "[{d}]", .{index + 1}) catch "[-]";
        var x = buf.setString(row.x, row.y, tag, row.width, self.key_style.over(base));

        var right = row.right();
        const src_w = text.width(item.source);
        const min_title = x +| 1 +| @min(text.width(item.title), 4);
        if (src_w > 0 and min_title +| src_w +| 1 <= right) {
            right -= src_w;
            _ = buf.setString(right, row.y, item.source, src_w, self.meta_style.over(base));
            right -= 1;
        }

        x = @min(x + 1, right);
        if (right > x) {
            (Content{ .text = item.title }).draw(.init(x, row.y, right - x, 1), buf, self.title_style.over(base), .left, "…");
        }
    }

    fn renderSnippet(self: *const CitationList, snippet: []const u8, row: Rect, buf: *Buffer) void {
        const st = self.quote_style.over(self.style);
        const x = buf.setString(row.x, row.y, "  “", row.width, st);
        const line = snippet[0 .. std.mem.indexOfScalar(u8, snippet, '\n') orelse snippet.len];
        if (row.right() > x + 1) {
            (Content{ .text = line }).draw(.init(x, row.y, row.right() - x - 1, 1), buf, st, .left, "…");
            const end = @min(x + text.width(line), row.right() - 1);
            _ = buf.setString(end, row.y, "”", row.right() - end, st);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "citations show snippets and open by key or number" {
    var list: CitationList = .{
        .items = &.{
            .{ .title = "Orders", .source = "orders.zig:14", .snippet = "if (late) notify();" },
            .{ .title = "Menu", .source = "menu.md:3", .snippet = "ramen 12" },
        },
        .focused = true,
    };
    const area: Rect = .init(0, 0, 32, 3);
    try expectRender(testing.allocator, 32, 3, list,
        \\[1] Orders         orders.zig:14
        \\  “if (late) notify();”
        \\[2] Menu               menu.md:3
    );
    try testing.expect(list.handleKey(.{ .code = .{ .char = '2' } }, area));
    try testing.expectEqual(1, list.selected);
    try testing.expectEqual(1, list.takeActivated());
    try testing.expectEqual(null, list.takeActivated());
}

test "every size" {
    const list: CitationList = .{
        .items = &.{
            .{ .title = "Guide", .source = "GUIDE.md", .snippet = "plain value" },
            .{ .title = "Root", .source = "root.zig" },
        },
        .focused = true,
    };
    for (0..18) |w| for (0..5) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        list.render(buf.area, &buf);
    };
}
