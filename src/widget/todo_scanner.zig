//! `TodoScanner`: `TODO`, `FIXME`, `HACK`, and `NOTE` comments found across a
//! codebase with their file, line, and Enter to jump to them.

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

pub const TodoComment = struct {
    kind: enum { todo, fixme, hack, note } = .todo,
    text: []const u8,
    file: []const u8 = "",
    line: u32 = 0,
    author: []const u8 = "",
};

pub const TodoScanner = struct {
    items: []const TodoComment = &.{},
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No TODO comments",
    focused: bool = true,
    style: Style = .{},
    todo_style: Style = Style.default.withFg(.cyan),
    fixme_style: Style = Style.default.withFg(.red).withBold(),
    hack_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Comment the user asked to jump to, once.
    pub fn takePicked(self: *TodoScanner) ?usize {
        return rows.take(&self.picked);
    }

    pub fn handleKey(self: *TodoScanner, key: Key, area: Rect) bool {
        return rows.pickKey(self, key, "picked", self.items.len, area.height);
    }

    pub fn handleMouse(self: *TodoScanner, event: MouseEvent, area: Rect) bool {
        return rows.pickMouse(self, event, "picked", area, self.items.len);
    }

    pub fn render(self: TodoScanner, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.items.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }
        var it = rows.visible(self, self.items.len, area);
        while (it.next()) |row| {
            const item = self.items[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.items.len - 1), buf);
            const meta = self.meta_style.over(base);
            const tag, const tag_st = switch (item.kind) {
                .fixme => .{ "! FIXME", self.fixme_style.over(base) },
                .hack => .{ "~ HACK ", self.hack_style.over(base) },
                .todo => .{ "• TODO ", self.todo_style.over(base) },
                .note => .{ "· NOTE ", meta },
            };
            var rest = rows.column(row.rect, tag, 7, tag_st, buf);
            if (item.file.len > 0) {
                var loc_buf: [128]u8 = undefined;
                const loc = if (item.line > 0)
                    std.fmt.bufPrint(&loc_buf, "{s}:{d}", .{ item.file, item.line }) catch item.file
                else
                    item.file;
                rest = rows.right(rest, loc, 10, meta, buf);
            }
            if (item.author.len > 0) rest = rows.right(rest, item.author, 12, meta, buf);
            rows.cut(rest, item.text, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "todo tags, locations and picking" {
    var list: TodoScanner = .{ .items = &.{
        .{ .kind = .fixme, .text = "guard empty order", .file = "pay.zig", .line = 19 },
        .{ .kind = .todo, .text = "add tea pairings", .file = "menu.zig", .line = 42, .author = "ken" },
    } };
    try expectRender(testing.allocator, 48, 2, list,
        \\! FIXME guard empty order             pay.zig:19
        \\• TODO  add tea pairings         ken menu.zig:42
    );
    const area: Rect = .init(0, 0, 48, 2);
    try testing.expect(list.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(usize, 0), list.takePicked().?);
    try expectRender(testing.allocator, 0, 0, list, "");
    try expectRender(testing.allocator, 1, 1, TodoScanner{}, "N");
}
