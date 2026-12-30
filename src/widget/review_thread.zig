//! `ReviewThread`: the comments on a line of code, folded to one row once it
//! is resolved.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const ReviewComment = struct {
    author: []const u8,
    /// Such as `2h`.
    age: []const u8 = "",
    text: []const u8,
};

pub const ReviewThread = struct {
    /// Such as `src/orders.zig:31`.
    place: []const u8 = "",
    /// The code it is about.
    code: []const u8 = "",
    comments: []const ReviewComment = &.{},
    resolved: bool = false,
    is_open: bool = true,
    /// First row of the comments on screen.
    scroll: usize = 0,
    changed: bool = false,
    reply: bool = false,
    focused: bool = true,
    style: Style = .{},
    place_style: Style = Style.default.withFg(.cyan),
    author_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    resolved_style: Style = Style.default.withFg(.green),
    selected_style: Style = Style.default.withReverse(),

    /// Whether `resolved` was changed, once.
    pub fn takeChanged(self: *ReviewThread) bool {
        defer self.changed = false;
        return self.changed;
    }

    /// Whether to open an input for an answer, once.
    pub fn takeReply(self: *ReviewThread) bool {
        defer self.reply = false;
        return self.reply;
    }

    /// Rows for all of it.
    pub fn height(self: ReviewThread, width: u16) usize {
        if (!self.is_open) return 1;
        return self.head() + self.lineCount(width);
    }

    fn head(self: ReviewThread) u16 {
        return if (self.code.len > 0) 2 else 1;
    }

    fn lineCount(self: ReviewThread, width: u16) usize {
        var n: usize = 0;
        for (self.comments) |comment| n +|= 1 + textRows(comment.text, width -| 2);
        return n;
    }

    fn textRows(str: []const u8, width: u16) usize {
        if (width == 0) return 0;
        var n: usize = 0;
        var it = text.wrap(str, width);
        while (it.next()) |_| n += 1;
        return n;
    }

    fn view(self: ReviewThread, area: Rect) rows.Viewport {
        const h = area.height -| self.head();
        const total = self.lineCount(area.width);
        return .{ .total = total, .height = h, .offset = @min(self.scroll, total -| h) };
    }

    /// Enter folds, `x` resolves or opens it again, and `r` asks for a reply.
    /// The arrow and paging keys scroll.
    pub fn handleKey(self: *ReviewThread, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.is(.enter)) {
            self.is_open = !self.is_open;
        } else if (key.matches('x', .{})) {
            self.resolved = !self.resolved;
            self.is_open = !self.resolved;
            self.changed = true;
        } else if (key.matches('r', .{})) {
            self.reply = true;
            self.is_open = true;
        } else {
            const move = rows.Viewport.Move.fromKey(key) orelse return false;
            const v = self.view(area);
            if (!self.is_open or v.maxOffset() == 0) return false;
            self.scroll = v.scrolled(move);
        }
        return true;
    }

    /// A click on the first row folds, and the wheel scrolls.
    pub fn handleMouse(self: *ReviewThread, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position())) return false;
        const v = self.view(area);
        if (self.is_open) if (event.scrolled(v.offset, v.maxOffset())) |to| {
            self.scroll = to;
            return true;
        };
        if (!event.isLeft(.press) or event.row != area.y) return false;
        self.is_open = !self.is_open;
        return true;
    }

    pub fn render(self: ReviewThread, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const top = rows.rowRect(area, 0);
        const base = rows.start(self, top, true, buf);
        var rest = rows.left(top, if (self.is_open) "▾ " else "▸ ", base, buf);
        if (self.resolved) {
            rest = rows.right(rest, "✓ resolved", 8, self.resolved_style.over(base), buf);
        } else rest = rows.rightFmt(rest, 8, "{d} {s}", .{ self.comments.len, if (self.comments.len == 1) "comment" else "comments" }, self.meta_style.over(base), buf);
        rows.cut(rest, self.place, self.place_style.over(base), buf);
        if (!self.is_open) return;

        if (self.code.len > 0 and area.height > 1) rows.cut(rows.skip(rows.rowRect(area, 1), 2), std.mem.trim(u8, self.code, " \t"), self.meta_style.over(self.style), buf);
        const inside = rows.below(area, self.head());
        const v = self.view(area);
        var line: usize = 0;
        for (self.comments) |comment| {
            if (self.rowOf(line, v, inside)) |row| {
                var r = rows.left(row, "● ", self.meta_style.over(self.style), buf);
                r = rows.left(r, comment.author, self.author_style.over(self.style), buf);
                _ = rows.left(rows.skip(r, 1), comment.age, self.meta_style.over(self.style), buf);
            }
            line += 1;
            if (inside.width < 3) continue;
            var it = text.wrap(comment.text, inside.width - 2);
            while (it.next()) |part| : (line += 1) {
                const row = self.rowOf(line, v, inside) orelse continue;
                _ = rows.left(rows.left(row, "│ ", self.meta_style.over(self.style), buf), part, self.style, buf);
            }
        }
    }

    fn rowOf(_: ReviewThread, line: usize, v: rows.Viewport, inside: Rect) ?Rect {
        if (line < v.offset or line - v.offset >= inside.height) return null;
        return rows.rowRect(inside, line - v.offset);
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "it folds once it is resolved" {
    var thread: ReviewThread = .{ .place = "a.zig:3", .code = "  boil();", .comments = &.{
        .{ .author = "Ada", .age = "2h", .text = "Is it warm enough by then?" },
        .{ .author = "Grace", .text = "Yes" },
    } };
    try expectRender(testing.allocator, 26, 7, thread,
        \\▾ a.zig:3       2 comments
        \\  boil();
        \\● Ada 2h
        \\│ Is it warm enough by
        \\│ then?
        \\● Grace
        \\│ Yes
    );
    try testing.expectEqual(7, thread.height(26));
    const area: Rect = .init(0, 0, 26, 4);
    _ = thread.handleKey(.{ .code = .end }, area);
    try testing.expectEqual(3, thread.scroll);
    _ = thread.handleKey(.{ .code = .{ .char = 'x' } }, area);
    try testing.expect(thread.takeChanged());
    try expectRender(testing.allocator, 26, 2, thread, "▸ a.zig:3       ✓ resolved");
}
