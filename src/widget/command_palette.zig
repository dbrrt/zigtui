//! `CommandPalette`: every action of an app, found by a few letters.
//!
//! ```zig
//! var storage: [64]zui.Command = undefined;
//! palette.commands = keymap.commands(&storage);
//! ```

const block = @import("block.zig");
const Filter = @import("../filter.zig").Filter;
const fuzzy = @import("../fuzzy.zig");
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

pub const Command = struct {
    /// What `takeChosen` returns.
    id: usize,
    name: []const u8,
    /// The key that does the same.
    key: []const u8 = "",
    group: []const u8 = "",
};

pub const CommandPalette = struct {
    commands: []const Command = &.{},
    is_open: bool = false,
    query: Filter = .{},
    /// Counted from the best match.
    selected: usize = 0,
    offset: usize = 0,
    chosen: ?usize = null,
    placeholder: []const u8 = "Type a command",
    max_rows: u16 = 10,
    max_width: u16 = 60,
    borders: block.BorderSet = .rounded,
    style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    match_style: Style = Style.default.withBold().withUnderline(),
    placeholder_style: Style = Style.default.withDim(),
    key_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),

    /// More than this are not looked at.
    pub const max_commands = 256;

    const Found = struct {
        index: u16,
        match: fuzzy.Match,

        fn better(_: void, a: Found, b: Found) bool {
            return a.match.score > b.match.score;
        }
    };

    pub fn open(self: *CommandPalette) void {
        self.is_open = true;
        self.query.clear();
        self.selected = 0;
        self.offset = 0;
        self.chosen = null;
    }

    /// The `id` of the command that was chosen, once.
    pub fn takeChosen(self: *CommandPalette) ?usize {
        defer self.chosen = null;
        return self.chosen;
    }

    fn find(self: *const CommandPalette, out: *[max_commands]Found) []const Found {
        var n: usize = 0;
        for (self.commands[0..@min(self.commands.len, max_commands)], 0..) |command, i| {
            const match = fuzzy.match(self.query.text(), command.name) orelse continue;
            out[n] = .{ .index = @intCast(i), .match = match };
            n += 1;
        }
        // Equal ones stay in their order.
        if (self.query.len > 0) std.mem.sort(Found, out[0..n], {}, Found.better);
        return out[0..n];
    }

    /// Where it goes, in the upper part of the screen.
    pub fn place(self: *const CommandPalette, screen: Rect) Rect {
        const width = @min(self.max_width, screen.width);
        const height = @min(self.max_rows +| 3, screen.height);
        return .init(screen.x + (screen.width - width) / 2, screen.y + (screen.height - height) / 4, width, height);
    }

    /// Letters search, Up and Down move, Enter chooses and Escape closes.
    /// Takes every key while it is open. `screen` is the area given to
    /// `render`.
    pub fn handleKey(self: *CommandPalette, key: Key, screen: Rect) bool {
        if (!self.is_open) return false;
        if (key.is(.escape)) {
            self.is_open = false;
            return true;
        }
        var storage: [max_commands]Found = undefined;
        if (key.is(.enter)) {
            const found = self.find(&storage);
            if (self.selected >= found.len) return true;
            self.chosen = self.commands[found[self.selected].index].id;
            self.is_open = false;
        } else if (self.query.handleKey(key)) {
            self.selected = 0;
            self.offset = 0;
        } else if (Viewport.Move.fromKey(key)) |move| {
            const view: Viewport = .{ .total = self.find(&storage).len, .height = self.place(screen).height -| 3, .offset = self.offset };
            self.selected = view.moved(self.selected, move);
            self.offset = view.reveal(self.selected);
        }
        return true;
    }

    /// A left press chooses, or closes when it is elsewhere. The wheel
    /// scrolls. Returns whether the event was consumed.
    pub fn handleMouse(self: *CommandPalette, event: MouseEvent, screen: Rect) bool {
        if (!self.is_open) return false;
        const area = self.place(screen);
        var storage: [max_commands]Found = undefined;
        const found = self.find(&storage);
        const rows: Rect = .init(area.x, area.y + @min(2, area.height), area.width, area.height -| 3);
        const view: Viewport = .{ .total = found.len, .height = rows.height, .offset = self.offset };
        if (event.scrolled(self.offset, view.maxOffset())) |offset| {
            self.offset = offset;
        } else if (event.isLeft(.press)) {
            if (view.rowAt(rows, event.position())) |i| {
                self.chosen = self.commands[found[i].index].id;
                self.is_open = false;
            } else if (!area.contains(event.position())) self.is_open = false;
        }
        return true;
    }

    /// Where to put the terminal's cursor.
    pub fn cursorPosition(self: *const CommandPalette, screen: Rect) ?geometry.Position {
        const area = self.place(screen);
        if (!self.is_open or area.width < 5 or area.height < 3) return null;
        return .{ .x = @min(area.x + 2 + text.width(self.query.text()), area.right() - 2), .y = area.y + 1 };
    }

    pub fn render(self: CommandPalette, screen: Rect, buf: *Buffer) void {
        const area = self.place(screen);
        if (!self.is_open or area.width < 5 or area.height < 3) return;
        buf.fill(area, " ", self.style);
        (block.Block{ .borders = self.borders, .style = self.border_style.over(self.style) }).render(area, buf);
        const input: Rect = .init(area.x + 2, area.y + 1, area.width - 4, 1);
        if (self.query.len == 0) {
            (Content{ .text = self.placeholder }).draw(input, buf, self.placeholder_style.over(self.style), .left, "…");
        } else _ = buf.setString(input.x, input.y, self.query.text(), input.width, self.style);

        var storage: [max_commands]Found = undefined;
        const found = self.find(&storage);
        const height = area.height - 3;
        for (found[@min(self.offset, found.len)..@min(self.offset +| height, found.len)], 0..) |item, k| {
            const row: Rect = .init(area.x + 1, area.y + 2 + @as(u16, @intCast(k)), area.width - 2, 1);
            self.renderCommand(self.commands[item.index], item.match, self.offset +| k == self.selected, row, buf);
        }
    }

    fn renderCommand(self: CommandPalette, command: Command, match: fuzzy.Match, here: bool, row: Rect, buf: *Buffer) void {
        const st = if (here) self.selected_style.over(self.style) else self.style;
        if (here) buf.fill(row, " ", st);
        const key_width = text.width(command.key);
        const shows_key = key_width > 0 and key_width + 8 < row.width;
        if (shows_key) _ = buf.setString(row.right() - 1 - key_width, row.y, command.key, key_width, if (here) st else self.key_style.over(self.style));
        const end = row.right() - 1 - if (shows_key) key_width + 1 else 0;
        var x = row.x + 1;
        if (command.group.len > 0) {
            const dim = if (here) st else self.key_style.over(self.style);
            x = buf.setString(x, row.y, command.group, end -| x, dim);
            x = buf.setString(x, row.y, ": ", end -| x, dim);
        }
        var it = text.graphemes(command.name);
        while (it.next()) |g| {
            if (g.width == 0) continue;
            if (x + g.width > end) break;
            const marked = g.offset < fuzzy.max_length and match.marks.isSet(g.offset);
            x += buf.setCell(x, row.y, g.bytes, if (marked) self.match_style.over(st) else st);
        }
    }
};

