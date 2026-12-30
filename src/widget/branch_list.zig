//! `BranchList`: branches with how far each is behind and ahead of the main
//! one, as two bars from a middle line.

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

pub const Branch = struct {
    name: []const u8,
    behind: u32 = 0,
    ahead: u32 = 0,
    /// Such as `3d`.
    age: []const u8 = "",
    current: bool = false,
    /// It is in the main branch already.
    merged: bool = false,
};

pub const BranchList = struct {
    branches: []const Branch = &.{},
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    /// Columns of each of the two bars.
    bar_width: u16 = 8,
    focused: bool = true,
    style: Style = .{},
    current_style: Style = Style.default.withBold(),
    behind_style: Style = Style.default.withFg(.red),
    ahead_style: Style = Style.default.withFg(.green),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// The branch to switch to, once.
    pub fn takePicked(self: *BranchList) ?usize {
        defer self.picked = null;
        return self.picked;
    }

    /// The arrow and paging keys move, and Enter picks.
    pub fn handleKey(self: *BranchList, key: Key, area: Rect) bool {
        if (!self.focused or self.branches.len == 0) return false;
        if (!key.is(.enter)) return rows.handleKey(self, key, self.branches.len, area.height);
        self.picked = @min(self.selected, self.branches.len - 1);
        return true;
    }

    /// A click selects, a double click picks, and the wheel scrolls.
    pub fn handleMouse(self: *BranchList, event: MouseEvent, area: Rect) bool {
        switch (rows.handleMouse(self, event, area, self.branches.len)) {
            .none => return false,
            .scrolled => {},
            .row => |row| if (event.clicks == 2) {
                self.picked = row;
            },
        }
        return true;
    }

    pub fn render(self: BranchList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.branches.len == 0) return;
        buf.fill(area, " ", self.style);
        // One scale for all, so that the bars can be compared.
        var most: u32 = 1;
        for (self.branches) |b| most = @max(most, b.behind, b.ahead);
        const digits: u16 = @intCast(std.fmt.count("{d}", .{most}));
        const age = rows.widest(self.branches, "age", 6);
        const half = self.bar_width +| digits +| 1;
        const bars_width = half *| 2 +| 1;
        const with_bars = self.bar_width > 0 and area.width / 2 >= bars_width;

        var it = rows.visible(self, self.branches.len, area);
        while (it.next()) |row| {
            const branch = self.branches[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.branches.len - 1), buf);
            const name_style = if (branch.current) self.current_style.over(base) else base;
            var rest = rows.left(row.rect, if (branch.current) "● " else "  ", name_style, buf);
            const age_rect = rows.skip(rest, rest.width -| age);
            _ = rows.number(age_rect, branch.age, age, self.meta_style.over(base), buf);
            rest = rows.first(rest, rest.width -| (age + 1));
            if (with_bars) {
                const all = rows.skip(rest, rest.width - bars_width);
                rest = rows.first(rest, rest.width - bars_width -| 1);
                if (branch.merged) {
                    rows.cut(rows.skip(all, half - 3), "merged", self.meta_style.over(base), buf);
                } else self.renderBars(branch, most, digits, all, base, buf);
            }
            rows.cut(rest, branch.name, name_style, buf);
        }
    }

    fn renderBars(self: BranchList, branch: Branch, most: u32, digits: u16, row: Rect, base: Style, buf: *Buffer) void {
        const half = self.bar_width + digits + 1;
        _ = buf.setString(row.x + half, row.y, "│", 1, self.meta_style.over(base));
        const behind = cells(branch.behind, most, self.bar_width);
        const ahead = cells(branch.ahead, most, self.bar_width);
        const left_end = row.x + half;
        const right_start = row.x + half + 1;
        const behind_style = self.behind_style.over(base);
        const ahead_style = self.ahead_style.over(base);
        buf.fill(.init(left_end - behind, row.y, behind, 1), "━", behind_style);
        buf.fill(.init(right_start, row.y, ahead, 1), "━", ahead_style);
        if (branch.behind > 0) _ = rows.rightFmt(.init(row.x, row.y, half - behind - 1, 1), 0, "{d}", .{branch.behind}, behind_style, buf);
        if (branch.ahead > 0) _ = rows.leftFmt(.init(right_start + ahead + 1, row.y, half - ahead - 1, 1), "{d}", .{branch.ahead}, ahead_style, buf);
    }

    fn cells(n: u32, most: u32, width: u16) u16 {
        if (n == 0) return 0;
        return @max(1, @as(u16, @intCast(@as(u64, n) * width / most)));
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "bars go from the middle" {
    var list: BranchList = .{ .bar_width = 4, .branches = &.{
        .{ .name = "main", .current = true, .age = "1h" },
        .{ .name = "soup", .behind = 2, .ahead = 8, .age = "3d" },
        .{ .name = "tea", .merged = true, .age = "2w" },
    } };
    try expectRender(testing.allocator, 30, 3, list,
        \\● main              │       1h
        \\  soup           2 ━│━━━━ 8 3d
        \\  tea            merged     2w
    );
    const area: Rect = .init(0, 0, 30, 3);
    _ = list.handleKey(.{ .code = .end }, area);
    _ = list.handleKey(.{ .code = .enter }, area);
    try testing.expectEqual(2, list.takePicked());
}
