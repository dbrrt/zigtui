//! `SlashMenu`: a completion popup for `/commands` and `@mentions` typed in a
//! prompt composer.

const Block = @import("block.zig").Block;
const BorderSet = @import("block.zig").BorderSet;
const Viewport = @import("../viewport.zig").Viewport;
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const fuzzy = @import("../fuzzy.zig");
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

pub const SlashItem = struct {
    name: []const u8,
    /// Optional argument hint such as `<path>` or `[model]`.
    args: []const u8 = "",
    description: []const u8 = "",
    /// Leading trigger character (`/` or `@`).
    prefix: u8 = '/',
};

pub const max_matches = 64;

pub const SlashMenu = struct {
    items: []const SlashItem = &.{},
    /// Text after the trigger, or including the trigger (`"/co"` or `"co"`).
    query: []const u8 = "",
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    is_open: bool = true,
    focused: bool = true,
    max_rows: u16 = 6,
    borders: BorderSet = .rounded,
    style: Style = .{},
    key_style: Style = Style.default.withFg(.cyan).withBold(),
    description_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Index into `items` of the command chosen by the user, once.
    pub fn takePicked(self: *SlashMenu) ?usize {
        defer self.picked = null;
        return self.picked;
    }

    fn cleanQuery(self: *const SlashMenu) struct { trigger: ?u8, needle: []const u8 } {
        if (self.query.len > 0 and (self.query[0] == '/' or self.query[0] == '@')) {
            return .{ .trigger = self.query[0], .needle = self.query[1..] };
        }
        return .{ .trigger = null, .needle = self.query };
    }

    fn collectMatches(self: *const SlashMenu, out: *[max_matches]usize) []usize {
        const q = self.cleanQuery();
        var scores: [max_matches]i32 = undefined;
        var len: usize = 0;
        for (self.items, 0..) |item, idx| {
            if (q.trigger) |trig| if (item.prefix != trig) continue;
            // Without anything typed they stay in their order.
            const m: fuzzy.Match = if (q.needle.len == 0) .{} else fuzzy.match(q.needle, item.name) orelse continue;
            if (len < max_matches) {
                var pos = len;
                while (pos > 0 and m.score > scores[pos - 1]) : (pos -= 1) {
                    out[pos] = out[pos - 1];
                    scores[pos] = scores[pos - 1];
                }
                out[pos] = idx;
                scores[pos] = m.score;
                len += 1;
            }
        }
        return out[0..len];
    }

    pub fn matchCount(self: SlashMenu) usize {
        var indices: [max_matches]usize = undefined;
        return self.collectMatches(&indices).len;
    }

    fn box(self: *const SlashMenu) Block {
        return .{ .borders = self.borders, .style = self.border_style.over(self.style) };
    }

    /// Preferred height, including borders.
    pub fn height(self: SlashMenu) u16 {
        if (!self.is_open) return 0;
        const count = @max(self.matchCount(), 1);
        const rows: u16 = @intCast(@min(count, @max(self.max_rows, 1)));
        return rows +| 2;
    }

    /// Up/Down navigate, Enter/Tab accept, Escape closes.
    pub fn handleKey(self: *SlashMenu, key: Key, area: Rect) bool {
        if (!self.focused or !self.is_open) return false;
        if (key.is(.escape)) {
            self.is_open = false;
            return true;
        }
        var indices: [max_matches]usize = undefined;
        const matches = self.collectMatches(&indices);
        if (matches.len == 0) return false;

        const inner = self.box().innerArea(area);
        const cur = @min(self.selected, matches.len - 1);
        if (key.is(.enter) or key.is(.tab)) {
            self.picked = matches[cur];
            return true;
        }
        const move = Viewport.Move.fromKey(key) orelse return false;
        const v: Viewport = .{ .total = matches.len, .height = inner.height, .offset = self.offset };
        self.selected = v.moved(cur, move);
        self.offset = v.reveal(self.selected);
        return true;
    }

    /// Clicking an entry chooses it; the wheel scrolls.
    pub fn handleMouse(self: *SlashMenu, event: MouseEvent, area: Rect) bool {
        if (!self.is_open) return false;
        const inner = self.box().innerArea(area);
        if (!inner.contains(event.position())) return false;
        var indices: [max_matches]usize = undefined;
        const matches = self.collectMatches(&indices);
        if (matches.len == 0) return false;

        const v: Viewport = .{ .total = matches.len, .height = inner.height, .offset = @min(self.offset, matches.len -| inner.height) };
        if (event.scrolled(v.offset, v.maxOffset())) |to| {
            self.offset = to;
            return true;
        }
        if (!event.isLeft(.press)) return false;
        const row = v.rowAt(inner, event.position()) orelse return false;
        self.selected = row;
        self.picked = matches[row];
        return true;
    }

    pub fn render(self: SlashMenu, area: Rect, buf: *Buffer) void {
        if (!self.is_open or area.isEmpty()) return;
        const frame = self.box();
        frame.render(area, buf);
        const inner = frame.innerArea(area);
        if (inner.isEmpty()) return;
        buf.fill(inner, " ", self.style);

        var indices: [max_matches]usize = undefined;
        const matches = self.collectMatches(&indices);
        if (matches.len == 0) {
            _ = buf.setString(inner.x, inner.y, "No matching command", inner.width, self.description_style.over(self.style));
            return;
        }

        const cur = @min(self.selected, matches.len - 1);
        const v: Viewport = .{ .total = matches.len, .height = inner.height, .offset = @min(self.offset, matches.len -| inner.height) };
        const offset = v.offset;

        var name_col: u16 = 6;
        for (matches) |idx| {
            const item = self.items[idx];
            const w = 1 +| text.width(item.name) +| (if (item.args.len > 0) 1 +| text.width(item.args) else 0);
            name_col = @max(name_col, @min(w, inner.width / 2));
        }

        for (0..inner.height) |k| {
            const m_idx = offset + k;
            if (m_idx >= matches.len) break;
            const item = self.items[matches[m_idx]];
            const row: Rect = .init(inner.x, inner.y + @as(u16, @intCast(k)), inner.width, 1);
            const is_sel = m_idx == cur and self.focused;
            const base = if (is_sel) self.selected_style.over(self.style) else self.style;
            buf.fill(row, " ", base);

            const trig = [_]u8{item.prefix};
            var x = buf.setString(row.x, row.y, &trig, row.width, self.key_style.over(base));
            x = buf.setString(x, row.y, item.name, row.right() - x, self.key_style.over(base));
            if (item.args.len > 0 and x + 1 < row.right()) {
                x = buf.setString(x + 1, row.y, item.args, row.right() - x - 1, self.description_style.over(base));
            }
            const desc_x = @max(x +| 2, row.x +| name_col +| 2);
            if (item.description.len > 0 and desc_x < row.right()) {
                (Content{ .text = item.description }).draw(.init(desc_x, row.y, row.right() - desc_x, 1), buf, self.description_style.over(base), .left, "…");
            }
        }
    }
};

