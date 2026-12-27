//! `Pager`: long text on a whole screen, with search, marks and the
//! position, like `less`.
//!
//! The text may have colors, see `AnsiText`.

const AnsiText = @import("ansi_text.zig").AnsiText;
const Filter = @import("../filter.zig").Filter;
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

pub const Pager = struct {
    content: []const u8,
    title: []const u8 = "",
    scroll: usize = 0,
    wrap: bool = true,
    search: Filter = .{},
    /// What the next key is for: a letter of the search, or the name of a
    /// mark.
    pending: enum { none, search, set_mark, go_to_mark } = .none,
    /// Row of each mark, a to z.
    marks: [26]?usize = @splat(null),
    /// The last search found nothing.
    not_found: bool = false,
    focused: bool = true,
    style: Style = .{},
    match_style: Style = Style.default.withReverse(),
    status_style: Style = Style.default.withReverse(),

    fn page(self: *const Pager) AnsiText {
        return .{
            .content = self.content,
            .style = self.style,
            .wrap = self.wrap,
            .scroll = self.scroll,
            .highlight = self.search.text(),
            .match_style = self.match_style,
        };
    }

    /// The rows above the status line.
    fn body(area: Rect) Rect {
        return .init(area.x, area.y, area.width, area.height -| 1);
    }

    fn view(self: *const Pager, area: Rect) Viewport {
        const rows = body(area);
        return .{ .total = self.page().lineCount(rows.width), .height = rows.height, .offset = self.scroll };
    }

    /// How much of the text is above the end of the window, 0 to 100.
    pub fn percentage(self: *const Pager, area: Rect) u8 {
        const v = self.view(area);
        if (v.total == 0) return 100;
        return @intCast(@as(u128, @min(v.offset + v.height, v.total)) * 100 / v.total);
    }

    /// Goes to the next row with a match, or the previous one.
    pub fn findNext(self: *Pager, direction: enum { forward, back }, area: Rect) void {
        if (self.search.len == 0) return;
        const width = body(area).width;
        const text_page = self.page();
        var found: ?usize = null;
        if (direction == .forward) {
            found = text_page.findMatch(width, self.scroll + 1);
        } else {
            var from: usize = 0;
            while (text_page.findMatch(width, from)) |row| : (from = row + 1) {
                if (row >= self.scroll) break;
                found = row;
            }
        }
        self.not_found = found == null;
        if (found) |row| self.scroll = @min(row, self.view(area).maxOffset());
    }

    /// - Arrows, j, k, paging, Space and b, g and G scroll.
    /// - `/` searches, n and N go to the next and previous match.
    /// - m and a letter set a mark, ' and the letter go back to it.
    /// - Escape ends the search.
    ///
    /// Returns whether the key was consumed. `area` is the one passed to
    /// `render`.
    pub fn handleKey(self: *Pager, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        switch (self.pending) {
            .none => {},
            .search => {
                if (key.is(.enter)) {
                    self.pending = .none;
                    // A match on the first row counts as well.
                    const at_top = if (self.page().findMatch(body(area).width, self.scroll)) |row| row == self.scroll else false;
                    if (at_top) self.not_found = false else self.findNext(.forward, area);
                } else if (key.is(.escape)) {
                    self.pending = .none;
                    self.search.clear();
                } else return self.search.handleKey(key);
                return true;
            },
            .set_mark, .go_to_mark => |action| {
                self.pending = .none;
                const letter = switch (key.code) {
                    .char => |c| if (c >= 'a' and c <= 'z') c - 'a' else return true,
                    else => return true,
                };
                if (action == .set_mark) {
                    self.marks[letter] = self.scroll;
                } else if (self.marks[letter]) |row| self.scroll = @min(row, self.view(area).maxOffset());
                return true;
            },
        }
        if (key.is(.escape) and self.search.len > 0) {
            self.search.clear();
            self.not_found = false;
            return true;
        }
        if (Viewport.Move.fromKey(key)) |move| {
            self.scroll = self.view(area).scrolled(move);
            return true;
        }
        if (key.mods.ctrl or key.mods.alt) return false;
        const c = switch (key.code) {
            .char => |c| c,
            else => return false,
        };
        const move: Viewport.Move = switch (c) {
            'j' => .down,
            'k' => .up,
            ' ' => .page_down,
            'b' => .page_up,
            'g' => .first,
            'G' => .last,
            '/' => {
                self.search.clear();
                self.not_found = false;
                self.pending = .search;
                return true;
            },
            'n' => {
                self.findNext(.forward, area);
                return true;
            },
            'N' => {
                self.findNext(.back, area);
                return true;
            },
            'm' => {
                self.pending = .set_mark;
                return true;
            },
            '\'' => {
                self.pending = .go_to_mark;
                return true;
            },
            else => return false,
        };
        self.scroll = self.view(area).scrolled(move);
        return true;
    }

    /// The wheel scrolls. Returns whether the event was consumed.
    pub fn handleMouse(self: *Pager, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position())) return false;
        self.scroll = event.scrolled(self.scroll, self.view(area).maxOffset()) orelse return false;
        return true;
    }

    pub fn render(self: Pager, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        self.page().render(body(area), buf);
        const y = area.bottom() - 1;
        buf.fill(.init(area.x, y, area.width, 1), " ", self.status_style);
        const left: [2][]const u8 = switch (self.pending) {
            .search => .{ "/", self.search.text() },
            .set_mark => .{ "mark: ", "a-z" },
            .go_to_mark => .{ "go to mark: ", "a-z" },
            .none => if (self.not_found) .{ "not found: ", self.search.text() } else .{ self.title, "" },
        };
        var x = area.x;
        for (left) |part| x = buf.setString(x, y, part, area.right() - x, self.status_style);

        var scratch: [8]u8 = undefined;
        const shown = std.fmt.bufPrint(&scratch, "{d}%", .{self.percentage(area)}) catch unreachable;
        const w = text.width(shown);
        if (x + 1 + w <= area.right()) _ = buf.setString(area.right() - w, y, shown, w, self.status_style);
    }
};

