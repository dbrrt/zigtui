//! `HelpOverlay`: every key of an app, in groups.
//!
//! ```zig
//! var storage: [64]zui.HelpItem = undefined;
//! help.items = keymap.help(&storage);
//! ```

const block = @import("block.zig");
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

pub const HelpItem = struct {
    keys: []const []const u8,
    description: []const u8,
    group: []const u8 = "",
};

pub const HelpOverlay = struct {
    items: []const HelpItem = &.{},
    is_open: bool = false,
    title: []const u8 = " Keys ",
    /// First row shown, when not all fit.
    offset: usize = 0,
    /// As many columns of this width as fit are used.
    column_width: u16 = 34,
    key_width: u16 = 14,
    borders: block.BorderSet = .rounded,
    style: Style = .{},
    heading_style: Style = Style.default.withBold(),
    key_style: Style = Style.default.withFg(.cyan),
    border_style: Style = Style.default.withDim(),

    pub fn open(self: *HelpOverlay) void {
        self.is_open = true;
        self.offset = 0;
    }

    const Row = union(enum) { blank, heading: []const u8, item: HelpItem };

    /// Goes through the groups in the order they first appear.
    const Rows = struct {
        items: []const HelpItem,
        group: usize = 0,
        i: usize = 0,
        stage: enum { find, blank, heading, items } = .find,
        any: bool = false,

        fn next(self: *Rows) ?Row {
            while (true) switch (self.stage) {
                .find => {
                    if (self.group >= self.items.len) return null;
                    const name = self.items[self.group].group;
                    const seen = for (self.items[0..self.group]) |item| {
                        if (std.mem.eql(u8, item.group, name)) break true;
                    } else false;
                    if (seen) {
                        self.group += 1;
                        continue;
                    }
                    self.stage = if (self.any) .blank else .heading;
                    self.any = true;
                },
                .blank => {
                    self.stage = .heading;
                    return .blank;
                },
                .heading => {
                    self.stage = .items;
                    self.i = self.group;
                    const name = self.items[self.group].group;
                    if (name.len > 0) return .{ .heading = name };
                },
                .items => {
                    while (self.i < self.items.len) {
                        defer self.i += 1;
                        const item = self.items[self.i];
                        if (std.mem.eql(u8, item.group, self.items[self.group].group)) return .{ .item = item };
                    }
                    self.group += 1;
                    self.stage = .find;
                },
            };
        }
    };

    fn rowCount(self: *const HelpOverlay) usize {
        var rows: Rows = .{ .items = self.items };
        var n: usize = 0;
        while (rows.next()) |_| n += 1;
        return n;
    }

    const Layout = struct { area: Rect, columns: u16, rows: u16, total: usize };

    fn layout(self: *const HelpOverlay, screen: Rect) Layout {
        const total = self.rowCount();
        const room_x = screen.width -| 4;
        const room_y = screen.height -| 2;
        const width = @max(@min(self.column_width, room_x), 1);
        // No more columns than it takes to show all.
        const wanted = (total + room_y) / @max(room_y, 1);
        const columns: u16 = @intCast(std.math.clamp(wanted, 1, @max(room_x / width, 1)));
        const rows: u16 = @intCast(@min((total + columns - 1) / columns, room_y));
        const w = @min(columns * width + 4, screen.width);
        const h = @min(rows + 2, screen.height);
        return .{
            .area = .init(screen.x + (screen.width - w) / 2, screen.y + (screen.height - h) / 2, w, h),
            .columns = columns,
            .rows = rows,
            .total = total,
        };
    }

    fn maxOffset(l: Layout) usize {
        return l.total -| @as(usize, l.rows) * l.columns;
    }

    /// Arrows and paging scroll, and Escape, Enter, q and ? close it. Takes
    /// every key while it is open. `screen` is the area given to `render`.
    pub fn handleKey(self: *HelpOverlay, key: Key, screen: Rect) bool {
        if (!self.is_open) return false;
        if (key.is(.escape) or key.is(.enter) or key.matches('q', .{}) or key.matches('?', .{})) {
            self.is_open = false;
        } else if (Viewport.Move.fromKey(key)) |move| {
            const l = self.layout(screen);
            self.offset = @min((Viewport{ .total = l.total, .height = l.rows, .offset = self.offset }).scrolled(move), maxOffset(l));
        }
        return true;
    }

    /// The wheel scrolls and a left press closes it. Returns whether the
    /// event was consumed.
    pub fn handleMouse(self: *HelpOverlay, event: MouseEvent, screen: Rect) bool {
        if (!self.is_open) return false;
        if (event.scrolled(self.offset, maxOffset(self.layout(screen)))) |offset| self.offset = offset;
        if (event.isLeft(.press)) self.is_open = false;
        return true;
    }

    pub fn render(self: HelpOverlay, screen: Rect, buf: *Buffer) void {
        if (!self.is_open) return;
        const l = self.layout(screen);
        if (l.area.width < 5 or l.area.height < 3) return;
        buf.fill(l.area, " ", self.style);
        (block.Block{ .title = self.title, .borders = self.borders, .style = self.border_style.over(self.style) }).render(l.area, buf);
        const width = (l.area.width - 4) / l.columns;
        var rows: Rows = .{ .items = self.items };
        for (0..self.offset) |_| if (rows.next() == null) return;
        for (0..l.columns) |column| for (0..l.rows) |y| {
            const at: Rect = .init(l.area.x + 2 + @as(u16, @intCast(column)) * width, l.area.y + 1 + @as(u16, @intCast(y)), width, 1);
            switch (rows.next() orelse return) {
                .blank => {},
                .heading => |name| (Content{ .text = name }).draw(at, buf, self.heading_style.over(self.style), .left, "…"),
                .item => |item| self.renderItem(item, at, buf),
            }
        };
    }

    fn renderItem(self: HelpOverlay, item: HelpItem, at: Rect, buf: *Buffer) void {
        const keys: Rect = .init(at.x, at.y, @min(self.key_width, at.width / 3 * 2), 1);
        var x = keys.x;
        for (item.keys, 0..) |key, i| {
            // Whole keys only, but at least one.
            const w = text.width(key) + @as(u16, if (i > 0) 3 else 0);
            if (i > 0 and x + w >= keys.right()) break;
            if (i > 0) x = buf.setString(x, at.y, " / ", keys.right() - x, self.style);
            x = buf.setString(x, at.y, key, keys.right() - x, self.key_style.over(self.style));
        }
        if (at.width > keys.width + 1) (Content{ .text = item.description }).draw(.init(keys.right(), at.y, at.width - keys.width - 1, 1), buf, self.style, .left, "…");
    }
};

