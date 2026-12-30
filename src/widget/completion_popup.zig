//! `CompletionPopup`: what the word at the cursor could become, best match
//! first, with the documentation of the selected entry at the side.

const Block = @import("block.zig").Block;
const BorderSet = @import("block.zig").BorderSet;
const fuzzy = @import("../fuzzy.zig");
const rich = @import("../rich.zig");
const text = @import("../text.zig");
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
pub const CompletionItem = struct {
    label: []const u8,
    kind: Kind = .text,
    /// A type or signature, at the right.
    detail: []const u8 = "",
    documentation: []const u8 = "",

    pub const Kind = enum {
        text,
        function,
        variable,
        field,
        type,
        keyword,
        constant,
        module,
        snippet,

        fn letter(self: Kind) []const u8 {
            return switch (self) {
                .text => "t",
                .function => "f",
                .variable => "v",
                .field => ".",
                .type => "T",
                .keyword => "k",
                .constant => "c",
                .module => "m",
                .snippet => "s",
            };
        }
    };
};

/// More matches than this are not shown.
pub const max_matches = 128;

pub const CompletionPopup = struct {
    items: []const CompletionItem = &.{},
    /// What was typed of the word.
    query: []const u8 = "",
    /// Counted among the matches.
    selected: usize = 0,
    offset: usize = 0,
    /// Index into `items`, see `takePicked`.
    picked: ?usize = null,
    is_open: bool = true,
    focused: bool = true,
    /// The documentation needs at least 40 columns in all.
    show_documentation: bool = true,
    max_rows: u16 = 8,
    borders: BorderSet = .rounded,
    style: Style = .{},
    border_style: Style = Style.default.withDim(),
    kind_style: Style = Style.default.withFg(.cyan),
    detail_style: Style = Style.default.withDim(),
    match_style: Style = Style.default.withBold().withUnderline(),
    selected_style: Style = Style.default.withReverse(),

    /// The entry to insert, once.
    pub fn takePicked(self: *CompletionPopup) ?usize {
        defer self.picked = null;
        return self.picked;
    }

    fn box(self: CompletionPopup) Block {
        return .{ .borders = self.borders, .style = self.border_style.over(self.style) };
    }

    /// Rows to give it, with the borders. 0 when there is nothing to show.
    pub fn height(self: CompletionPopup) u16 {
        var storage: [max_matches]usize = undefined;
        const n = rows.ranked(self.query, self.items, "label", &storage).len;
        if (!self.is_open or n == 0) return 0;
        return @as(u16, @intCast(@min(n, @max(self.max_rows, 1)))) + 2;
    }

    fn listArea(self: CompletionPopup, area: Rect) Rect {
        const inner = self.box().innerArea(area);
        if (!self.show_documentation or inner.width < 38) return inner;
        for (self.items) |item| {
            if (item.documentation.len > 0) return .init(inner.x, inner.y, inner.width / 2, inner.height);
        }
        return inner;
    }

    /// Up and Down move, Enter and Tab pick, and Escape closes. Other keys
    /// are left for the editor.
    pub fn handleKey(self: *CompletionPopup, key: Key, area: Rect) bool {
        if (!self.focused or !self.is_open) return false;
        if (key.is(.escape)) {
            self.is_open = false;
            return true;
        }
        var storage: [max_matches]usize = undefined;
        const matches = rows.ranked(self.query, self.items, "label", &storage);
        if (matches.len == 0) return false;
        if (key.is(.enter) or key.is(.tab)) {
            self.picked = matches[@min(self.selected, matches.len - 1)];
            return true;
        }
        // Home and End belong to the line that is being edited.
        if (key.is(.home) or key.is(.end)) return false;
        return rows.handleKey(self, key, matches.len, self.listArea(area).height);
    }

    /// A click picks an entry, and the wheel scrolls.
    pub fn handleMouse(self: *CompletionPopup, event: MouseEvent, area: Rect) bool {
        if (!self.is_open) return false;
        var storage: [max_matches]usize = undefined;
        const matches = rows.ranked(self.query, self.items, "label", &storage);
        switch (rows.handleMouse(self, event, self.listArea(area), matches.len)) {
            .none => return false,
            .scrolled => {},
            .row => |row| self.picked = matches[row],
        }
        return true;
    }

    pub fn render(self: CompletionPopup, area: Rect, buf: *Buffer) void {
        if (!self.is_open or area.isEmpty()) return;
        var storage: [max_matches]usize = undefined;
        const matches = rows.ranked(self.query, self.items, "label", &storage);
        if (matches.len == 0) return;
        const frame = self.box();
        frame.render(area, buf);
        const inner = frame.innerArea(area);
        if (inner.isEmpty()) return;
        buf.fill(inner, " ", self.style);

        const list = self.listArea(area);
        const current = @min(self.selected, matches.len - 1);
        const v = rows.viewport(self, matches.len, list.height);
        for (v.offset..@min(v.offset + list.height, matches.len), 0..) |i, k| {
            self.renderItem(self.items[matches[i]], i == current, rows.rowRect(list, k), buf);
        }
        if (list.width == inner.width) return;

        for (0..inner.height) |k| _ = buf.setString(list.right(), inner.y + @as(u16, @intCast(k)), "│", 1, frame.style);
        const side: Rect = .init(list.right() + 2, inner.y, inner.width - list.width - 2, inner.height);
        (rich.Content{ .text = self.items[matches[current]].documentation }).drawWrapped(side, buf, self.style, .left);
    }

    fn renderItem(self: CompletionPopup, item: CompletionItem, current: bool, row: Rect, buf: *Buffer) void {
        const base = if (current) self.selected_style.over(self.style) else self.style;
        buf.fill(row, " ", base);
        var rest = rows.left(row, item.kind.letter(), self.kind_style.over(base), buf);
        rest = rows.left(rest, " ", base, buf);
        const space = rows.right(rest, item.detail, @min(text.width(item.label), rest.width), self.detail_style.over(base), buf);
        rows.cut(space, item.label, base, buf);
        const marks = (fuzzy.match(self.query, item.label) orelse return).marks;
        var x = space.x;
        var it = text.graphemes(item.label);
        while (it.next()) |g| {
            if (x + g.width > space.right() -| 1 and x + g.width < space.x +| text.width(item.label)) break;
            if (g.offset < fuzzy.max_length and marks.isSet(g.offset)) buf.restyle(.init(x, row.y, g.width, 1), self.match_style);
            x += g.width;
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

const items = [_]CompletionItem{
    .{ .label = "append", .kind = .function, .detail = "!void", .documentation = "Adds one item." },
    .{ .label = "appendSlice", .kind = .function, .detail = "!void" },
    .{ .label = "capacity", .kind = .field, .detail = "usize" },
};

test "the best match is first and Enter picks it" {
    var popup: CompletionPopup = .{ .items = &items, .query = "ca" };
    const area: Rect = .init(0, 0, 22, 3);
    try testing.expectEqual(3, popup.height());
    try expectRender(testing.allocator, 22, 3, popup,
        \\╭────────────────────╮
        \\│. capacity     usize│
        \\╰────────────────────╯
    );
    try testing.expect(popup.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(2, popup.takePicked());
    try testing.expectEqual(null, popup.takePicked());
    popup.query = "zzz";
    try testing.expectEqual(0, popup.height());
    try testing.expect(!popup.handleKey(.{ .code = .enter }, area));
}

test "documentation is at the side when there is room" {
    try expectRender(testing.allocator, 44, 4, CompletionPopup{ .items = &items },
        \\╭──────────────────────────────────────────╮
        \\│f append        !void│ Adds one item.     │
        \\│f appendSlice   !void│                    │
        \\╰──────────────────────────────────────────╯
    );
}

test "a click picks and Escape closes" {
    var popup: CompletionPopup = .{ .items = &items };
    const area: Rect = .init(0, 0, 22, 5);
    try testing.expect(popup.handleMouse(.{ .col = 3, .row = 2, .button = .left, .action = .press }, area));
    try testing.expectEqual(1, popup.takePicked());
    try testing.expect(!popup.handleKey(.{ .code = .end }, area));
    try testing.expect(popup.handleKey(.{ .code = .escape }, area));
    try testing.expect(!popup.is_open);
}
