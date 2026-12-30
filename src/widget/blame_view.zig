//! `BlameView`: code with the commit that last changed each line. The newer
//! a commit is, the brighter it is shown.

const syntax = @import("../syntax.zig");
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
pub const BlameCommit = struct {
    /// Shortened.
    id: []const u8,
    author: []const u8,
    /// Such as `3d`.
    age: []const u8 = "",
    days: u32 = 0,
    summary: []const u8 = "",
};

pub const BlameView = struct {
    content: []const u8 = "",
    commits: []const BlameCommit = &.{},
    /// For each line, the index of its commit.
    lines: []const u32 = &.{},
    language: ?*const syntax.Language = null,
    colors: syntax.Colors = .{},
    selected: usize = 0,
    offset: usize = 0,
    opened: ?u32 = null,
    /// Columns for the commit. Without room for as many columns of code, or
    /// with fewer than 4, it is left out.
    commit_width: u16 = 22,
    /// Up to how many days old a commit is new, and then recent.
    new_days: u32 = 7,
    recent_days: u32 = 90,
    /// The last row tells about the commit of the selected line.
    show_summary: bool = true,
    focused: bool = true,
    style: Style = .{},
    new_style: Style = Style.default.withFg(.yellow).withBold(),
    recent_style: Style = Style.default.withFg(.cyan),
    old_style: Style = Style.default.withDim(),
    gutter_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),
    /// Marks the other lines of the commit.
    related_style: Style = Style.default.withBold(),

    /// The commit to show, once.
    pub fn takeOpened(self: *BlameView) ?u32 {
        defer self.opened = null;
        return self.opened;
    }

    pub fn lineCount(self: BlameView) usize {
        const body = std.mem.trimEnd(u8, self.content, "\n");
        return if (body.len == 0) 0 else std.mem.count(u8, body, "\n") + 1;
    }

    /// The commit of a line.
    pub fn commitAt(self: BlameView, line: usize) ?u32 {
        if (line >= self.lines.len or self.lines[line] >= self.commits.len) return null;
        return self.lines[line];
    }

    fn codeArea(self: BlameView, area: Rect) Rect {
        const below: u16 = if (self.show_summary and area.height > 2) 1 else 0;
        return .init(area.x, area.y, area.width, area.height - below);
    }

    /// The arrow and paging keys move, `[` and `]` go to the previous and the
    /// next line of another commit, and Enter opens the commit.
    pub fn handleKey(self: *BlameView, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        const total = self.lineCount();
        if (total == 0) return false;
        const height = self.codeArea(area).height;
        const at = @min(self.selected, total - 1);
        if (key.is(.enter)) {
            self.opened = self.commitAt(at) orelse return false;
        } else if (key.matches(']', .{})) {
            var to = at;
            while (to + 1 < total and self.commitAt(to) == self.commitAt(at)) to += 1;
            self.selected = to;
        } else if (key.matches('[', .{})) {
            var to = at;
            while (to > 0 and self.commitAt(to) == self.commitAt(at)) to -= 1;
            self.selected = to;
        } else return rows.handleKey(self, key, total, height);
        self.offset = rows.viewport(self, total, height).reveal(@min(self.selected, total - 1));
        return true;
    }

    /// A click selects a line, a double click opens its commit, and the wheel
    /// scrolls.
    pub fn handleMouse(self: *BlameView, event: MouseEvent, area: Rect) bool {
        switch (rows.handleMouse(self, event, self.codeArea(area), self.lineCount())) {
            .none => return false,
            .scrolled => {},
            .row => |row| if (event.clicks == 2) {
                self.opened = self.commitAt(row);
            },
        }
        return true;
    }

    fn ageStyle(self: BlameView, commit: BlameCommit) Style {
        if (commit.days <= self.new_days) return self.new_style;
        return if (commit.days <= self.recent_days) self.recent_style else self.old_style;
    }

    pub fn render(self: BlameView, area: Rect, buf: *Buffer) void {
        const total = self.lineCount();
        if (area.isEmpty() or total == 0) return;
        buf.fill(area, " ", self.style);
        const inside = self.codeArea(area);
        const v = rows.viewport(self, total, inside.height);
        const current = @min(self.selected, total - 1);
        const commit_width: u16 = if (self.commit_width > 3 and area.width / 2 >= self.commit_width) self.commit_width else 0;
        const digits: u16 = @intCast(std.fmt.count("{d}", .{total}));

        var lines = std.mem.splitScalar(u8, self.content, '\n');
        for (0..v.offset) |_| _ = lines.next();
        var state = if (v.offset > 0) syntax.stateAfter(self.language, self.content[0..(lines.index orelse self.content.len) -| 1]) else 0;
        for (v.offset..@min(v.offset + inside.height, total), 0..) |i, k| {
            const line = lines.next() orelse break;
            const row = rows.rowRect(inside, k);
            const commit = self.commitAt(i);
            const base = if (self.focused and i == current) self.selected_style.over(self.style) else self.style;
            buf.fill(row, " ", base);
            // Only on the first line of a commit, and at the top.
            const starts = k == 0 or self.commitAt(i - 1) != commit;
            if (commit_width > 0) if (commit) |c| {
                const st = self.ageStyle(self.commits[c]);
                const related = if (self.commitAt(current) == c) self.related_style.over(st) else st;
                self.renderCommit(self.commits[c], starts, .init(row.x, row.y, commit_width, 1), related.over(base), buf);
            };
            var rest: Rect = .init(row.x + commit_width, row.y, row.width - commit_width, 1);
            var scratch: [24]u8 = undefined;
            const number = std.fmt.bufPrint(&scratch, "{d}", .{i + 1}) catch unreachable;
            const pad = @min(digits - @as(u16, @intCast(number.len)), rest.width);
            rest = .init(rest.x + pad, rest.y, rest.width - pad, 1);
            rest = rows.left(rest, number, self.gutter_style.over(base), buf);
            rest = rows.left(rest, " ", base, buf);
            syntax.draw(buf, rest, line, &state, .{ .language = self.language, .colors = self.colors, .style = base });
        }
        if (inside.height == area.height) return;
        const commit = self.commits[self.commitAt(current) orelse return];
        var rest = rows.rowRect(area, area.height - 1);
        rest = rows.left(rest, commit.id, self.ageStyle(commit).over(self.style), buf);
        rest = rows.left(rest, " ", self.style, buf);
        rows.cut(rest, commit.summary, self.style, buf);
    }

    fn renderCommit(_: BlameView, commit: BlameCommit, starts: bool, row: Rect, style: Style, buf: *Buffer) void {
        const edge: Rect = .init(row.right() - 2, row.y, 1, 1);
        _ = rows.left(edge, "│", style, buf);
        if (!starts) return;
        var rest: Rect = .init(row.x, row.y, row.width -| 3, 1);
        rest = rows.left(rest, commit.id, style, buf);
        rest = rows.left(rest, " ", style, buf);
        rest = rows.right(rest, commit.age, @min(text.width(commit.author), 3), style, buf);
        rows.cut(rest, commit.author, style, buf);
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

const sample: BlameView = .{
    .content = "one\ntwo\nthree\nfour\n",
    .commits = &.{
        .{ .id = "a1b2", .author = "Ada", .age = "2d", .days = 2, .summary = "Warm the pot" },
        .{ .id = "c3d4", .author = "Grace", .age = "1y", .days = 400, .summary = "First soup" },
    },
    .lines = &.{ 0, 0, 1, 0 },
    .commit_width = 16,
};

test "a commit is named once for its lines" {
    try expectRender(testing.allocator, 34, 5, sample,
        \\a1b2 Ada   2d │ 1 one
        \\              │ 2 two
        \\c3d4 Grace 1y │ 3 three
        \\a1b2 Ada   2d │ 4 four
        \\a1b2 Warm the pot
    );
    try expectRender(testing.allocator, 12, 2, sample, "1 one\n2 two");
}

test "going from commit to commit" {
    var view = sample;
    const area: Rect = .init(0, 0, 34, 3);
    try testing.expect(view.handleKey(.{ .code = .{ .char = ']' } }, area));
    try testing.expectEqual(2, view.selected);
    try testing.expectEqual(1, view.offset);
    _ = view.handleKey(.{ .code = .enter }, area);
    try testing.expectEqual(1, view.takeOpened());
    _ = view.handleKey(.{ .code = .{ .char = '[' } }, area);
    try testing.expectEqual(1, view.selected);
    try testing.expect(view.handleMouse(.{ .col = 20, .row = 0, .button = .left, .action = .press, .clicks = 2 }, area));
    try testing.expectEqual(0, view.takeOpened());
}

test "missing commits and every size" {
    var view = sample;
    view.lines = &.{9};
    var narrow = sample;
    narrow.commit_width = 1;
    for (0..40) |w| for (0..5) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        view.render(buf.area, &buf);
        sample.render(buf.area, &buf);
        narrow.render(buf.area, &buf);
    };
}
