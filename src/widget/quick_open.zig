//! `QuickOpen`: fuzzy file, symbol, and line picker overlay (`Ctrl+P`) with
//! matched-character highlighting, relative path display, and mode prefix
//! detection (`>` commands, `@` symbols, `:` go-to-line).

const std = @import("std");
const block = @import("block.zig");
const Filter = @import("../filter.zig").Filter;
const fuzzy = @import("../fuzzy.zig");
const Viewport = @import("../viewport.zig").Viewport;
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

pub const QuickOpenMode = enum {
    files,
    commands,
    symbols,
    line,
};

pub const QuickOpenItem = struct {
    /// Returned by `takeOpened`.
    id: usize,
    name: []const u8,
    /// Relative directory or container label shown muted beside `name`.
    path: []const u8 = "",
    badge: []const u8 = "",
    recent: bool = false,
};

pub const QuickOpen = struct {
    items: []const QuickOpenItem = &.{},
    is_open: bool = false,
    query: Filter = .{},
    selected: usize = 0,
    offset: usize = 0,
    opened: ?usize = null,
    placeholder: []const u8 = "Go to file... (> cmd, @ sym, : line)",
    max_rows: u16 = 10,
    max_width: u16 = 64,
    borders: block.BorderSet = .rounded,
    focused: bool = true,
    style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    match_style: Style = Style.default.withFg(.cyan).withBold().withUnderline(),
    path_style: Style = Style.default.withDim(),
    badge_style: Style = Style.default.withFg(.yellow),
    placeholder_style: Style = Style.default.withDim(),
    mode_style: Style = Style.default.withFg(.cyan).withBold(),
    border_style: Style = Style.default.withDim(),

    pub const max_items = 256;

    const Found = struct {
        index: u16,
        match: fuzzy.Match,

        fn better(_: void, a: Found, b: Found) bool {
            return a.match.score > b.match.score;
        }
    };

    pub fn open(self: *QuickOpen) void {
        self.is_open = true;
        self.query.clear();
        self.selected = 0;
        self.offset = 0;
        self.opened = null;
    }

    /// Returns the `id` of the chosen item, once.
    pub fn takeOpened(self: *QuickOpen) ?usize {
        return rows.take(&self.opened);
    }

    /// Active mode inferred from the leading prefix character (`>`, `@`, `:`).
    pub fn mode(self: *const QuickOpen) QuickOpenMode {
        const q = self.query.text();
        if (q.len == 0) return .files;
        return switch (q[0]) {
            '>' => .commands,
            '@' => .symbols,
            ':' => .line,
            else => .files,
        };
    }

    fn effectiveQuery(self: *const QuickOpen) []const u8 {
        const q = self.query.text();
        if (q.len == 0) return q;
        return switch (q[0]) {
            '>', '@', ':' => std.mem.trimStart(u8, q[1..], " "),
            else => q,
        };
    }

    fn find(self: *const QuickOpen, out: *[max_items]Found) []const Found {
        const q = self.effectiveQuery();
        var n: usize = 0;
        for (self.items[0..@min(self.items.len, max_items)], 0..) |item, i| {
            var m = fuzzy.match(q, item.name) orelse blk: {
                if (item.path.len == 0) continue;
                break :blk fuzzy.match(q, item.path) orelse continue;
            };
            if (item.recent and q.len == 0) m.score += 5;
            out[n] = .{ .index = @intCast(i), .match = m };
            n += 1;
        }
        if (q.len > 0) std.mem.sort(Found, out[0..n], {}, Found.better);
        return out[0..n];
    }

    fn boxRect(self: QuickOpen, area: Rect) Rect {
        if (area.isEmpty()) return .init(area.x, area.y, 0, 0);
        const w: u16 = @min(area.width, @max(@as(u16, 1), self.max_width));
        const desired_h: u16 = @min(self.max_rows, @as(u16, @intCast(@min(self.items.len, std.math.maxInt(u16))))) +| 4;
        const h: u16 = @min(area.height, @max(@as(u16, 1), desired_h));
        const x = area.x + (area.width - w) / 2;
        return .init(x, area.y, w, h);
    }

    fn listRect(self: QuickOpen, box: Rect) Rect {
        const inner = (block.Block{ .borders = self.borders }).innerArea(box);
        return rows.below(inner, 2);
    }

    pub fn handleKey(self: *QuickOpen, key: Key) bool {
        if (!self.is_open or !self.focused) return false;
        if (key.is(.escape)) {
            self.is_open = false;
            return true;
        }

        var scratch: [max_items]Found = undefined;
        const found = self.find(&scratch);

        if (key.is(.enter)) {
            if (found.len > 0) {
                const cur = @min(self.selected, found.len - 1);
                self.opened = self.items[found[cur].index].id;
            }
            self.is_open = false;
            return true;
        }
        if (key.is(.up) or key.matches('p', .{ .ctrl = true })) {
            if (found.len > 0) {
                const cur = @min(self.selected, found.len - 1);
                self.selected = cur -| 1;
                const vp: Viewport = .{ .total = found.len, .height = self.max_rows, .offset = self.offset };
                self.offset = vp.reveal(self.selected);
            }
            return true;
        }
        if (key.is(.down) or key.matches('n', .{ .ctrl = true })) {
            if (found.len > 0) {
                const cur = @min(self.selected, found.len - 1);
                self.selected = @min(cur + 1, found.len - 1);
                const vp: Viewport = .{ .total = found.len, .height = self.max_rows, .offset = self.offset };
                self.offset = vp.reveal(self.selected);
            }
            return true;
        }
        if (self.query.handleKey(key)) {
            self.selected = 0;
            self.offset = 0;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *QuickOpen, event: MouseEvent, area: Rect) bool {
        if (!self.is_open or area.isEmpty()) return false;
        const box = self.boxRect(area);
        if (!box.contains(event.position())) {
            if (event.isLeft(.press)) {
                self.is_open = false;
                return true;
            }
            return false;
        }

        var scratch: [max_items]Found = undefined;
        const found = self.find(&scratch);
        const list = self.listRect(box);
        const hit = rows.handleMouse(self, event, list, found.len);
        if (hit == .row) {
            self.opened = self.items[found[hit.row].index].id;
            self.is_open = false;
        }
        return hit != .none or event.isLeft(.press);
    }

    fn modeTag(m: QuickOpenMode) []const u8 {
        return switch (m) {
            .files => "FILE",
            .commands => "CMD ",
            .symbols => "SYM ",
            .line => "LINE",
        };
    }

    /// Where to put the terminal's cursor when QuickOpen is open.
    pub fn cursorPosition(self: *const QuickOpen, area: Rect) ?geometry.Position {
        if (!self.is_open or !self.focused or area.isEmpty()) return null;
        const box = self.boxRect(area);
        if (box.isEmpty()) return null;
        const inner = (block.Block{ .borders = self.borders }).innerArea(box);
        if (inner.width <= 6 or inner.height == 0) return null;
        const start_x = inner.x + 5; // 4-char modeTag + 1 space
        return .{
            .x = @min(start_x + text.width(self.query.text()), inner.right() - 1),
            .y = inner.y,
        };
    }

    pub fn render(self: QuickOpen, area: Rect, buf: *Buffer) void {
        if (!self.is_open or area.isEmpty()) return;
        const box = self.boxRect(area);
        if (box.isEmpty()) return;

        buf.fill(box, " ", self.style);
        const frame: block.Block = .{
            .borders = self.borders,
            .style = self.border_style.over(self.style),
        };
        frame.render(box, buf);

        const inner = frame.innerArea(box);
        if (inner.isEmpty()) return;

        // Input row.
        var input_row = rows.rowRect(inner, 0);
        input_row = rows.left(input_row, modeTag(self.mode()), self.mode_style.over(self.style), buf);
        input_row = rows.left(input_row, " ", self.style, buf);
        if (self.query.len > 0) {
            rows.cut(input_row, self.query.text(), self.style, buf);
        } else {
            rows.cut(input_row, self.placeholder, self.placeholder_style.over(self.style), buf);
        }

        if (inner.height < 2) return;
        buf.fill(rows.rowRect(inner, 1), "─", self.border_style.over(self.style));

        const list = rows.below(inner, 2);
        if (list.isEmpty()) return;

        var scratch: [max_items]Found = undefined;
        const found = self.find(&scratch);
        if (found.len == 0) {
            rows.cut(rows.rowRect(list, 0), "No matching results", self.placeholder_style.over(self.style), buf);
            return;
        }

        const sel = @min(self.selected, found.len - 1);
        const name_q = self.effectiveQuery();
        var vis = rows.visible(&self, found.len, list);
        while (vis.next()) |r| {
            const f = found[r.index];
            const item = self.items[f.index];
            const is_sel = (r.index == sel);
            const base = rows.start(&self, r.rect, is_sel, buf);
            var rem = r.rect;

            const badge = if (item.badge.len > 0) item.badge else if (item.recent) "recent" else "";
            if (badge.len > 0) {
                rem = rows.right(rem, badge, 4, self.badge_style.over(base), buf);
            }

            // Draw item name with matched characters highlighted.
            const name_match = fuzzy.match(name_q, item.name);
            var x = rem.x;
            const limit = rem.right();
            var idx: usize = 0;
            while (idx < item.name.len and x < limit) {
                const len = std.unicode.utf8ByteSequenceLength(item.name[idx]) catch 1;
                const end = @min(idx + len, item.name.len);
                const slice = item.name[idx..end];
                const cw = text.width(slice);
                if (x + cw > limit) break;
                const matched = if (name_match) |nm| idx < fuzzy.max_length and nm.marks.isSet(idx) else false;
                const st = if (matched) self.match_style.over(base) else base;
                _ = buf.setString(x, rem.y, slice, limit - x, st);
                x += cw;
                idx = end;
            }

            if (item.path.len > 0 and x + 2 < limit) {
                const path_rect = Rect.init(x + 1, rem.y, limit - (x + 1), 1);
                rows.cut(path_rect, item.path, self.path_style.over(base), buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "quick open filters files fuzzily, detects modes, and opens selection" {
    var qo: QuickOpen = .{
        .items = &.{
            .{ .id = 10, .name = "code_editor.zig", .path = "src/widget", .recent = true },
            .{ .id = 20, .name = "file_explorer.zig", .path = "src/widget" },
            .{ .id = 30, .name = "build.zig", .path = "." },
        },
    };
    qo.open();
    try testing.expect(qo.is_open);
    try testing.expectEqual(QuickOpenMode.files, qo.mode());

    // Type "ce" -> matches code_editor.zig.
    try testing.expect(qo.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(qo.handleKey(.{ .code = .{ .char = 'e' } }));
    try testing.expect(qo.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 10), qo.takeOpened());
    try testing.expect(!qo.is_open);

    // Mode detection for `@` symbols.
    qo.open();
    try testing.expect(qo.handleKey(.{ .code = .{ .char = '@' } }));
    try testing.expectEqual(QuickOpenMode.symbols, qo.mode());

    // Renders safely with wide UTF-8 names and tiny rects.
    var wide_qo: QuickOpen = .{
        .is_open = true,
        .items = &.{.{ .id = 1, .name = "設定.zig", .path = "src/日本語" }},
    };
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 40, 8));
    defer buf.deinit();
    wide_qo.render(buf.area, &buf);

    try expectRender(testing.allocator, 0, 0, qo, "");
    try expectRender(testing.allocator, 1, 1, wide_qo, "╭");
}
