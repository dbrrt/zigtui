//! `WelcomePage`: VS Code-style Start / Get Started workbench page shown when
//! no editor tab is open, featuring Start actions, Recent Workspaces, and
//! Walkthrough progress items.

const std = @import("std");
const Buffer = @import("../buffer.zig").Buffer;
const Position = @import("../geometry.zig").Position;
const Rect = @import("../geometry.zig").Rect;
const Style = @import("../style.zig").Style;
const Key = @import("../event.zig").Key;
const MouseEvent = @import("../event.zig").MouseEvent;
const rows = @import("../rows.zig");

/// Section inside `WelcomePage`.
pub const WelcomeSection = enum {
    start,
    recent,
    walkthrough,
};

/// A quick-start command entry (e.g. New File, Open Folder, Clone Repo).
pub const StartAction = struct {
    id: []const u8,
    icon: []const u8 = "▸",
    label: []const u8,
    shortcut: []const u8 = "",
};

/// A recently opened folder or workspace.
pub const RecentWorkspace = struct {
    name: []const u8,
    path: []const u8 = "",
};

/// A guided onboarding walkthrough with completion progress.
pub const WalkthroughItem = struct {
    id: []const u8,
    title: []const u8,
    done: u16 = 0,
    total: u16 = 1,
};

/// Selection emitted when the user activates an item on `WelcomePage`.
pub const WelcomeSelection = struct {
    section: WelcomeSection,
    index: usize,
};

