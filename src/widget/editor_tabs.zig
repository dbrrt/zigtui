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
};

pub const EditorTabRequest = struct {
    action: EditorTabAction,
    index: usize,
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
        slots: [32]Slot = undefined,
        len: usize = 0,
        has_left: bool = false,
        has_right: bool = false,
        split_x: ?u16 = null,
        split_w: u16 = 0,
    };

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
            // Reserve 2 cols for right overflow indicator if more tabs follow.
            const reserve_right: u16 = if (i + 1 < self.tabs.len) 2 else 0;
            const avail = remaining -| reserve_right;
            if (avail < 3) {
                if (i < self.tabs.len) out.has_right = true;
                break;
            }

            const title_w = text.width(tab.title);
            const prefix_w: u16 = if (tab.pinned) 2 else 0;
            const suffix_w: u16 = if (tab.dirty) 2 else if (self.show_close and !tab.pinned) 2 else 0;
            const ideal = @min(@as(u16, 2) +| prefix_w +| title_w +| suffix_w, avail);
            const w = @max(@min(ideal, avail), @min(@as(u16, 3), avail));

            const close_x: ?u16 = if (self.show_close and !tab.pinned and w >= 4) x + w - 2 else null;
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

    fn selectIndex(self: *EditorTabs, idx: usize) void {
        if (self.tabs.len == 0) return;
        const clamped = @min(idx, self.tabs.len - 1);
        self.active = clamped;
        if (clamped < self.offset) self.offset = clamped;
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
            self.request = .{ .action = .move_left, .index = cur };
            return true;
        }
        if (key.matches(']', .{})) {
            self.request = .{ .action = .move_right, .index = cur };
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *EditorTabs, event: MouseEvent, area: Rect) bool {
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
        if (event.row != area.y) return false;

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
                    if (slot.close_x) |cx| {
                        if (event.col == cx) {
                            self.request = .{ .action = .close, .index = slot.index };
                            return true;
                        }
                    }
                    self.selectIndex(slot.index);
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
