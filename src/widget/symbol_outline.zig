//! `SymbolOutline`: the functions, types and other names in a file, with the
//! one that the cursor is in marked.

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
pub const Symbol = struct {
    name: []const u8,
    kind: Kind = .function,
    /// The first line of it.
    line: usize = 0,
    /// How deep it is inside of others.
    depth: u16 = 0,
    /// Such as its type, after the name.
    detail: []const u8 = "",

    pub const Kind = enum {
        function,
        type,
        field,
        constant,
        variable,
        module,
        @"test",

        fn letter(self: Kind) []const u8 {
            return switch (self) {
                .function => "f",
                .type => "T",
                .field => ".",
                .constant => "c",
                .variable => "v",
                .module => "m",
                .@"test" => "t",
            };
        }
    };
};

pub const SymbolOutline = struct {
    /// In the order of their lines.
    symbols: []const Symbol = &.{},
    /// Where the cursor of the editor is.
    line: ?usize = null,
    selected: usize = 0,
    offset: usize = 0,
    opened: ?usize = null,
    focused: bool = true,
    show_lines: bool = true,
    empty_text: []const u8 = "No symbols",
    style: Style = .{},
    kind_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),
    guide_style: Style = Style.default.withDim(),
    current_style: Style = Style.default.withBold(),
    selected_style: Style = Style.default.withReverse(),

    /// The symbol to go to, once.
    pub fn takeOpened(self: *SymbolOutline) ?usize {
        defer self.opened = null;
        return self.opened;
    }

    /// The symbol that `line` is in: the last one that starts before.
    pub fn current(self: SymbolOutline) ?usize {
        const line = self.line orelse return null;
        var found: ?usize = null;
        for (self.symbols, 0..) |symbol, i| {
            if (symbol.line > line) break;
            found = i;
        }
        return found;
    }

    /// Selects the symbol that `line` is in, for an outline that goes along
    /// with the editor.
    pub fn follow(self: *SymbolOutline, area: Rect) void {
        self.selected = self.current() orelse return;
        self.offset = rows.viewport(self, self.symbols.len, area.height).reveal(self.selected);
    }

    /// The arrow and paging keys move, and Enter opens.
    pub fn handleKey(self: *SymbolOutline, key: Key, area: Rect) bool {
        if (!self.focused or self.symbols.len == 0) return false;
        if (key.is(.enter)) {
            self.opened = @min(self.selected, self.symbols.len - 1);
            return true;
        }
        return rows.handleKey(self, key, self.symbols.len, area.height);
    }

    /// A click opens a symbol, and the wheel scrolls.
    pub fn handleMouse(self: *SymbolOutline, event: MouseEvent, area: Rect) bool {
        switch (rows.handleMouse(self, event, area, self.symbols.len)) {
            .none => return false,
            .scrolled => {},
            .row => |row| self.opened = row,
        }
        return true;
    }

    pub fn render(self: SymbolOutline, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const total = self.symbols.len;
        if (total == 0) return rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
        const v = rows.viewport(self, total, area.height);
        const inside = self.current();
        for (v.offset..@min(v.offset + area.height, total), 0..) |i, k| {
            const symbol = self.symbols[i];
            const row = rows.rowRect(area, k);
            const base = if (self.focused and i == @min(self.selected, total - 1)) self.selected_style.over(self.style) else self.style;
            buf.fill(row, " ", base);
            var rest = rows.left(row, if (inside == i) "▸" else " ", self.current_style.over(base), buf);
            // Deep ones keep half of the width for their name.
            for (0..@min(symbol.depth, area.width / 4)) |_| rest = rows.left(rest, "│ ", self.guide_style.over(base), buf);
            rest = rows.left(rest, symbol.kind.letter(), self.kind_style.over(base), buf);
            rest = rows.left(rest, " ", base, buf);
            if (self.show_lines) {
                var scratch: [24]u8 = undefined;
                const number = std.fmt.bufPrint(&scratch, "{d}", .{symbol.line}) catch unreachable;
                rest = rows.right(rest, number, 6, self.meta_style.over(base), buf);
            }
            const name_style = if (inside == i) self.current_style.over(base) else base;
            const fits = text.width(symbol.name) < rest.width;
            rows.cut(rest, symbol.name, name_style, buf);
            if (!fits or symbol.detail.len == 0) continue;
            const used = text.width(symbol.name) + 1;
            rows.cut(.init(rest.x + used, rest.y, rest.width - used, 1), symbol.detail, self.meta_style.over(base), buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

const symbols = [_]Symbol{
    .{ .name = "Order", .kind = .type, .line = 3 },
    .{ .name = "table", .kind = .field, .line = 4, .depth = 1, .detail = "u8" },
    .{ .name = "cook", .line = 12, .depth = 1 },
    .{ .name = "main", .line = 30 },
};

test "the symbol at the cursor is marked" {
    var outline: SymbolOutline = .{ .symbols = &symbols, .line = 20 };
    try testing.expectEqual(2, outline.current());
    try expectRender(testing.allocator, 20, 4, outline,
        \\ T Order           3
        \\ │ . table u8      4
        \\▸│ f cook         12
        \\ f main           30
    );
    outline.follow(.init(0, 0, 20, 2));
    try testing.expectEqual(1, outline.offset);
    outline.line = 1;
    try testing.expectEqual(null, outline.current());
}

test "opening" {
    var outline: SymbolOutline = .{ .symbols = &symbols };
    const area: Rect = .init(0, 0, 20, 2);
    _ = outline.handleKey(.{ .code = .end }, area);
    _ = outline.handleKey(.{ .code = .enter }, area);
    try testing.expectEqual(3, outline.takeOpened());
    try testing.expect(outline.handleMouse(.{ .col = 0, .row = 0, .button = .left, .action = .press }, area));
    try testing.expectEqual(2, outline.takeOpened());
}

test "every size" {
    for (0..16) |w| for (0..5) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        (SymbolOutline{ .symbols = &symbols, .line = 5 }).render(buf.area, &buf);
    };
}
