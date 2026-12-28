//! `Paginator`: goes through a long list page by page.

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

pub const Paginator = struct {
    /// Items in all.
    total: usize,
    page_size: usize = 20,
    /// The current page, counted from 0.
    page: usize = 0,
    /// A page number being typed. Enter goes there.
    typed: usize = 0,
    focused: bool = true,
    /// Write which items these are, after the pages.
    show_range: bool = true,
    style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    disabled_style: Style = Style.default.withDim(),
    value_style: Style = Style.default.withDim(),

    pub fn pageCount(self: Paginator) usize {
        const size = @max(self.page_size, 1);
        return @max(1, self.total / size + @intFromBool(self.total % size > 0));
    }

    fn current(self: Paginator) usize {
        return @min(self.page, self.pageCount() - 1);
    }

    /// The items on the current page, from and up to.
    pub fn range(self: Paginator) [2]usize {
        const start = self.current() * @max(self.page_size, 1);
        return .{ start, @min(start +| self.page_size, self.total) };
    }

    /// Changes the size of a page, and stays at the same items.
    pub fn setPageSize(self: *Paginator, size: usize) void {
        const first = self.range()[0];
        self.page_size = @max(size, 1);
        self.page = first / self.page_size;
    }

    /// Left and Right go one page, Home and End to the ends. A number and
    /// Enter goes to that page. Returns whether the key was consumed.
    pub fn handleKey(self: *Paginator, key: Key) bool {
        if (!self.focused or key.mods.ctrl or key.mods.alt) return false;
        const last = self.pageCount() - 1;
        const at = self.current();
        const typed = self.typed;
        self.typed = 0;
        switch (key.code) {
            .left, .page_up => self.page = at -| 1,
            .right, .page_down => self.page = @min(at + 1, last),
            .home => self.page = 0,
            .end => self.page = last,
            .char => |c| {
                self.typed = typed;
                if (c < '0' or c > '9') return false;
                self.typed = @min(typed *| 10 +| (c - '0'), 1_000_000_000);
            },
            .enter => {
                if (typed == 0) return false;
                self.page = @min(typed - 1, last);
            },
            .escape => return typed > 0,
            else => {
                self.typed = typed;
                return false;
            },
        }
        return true;
    }

    const Part = union(enum) { previous, next, page: usize, gap };

    /// The parts in order: ‹ 1 … 4 5 6 … 20 ›
    const Parts = struct {
        n: usize,
        at: usize,
        i: usize = 0,

        fn next(self: *Parts) ?Part {
            // Slots: previous, first, gap, three around the page, gap, last, next.
            while (self.i < 9) {
                defer self.i += 1;
                const last = self.n - 1;
                switch (self.i) {
                    0 => return .previous,
                    1 => return .{ .page = 0 },
                    2 => if (self.at > 2) return if (self.at == 3) .{ .page = 1 } else .gap,
                    3, 4, 5 => {
                        const page = self.at +| self.i;
                        if (page >= 4 + 1 and page - 4 < last) return .{ .page = page - 4 };
                    },
                    6 => if (self.at +| 2 < last) return if (self.at + 3 == last) .{ .page = last - 1 } else .gap,
                    7 => if (last > 0) return .{ .page = last },
                    else => return .next,
                }
            }
            return null;
        }
    };

    fn label(part: Part, out: []u8) []const u8 {
        return switch (part) {
            .previous => " ‹ ",
            .next => " › ",
            .gap => "…",
            .page => |i| std.fmt.bufPrint(out, " {d} ", .{i + 1}) catch unreachable,
        };
    }

    /// A left press on a page goes there. Returns whether the event was
    /// consumed.
    pub fn handleMouse(self: *Paginator, event: MouseEvent, area: Rect) bool {
        if (!event.isLeft(.press) or !area.contains(event.position()) or event.row != area.y) return false;
        var parts: Parts = .{ .n = self.pageCount(), .at = self.current() };
        var x: u32 = area.x;
        while (parts.next()) |part| {
            var scratch: [24]u8 = undefined;
            const end = x + text.width(label(part, &scratch));
            defer x = end;
            if (event.col < x or event.col >= end) continue;
            switch (part) {
                .previous => self.page = self.current() -| 1,
                .next => self.page = @min(self.current() + 1, self.pageCount() - 1),
                .page => |i| self.page = i,
                .gap => return false,
            }
            return true;
        }
        return false;
    }

    pub fn render(self: Paginator, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const at = self.current();
        var parts: Parts = .{ .n = self.pageCount(), .at = at };
        var x = area.x;
        var scratch: [80]u8 = undefined;
        while (parts.next()) |part| {
            const st = switch (part) {
                .previous => if (at == 0) self.disabled_style else self.style,
                .next => if (at + 1 == self.pageCount()) self.disabled_style else self.style,
                .page => |i| if (i == at) self.selected_style else self.style,
                .gap => self.disabled_style,
            };
            x = buf.setString(x, area.y, label(part, &scratch), area.right() - x, st);
        }
        const rest = if (self.typed > 0)
            std.fmt.bufPrint(&scratch, " go to {d}", .{self.typed}) catch unreachable
        else if (self.show_range and self.total > 0)
            std.fmt.bufPrint(&scratch, " {d}-{d} of {d}", .{ self.range()[0] + 1, self.range()[1], self.total }) catch unreachable
        else
            "";
        if (text.width(rest) <= area.right() - x) _ = buf.setString(x, area.y, rest, area.right() - x, self.value_style);
    }
};

test "pages, their range and jumping" {
    const testing = std.testing;
    const expectRender = @import("../testing.zig").expectRender;
    var pages: Paginator = .{ .total = 195, .page_size = 10, .focused = true };
    try expectRender(testing.allocator, 40, 1, pages, " ‹  1  2 … 20  ›  1-10 of 195");
    pages.page = 9;
    try expectRender(testing.allocator, 40, 1, pages, " ‹  1 … 9  10  11 … 20  ›  91-100 of 195");
    pages.page = 3;
    try expectRender(testing.allocator, 40, 1, pages, " ‹  1  2  3  4  5 … 20  ›  31-40 of 195");
    for ([_]Key.Code{ .{ .char = '1' }, .{ .char = '8' }, .enter, .right }) |code| try testing.expect(pages.handleKey(.{ .code = code }));
    try testing.expectEqual(18, pages.page);
    _ = pages.handleKey(.{ .code = .end });
    try testing.expectEqual([2]usize{ 190, 195 }, pages.range());
    pages.setPageSize(50);
    try testing.expectEqual(3, pages.page);
    try testing.expect(pages.handleMouse(.{ .col = 4, .row = 0, .button = .left, .action = .press }, .init(0, 0, 40, 1)));
    try testing.expectEqual(0, pages.page);
    pages.total = 0;
    try expectRender(testing.allocator, 12, 1, pages, " ‹  1  ›");
    try testing.expectEqual([2]usize{ 0, 0 }, pages.range());
}
