//! What widgets made of rows have in common: a cursor in `selected`, the
//! first visible row in `offset`, groups that fold, and rows with text at
//! both ends.

const std = @import("std");
const buffer_mod = @import("buffer.zig");
const event_mod = @import("event.zig");
const fuzzy = @import("fuzzy.zig");
const geometry = @import("geometry.zig");
const rich = @import("rich.zig");
const style_mod = @import("style.zig");
const text = @import("text.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;
pub const Viewport = @import("viewport.zig").Viewport;

/// The rows on screen, with an offset that is not past the end.
pub fn viewport(self: anytype, total: usize, height: u16) Viewport {
    return .{ .total = total, .height = height, .offset = @min(self.offset, total -| height) };
}

/// The arrow, paging, Home and End keys move `selected` and scroll to it.
pub fn handleKey(self: anytype, key: Key, total: usize, height: u16) bool {
    const move = Viewport.Move.fromKey(key) orelse return false;
    if (total == 0) return false;
    self.selected = viewport(self, total, height).moved(@min(self.selected, total - 1), move);
    self.offset = viewport(self, total, height).reveal(self.selected);
    return true;
}

pub const Hit = union(enum) { none, scrolled, row: usize };

/// The wheel scrolls and a left press selects. `area` holds the rows only.
pub fn handleMouse(self: anytype, event: MouseEvent, area: Rect, total: usize) Hit {
    if (!area.contains(event.position())) return .none;
    const v = viewport(self, total, area.height);
    if (event.scrolled(v.offset, v.maxOffset())) |to| {
        self.offset = to;
        return .scrolled;
    }
    if (!event.isLeft(.press)) return .none;
    const row = v.rowAt(area, event.position()) orelse return .none;
    self.offset = v.offset;
    self.selected = row;
    return .{ .row = row };
}

/// `handleKey` for a list where Enter puts the row into the field `picked`.
pub fn pickKey(self: anytype, key: Key, comptime picked: []const u8, total: usize, height: u16) bool {
    if (!self.focused or total == 0) return false;
    if (!key.is(.enter)) return handleKey(self, key, total, height);
    @field(self, picked) = @min(self.selected, total - 1);
    return true;
}

/// `handleMouse` for a list where a double click puts the row into the field
/// `picked`.
pub fn pickMouse(self: anytype, event: MouseEvent, comptime picked: []const u8, area: Rect, total: usize) bool {
    const hit = handleMouse(self, event, area, total);
    if (hit == .row and event.clicks == 2) @field(self, picked) = hit.row;
    return hit != .none;
}

/// Gives what a field holds, once.
pub fn take(field: anytype) @TypeOf(field.*) {
    defer field.* = null;
    return field.*;
}

/// The rect of a row on screen.
pub fn rowRect(area: Rect, k: usize) Rect {
    return .init(area.x, area.y + @as(u16, @intCast(k)), area.width, 1);
}

/// Draws `str` and returns what is left of the row.
pub fn left(row: Rect, str: []const u8, style: Style, buf: *Buffer) Rect {
    if (row.isEmpty()) return row;
    const x = @min(buf.setString(row.x, row.y, str, row.width, style), row.right());
    return .init(x, row.y, row.right() - x, 1);
}

/// Draws `str` at the right end and returns the row without it and the gap
/// before it. It is left out when fewer than `keep` columns would remain.
pub fn right(row: Rect, str: []const u8, keep: u16, style: Style, buf: *Buffer) Rect {
    const w = text.width(str);
    if (w == 0 or row.isEmpty() or keep +| w +| 1 > row.width) return row;
    _ = buf.setString(row.right() - w, row.y, str, w, style);
    return .init(row.x, row.y, row.width - w - 1, 1);
}

/// Draws `str` in what is left of a row, with an ellipsis when it is cut.
pub fn cut(row: Rect, str: []const u8, style: Style, buf: *Buffer) void {
    if (!row.isEmpty()) (rich.Content{ .text = str }).draw(row, buf, style, .left, "…");
}

/// The visible rows from the top down, with where each one goes.
pub const Visible = struct {
    area: Rect,
    index: usize,
    end: usize,
    k: usize = 0,

    pub const Row = struct { index: usize, rect: Rect };

    pub fn next(self: *Visible) ?Row {
        if (self.index >= self.end) return null;
        defer {
            self.index += 1;
            self.k += 1;
        }
        return .{ .index = self.index, .rect = rowRect(self.area, self.k) };
    }
};

pub fn visible(self: anytype, total: usize, area: Rect) Visible {
    const v = viewport(self, total, area.height);
    return .{ .area = area, .index = v.offset, .end = @min(v.offset +| area.height, total) };
}

/// Clears a row, and returns the style that everything in it goes over.
pub fn start(self: anytype, row: Rect, current: bool, buf: *Buffer) Style {
    const base = if (current and self.focused) self.selected_style.over(self.style) else self.style;
    buf.fill(row, " ", base);
    return base;
}

/// The row without its first `n` columns.
pub fn skip(row: Rect, n: usize) Rect {
    const w: u16 = @intCast(@min(n, row.width));
    return .init(row.x + w, row.y, row.width - w, row.height);
}

/// The first `n` columns of the row.
pub fn first(row: Rect, n: usize) Rect {
    return .init(row.x, row.y, @intCast(@min(n, row.width)), row.height);
}

/// The rows below the first `n`.
pub fn below(area: Rect, n: usize) Rect {
    const h: u16 = @intCast(@min(n, area.height));
    return .init(area.x, area.y + h, area.width, area.height - h);
}

/// `left` with a format. What it writes is short.
pub fn leftFmt(row: Rect, comptime fmt: []const u8, args: anytype, style: Style, buf: *Buffer) Rect {
    var scratch: [128]u8 = undefined;
    return left(row, std.fmt.bufPrint(&scratch, fmt, args) catch return row, style, buf);
}

/// `right` with a format.
pub fn rightFmt(row: Rect, keep: u16, comptime fmt: []const u8, args: anytype, style: Style, buf: *Buffer) Rect {
    var scratch: [128]u8 = undefined;
    return right(row, std.fmt.bufPrint(&scratch, fmt, args) catch return row, keep, style, buf);
}

/// Text in a column of `width`, with a space after it. Returns the rest.
pub fn column(row: Rect, str: []const u8, width: u16, style: Style, buf: *Buffer) Rect {
    cut(first(row, width), str, style, buf);
    return skip(row, width +| 1);
}

/// Text at the right end of a column of `width`, with a space after it.
pub fn number(row: Rect, str: []const u8, width: u16, style: Style, buf: *Buffer) Rect {
    cut(skip(first(row, width), width -| text.width(str)), str, style, buf);
    return skip(row, width +| 1);
}

/// The widest `field` of the items, at most `max`.
pub fn widest(items: anytype, comptime field: []const u8, max: u16) u16 {
    var w: u16 = 0;
    for (items) |item| w = @max(w, text.width(@field(item, field)));
    return @min(w, max);
}

/// A bar over the whole row for a part of 0 to 1, with a track behind it.
pub fn bar(row: Rect, part: f64, style: Style, track: Style, buf: *Buffer) void {
    if (row.isEmpty()) return;
    buf.fill(row, "─", track);
    const share = if (part > 0) @min(part, 1) else 0;
    const cells: u16 = @intFromFloat(@round(share * @as(f64, @floatFromInt(row.width))));
    buf.fill(first(row, cells), "━", style);
}

/// Indices of the items whose `field` matches the query, the best first. All
/// of them in their order when the query is empty.
pub fn ranked(query: []const u8, items: anytype, comptime field: []const u8, out: []usize) []usize {
    var len: usize = 0;
    if (query.len == 0) {
        while (len < @min(items.len, out.len)) : (len += 1) out[len] = len;
        return out[0..len];
    }
    for (items, 0..) |item, i| {
        const score = (fuzzy.match(query, @field(item, field)) orelse continue).score;
        var at = len;
        // Ranking again is slow for many matches, and there are few on a screen.
        while (at > 0 and score > fuzzy.match(query, @field(items[out[at - 1]], field)).?.score) at -= 1;
        if (at == out.len) continue;
        if (len < out.len) len += 1;
        std.mem.copyBackwards(usize, out[at + 1 .. len], out[at .. len - 1]);
        out[at] = i;
    }
    return out[0..len];
}

/// A row of `groups`, each of which has `items`: a heading, or an item.
pub const Place = struct { group: usize, item: ?usize = null };

pub fn isFolded(folded: []const bool, group: usize) bool {
    return group < folded.len and folded[group];
}

/// Rows that the groups take, with a heading for each.
pub fn groupedTotal(groups: anytype, folded: []const bool) usize {
    var n: usize = 0;
    for (groups, 0..) |group, i| n += 1 + if (isFolded(folded, i)) 0 else group.items.len;
    return n;
}

pub fn placeAt(groups: anytype, folded: []const bool, row: usize) ?Place {
    var at = row;
    for (groups, 0..) |group, i| {
        if (at == 0) return .{ .group = i };
        const n = if (isFolded(folded, i)) 0 else group.items.len;
        if (at <= n) return .{ .group = i, .item = at - 1 };
        at -= 1 + n;
    }
    return null;
}

/// Folds or unfolds the group that a row is in, and puts the cursor on its
/// heading. Returns whether anything changed.
pub fn fold(self: anytype, groups: anytype, folded: []bool, row: usize, to: ?bool, height: u16) bool {
    const place = placeAt(groups, folded, row) orelse return false;
    if (place.group >= folded.len) return false;
    const wanted = to orelse !folded[place.group];
    if (folded[place.group] == wanted) return false;
    self.selected = row - if (place.item) |item| item + 1 else 0;
    folded[place.group] = wanted;
    self.offset = viewport(self, groupedTotal(groups, folded), height).reveal(self.selected);
    return true;
}

const testing = std.testing;

test "ranking keeps the order without a query and the best with one" {
    const Item = struct { name: []const u8 };
    const items = [_]Item{ .{ .name = "a very long name of a command" }, .{ .name = "close" }, .{ .name = "open" }, .{ .name = "pen" } };
    var out: [2]usize = undefined;
    try testing.expectEqualSlices(usize, &.{ 0, 1 }, ranked("", &items, "name", &out));
    try testing.expectEqualSlices(usize, &.{ 3, 2 }, ranked("pen", &items, "name", &out));
    try testing.expectEqual(0, ranked("pen", &items, "name", out[0..0]).len);
}

test "the parts of a row" {
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 12, 1));
    defer buf.deinit();
    var rest = column(buf.area, "abcdef", 3, .{}, &buf);
    rest = number(rest, "7", 3, .{}, &buf);
    bar(rest, 0.5, .{}, .{}, &buf);
    const row = try @import("testing.zig").rowText(testing.allocator, &buf, 0);
    defer testing.allocator.free(row);
    try testing.expectEqualStrings("ab…   7 ━━──", row);
    try testing.expect(skip(rest, 99).isEmpty());
    try testing.expect(below(buf.area, 5).isEmpty());
}

test "rows of groups" {
    const Group = struct { items: []const u8 };
    const groups = [_]Group{ .{ .items = "ab" }, .{ .items = "" }, .{ .items = "c" } };
    var folded = [_]bool{ false, false, false };
    try testing.expectEqual(6, groupedTotal(&groups, &folded));
    try testing.expectEqual(Place{ .group = 0, .item = 1 }, placeAt(&groups, &folded, 2).?);
    try testing.expectEqual(Place{ .group = 2, .item = 0 }, placeAt(&groups, &folded, 5).?);
    try testing.expectEqual(null, placeAt(&groups, &folded, 6));
    var cursor: struct { selected: usize = 2, offset: usize = 2 } = .{};
    try testing.expect(fold(&cursor, &groups, &folded, 2, true, 3));
    try testing.expectEqual(0, cursor.selected);
    try testing.expectEqual(0, cursor.offset);
    try testing.expectEqual(4, groupedTotal(&groups, &folded));
    try testing.expect(!fold(&cursor, &groups, &folded, 0, true, 3));
}