/// VS Code-style Get Started / Welcome workbench tab.
pub const WelcomePage = struct {
    title: []const u8 = "ZigCode",
    subtitle: []const u8 = "Editing evolved, in the terminal",
    actions: []const StartAction = &.{},
    recent: []const RecentWorkspace = &.{},
    walkthroughs: []const WalkthroughItem = &.{},
    selected: usize = 0,
    offset: usize = 0,
    focused: bool = true,
    activated: ?WelcomeSelection = null,

    style: Style = .{},
    title_style: Style = Style.default.withFg(.cyan).withBold(),
    heading_style: Style = Style.default.withBold(),
    selected_style: Style = Style.default.withReverse(),
    link_style: Style = Style.default.withFg(.cyan),
    filled_style: Style = Style.default.withFg(.green),
    meta_style: Style = Style.default.withDim(),

    /// Returns the last activated start action, recent workspace, or walkthrough, once.
    pub fn takeActivated(self: *WelcomePage) ?WelcomeSelection {
        return rows.take(&self.activated);
    }

    /// Total number of selectable entries across Start, Recent, and Walkthroughs.
    pub fn totalItems(self: WelcomePage) usize {
        return self.actions.len +| self.recent.len +| self.walkthroughs.len;
    }

    fn resolve(self: WelcomePage, flat: usize) ?WelcomeSelection {
        if (flat < self.actions.len) return .{ .section = .start, .index = flat };
        const rem1 = flat - self.actions.len;
        if (rem1 < self.recent.len) return .{ .section = .recent, .index = rem1 };
        const rem2 = rem1 - self.recent.len;
        if (rem2 < self.walkthroughs.len) return .{ .section = .walkthrough, .index = rem2 };
        return null;
    }

    const RowKind = union(enum) {
        heading: []const u8,
        item: struct { flat: usize, sel: WelcomeSelection },
        blank,
    };

    const max_rows = 64;

    fn buildRows(self: WelcomePage, out: *[max_rows]RowKind) []const RowKind {
        var n: usize = 0;
        var flat: usize = 0;

        if (self.actions.len > 0 and n < max_rows) {
            out[n] = .{ .heading = "Start" };
            n += 1;
            for (0..self.actions.len) |i| {
                if (n >= max_rows) break;
                out[n] = .{ .item = .{ .flat = flat, .sel = .{ .section = .start, .index = i } } };
                n += 1;
                flat += 1;
            }
        }
        if (self.recent.len > 0 and n < max_rows) {
            if (n > 0 and n < max_rows) {
                out[n] = .blank;
                n += 1;
            }
            if (n < max_rows) {
                out[n] = .{ .heading = "Recent" };
                n += 1;
            }
            for (0..self.recent.len) |i| {
                if (n >= max_rows) break;
                out[n] = .{ .item = .{ .flat = flat, .sel = .{ .section = .recent, .index = i } } };
                n += 1;
                flat += 1;
            }
        }
        if (self.walkthroughs.len > 0 and n < max_rows) {
            if (n > 0 and n < max_rows) {
                out[n] = .blank;
                n += 1;
            }
            if (n < max_rows) {
                out[n] = .{ .heading = "Walkthroughs" };
                n += 1;
            }
            for (0..self.walkthroughs.len) |i| {
                if (n >= max_rows) break;
                out[n] = .{ .item = .{ .flat = flat, .sel = .{ .section = .walkthrough, .index = i } } };
                n += 1;
                flat += 1;
            }
        }
        return out[0..n];
    }

    fn headerRows(self: WelcomePage, area: Rect) u16 {
        if (area.height <= 3) return 0;
        var h: u16 = 0;
        if (self.title.len > 0) h += 1;
        if (self.subtitle.len > 0 and area.height > h +| 2) h += 1;
        if (h > 0 and area.height > h +| 2) h += 1; // blank separator
        return h;
    }

    pub fn handleKey(self: *WelcomePage, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        const total = self.totalItems();
        if (total == 0) return false;
        const cur = @min(self.selected, total - 1);
        const body = rows.below(area, self.headerRows(area));

        if (key.is(.enter) or key.matches(' ', .{})) {
            self.activated = self.resolve(cur);
            return true;
        }
        if (key.matches('k', .{})) {
            self.selected = cur -| 1;
            self.offset = rows.viewport(self, total, body.height).reveal(self.selected);
            return true;
        }
        if (key.matches('j', .{})) {
            self.selected = @min(cur +| 1, total - 1);
            self.offset = rows.viewport(self, total, body.height).reveal(self.selected);
            return true;
        }
        return rows.handleKey(self, key, total, body.height);
    }

    /// Selectable item at `pos`, or null on headings, blank rows, or outside `area`.
    pub fn itemAt(self: WelcomePage, pos: Position, area: Rect) ?WelcomeSelection {
        if (area.isEmpty() or !area.contains(pos) or self.totalItems() == 0) return null;
        const body = rows.below(area, self.headerRows(area));
        if (!body.contains(pos)) return null;
        var scratch: [max_rows]RowKind = undefined;
        const list = self.buildRows(&scratch);
        if (list.len == 0) return null;
        const start = @min(self.offset, list.len - 1);
        const idx = start +| (pos.y - body.y);
        if (idx < list.len) {
            switch (list[idx]) {
                .item => |it| return it.sel,
                else => {},
            }
        }
        return null;
    }

    pub fn handleMouse(self: *WelcomePage, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        const total = self.totalItems();
        if (total == 0) return false;
        const body = rows.below(area, self.headerRows(area));
        if (!body.contains(event.position())) return false;

        if (event.action == .scroll_up) {
            self.selected = @min(self.selected, total - 1) -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected = @min(@min(self.selected, total - 1) +| 1, total - 1);
            return true;
        }
        if (!event.isLeft(.press)) return false;

        var scratch: [max_rows]RowKind = undefined;
        const list = self.buildRows(&scratch);
        if (list.len == 0) return false;
        const start = @min(self.offset, list.len - 1);
        const idx = start +| (event.row - body.y);
        if (idx < list.len) {
            switch (list[idx]) {
                .item => |it| {
                    self.selected = it.flat;
                    self.activated = it.sel;
                    return true;
                },
                else => {},
            }
        }
        return false;
    }

    pub fn render(self: WelcomePage, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);

        const meta = self.meta_style.over(self.style);
        const pad_x: u16 = if (area.width >= 20) 2 else 0;
        const inner = Rect.init(area.x +| pad_x, area.y, area.width -| (pad_x *| 2), area.height);
        if (inner.isEmpty()) return;

        var y: u16 = 0;
        if (inner.height > 3 and self.title.len > 0) {
            rows.cut(rows.rowRect(inner, y), self.title, self.title_style.over(self.style), buf);
            y += 1;
            if (self.subtitle.len > 0 and inner.height > y +| 2) {
                rows.cut(rows.rowRect(inner, y), self.subtitle, meta, buf);
                y += 1;
            }
            if (inner.height > y +| 2) y += 1;
        }

        const body = rows.below(inner, y);
        if (body.isEmpty()) return;

        var scratch: [max_rows]RowKind = undefined;
        const list = self.buildRows(&scratch);
        if (list.len == 0) {
            rows.cut(rows.rowRect(body, 0), self.title, self.title_style.over(self.style), buf);
            return;
        }

        const total = self.totalItems();
        const sel = if (total > 0) @min(self.selected, total - 1) else 0;
        const start = @min(self.offset, list.len -| 1);

        var r: u16 = 0;
        while (r < body.height and start + r < list.len) : (r += 1) {
            var rem = rows.rowRect(body, r);
            switch (list[start + r]) {
                .blank => {},
                .heading => |h| {
                    rows.cut(rem, h, self.heading_style.over(self.style), buf);
                },
                .item => |it| {
                    const is_sel = (it.flat == sel);
                    const row_st = if (is_sel) self.selected_style.over(self.style) else self.style;
                    buf.fill(rem, " ", row_st);

                    switch (it.sel.section) {
                        .start => {
                            const act = self.actions[it.sel.index];
                            if (act.shortcut.len > 0 and rem.width >= 20) {
                                rem = rows.right(rem, act.shortcut, @min(@as(u16, 14), rem.width / 3), if (is_sel) row_st else meta, buf);
                            }
                            rem = rows.left(rem, "  ", row_st, buf);
                            rem = rows.left(rem, act.icon, if (is_sel) row_st else self.link_style.over(row_st), buf);
                            rem = rows.left(rem, " ", row_st, buf);
                            rows.cut(rem, act.label, if (is_sel) row_st else self.link_style.over(row_st), buf);
                        },
                        .recent => {
                            const rec = self.recent[it.sel.index];
                            rem = rows.left(rem, "  ", row_st, buf);
                            rem = rows.left(rem, rec.name, if (is_sel) row_st else self.link_style.over(row_st), buf);
                            if (rec.path.len > 0 and !rem.isEmpty()) {
                                rem = rows.left(rem, "  ", row_st, buf);
                                rows.cut(rem, rec.path, if (is_sel) row_st else meta, buf);
                            }
                        },
                        .walkthrough => {
                            const wt = self.walkthroughs[it.sel.index];
                            const denom: u16 = @max(@as(u16, 1), wt.total);
                            const done: u16 = @min(wt.done, denom);
                            if (rem.width >= 18) {
                                rem = rows.rightFmt(
                                    rem,
                                    8,
                                    "{d}/{d}",
                                    .{ done, denom },
                                    if (is_sel) row_st else if (done == denom) self.filled_style.over(row_st) else meta,
                                    buf,
                                );
                            }
                            rem = rows.left(rem, "  ★ ", if (is_sel) row_st else self.filled_style.over(row_st), buf);
                            rows.cut(rem, wt.title, row_st, buf);
                        },
                    }
                },
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "welcome page navigates across start, recent, and walkthrough sections" {
    var wp: WelcomePage = .{
        .actions = &.{
            .{ .id = "new_file", .label = "New File...", .shortcut = "Ctrl+N" },
            .{ .id = "open_folder", .label = "Open Folder...", .shortcut = "Ctrl+K Ctrl+O" },
        },
        .recent = &.{
            .{ .name = "zigtui", .path = "~/dev/zigtui" },
        },
        .walkthroughs = &.{
            .{ .id = "zig_setup", .title = "Get Started with Zig", .done = 3, .total = 5 },
        },
    };
    const area = Rect.init(0, 0, 56, 14);

    try testing.expectEqual(@as(usize, 4), wp.totalItems());

    // Enter activates first Start action.
    try testing.expect(wp.handleKey(.{ .code = .enter }, area));
    const a1 = wp.takeActivated().?;
    try testing.expectEqual(WelcomeSection.start, a1.section);
    try testing.expectEqual(@as(usize, 0), a1.index);

    // Move down twice -> Recent workspace 0.
    try testing.expect(wp.handleKey(.{ .code = .down }, area));
    try testing.expect(wp.handleKey(.{ .code = .down }, area));
    try testing.expect(wp.handleKey(.{ .code = .enter }, area));
    const a2 = wp.takeActivated().?;
    try testing.expectEqual(WelcomeSection.recent, a2.section);
    try testing.expectEqual(@as(usize, 0), a2.index);

    // Move down once more -> Walkthrough 0.
    try testing.expect(wp.handleKey(.{ .code = .down }, area));
    try testing.expect(wp.handleKey(.{ .code = .enter }, area));
    const a3 = wp.takeActivated().?;
    try testing.expectEqual(WelcomeSection.walkthrough, a3.section);
    try testing.expectEqual(@as(usize, 0), a3.index);

    // Wide UTF-8 renders safely.
    const wide: WelcomePage = .{
        .title = "開始ページ",
        .recent = &.{.{ .name = "プロジェクト", .path = "~/開発" }},
    };
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 32, 8));
    defer buf.deinit();
    wide.render(buf.area, &buf);

    try expectRender(testing.allocator, 0, 0, wp, "");
    try expectRender(testing.allocator, 1, 1, WelcomePage{}, "Z");
}
