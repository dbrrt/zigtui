//! `SettingsEditor`: VS Code-style searchable Settings editor (`Ctrl+,`) with
//! User/Workspace scope tabs, modified-only filter, type-aware controls, and
//! reset-to-default requests.

const std = @import("std");
const Buffer = @import("../buffer.zig").Buffer;
const Rect = @import("../geometry.zig").Rect;
const Style = @import("../style.zig").Style;
const Key = @import("../event.zig").Key;
const MouseEvent = @import("../event.zig").MouseEvent;
const Filter = @import("../filter.zig").Filter;
const rows = @import("../rows.zig");

/// Where a setting value applies.
pub const SettingsScope = enum {
    user,
    workspace,
};

/// Input control kind for a setting entry.
pub const SettingKind = enum {
    boolean,
    choice,
    text,
    number,
};

/// One configurable editor or workbench setting.
pub const SettingItem = struct {
    /// Dot-separated identifier, e.g. `"editor.tabSize"`.
    id: []const u8,
    /// Section or category, e.g. `"Editor"`.
    category: []const u8 = "",
    /// Human-readable title.
    title: []const u8,
    /// Short explanation displayed beside or below the setting.
    description: []const u8 = "",
    kind: SettingKind = .text,
    /// Current serialized value (e.g. `"true"`, `"4"`, `"on"`).
    value: []const u8 = "",
    /// Default serialized value for comparison and reset hints.
    default_value: []const u8 = "",
    /// True when the current value differs from default.
    modified: bool = false,
};

/// User intent emitted by `SettingsEditor`.
pub const SettingsAction = enum {
    toggle,
    edit,
    cycle_next,
    cycle_prev,
    reset,
    switch_scope,
};

/// Action paired with the target setting index (0 for `switch_scope`).
pub const SettingsRequest = struct {
    action: SettingsAction,
    index: usize,
};

