//! `ActivityBar`: vertical workbench icon strip that switches primary sidebar
//! views (Explorer, Search, Source Control, Debug, Extensions) with badge
//! counts and click-to-collapse sidebar toggle.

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

pub const ActivityAction = enum {
    select,
    toggle_sidebar,
};

pub const ActivityRequest = struct {
    action: ActivityAction,
    index: usize,
};

pub const ActivityItem = struct {
    id: []const u8,
    icon: []const u8,
    label: []const u8 = "",
    badge: u32 = 0,
    badge_text: []const u8 = "",
    /// Pin to the bottom of the bar (e.g. Accounts, Settings).
    bottom: bool = false,
    disabled: bool = false,
};

pub const ActivityBar = struct {
    items: []const ActivityItem = &.{},
    active: usize = 0,
    /// Whether the companion primary sidebar is currently visible.
    sidebar_open: bool = true,
    show_labels: bool = false,
    show_badges: bool = true,
    request: ?ActivityRequest = null,
    focused: bool = true,
    style: Style = .{},
    active_style: Style = Style.default.withFg(.cyan).withBold(),
    indicator_style: Style = Style.default.withFg(.cyan).withBold(),
    inactive_style: Style = Style.default.withDim(),
    badge_style: Style = Style.default.withFg(.black).withBg(.cyan).withBold(),
    disabled_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),

    /// Returns the pending selection or sidebar toggle request, once.
    pub fn takeRequest(self: *ActivityBar) ?ActivityRequest {
        return rows.take(&self.request);
    }

    /// Total unread/pending badge count across enabled items.
    pub fn totalBadges(self: ActivityBar) u32 {
        var sum: u32 = 0;
        for (self.items) |it| {
            if (!it.disabled) sum +|= it.badge;
        }
        return sum;
    }

    fn slotHeight(self: ActivityBar, area: Rect) u16 {
        if (area.height < 4 or self.items.len == 0) return 1;
        const needed: usize = self.items.len * 2;
        return if (needed <= area.height) 2 else 1;
    }

    const Placement = struct {
        index: usize,
        y: u16,
        height: u16,
    };

    fn computeLayout(self: ActivityBar, area: Rect, out: *[32]Placement) []const Placement {
        if (area.isEmpty() or self.items.len == 0) return out[0..0];
        const step = self.slotHeight(area);
        const cap = @min(self.items.len, out.len);

        var top_count: usize = 0;
        var bot_count: usize = 0;
        for (self.items[0..cap]) |it| {
            if (it.bottom) bot_count += 1 else top_count += 1;
        }

        const max_slots: usize = area.height / step;
        const shown_bot = @min(bot_count, max_slots);
        const shown_top = @min(top_count, max_slots -| shown_bot);

        var n: usize = 0;
        var top_y: u16 = area.y;
        var placed_top: usize = 0;
        for (self.items[0..cap], 0..) |it, i| {
            if (it.bottom) continue;
            if (placed_top >= shown_top) break;
            out[n] = .{ .index = i, .y = top_y, .height = step };
            n += 1;
            top_y +|= step;
            placed_top += 1;
        }

        var bot_y: u16 = area.bottom() -| @as(u16, @intCast(shown_bot * step));
        var skipped_bot = bot_count -| shown_bot;
        for (self.items[0..cap], 0..) |it, i| {
            if (!it.bottom) continue;
            if (skipped_bot > 0) {
                skipped_bot -= 1;
                continue;
            }
            if (bot_y >= area.bottom()) break;
            out[n] = .{ .index = i, .y = bot_y, .height = @min(step, area.bottom() - bot_y) };
            n += 1;
            bot_y +|= step;
        }
        return out[0..n];
    }

    fn activate(self: *ActivityBar, idx: usize) void {
        if (idx >= self.items.len or self.items[idx].disabled) return;
        if (idx == self.active) {
            self.sidebar_open = !self.sidebar_open;
            self.request = .{ .action = .toggle_sidebar, .index = idx };
        } else {
            self.active = idx;
            self.sidebar_open = true;
            self.request = .{ .action = .select, .index = idx };
        }
    }

    fn moveBy(self: *ActivityBar, dir: i8) bool {
        if (self.items.len == 0) return false;
        const n = self.items.len;
        const cur = @min(self.active, n - 1);
        var i: usize = cur;
        var tries: usize = 0;
        while (tries < n) : (tries += 1) {
            if (dir < 0) {
                if (i == 0) return false;
                i -= 1;
            } else {
                if (i + 1 >= n) return false;
                i += 1;
            }
            if (!self.items[i].disabled) {
                self.active = i;
                self.sidebar_open = true;
                self.request = .{ .action = .select, .index = i };
                return true;
            }
        }
        return false;
    }

    pub fn handleKey(self: *ActivityBar, key: Key) bool {
        if (!self.focused or self.items.len == 0) return false;
        if (key.is(.up) or key.matches('k', .{})) return self.moveBy(-1);
        if (key.is(.down) or key.matches('j', .{})) return self.moveBy(1);
        if (key.is(.enter) or key.matches(' ', .{})) {
            const cur = @min(self.active, self.items.len - 1);
            if (self.items[cur].disabled) return false;
            self.sidebar_open = !self.sidebar_open;
            self.request = .{ .action = .toggle_sidebar, .index = cur };
            return true;
        }
        if (key.code == .char and !key.mods.ctrl and !key.mods.alt) {
            const c = key.code.char;
            if (c >= '1' and c <= '9') {
                const idx: usize = @intCast(c - '1');
                if (idx < self.items.len and !self.items[idx].disabled) {
                    self.activate(idx);
                    return true;
                }
            }
        }
        return false;
    }

    pub fn handleMouse(self: *ActivityBar, event: MouseEvent, area: Rect) bool {
        if (self.items.len == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        if (event.action == .scroll_up) return self.moveBy(-1);
        if (event.action == .scroll_down) return self.moveBy(1);
        if (event.isLeft(.press)) {
            var slots: [32]Placement = undefined;
            const placed = self.computeLayout(area, &slots);
            for (placed) |p| {
                if (event.row >= p.y and event.row < p.y + p.height) {
                    if (self.items[p.index].disabled) return false;
                    self.activate(p.index);
                    return true;
                }
            }
        }
        return false;
    }

    pub fn render(self: ActivityBar, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);

        const has_border = area.width >= 3;
        const inner_w: u16 = if (has_border) area.width - 1 else area.width;
        if (has_border) {
            const bx = area.right() - 1;
            const b_st = self.border_style.over(self.style);
            var y: u16 = area.y;
            while (y < area.bottom()) : (y += 1) {
                _ = buf.setCell(bx, y, "│", b_st);
            }
        }

        if (self.items.len == 0 or inner_w == 0) return;

        var slots: [32]Placement = undefined;
        const placed = self.computeLayout(area, &slots);
        const cur = @min(self.active, self.items.len - 1);

        const act_st = self.active_style.over(self.style);
        const ind_st = self.indicator_style.over(self.style);
        const inact_st = self.inactive_style.over(self.style);
        const dis_st = self.disabled_style.over(self.style);
        const bdg_st = self.badge_style.over(self.style);

        for (placed) |p| {
            const it = self.items[p.index];
            const is_act = (p.index == cur);
            const item_st = if (it.disabled) dis_st else if (is_act and self.sidebar_open) act_st else inact_st;

            if (is_act and inner_w >= 2) {
                const bar_glyph = if (self.sidebar_open) "▎" else "▏";
                var dy: u16 = 0;
                while (dy < p.height) : (dy += 1) {
                    _ = buf.setCell(area.x, p.y + dy, bar_glyph, if (self.sidebar_open) ind_st else inact_st);
                }
            }

            const content_x = area.x + @as(u16, if (inner_w >= 2) 1 else 0);
            const content_w = inner_w - @as(u16, if (inner_w >= 2) 1 else 0);
            if (content_w == 0) continue;

            var row = Rect.init(content_x, p.y, content_w, 1);

            var badge_buf: [16]u8 = undefined;
            const badge_str: []const u8 = if (!self.show_badges or it.disabled)
                ""
            else if (it.badge_text.len > 0)
                it.badge_text
            else if (it.badge > 99)
                "99+"
            else if (it.badge > 0)
                std.fmt.bufPrint(&badge_buf, "{d}", .{it.badge}) catch ""
            else
                "";

            if (self.show_labels and it.label.len > 0 and content_w >= 6) {
                if (badge_str.len > 0) {
                    row = rows.right(row, badge_str, 3, bdg_st, buf);
                }
                row = rows.left(row, it.icon, item_st, buf);
                if (!row.isEmpty()) {
                    row = rows.left(row, " ", item_st, buf);
                    rows.cut(row, it.label, item_st, buf);
                }
            } else {
                const icon_w = text.width(it.icon);
                const pad: u16 = if (content_w > icon_w) (content_w - icon_w) / 2 else 0;
                _ = buf.setString(content_x + pad, p.y, it.icon, content_w - pad, item_st);

                if (badge_str.len > 0) {
                    if (p.height >= 2) {
                        const bw = text.width(badge_str);
                        const bx = content_x + (content_w -| bw);
                        _ = buf.setString(bx, p.y + 1, badge_str, content_w, bdg_st);
                    } else if (content_w >= icon_w + text.width(badge_str)) {
                        const bw = text.width(badge_str);
                        _ = buf.setString(content_x + content_w - bw, p.y, badge_str, bw, bdg_st);
                    }
                }
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "activity bar switches views, toggles sidebar and handles badges" {
    var bar: ActivityBar = .{
        .items = &.{
            .{ .id = "explorer", .icon = "Files", .label = "Explorer" },
            .{ .id = "search", .icon = "Find", .label = "Search" },
            .{ .id = "scm", .icon = "Git", .label = "Source", .badge = 4 },
            .{ .id = "debug", .icon = "Run", .label = "Debug", .disabled = true },
            .{ .id = "ext", .icon = "Ext", .label = "Extensions", .badge = 2 },
            .{ .id = "settings", .icon = "Cfg", .label = "Settings", .bottom = true },
        },
        .show_labels = true,
    };

    try testing.expectEqual(@as(u32, 6), bar.totalBadges());
    try testing.expect(bar.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), bar.active);
    try testing.expectEqual(ActivityAction.select, bar.takeRequest().?.action);

    // Pressing Enter on active view collapses the sidebar.
    try testing.expect(bar.handleKey(.{ .code = .enter }));
    try testing.expect(!bar.sidebar_open);
    try testing.expectEqual(ActivityAction.toggle_sidebar, bar.takeRequest().?.action);

    // Direct jump skips disabled item (index 3) and accepts index 2.
    try testing.expect(!bar.handleKey(.{ .code = .{ .char = '4' } }));
    try testing.expect(bar.handleKey(.{ .code = .{ .char = '3' } }));
    try testing.expectEqual(@as(usize, 2), bar.active);
    try testing.expect(bar.sidebar_open);

    // Mouse click on top slot selects explorer.
    const area = Rect.init(0, 0, 16, 14);
    try testing.expect(bar.handleMouse(.{ .col = 2, .row = 0, .button = .left, .action = .press }, area));
    try testing.expectEqual(@as(usize, 0), bar.active);

    // Wide label renders safely.
    var wide_bar: ActivityBar = .{
        .items = &.{.{ .id = "jp", .icon = "文", .label = "探検", .badge = 1 }},
        .show_labels = true,
    };
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 12, 3));
    defer buf.deinit();
    wide_bar.render(buf.area, &buf);

    try expectRender(testing.allocator, 0, 0, bar, "");
    try expectRender(testing.allocator, 1, 1, ActivityBar{}, " ");
}
