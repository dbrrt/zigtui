//! `AvatarGroup`: compact monogram tiles with presence badges and `+N`
//! overflow count.

const std = @import("std");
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

pub const AvatarStatus = enum {
    online,
    busy,
    away,
    offline,

    pub fn symbol(self: AvatarStatus) []const u8 {
        return switch (self) {
            .online => "●",
            .busy => "◆",
            .away => "◐",
            .offline => "○",
        };
    }
};

pub const Avatar = struct {
    initials: []const u8,
    name: []const u8 = "",
    status: AvatarStatus = .online,
};

pub const AvatarGroup = struct {
    avatars: []const Avatar = &.{},
    max_visible: u16 = 4,
    gap: u16 = 1,
    show_status: bool = true,
    show_names: bool = false,
    selected: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "Nobody active",
    focused: bool = true,
    style: Style = .{},
    tile_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    online_success_style: Style = Style.default.withFg(.green),
    busy_danger_style: Style = Style.default.withFg(.red).withBold(),
    away_warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Avatar index chosen with Enter or click, once.
    pub fn takePicked(self: *AvatarGroup) ?usize {
        return rows.take(&self.picked);
    }

    fn visibleCount(self: AvatarGroup) usize {
        if (self.max_visible == 0) return 0;
        return @min(self.avatars.len, self.max_visible);
    }

    fn tileWidth(self: AvatarGroup, av: Avatar) u16 {
        const init_w = @min(text.width(av.initials), 3);
        const st_w: u16 = if (self.show_status) 1 else 0;
        const name_w: u16 = if (self.show_names and av.name.len > 0) 1 +| @min(text.width(av.name), 10) else 0;
        return 2 +| init_w +| st_w +| name_w;
    }

    pub fn handleKey(self: *AvatarGroup, key: Key) bool {
        const vis = self.visibleCount();
        if (!self.focused or vis == 0) return false;
        self.selected = @min(self.selected, vis - 1);

        if (key.is(.left) or key.matches('h', .{})) {
            if (self.selected > 0) self.selected -= 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{}) or key.is(.tab)) {
            if (self.selected + 1 < vis) self.selected += 1;
            return true;
        }
        if (key.is(.enter) or key.matches(' ', .{})) {
            self.picked = self.selected;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *AvatarGroup, event: MouseEvent, area: Rect) bool {
        const vis = self.visibleCount();
        if (vis == 0 or area.isEmpty() or !area.contains(.{ .x = event.col, .y = event.row })) return false;
        if (event.action != .press or event.button != .left or event.row != area.y) return false;

        var x = area.x;
        const step_gap = @min(self.gap, area.width);
        for (self.avatars[0..vis], 0..) |av, i| {
            const w = @min(self.tileWidth(av), area.right() -| x);
            if (w == 0) break;
            if (event.col >= x and event.col < x +| w) {
                self.selected = i;
                self.picked = i;
                return true;
            }
            x = x +| w +| step_gap;
            if (x >= area.right()) break;
        }
        return false;
    }

    pub fn render(self: AvatarGroup, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.avatars.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }

        const vis = self.visibleCount();
        const cur = if (vis > 0) @min(self.selected, vis - 1) else 0;
        const step_gap = @min(self.gap, area.width);
        var rest = rows.rowRect(area, 0);

        for (self.avatars[0..vis], 0..) |av, i| {
            if (rest.isEmpty()) break;
            const current = self.focused and i == cur;
            const base = if (current) self.selected_style.over(self.style) else self.style;
            const tile_st = if (current) base else self.tile_accent_style.over(base);
            const meta = if (current) base else self.meta_style.over(base);
            const status_st = switch (av.status) {
                .online => self.online_success_style.over(base),
                .busy => self.busy_danger_style.over(base),
                .away => self.away_warning_style.over(base),
                .offline => meta,
            };

            rest = rows.left(rest, "[", meta, buf);
            const init_rect = rows.first(rest, @min(@as(u16, 3), rest.width));
            const next_x = buf.setString(init_rect.x, init_rect.y, av.initials, init_rect.width, tile_st);
            const used = @min(next_x, rest.right()) - rest.x;
            rest = rows.skip(rest, used);
            if (self.show_status) rest = rows.left(rest, av.status.symbol(), status_st, buf);
            if (self.show_names and av.name.len > 0 and rest.width > 2) {
                rest = rows.left(rest, " ", base, buf);
                const nw = @min(@as(u16, 10), rest.width -| 1);
                const nx = buf.setString(rest.x, rest.y, av.name, nw, base);
                rest = rows.skip(rest, @min(nx, rest.right()) - rest.x);
            }
            rest = rows.left(rest, "]", meta, buf);
            if (i + 1 < vis or self.avatars.len > vis) rest = rows.skip(rest, step_gap);
        }

        if (self.avatars.len > vis and !rest.isEmpty()) {
            _ = rows.leftFmt(rest, "+{d}", .{self.avatars.len - vis}, self.meta_style.over(self.style).withBold(), buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "avatar group renders monograms, presence symbols and overflow count" {
    var group: AvatarGroup = .{
        .max_visible = 3,
        .avatars = &.{
            .{ .initials = "KM", .name = "ken", .status = .online },
            .{ .initials = "MO", .name = "mio", .status = .busy },
            .{ .initials = "RN", .name = "ren", .status = .away },
            .{ .initials = "YU", .name = "yuki", .status = .offline },
            .{ .initials = "TA", .name = "taro", .status = .online },
        },
    };
    try expectRender(testing.allocator, 24, 1, group, "[KM●] [MO◆] [RN◐] +2");
    try testing.expect(group.handleKey(.{ .code = .right }));
    try testing.expect(group.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(usize, 1), group.takePicked().?);
    try expectRender(testing.allocator, 0, 0, group, "");
    try expectRender(testing.allocator, 1, 1, AvatarGroup{}, "N");
}
