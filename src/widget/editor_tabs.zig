//! `EditorTabs`: horizontal open-editor tab strip with dirty dots, pinned
//! markers, italic preview tabs, diagnostic tints, close buttons, overflow
//! indicators, and split-editor trigger.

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

pub const EditorTabAction = enum {
    select,
    close,
    toggle_pin,
    split_right,
    move_left,
    move_right,
    move,
};

pub const EditorTabRequest = struct {
    action: EditorTabAction,
    index: usize,
    /// Destination index when `action` is `.move`.
    to: usize = 0,
};

pub const EditorTab = struct {
    title: []const u8,
    language: []const u8 = "",
    dirty: bool = false,
    pinned: bool = false,
    /// Preview tabs render in italics until edited or pinned.
    preview: bool = false,
    errors: u16 = 0,
    warnings: u16 = 0,
};

pub const EditorTabs = struct {
    tabs: []const EditorTab = &.{},
    active: usize = 0,
    offset: usize = 0,
    show_close: bool = true,
    show_split_button: bool = true,
    request: ?EditorTabRequest = null,
    empty_text: []const u8 = "No open editors",
    focused: bool = true,
    style: Style = .{},
    active_style: Style = Style.default.withBold().withReverse(),
    inactive_style: Style = Style.default.withDim(),
    dirty_style: Style = Style.default.withFg(.yellow).withBold(),
    pinned_style: Style = Style.default.withFg(.cyan).withBold(),
    error_style: Style = Style.default.withFg(.red).withBold(),
    warning_style: Style = Style.default.withFg(.yellow),
    close_style: Style = Style.default.withDim(),
    divider_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    /// What `follow` last scrolled to.
    followed: ?Followed = null,
    /// Tab index currently being dragged, or null.
    dragging: ?usize = null,

    const Followed = struct { active: usize, len: usize, width: u16 };

    /// Returns the pending tab action request, once.
    pub fn takeRequest(self: *EditorTabs) ?EditorTabRequest {
        return rows.take(&self.request);
    }

    /// Number of unsaved (dirty) tabs.
    pub fn dirtyCount(self: EditorTabs) usize {
        var n: usize = 0;
        for (self.tabs) |t| if (t.dirty) {
            n += 1;
        };
        return n;
    }

    const Slot = struct {
        index: usize,
        x: u16,
        width: u16,
        close_x: ?u16,
    };

    const Layout = struct {
        slots: [64]Slot = undefined,
        len: usize = 0,
        has_left: bool = false,
        has_right: bool = false,
        split_x: ?u16 = null,
        split_w: u16 = 0,
    };

    /// The columns a tab takes when there is room for all of it.
    fn naturalWidth(self: EditorTabs, tab: EditorTab) u16 {
        const prefix_w: u16 = if (tab.pinned) 2 else 0;
        const suffix_w: u16 = if (tab.dirty or (self.show_close and !tab.pinned)) 2 else 0;
        return @as(u16, 2) +| prefix_w +| text.width(tab.title) +| suffix_w;
    }

    /// Whether a tab is drawn in full when the strip starts at `offset`.
    fn fits(self: EditorTabs, index: usize, offset: usize, area: Rect) bool {
        var at = self;
        at.offset = offset;
        const layout = at.computeLayout(area);
        for (layout.slots[0..layout.len]) |slot| {
            if (slot.index == index) return slot.width >= self.naturalWidth(self.tabs[index]);
        }
        return false;
    }

    /// Scrolls to the active tab after it, the number of tabs or the width
    /// changed. In between, the arrows at the ends scroll freely. Call it
    /// before `render`, with the same area.
    pub fn follow(self: *EditorTabs, area: Rect) void {
        if (area.isEmpty() or self.tabs.len == 0) return;
        const last = self.tabs.len - 1;
        const now: Followed = .{ .active = @min(self.active, last), .len = self.tabs.len, .width = area.width };
        if (std.meta.eql(self.followed, @as(?Followed, now))) return;
        self.followed = now;

        self.offset = @min(self.offset, now.active);
        while (self.offset < now.active and !self.fits(now.active, self.offset, area)) self.offset += 1;
        // Leave no gap at the end that earlier tabs could fill.
        while (self.offset > 0 and self.fits(last, self.offset - 1, area)) self.offset -= 1;
    }

    fn computeLayout(self: EditorTabs, area: Rect) Layout {
        var out: Layout = .{};
        if (area.isEmpty() or self.tabs.len == 0) return out;

        var left_x = area.x;
        var right_x = area.right();

        if (self.show_split_button and right_x - left_x >= 8) {
            out.split_w = 3;
            right_x -= 3;
            out.split_x = right_x;
        }

        const start = @min(self.offset, self.tabs.len - 1);
        if (start > 0 and right_x - left_x >= 4) {
            out.has_left = true;
            left_x += 2;
        }

        var x = left_x;
        var i = start;
        while (i < self.tabs.len and out.len < out.slots.len) : (i += 1) {
            const tab = self.tabs[i];
            const remaining = right_x -| x;
            const natural = self.naturalWidth(tab);
            // Reserve 2 cols for right overflow indicator if more tabs follow,
            // or if scrolling would show more of the last one.
            const cut_last = i + 1 == self.tabs.len and out.len > 0 and natural > remaining;
            if (cut_last) out.has_right = true;
            const reserve_right: u16 = if (i + 1 < self.tabs.len or cut_last) 2 else 0;
            const avail = remaining -| reserve_right;
            if (avail < 3) {
                if (i < self.tabs.len) out.has_right = true;
                break;
            }

            const w = @max(@min(natural, avail), 3);

            const close_x: ?u16 = if (self.show_close and !tab.pinned and w >= 4 and (out.len == 0 or w >= natural)) x + w - 2 else null;
            out.slots[out.len] = .{
                .index = i,
                .x = x,
                .width = w,
                .close_x = close_x,
            };
            out.len += 1;
            x +|= w +| 1; // +1 for divider
        }

        if (i < self.tabs.len) out.has_right = true;
        return out;
    }

    /// Tab index whose close button is at `pos`, or null.
    pub fn closeTabAt(self: EditorTabs, pos: geometry.Position, area: Rect) ?usize {
        if (self.tabs.len == 0 or area.isEmpty() or !area.contains(pos) or pos.y != area.y) return null;
        const layout = self.computeLayout(area);
        if (layout.split_x) |sx| {
            if (pos.x >= sx and pos.x < sx + layout.split_w) return null;
        }
        if (layout.has_left and pos.x < area.x + 2) return null;
        if (layout.has_right and pos.x +| 2 >= (layout.split_x orelse area.right())) return null;
        for (layout.slots[0..layout.len]) |slot| {
            if (slot.close_x) |cx| {
                if (pos.x == cx) return slot.index;
            }
        }
        return null;
    }

    fn selectIndex(self: *EditorTabs, idx: usize) void {
        if (self.tabs.len == 0) return;
        const clamped = @min(idx, self.tabs.len - 1);
        self.active = clamped;
        if (clamped < self.offset) self.offset = clamped;
        self.followed = null;
        self.request = .{ .action = .select, .index = clamped };
    }

    pub fn handleKey(self: *EditorTabs, key: Key) bool {
        if (!self.focused or self.tabs.len == 0) return false;
        const n = self.tabs.len;
        const cur = @min(self.active, n - 1);

        if (key.is(.left) or key.matches('h', .{})) {
            self.selectIndex(cur -| 1);
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selectIndex(@min(cur + 1, n - 1));
            return true;
        }
        if (key.matches('x', .{}) or key.matches('w', .{}) or key.is(.delete)) {
            self.request = .{ .action = .close, .index = cur };
            return true;
        }
        if (key.matches('p', .{})) {
            self.request = .{ .action = .toggle_pin, .index = cur };
            return true;
        }
        if (key.matches('\\', .{})) {
            self.request = .{ .action = .split_right, .index = cur };
            return true;
        }
        if (key.matches('[', .{})) {
            self.request = .{ .action = .move_left, .index = cur, .to = cur -| 1 };
            return true;
        }
        if (key.matches(']', .{})) {
            self.request = .{ .action = .move_right, .index = cur, .to = @min(cur + 1, n - 1) };
            return true;
        }
        return false;
    }

    fn finishDragMove(self: *EditorTabs, from: usize, to: usize) void {
        self.dragging = to;
        self.active = to;
        if (to < self.offset) self.offset = to;
        self.followed = null;
        self.request = .{ .action = .move, .index = from, .to = to };
    }

    fn dragTo(self: *EditorTabs, from: usize, col: u16, area: Rect) void {
        const layout = self.computeLayout(area);
        if (layout.len == 0) return;

        const right_edge = layout.split_x orelse area.right();
        if (layout.has_left and col < area.x +| 2 and from > 0) {
            self.offset -|= 1;
            const to = @min(self.offset, from - 1);
            self.finishDragMove(from, to);
            return;
        }
        if (layout.has_right and col +| 2 >= right_edge and from + 1 < self.tabs.len) {
            const last_vis = layout.slots[layout.len - 1].index;
            const to = if (from < last_vis) last_vis else @min(from + 1, self.tabs.len - 1);
            if (to > last_vis) self.offset = @min(self.offset +| 1, self.tabs.len - 1);
            self.finishDragMove(from, to);
            return;
        }

        var target = from;
        for (layout.slots[0..layout.len]) |slot| {
            if (slot.index < from and col < slot.x +| (slot.width +| 1) / 2) {
                target = slot.index;
                break;
            }
            if (slot.index > from and col >= slot.x +| slot.width / 2) {
                target = slot.index;
            }
        }
        if (target != from) self.finishDragMove(from, target);
    }

    pub fn handleMouse(self: *EditorTabs, event: MouseEvent, area: Rect) bool {
        if (self.dragging) |raw_from| {
            if (event.isLeft(.drag)) {
                if (self.tabs.len == 0 or area.isEmpty()) {
                    self.dragging = null;
                    return false;
                }
                const from = @min(raw_from, self.tabs.len - 1);
                self.dragging = from;
                self.dragTo(from, event.col, area);
                return true;
            }
            self.dragging = null;
            if (event.isLeft(.release)) return true;
        }

        if (self.tabs.len == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const n = self.tabs.len;
        const cur = @min(self.active, n - 1);

        if (event.action == .scroll_up) {
            self.selectIndex(cur -| 1);
            return true;
        }
        if (event.action == .scroll_down) {
            self.selectIndex(@min(cur + 1, n - 1));
            return true;
        }

        const layout = self.computeLayout(area);

        if (event.isLeft(.press)) {
            if (layout.split_x) |sx| {
                if (event.col >= sx and event.col < sx + layout.split_w) {
                    self.request = .{ .action = .split_right, .index = cur };
                    return true;
                }
            }
            if (layout.has_left and event.col < area.x + 2) {
                self.offset = self.offset -| 1;
                return true;
            }
            if (layout.has_right and event.col +| 2 >= (layout.split_x orelse area.right())) {
                self.offset = @min(self.offset +| 1, n - 1);
                return true;
            }
            for (layout.slots[0..layout.len]) |slot| {
                if (event.col >= slot.x and event.col < slot.x + slot.width) {
                    if (event.row == area.y) if (slot.close_x) |cx| {
                        if (event.col == cx) {
                            self.request = .{ .action = .close, .index = slot.index };
                            return true;
                        }
                    };
                    self.selectIndex(slot.index);
                    self.dragging = slot.index;
                    return true;
                }
            }
        } else if (event.button == .middle and event.action == .press) {
            for (layout.slots[0..layout.len]) |slot| {
                if (event.col >= slot.x and event.col < slot.x + slot.width) {
                    self.request = .{ .action = .close, .index = slot.index };
                    return true;
                }
            }
        }
        return false;
    }

    pub fn render(self: EditorTabs, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.tabs.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const cur = @min(self.active, self.tabs.len - 1);
        const layout = self.computeLayout(area);
        const div_st = self.divider_style.over(self.style);

        if (area.height >= 2) {
            buf.fill(rows.rowRect(area, 1), "─", div_st);
        }

        if (layout.has_left) {
            _ = buf.setString(area.x, area.y, "‹ ", area.width, meta);
        }

        for (layout.slots[0..layout.len], 0..) |slot, si| {
            const tab = self.tabs[slot.index];
            const is_act = (slot.index == cur);
            var tab_st = if (is_act) self.active_style.over(self.style) else self.inactive_style.over(self.style);
            if (!is_act) {
                if (tab.errors > 0) {
                    tab_st = self.error_style.over(self.style);
                } else if (tab.warnings > 0) {
                    tab_st = self.warning_style.over(self.style);
                }
            }
            if (tab.preview) tab_st = tab_st.withItalic();

            const tab_rect = Rect.init(slot.x, area.y, slot.width, 1);
            buf.fill(tab_rect, " ", tab_st);

            var inner = Rect.init(slot.x + 1, area.y, slot.width -| 2, 1);
            if (tab.pinned and !inner.isEmpty()) {
                inner = rows.left(inner, "◆ ", self.pinned_style.over(tab_st), buf);
            }

            if (slot.close_x) |cx| {
                const trail_glyph = if (tab.dirty) "●" else "×";
                const trail_st = if (tab.dirty) self.dirty_style.over(tab_st) else self.close_style.over(tab_st);
                _ = buf.setCell(cx, area.y, trail_glyph, trail_st);
                if (inner.right() > cx) {
                    inner.width = cx -| inner.x -| 1;
                }
            } else if (tab.dirty and inner.width >= 3) {
                inner = rows.right(inner, "●", 1, self.dirty_style.over(tab_st), buf);
            }

            rows.cut(inner, tab.title, tab_st, buf);

            if (is_act and area.height >= 2) {
                buf.fill(Rect.init(slot.x, area.y + 1, slot.width, 1), "━", self.pinned_style.over(self.style));
            }

            const div_x = slot.x + slot.width;
            if (si + 1 < layout.len and div_x < area.right()) {
                _ = buf.setCell(div_x, area.y, "│", div_st);
            }
        }

        if (layout.has_right) {
            const rx = (layout.split_x orelse area.right()) -| 2;
            if (rx >= area.x and rx < area.right()) {
                _ = buf.setString(rx, area.y, " ›", area.right() - rx, meta);
            }
        }

        if (layout.split_x) |sx| {
            _ = buf.setString(sx, area.y, " ⊞ ", area.right() -| sx, meta);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "editor tabs select, pin, split, and close via keyboard and mouse" {
    var tabs: EditorTabs = .{
        .tabs = &.{
            .{ .title = "main.zig", .pinned = true },
            .{ .title = "editor.zig", .dirty = true, .errors = 1 },
            .{ .title = "readme.md", .preview = true },
        },
    };

    try testing.expectEqual(@as(usize, 1), tabs.dirtyCount());
    try testing.expect(tabs.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), tabs.active);
    try testing.expectEqual(EditorTabAction.select, tabs.takeRequest().?.action);

    try testing.expect(tabs.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expectEqual(EditorTabAction.toggle_pin, tabs.takeRequest().?.action);

    try testing.expect(tabs.handleKey(.{ .code = .{ .char = '\\' } }));
    try testing.expectEqual(EditorTabAction.split_right, tabs.takeRequest().?.action);

    try testing.expect(tabs.handleKey(.{ .code = .{ .char = 'x' } }));
    const close_req = tabs.takeRequest().?;
    try testing.expectEqual(EditorTabAction.close, close_req.action);
    try testing.expectEqual(@as(usize, 1), close_req.index);

    // Clicking the first tab activates index 0.
    const area = Rect.init(0, 0, 50, 2);
    try testing.expect(tabs.handleMouse(.{ .col = 2, .row = 0, .button = .left, .action = .press }, area));
    try testing.expectEqual(@as(usize, 0), tabs.active);

    // Wide UTF-8 title renders safely.
    const wide_tabs: EditorTabs = .{
        .tabs = &.{.{ .title = "設定.zig", .dirty = true }},
    };
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 20, 2));
    defer buf.deinit();
    wide_tabs.render(buf.area, &buf);

    try expectRender(testing.allocator, 0, 0, tabs, "");
    try expectRender(testing.allocator, 1, 1, EditorTabs{}, "N");
}

test "follow brings every tab into view, and the arrows still scroll" {
    const items = [_]EditorTab{
        .{ .title = "pty.zig" },
        .{ .title = "root.zig", .pinned = true },
        .{ .title = "style.zig", .dirty = true },
        .{ .title = "focus.zig" },
        .{ .title = "diff.zig" },
    };
    for (14..70) |width| {
        const area = Rect.init(0, 0, @intCast(width), 2);
        var tabs: EditorTabs = .{ .tabs = &items, .show_split_button = false };
        for (0..items.len) |_| {
            tabs.follow(area);
            // The widest tab takes 13 columns and the arrows 4. With less
            // room, the strip starts at the active tab and cuts it off.
            try testing.expect(tabs.fits(tabs.active, tabs.offset, area) or
                (width < 17 and tabs.offset == tabs.active));
            _ = tabs.handleKey(.{ .code = .right });
        }
        try testing.expectEqual(items.len - 1, tabs.active);

        // From the first tab, clicking the right arrow leads to the last one.
        tabs.active = 0;
        tabs.follow(area);
        try testing.expectEqual(@as(usize, 0), tabs.offset);
        while (tabs.computeLayout(area).has_right) {
            try testing.expect(tabs.handleMouse(.{ .col = area.right() - 1, .row = 0, .button = .left, .action = .press }, area));
            tabs.follow(area);
        }
        try testing.expectEqual(@as(usize, 0), tabs.active);
        try testing.expect(tabs.fits(items.len - 1, tabs.offset, area));
    }

    // Once there is room again, the strip moves back.
    var tabs: EditorTabs = .{ .tabs = &items, .active = 4, .show_split_button = false };
    tabs.follow(.init(0, 0, 20, 2));
    try testing.expect(tabs.offset > 0);
    tabs.follow(.init(0, 0, 80, 2));
    try testing.expectEqual(@as(usize, 0), tabs.offset);
}

test "closeTabAt hits only unpinned tab close buttons" {
    const items = [_]EditorTab{
        .{ .title = "pin.zig", .pinned = true },
        .{ .title = "main.zig" },
    };
    const tabs: EditorTabs = .{ .tabs = &items };
    const area = Rect.init(0, 0, 48, 2);
    const layout = tabs.computeLayout(area);
    try testing.expectEqual(@as(?u16, null), layout.slots[0].close_x);
    const cx = layout.slots[1].close_x.?;

    try testing.expectEqual(@as(?usize, 1), tabs.closeTabAt(.{ .x = cx, .y = 0 }, area));
    try testing.expectEqual(@as(?usize, null), tabs.closeTabAt(.{ .x = cx - 2, .y = 0 }, area));
    try testing.expectEqual(@as(?usize, null), tabs.closeTabAt(.{ .x = cx, .y = 1 }, area));
    try testing.expectEqual(@as(?usize, null), tabs.closeTabAt(.{ .x = layout.slots[0].x + 2, .y = 0 }, area));
}

test "clicking lower row or truncated last tab selects and scrolls it into view" {
    const items = [_]EditorTab{
        .{ .title = "root.zig" },
        .{ .title = "ansi_text.md" },
        .{ .title = "buffer.zig" },
        .{ .title = "edit.zig" },
        .{ .title = "folder.zig" },
        .{ .title = "geometry.zig" },
    };
    var tabs: EditorTabs = .{ .tabs = &items, .active = 0, .show_split_button = false };
    // Width 80 fits tabs 0..4 and truncates tab 5 ("geometry.zig") at the right edge.
    const area = Rect.init(0, 0, 80, 2);
    tabs.follow(area);

    const layout = tabs.computeLayout(area);
    const last_slot = layout.slots[layout.len - 1];
    try testing.expectEqual(@as(usize, 5), last_slot.index);
    try testing.expect(last_slot.width < tabs.naturalWidth(items[5]));
    // Truncated trailing tab omits `close_x` so clicking its right side selects rather than closes it.
    try testing.expectEqual(@as(?u16, null), last_slot.close_x);

    const right_edge_col = last_slot.x + last_slot.width - 1;
    try testing.expect(tabs.handleMouse(.{ .col = right_edge_col, .row = 1, .button = .left, .action = .press }, area));
    const req = tabs.takeRequest().?;
    try testing.expectEqual(EditorTabAction.select, req.action);
    try testing.expectEqual(@as(usize, 5), req.index);
    tabs.follow(area);
    try testing.expect(tabs.fits(5, tabs.offset, area));

    // Scrolling left with `‹` and clicking the already-active last tab brings it back into full view.
    try testing.expect(tabs.handleMouse(.{ .col = 0, .row = 1, .button = .left, .action = .press }, area));
    try testing.expect(!tabs.fits(5, tabs.offset, area));
    const scrolled_layout = tabs.computeLayout(area);
    const cut_slot = scrolled_layout.slots[scrolled_layout.len - 1];
    try testing.expect(tabs.handleMouse(.{ .col = cut_slot.x + 1, .row = 0, .button = .left, .action = .press }, area));
    tabs.follow(area);
    try testing.expect(tabs.fits(5, tabs.offset, area));
}

test "dragging tabs reorders left and right without oscillating on unequal widths" {
    const viewport = @import("../viewport.zig");
    var items = [_]EditorTab{
        .{ .title = "a.zig" },
        .{ .title = "very_long_module.zig" },
        .{ .title = "c.zig" },
    };
    var tabs: EditorTabs = .{ .tabs = &items, .show_split_button = false };
    const area = Rect.init(0, 0, 60, 2);

    // Grab the short first tab and sweep right column-by-column across the wide second tab and third tab.
    try testing.expect(tabs.handleMouse(.{ .col = 2, .row = 0, .button = .left, .action = .press }, area));
    _ = tabs.takeRequest();
    try testing.expectEqual(@as(?usize, 0), tabs.dragging);

    var moves: usize = 0;
    var col: u16 = 3;
    while (col <= 42) : (col += 1) {
        // Drift vertically outside `area` mid-drag to verify horizontal tracking persists.
        const row: u16 = if (col > 20) 5 else 0;
        try testing.expect(tabs.handleMouse(.{ .col = col, .row = row, .button = .left, .action = .drag }, area));
        if (tabs.takeRequest()) |req| {
            try testing.expectEqual(EditorTabAction.move, req.action);
            viewport.moveItem(EditorTab, &items, req.index, req.to);
            moves += 1;
        }
    }
    try testing.expectEqual(@as(usize, 2), moves);
    try testing.expectEqualStrings("very_long_module.zig", items[0].title);
    try testing.expectEqualStrings("c.zig", items[1].title);
    try testing.expectEqualStrings("a.zig", items[2].title);
    try testing.expectEqual(@as(usize, 2), tabs.active);

    // Drag back left to the first slot, then release outside the strip.
    try testing.expect(tabs.handleMouse(.{ .col = 2, .row = 4, .button = .left, .action = .drag }, area));
    const back = tabs.takeRequest().?;
    try testing.expectEqual(EditorTabAction.move, back.action);
    try testing.expectEqual(@as(usize, 2), back.index);
    try testing.expectEqual(@as(usize, 0), back.to);
    viewport.moveItem(EditorTab, &items, back.index, back.to);
    try testing.expectEqualStrings("a.zig", items[0].title);

    try testing.expect(tabs.handleMouse(.{ .col = 2, .row = 4, .button = .left, .action = .release }, area));
    try testing.expectEqual(@as(?usize, null), tabs.dragging);
    try testing.expect(!tabs.handleMouse(.{ .col = 2, .row = 4, .button = .left, .action = .drag }, area));
}
