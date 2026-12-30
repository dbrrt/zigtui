//! `DiffStat`: how much each file of a change grew and shrank, with bars on
//! one scale and the sum below.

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

pub const FileStat = struct {
    path: []const u8,
    added: u32 = 0,
    removed: u32 = 0,
};

pub const DiffStat = struct {
    files: []const FileStat = &.{},
    selected: usize = 0,
    offset: usize = 0,
    opened: ?usize = null,
    /// Up to how many columns the bars take.
    bar_width: u16 = 20,
    show_total: bool = true,
    focused: bool = true,
    style: Style = .{},
    added_style: Style = Style.default.withFg(.green),
    removed_style: Style = Style.default.withFg(.red),
    total_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// The file to show, once.
    pub fn takeOpened(self: *DiffStat) ?usize {
        defer self.opened = null;
        return self.opened;
    }

    fn list(self: DiffStat, area: Rect) Rect {
        return rows.below(.init(area.x, area.y, area.width, area.height - @intFromBool(self.show_total and area.height > 1)), 0);
    }

    /// The arrow and paging keys move, and Enter opens a file.
    pub fn handleKey(self: *DiffStat, key: Key, area: Rect) bool {
        if (!self.focused or self.files.len == 0) return false;
        if (!key.is(.enter)) return rows.handleKey(self, key, self.files.len, self.list(area).height);
        self.opened = @min(self.selected, self.files.len - 1);
        return true;
    }

    /// A click selects, a double click opens, and the wheel scrolls.
    pub fn handleMouse(self: *DiffStat, event: MouseEvent, area: Rect) bool {
        switch (rows.handleMouse(self, event, self.list(area), self.files.len)) {
            .none => return false,
            .scrolled => {},
            .row => |row| if (event.clicks == 2) {
                self.opened = row;
            },
        }
        return true;
    }

    pub fn render(self: DiffStat, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.files.len == 0) return;
        buf.fill(area, " ", self.style);
        const inside = self.list(area);
        var most: u64 = 1;
        var added: u64 = 0;
        var removed: u64 = 0;
        for (self.files) |file| {
            most = @max(most, @as(u64, file.added) + file.removed);
            added += file.added;
            removed += file.removed;
        }
        const digits: u16 = @intCast(std.fmt.count("{d}", .{most}));
        const width: u16 = @min(self.bar_width, area.width / 3);
        const names = rows.widest(self.files, "path", area.width -| (width +| digits +| 2));

        var it = rows.visible(self, self.files.len, inside);
        while (it.next()) |row| {
            const file = self.files[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.files.len - 1), buf);
            var rest = rows.column(row.rect, file.path, names, base, buf);
            var scratch: [24]u8 = undefined;
            const sum = @as(u64, file.added) + file.removed;
            rest = rows.number(rest, std.fmt.bufPrint(&scratch, "{d}", .{sum}) catch unreachable, digits, base, buf);
            rest = rows.first(rest, width);
            // At most one for each line, and at least one for each kind.
            const cells: u64 = @min(sum, @max(@as(u64, sum) * width / most, 2));
            var plus: u64 = if (sum == 0) 0 else @as(u64, file.added) * cells / sum;
            if (file.added > 0) plus = @max(plus, 1);
            if (file.removed > 0) plus = @min(plus, cells - 1);
            const green = rows.first(rest, plus);
            buf.fill(green, "+", self.added_style.over(base));
            buf.fill(rows.first(rows.skip(rest, plus), cells - plus), "-", self.removed_style.over(base));
        }
        if (inside.height == area.height) return;
        const st = self.total_style.over(self.style);
        var rest = rows.leftFmt(rows.rowRect(area, area.height - 1), "{d} {s}", .{ self.files.len, if (self.files.len == 1) "file" else "files" }, st, buf);
        rest = rows.leftFmt(rows.skip(rest, 1), "+{d}", .{added}, self.added_style.over(self.style), buf);
        _ = rows.leftFmt(rows.skip(rest, 1), "-{d}", .{removed}, self.removed_style.over(self.style), buf);
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "bars share a scale and small changes stay visible" {
    var stat: DiffStat = .{ .files = &.{
        .{ .path = "soup.zig", .added = 60, .removed = 20 },
        .{ .path = "tea.zig", .added = 1, .removed = 1 },
        .{ .path = "a.zig", .removed = 1 },
    } };
    try expectRender(testing.allocator, 24, 4, stat,
        \\soup.zig 80 ++++++--
        \\tea.zig   2 +-
        \\a.zig     1 -
        \\3 files +61 -22
    );
    _ = stat.handleKey(.{ .code = .enter }, .init(0, 0, 24, 4));
    try testing.expectEqual(0, stat.takeOpened());
}