const testing = std.testing;

test "slash menu filters commands and picks by Enter or click" {
    var menu: SlashMenu = .{
        .items = &.{
            .{ .name = "compact", .description = "Summarize history" },
            .{ .name = "clear", .description = "Start a fresh chat" },
            .{ .name = "model", .args = "<name>", .description = "Switch model" },
        },
        .query = "/c",
    };
    try testing.expectEqual(2, menu.matchCount());
    const area: Rect = .init(0, 0, 36, 4);
    try testing.expect(menu.handleKey(.{ .code = .down }, area));
    try testing.expect(menu.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(1, menu.takePicked());
    try testing.expect(menu.handleKey(.{ .code = .escape }, area));
    try testing.expect(!menu.is_open);
}

test "nothing typed keeps the order" {
    const menu: SlashMenu = .{ .items = &.{ .{ .name = "a-rather-long-name" }, .{ .name = "b" } }, .query = "/" };
    var indices: [max_matches]usize = undefined;
    try testing.expectEqualSlices(usize, &.{ 0, 1 }, menu.collectMatches(&indices));
}

test "every size" {
    const menu: SlashMenu = .{
        .items = &.{
            .{ .name = "review", .args = "[branch]", .description = "Review changes" },
            .{ .name = "orders.zig", .prefix = '@', .description = "src/orders.zig" },
        },
    };
    for (0..18) |w| for (0..7) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        menu.render(buf.area, &buf);
    };
}