test "commands are found, best first, and chosen" {
    const testing = std.testing;
    var palette: CommandPalette = .{ .commands = &.{
        .{ .id = 1, .name = "Transfer order" },
        .{ .id = 2, .name = "Save file", .key = "ctrl+s" },
        .{ .id = 3, .name = "Split view", .group = "View" },
    }, .max_rows = 3 };
    const screen: Rect = .init(0, 0, 28, 6);
    try testing.expect(!palette.handleKey(.{ .code = .enter }, screen));
    palette.open();
    for ("sf") |c| try testing.expect(palette.handleKey(.{ .code = .{ .char = c } }, screen));
    try @import("../testing.zig").expectRender(testing.allocator, 28, 6, palette,
        \\╭──────────────────────────╮
        \\│ sf                       │
        \\│ Save file         ctrl+s │
        \\│ Transfer order           │
        \\│                          │
        \\╰──────────────────────────╯
    );
    try testing.expect(palette.handleKey(.{ .code = .enter }, screen));
    try testing.expectEqual(2, palette.takeChosen());
    palette.open();
    try testing.expect(palette.handleMouse(.{ .col = 3, .row = 4, .button = .left, .action = .press }, screen));
    try testing.expectEqual(3, palette.takeChosen());
    palette.open();
    for (0..12) |w| for (0..7) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        palette.render(buf.area, &buf);
    };
}