const testing = std.testing;

fn press(pager: *Pager, keys: []const u8, area: Rect) !void {
    for (keys) |c| try testing.expect(pager.handleKey(.{ .code = if (c == '\n') .enter else .{ .char = c } }, area));
}

test "paging, searching and marks" {
    var pager: Pager = .{ .content = "one\ntwo\nthree\nfour\nfive\ntwo\nseven\neight", .title = "menu" };
    const area: Rect = .init(0, 0, 16, 4);
    try @import("../testing.zig").expectRender(testing.allocator, 16, 4, pager, "one\ntwo\nthree\nmenu         37%");
    try press(&pager, " ", area);
    try testing.expectEqual(3, pager.scroll);
    try press(&pager, "maG", area);
    try testing.expectEqual(5, pager.scroll);
    try testing.expectEqual(100, pager.percentage(area));
    try press(&pager, "'a", area);
    try testing.expectEqual(3, pager.scroll);
    try press(&pager, "g/TWO\n", area);
    try testing.expectEqual(1, pager.scroll);
    try press(&pager, "n", area);
    try testing.expectEqual(5, pager.scroll);
    try press(&pager, "n", area);
    try testing.expect(pager.not_found);
    try press(&pager, "N", area);
    try testing.expectEqual(1, pager.scroll);
    try testing.expect(pager.handleKey(.{ .code = .escape }, area));
    try testing.expect(!pager.handleKey(.{ .code = .escape }, area));
    try testing.expect(!pager.handleKey(.{ .code = .{ .char = 'q' } }, area));
}

test "no text and no room" {
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 3, 1));
    defer buf.deinit();
    var pager: Pager = .{ .content = "" };
    pager.render(buf.area, &buf);
    _ = pager.handleKey(.{ .code = .end }, .{});
    pager.content = "a\nb";
    pager.render(.{}, &buf);
    _ = pager.handleKey(.{ .code = .end }, buf.area);
}