test "keys are listed by group, in columns when needed" {
    const testing = std.testing;
    var help: HelpOverlay = .{ .items = &.{
        .{ .keys = &.{ "q", "ctrl+c" }, .description = "Quit", .group = "App" },
        .{ .keys = &.{"up"}, .description = "Up", .group = "Move" },
        .{ .keys = &.{"?"}, .description = "Help", .group = "App" },
    }, .column_width = 18, .key_width = 11, .is_open = true };
    const expectRender = @import("../testing.zig").expectRender;
    try expectRender(testing.allocator, 22, 8, help,
        \\╭ Keys ──────────────╮
        \\│ App                │
        \\│ q / ctrl+c Quit    │
        \\│ ?          Help    │
        \\│                    │
        \\│ Move               │
        \\│ up         Up      │
        \\╰────────────────────╯
    );
    try expectRender(testing.allocator, 40, 5, help,
        \\╭ Keys ────────────────────────────────╮
        \\│ App                                  │
        \\│ q / ctrl+c Quit   Move               │
        \\│ ?          Help   up         Up      │
        \\╰──────────────────────────────────────╯
    );
    const small: Rect = .init(0, 0, 22, 5);
    _ = help.handleKey(.{ .code = .end }, small);
    try testing.expectEqual(3, help.offset);
    try testing.expect(help.handleKey(.{ .code = .escape }, small));
    try testing.expect(!help.handleKey(.{ .code = .escape }, small));
    help.is_open = true;
    for (0..12) |w| for (0..6) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        help.render(buf.area, &buf);
    };
}
