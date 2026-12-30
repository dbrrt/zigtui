//! `SnippetPicker`: code template picker with trigger prefix, description,
//! and a live preview pane highlighting `$1` tab-stop placeholders.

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

pub const CodeSnippet = struct {
    prefix: []const u8,
    description: []const u8 = "",
    body: []const u8,
};

pub const SnippetPicker = struct {
    snippets: []const CodeSnippet = &.{},
    show_preview: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No snippets",
    focused: bool = true,
    style: Style = .{},
    prefix_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    tabstop_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    code_style: Style = .{},
    border_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Snippet index chosen with Enter or double-click, once.
    pub fn takePicked(self: *SnippetPicker) ?usize {
        return rows.take(&self.picked);
    }

    fn listHeight(self: SnippetPicker, height: u16) u16 {
        if (!self.show_preview or height < 4) return height;
        return @max(@as(u16, 1), height / 2);
    }

    pub fn handleKey(self: *SnippetPicker, key: Key, area: Rect) bool {
        return rows.pickKey(self, key, "picked", self.snippets.len, self.listHeight(area.height));
    }

    pub fn handleMouse(self: *SnippetPicker, event: MouseEvent, area: Rect) bool {
        const list_area: Rect = .init(area.x, area.y, area.width, self.listHeight(area.height));
        return rows.pickMouse(self, event, "picked", list_area, self.snippets.len);
    }

    pub fn render(self: SnippetPicker, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.snippets.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const list_h = self.listHeight(area.height);
        const list_area: Rect = .init(area.x, area.y, area.width, list_h);
        const pref_w = @max(@as(u16, 4), rows.widest(self.snippets, "prefix", @min(@as(u16, 14), area.width / 2)));

        const cur = @min(self.selected, self.snippets.len - 1);
        var it = rows.visible(self, self.snippets.len, list_area);
        while (it.next()) |row| {
            const snip = self.snippets[row.index];
            const current = row.index == cur;
            const base = rows.start(self, row.rect, current, buf);
            const rest = rows.column(row.rect, snip.prefix, pref_w, self.prefix_accent_style.over(base), buf);
            rows.cut(rest, snip.description, self.meta_style.over(base), buf);
        }

        if (!self.show_preview or area.height < 4 or list_h >= area.height) return;

        const sep_row = rows.rowRect(area, list_h);
        buf.fill(sep_row, "─", self.border_style.over(self.style));

        const preview = rows.below(area, list_h + 1);
        if (preview.isEmpty()) return;

        var lines = std.mem.splitScalar(u8, self.snippets[cur].body, '\n');
        var py: usize = 0;
        while (py < preview.height) : (py += 1) {
            const line = lines.next() orelse break;
            self.drawSnippetLine(rows.rowRect(preview, py), line, buf);
        }
    }

    fn drawSnippetLine(self: SnippetPicker, row: Rect, line: []const u8, buf: *Buffer) void {
        var r = row;
        const code_st = self.code_style.over(self.style);
        const stop_st = self.tabstop_warning_style.over(self.style);
        var i: usize = 0;
        while (i < line.len and !r.isEmpty()) {
            if (line[i] == '$' and i + 1 < line.len and std.ascii.isDigit(line[i + 1])) {
                var end = i + 2;
                while (end < line.len and std.ascii.isDigit(line[end])) : (end += 1) {}
                r = rows.left(r, line[i..end], stop_st, buf);
                i = end;
            } else if (std.mem.startsWith(u8, line[i..], "${")) {
                if (std.mem.indexOfScalarPos(u8, line, i + 2, '}')) |close| {
                    r = rows.left(r, line[i .. close + 1], stop_st, buf);
                    i = close + 1;
                    continue;
                }
                r = rows.left(r, line[i .. i + 1], code_st, buf);
                i += 1;
            } else {
                const next_dollar = std.mem.indexOfScalarPos(u8, line, i, '$') orelse line.len;
                r = rows.left(r, line[i..next_dollar], code_st, buf);
                i = next_dollar;
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "snippet picker renders trigger list and highlights tab stops in preview" {
    var picker: SnippetPicker = .{
        .snippets = &.{
            .{ .prefix = "test", .description = "unit test block", .body = "test \"$1\" {\n    $2\n}" },
            .{ .prefix = "errd", .description = "errdefer cleanup", .body = "errdefer $1;" },
        },
    };
    try expectRender(
        testing.allocator,
        30,
        6,
        picker,
        \\test unit test block
        \\errd errdefer cleanup
        \\
        \\──────────────────────────────
        \\test "$1" {
        \\    $2
        ,
    );
    const area: Rect = .init(0, 0, 30, 6);
    try testing.expect(picker.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(usize, 0), picker.takePicked().?);
    try expectRender(testing.allocator, 0, 0, picker, "");
    try expectRender(testing.allocator, 1, 1, SnippetPicker{}, "N");
}