/// Searchable VS Code-style Settings editor with User/Workspace scopes.
pub const SettingsEditor = struct {
    items: []const SettingItem = &.{},
    scope: SettingsScope = .user,
    /// Show only settings whose `modified` flag is true.
    modified_only: bool = false,
    selected: usize = 0,
    offset: usize = 0,
    query: Filter = .{},
    filtering: bool = false,
    show_header: bool = true,
    empty_text: []const u8 = "No matching settings",
    focused: bool = true,
    pending: ?SettingsRequest = null,

    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_style: Style = Style.default.withFg(.cyan).withBold(),
    selected_style: Style = Style.default.withReverse(),
    key_style: Style = Style.default.withFg(.cyan),
    value_style: Style = Style.default.withFg(.green),
    on_style: Style = Style.default.withFg(.green).withBold(),
    off_style: Style = Style.default.withDim(),
    warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),

    /// Returns the last setting action request, once.
    pub fn takeRequest(self: *SettingsEditor) ?SettingsRequest {
        return rows.take(&self.pending);
    }

    /// Number of settings currently marked modified.
    pub fn modifiedCount(self: SettingsEditor) usize {
        var n: usize = 0;
        for (self.items) |it| {
            if (it.modified) n += 1;
        }
        return n;
    }

    fn matchesItem(self: SettingsEditor, it: SettingItem) bool {
        if (self.modified_only and !it.modified) return false;
        if (self.query.len == 0) return true;
        return self.query.matches(it.id) or
            self.query.matches(it.title) or
            self.query.matches(it.category) or
            self.query.matches(it.description);
    }

    /// Number of settings visible under the active filter.
    pub fn visibleCount(self: SettingsEditor) usize {
        var n: usize = 0;
        for (self.items) |it| {
            if (self.matchesItem(it)) n += 1;
        }
        return n;
    }

    /// Original index in `items` for visible row `vis_row`.
    pub fn itemIndexAt(self: SettingsEditor, vis_row: usize) ?usize {
        var k: usize = 0;
        for (self.items, 0..) |it, i| {
            if (!self.matchesItem(it)) continue;
            if (k == vis_row) return i;
            k += 1;
        }
        return null;
    }

    /// Currently selected setting index in `items`.
    pub fn selectedIndex(self: SettingsEditor) ?usize {
        const total = self.visibleCount();
        if (total == 0) return null;
        return self.itemIndexAt(@min(self.selected, total - 1));
    }

    fn headerRows(self: SettingsEditor, area: Rect) u16 {
        var h: u16 = 0;
        if (self.show_header and area.height > 1) h += 1;
        if ((self.filtering or self.query.len > 0) and area.height > h +| 1) h += 1;
        return h;
    }

    fn isTruthy(val: []const u8) bool {
        return std.ascii.eqlIgnoreCase(val, "true") or
            std.mem.eql(u8, val, "1") or
            std.ascii.eqlIgnoreCase(val, "on");
    }

    pub fn handleKey(self: *SettingsEditor, key: Key, area: Rect) bool {
        if (!self.focused) return false;

        if (self.filtering) {
            if (key.is(.escape) or key.is(.enter)) {
                self.filtering = false;
                return true;
            }
            if (self.query.handleKey(key)) {
                self.selected = 0;
                self.offset = 0;
                return true;
            }
            return false;
        }

        if (key.matches('/', .{})) {
            self.filtering = true;
            return true;
        }
        if (key.is(.escape) and self.query.len > 0) {
            self.query.clear();
            self.selected = 0;
            self.offset = 0;
            return true;
        }
        if (key.is(.tab)) {
            self.scope = if (self.scope == .user) .workspace else .user;
            self.pending = .{ .action = .switch_scope, .index = 0 };
            return true;
        }
        if (key.matches('m', .{})) {
            self.modified_only = !self.modified_only;
            self.selected = 0;
            self.offset = 0;
            return true;
        }

        const total = self.visibleCount();
        if (total == 0) return false;
        const cur_row = @min(self.selected, total - 1);
        const body = rows.below(area, self.headerRows(area));

        if (key.is(.enter) or key.matches(' ', .{})) {
            if (self.itemIndexAt(cur_row)) |idx| {
                const kind = self.items[idx].kind;
                self.pending = .{
                    .action = switch (kind) {
                        .boolean => .toggle,
                        .choice => .cycle_next,
                        .text, .number => .edit,
                    },
                    .index = idx,
                };
            }
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            if (self.itemIndexAt(cur_row)) |idx| {
                const kind = self.items[idx].kind;
                self.pending = .{
                    .action = if (kind == .boolean) .toggle else .cycle_next,
                    .index = idx,
                };
            }
            return true;
        }
        if (key.is(.left) or key.matches('h', .{})) {
            if (self.itemIndexAt(cur_row)) |idx| {
                const kind = self.items[idx].kind;
                self.pending = .{
                    .action = if (kind == .boolean) .toggle else .cycle_prev,
                    .index = idx,
                };
            }
            return true;
        }
        if (key.matches('r', .{})) {
            if (self.itemIndexAt(cur_row)) |idx| {
                self.pending = .{ .action = .reset, .index = idx };
            }
            return true;
        }
        if (key.matches('k', .{})) {
            self.selected = cur_row -| 1;
            self.offset = rows.viewport(self, total, body.height).reveal(self.selected);
            return true;
        }
        if (key.matches('j', .{})) {
            self.selected = @min(cur_row +| 1, total - 1);
            self.offset = rows.viewport(self, total, body.height).reveal(self.selected);
            return true;
        }
        return rows.handleKey(self, key, total, body.height);
    }

    pub fn handleMouse(self: *SettingsEditor, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        if (self.show_header and area.height > 1 and event.row == area.y and event.isLeft(.press)) {
            self.scope = if (self.scope == .user) .workspace else .user;
            self.pending = .{ .action = .switch_scope, .index = 0 };
            return true;
        }
        const total = self.visibleCount();
        if (total == 0) return false;
        const body = rows.below(area, self.headerRows(area));
        const hit = rows.handleMouse(self, event, body, total);
        if (hit == .row and event.clicks >= 2) {
            if (self.itemIndexAt(hit.row)) |idx| {
                const kind = self.items[idx].kind;
                self.pending = .{
                    .action = switch (kind) {
                        .boolean => .toggle,
                        .choice => .cycle_next,
                        .text, .number => .edit,
                    },
                    .index = idx,
                };
            }
        }
        return hit != .none;
    }

    pub fn render(self: SettingsEditor, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);

        const meta = self.meta_style.over(self.style);
        var y_off: u16 = 0;

        if (self.show_header and area.height > 1) {
            var hdr = rows.rowRect(area, y_off);
            const mod_n = self.modifiedCount();
            if (self.modified_only) {
                hdr = rows.rightFmt(hdr, 14, "[mod:{d}]", .{mod_n}, self.warning_style.over(self.style), buf);
            } else {
                hdr = rows.rightFmt(hdr, 10, "{d} mod", .{mod_n}, meta, buf);
            }
            const user_st = if (self.scope == .user) self.active_style.over(self.style) else meta;
            const ws_st = if (self.scope == .workspace) self.active_style.over(self.style) else meta;
            hdr = rows.left(hdr, "SETTINGS  ", self.header_style.over(self.style), buf);
            hdr = rows.left(hdr, if (self.scope == .user) "[User]" else " User ", user_st, buf);
            hdr = rows.left(hdr, " ", meta, buf);
            _ = rows.left(hdr, if (self.scope == .workspace) "[Workspace]" else " Workspace ", ws_st, buf);
            y_off += 1;
        }

        if ((self.filtering or self.query.len > 0) and area.height > y_off +| 1) {
            var frow = rows.rowRect(area, y_off);
            frow = rows.left(frow, "Search: ", self.active_style.over(self.style), buf);
            if (self.query.len > 0) {
                rows.cut(frow, self.query.text(), self.style, buf);
            } else {
                rows.cut(frow, "type setting name or @modified...", meta, buf);
            }
            y_off += 1;
        }

        const body = rows.below(area, y_off);
        if (body.isEmpty()) return;

        const total = self.visibleCount();
        if (total == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        const sel = @min(self.selected, total - 1);
        const vp = rows.viewport(&self, total, body.height);

        var vis_row: usize = 0;
        var screen_row: u16 = 0;
        for (self.items) |it| {
            if (!self.matchesItem(it)) continue;
            defer vis_row += 1;
            if (vis_row < vp.offset) continue;
            if (screen_row >= body.height) break;

            const is_sel = (vis_row == sel);
            const row_st = if (is_sel) self.selected_style.over(self.style) else self.style;
            var rem = rows.rowRect(body, screen_row);
            buf.fill(rem, " ", row_st);

            // Modified bar indicator.
            const bar = if (it.modified) "│ " else "  ";
            const bar_st = if (it.modified and !is_sel) self.warning_style.over(row_st) else row_st;
            rem = rows.left(rem, bar, bar_st, buf);

            // Right-side value control.
            if (rem.width >= 16) {
                switch (it.kind) {
                    .boolean => {
                        const on = isTruthy(it.value);
                        const lbl = if (on) "[✓] on " else "[ ] off";
                        const st = if (is_sel) row_st else if (on) self.on_style.over(row_st) else self.off_style.over(row_st);
                        rem = rows.right(rem, lbl, 7, st, buf);
                    },
                    .choice => {
                        var vbuf: [40]u8 = undefined;
                        const s = std.fmt.bufPrint(&vbuf, "‹ {s} ›", .{it.value}) catch it.value;
                        const w = @min(@as(u16, 18), rem.width / 2);
                        rem = rows.right(rem, s, w, if (is_sel) row_st else self.value_style.over(row_st), buf);
                    },
                    .text, .number => {
                        const w = @min(@as(u16, 18), rem.width / 2);
                        rem = rows.right(rem, it.value, w, if (is_sel) row_st else self.value_style.over(row_st), buf);
                    },
                }
            }

            // Setting id + title / description.
            const id_st = if (is_sel) row_st else self.key_style.over(row_st);
            rem = rows.left(rem, it.id, id_st, buf);
            if (!rem.isEmpty() and it.description.len > 0) {
                rem = rows.left(rem, "  ", row_st, buf);
                rows.cut(rem, it.description, if (is_sel) row_st else meta, buf);
            } else if (!rem.isEmpty() and it.title.len > 0) {
                rem = rows.left(rem, "  ", row_st, buf);
                rows.cut(rem, it.title, if (is_sel) row_st else meta, buf);
            }
            screen_row += 1;
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "settings editor filters, switches scope, and emits edit requests" {
    var ed: SettingsEditor = .{
        .items = &.{
            .{ .id = "editor.tabSize", .category = "Editor", .title = "Tab Size", .kind = .number, .value = "4", .default_value = "4" },
            .{ .id = "editor.wordWrap", .category = "Editor", .title = "Word Wrap", .kind = .choice, .value = "on", .default_value = "off", .modified = true },
            .{ .id = "files.autoSave", .category = "Files", .title = "Auto Save", .kind = .boolean, .value = "true", .default_value = "false", .modified = true },
        },
    };
    const area = Rect.init(0, 0, 64, 6);

    try testing.expectEqual(@as(usize, 2), ed.modifiedCount());
    try testing.expectEqual(@as(usize, 3), ed.visibleCount());

    // Switch scope with Tab.
    try testing.expect(ed.handleKey(.{ .code = .tab }, area));
    try testing.expectEqual(SettingsScope.workspace, ed.scope);
    try testing.expectEqual(SettingsAction.switch_scope, ed.takeRequest().?.action);

    // Filter modified-only with `m`.
    try testing.expect(ed.handleKey(.{ .code = .{ .char = 'm' } }, area));
    try testing.expectEqual(@as(usize, 2), ed.visibleCount());

    // Move to Auto Save (boolean) and press Enter -> toggle.
    try testing.expect(ed.handleKey(.{ .code = .down }, area));
    try testing.expect(ed.handleKey(.{ .code = .enter }, area));
    const req = ed.takeRequest().?;
    try testing.expectEqual(SettingsAction.toggle, req.action);
    try testing.expectEqual(@as(usize, 2), req.index);

    // Reset with `r`.
    try testing.expect(ed.handleKey(.{ .code = .{ .char = 'r' } }, area));
    try testing.expectEqual(SettingsAction.reset, ed.takeRequest().?.action);

    // Wide UTF-8 renders safely.
    const wide: SettingsEditor = .{
        .items = &.{.{ .id = "editor.font", .title = "フォント", .value = "日本語", .modified = true }},
    };
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 30, 3));
    defer buf.deinit();
    wide.render(buf.area, &buf);

    try expectRender(testing.allocator, 0, 0, ed, "");
    try expectRender(testing.allocator, 1, 1, SettingsEditor{}, "N");
}
