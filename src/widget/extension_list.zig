//! `ExtensionList`: VS Code-style Extensions sidebar and marketplace browser
//! with installed/update/disabled badges, status filter tabs, inline search,
//! and install, update, enable, disable, and uninstall actions.

const std = @import("std");
const Filter = @import("../filter.zig").Filter;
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

pub const ExtensionState = enum {
    installed,
    available,
    disabled,
    update_available,
};

pub const ExtensionFilter = enum {
    all,
    installed,
    available,
    updates,

    pub fn next(self: ExtensionFilter) ExtensionFilter {
        return switch (self) {
            .all => .installed,
            .installed => .available,
            .available => .updates,
            .updates => .all,
        };
    }

    pub fn label(self: ExtensionFilter) []const u8 {
        return switch (self) {
            .all => "all",
            .installed => "installed",
            .available => "marketplace",
            .updates => "updates",
        };
    }
};

pub const ExtensionAction = enum {
    install,
    update,
    enable,
    disable,
    uninstall,
};

pub const ExtensionRequest = struct {
    action: ExtensionAction,
    /// Index into `ExtensionList.extensions`.
    index: usize,
};

pub const ExtensionItem = struct {
    id: []const u8,
    name: []const u8,
    publisher: []const u8 = "",
    version: []const u8 = "",
    description: []const u8 = "",
    downloads: []const u8 = "",
    /// Rating in tenths of a star (e.g. 48 renders as "4.8★"). Zero omits rating.
    rating: u8 = 0,
    state: ExtensionState = .installed,
};

pub const ExtensionList = struct {
    title: []const u8 = "EXTENSIONS",
    extensions: []const ExtensionItem = &.{},
    selected: usize = 0,
    offset: usize = 0,
    status_filter: ExtensionFilter = .all,
    query: Filter = .{},
    filtering: bool = false,
    show_header: bool = true,
    show_description: bool = true,
    request: ?ExtensionRequest = null,
    empty_text: []const u8 = "No matching extensions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    name_style: Style = Style.default.withBold(),
    installed_style: Style = Style.default.withFg(.green).withBold(),
    available_style: Style = Style.default.withFg(.cyan),
    disabled_style: Style = Style.default.withDim(),
    update_style: Style = Style.default.withFg(.yellow).withBold(),
    filter_style: Style = Style.default.withFg(.cyan),
    selected_style: Style = Style.default.withReverse(),
    meta_style: Style = Style.default.withDim(),

    /// Returns the pending install/update/enable/disable/uninstall request, once.
    pub fn takeRequest(self: *ExtensionList) ?ExtensionRequest {
        return rows.take(&self.request);
    }

    /// Number of extensions currently installed (including disabled and updateable).
    pub fn installedCount(self: ExtensionList) usize {
        var n: usize = 0;
        for (self.extensions) |ext| {
            if (ext.state != .available) n += 1;
        }
        return n;
    }

    fn matchesItem(self: *const ExtensionList, ext: ExtensionItem) bool {
        const status_ok = switch (self.status_filter) {
            .all => true,
            .installed => ext.state == .installed or ext.state == .disabled or ext.state == .update_available,
            .available => ext.state == .available,
            .updates => ext.state == .update_available,
        };
        if (!status_ok) return false;
        if (self.query.len == 0) return true;
        return self.query.matches(ext.name) or
            self.query.matches(ext.id) or
            self.query.matches(ext.publisher) or
            self.query.matches(ext.description);
    }

    /// Number of extensions visible under the active status and search filters.
    pub fn visibleCount(self: *const ExtensionList) usize {
        var n: usize = 0;
        for (self.extensions) |ext| {
            if (self.matchesItem(ext)) n += 1;
        }
        return n;
    }

    /// Index into `extensions` at visible row `row`, or null if out of range.
    pub fn itemIndexAt(self: *const ExtensionList, row: usize) ?usize {
        var k: usize = 0;
        for (self.extensions, 0..) |ext, i| {
            if (!self.matchesItem(ext)) continue;
            if (k == row) return i;
            k += 1;
        }
        return null;
    }

    pub fn stateBadge(state: ExtensionState) []const u8 {
        return switch (state) {
            .installed => "● INST",
            .available => "+ GET ",
            .disabled => "○ OFF ",
            .update_available => "↑ UPD ",
        };
    }

    fn primaryAction(state: ExtensionState) ExtensionAction {
        return switch (state) {
            .available => .install,
            .update_available => .update,
            .disabled => .enable,
            .installed => .disable,
        };
    }

    fn headerRows(self: *const ExtensionList, area: Rect) u16 {
        var h: u16 = 0;
        if (self.show_header and area.height > 1) h += 1;
        if ((self.filtering or self.query.len > 0) and area.height > h + 1) h += 1;
        return h;
    }

    pub fn handleKey(self: *ExtensionList, key: Key, area: Rect) bool {
        if (!self.focused) return false;

        if (self.filtering) {
            if (key.is(.escape)) {
                self.filtering = false;
                self.query.clear();
                self.selected = 0;
                self.offset = 0;
                return true;
            }
            if (key.is(.enter)) {
                self.filtering = false;
                return true;
            }
            if (self.query.handleKey(key)) {
                self.selected = 0;
                self.offset = 0;
                return true;
            }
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
        if (key.matches('f', .{})) {
            self.status_filter = self.status_filter.next();
            self.selected = 0;
            self.offset = 0;
            return true;
        }

        const total = self.visibleCount();
        if (total == 0) return false;

        const body = rows.below(area, self.headerRows(area));
        const cur_row = @min(self.selected, total - 1);
        const cur_idx = self.itemIndexAt(cur_row) orelse return false;
        const ext = self.extensions[cur_idx];

        if (key.is(.enter) or key.matches('i', .{})) {
            self.request = .{ .action = primaryAction(ext.state), .index = cur_idx };
            return true;
        }
        if (key.matches('e', .{})) {
            if (ext.state == .installed or ext.state == .update_available) {
                self.request = .{ .action = .disable, .index = cur_idx };
                return true;
            }
            if (ext.state == .disabled) {
                self.request = .{ .action = .enable, .index = cur_idx };
                return true;
            }
            return false;
        }
        if (key.matches('x', .{}) or key.is(.delete)) {
            if (ext.state != .available) {
                self.request = .{ .action = .uninstall, .index = cur_idx };
                return true;
            }
            return false;
        }
        if (key.matches('k', .{})) {
            self.selected = cur_row -| 1;
            self.offset = rows.viewport(self, total, body.height).reveal(self.selected);
            return true;
        }
        if (key.matches('j', .{})) {
            self.selected = @min(cur_row + 1, total - 1);
            self.offset = rows.viewport(self, total, body.height).reveal(self.selected);
            return true;
        }
        return rows.handleKey(self, key, total, body.height);
    }

    pub fn handleMouse(self: *ExtensionList, event: MouseEvent, area: Rect) bool {
        const total = self.visibleCount();
        if (total == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const body = rows.below(area, self.headerRows(area));
        const hit = rows.handleMouse(self, event, body, total);
        if (hit == .row and event.clicks >= 2) {
            if (self.itemIndexAt(hit.row)) |idx| {
                self.request = .{ .action = primaryAction(self.extensions[idx].state), .index = idx };
            }
        }
        return hit != .none;
    }

    fn stateStyle(self: ExtensionList, state: ExtensionState) Style {
        return switch (state) {
            .installed => self.installed_style,
            .available => self.available_style,
            .disabled => self.disabled_style,
            .update_available => self.update_style,
        };
    }

    pub fn render(self: ExtensionList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        var y_off: u16 = 0;
        if (self.show_header and area.height > 1) {
            var hdr = rows.rowRect(area, y_off);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} inst [{s}]",
                .{ self.installedCount(), self.status_filter.label() },
                self.filter_style.over(self.style),
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
            y_off += 1;
        }
        if ((self.filtering or self.query.len > 0) and area.height > y_off + 1) {
            var frow = rows.rowRect(area, y_off);
            frow = rows.left(frow, "/", self.filter_style.over(self.style), buf);
            rows.cut(
                frow,
                if (self.query.len > 0) self.query.text() else "search extensions...",
                if (self.query.len > 0) self.filter_style.over(self.style) else meta,
                buf,
            );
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

        for (self.extensions) |ext| {
            if (!self.matchesItem(ext)) continue;
            defer vis_row += 1;
            if (vis_row < vp.offset) continue;
            if (screen_row >= body.height) break;

            const is_sel = (vis_row == sel);
            const row = rows.rowRect(body, screen_row);
            const base = rows.start(&self, row, is_sel, buf);
            var rem = row;

            if (ext.rating > 0) {
                rem = rows.rightFmt(rem, 8, "{d}.{d}★", .{ ext.rating / 10, ext.rating % 10 }, self.update_style.over(base), buf);
            }
            if (ext.downloads.len > 0) {
                rem = rows.right(rem, ext.downloads, 8, self.meta_style.over(base), buf);
            }
            if (ext.version.len > 0) {
                rem = rows.rightFmt(rem, 8, "v{s}", .{ext.version}, self.meta_style.over(base), buf);
            }

            rem = rows.leftFmt(rem, "[{s}] ", .{stateBadge(ext.state)}, self.stateStyle(ext.state).over(base), buf);
            const name_st = if (is_sel and self.focused) base else if (ext.state == .disabled) self.disabled_style.over(base) else self.name_style.over(base);
            rem = rows.left(rem, ext.name, name_st, buf);

            if (ext.publisher.len > 0 and rem.width > 4) {
                rem = rows.leftFmt(rem, " @{s}", .{ext.publisher}, self.meta_style.over(base), buf);
            }
            if (self.show_description and ext.description.len > 0 and rem.width > 4) {
                rem = rows.left(rem, " — ", self.meta_style.over(base), buf);
                rows.cut(rem, ext.description, self.meta_style.over(base), buf);
            }
            screen_row += 1;
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "extension list filters by status and query and emits marketplace actions" {
    var list: ExtensionList = .{
        .extensions = &.{
            .{ .id = "ziglang.vscode-zig", .name = "Zig Language", .publisher = "ziglang", .version = "0.6.0", .downloads = "420K", .rating = 49, .state = .installed },
            .{ .id = "eamodio.gitlens", .name = "GitLens", .publisher = "gitkraken", .version = "15.2", .downloads = "32M", .rating = 46, .state = .update_available },
            .{ .id = "rust-lang.rust-analyzer", .name = "rust-analyzer", .publisher = "rust-lang", .version = "0.4.1", .downloads = "5.8M", .rating = 48, .state = .available },
            .{ .id = "ms.spell", .name = "Spell Check", .publisher = "ms", .version = "1.0.0", .state = .disabled },
        },
    };
    const area = Rect.init(0, 0, 62, 6);

    try testing.expectEqual(@as(usize, 3), list.installedCount());
    try testing.expectEqual(@as(usize, 4), list.visibleCount());

    // Move to GitLens (update_available) and press Enter -> update.
    try testing.expect(list.handleKey(.{ .code = .down }, area));
    try testing.expect(list.handleKey(.{ .code = .enter }, area));
    const upd = list.takeRequest().?;
    try testing.expectEqual(ExtensionAction.update, upd.action);
    try testing.expectEqual(@as(usize, 1), upd.index);

    // Press `x` -> uninstall.
    try testing.expect(list.handleKey(.{ .code = .{ .char = 'x' } }, area));
    try testing.expectEqual(ExtensionAction.uninstall, list.takeRequest().?.action);

    // Cycle status filter: all -> installed -> available -> updates.
    try testing.expect(list.handleKey(.{ .code = .{ .char = 'f' } }, area));
    try testing.expectEqual(ExtensionFilter.installed, list.status_filter);
    try testing.expectEqual(@as(usize, 3), list.visibleCount());
    try testing.expect(list.handleKey(.{ .code = .{ .char = 'f' } }, area));
    try testing.expectEqual(ExtensionFilter.available, list.status_filter);
    try testing.expectEqual(@as(usize, 1), list.visibleCount());
    try testing.expect(list.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(ExtensionAction.install, list.takeRequest().?.action);

    // Inline search matches wide UTF-8 names safely.
    var wide_list: ExtensionList = .{
        .extensions = &.{.{ .id = "jp.pack", .name = "日本語パック", .publisher = "ms", .version = "1.0", .state = .installed }},
    };
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 44, 3));
    defer buf.deinit();
    wide_list.render(buf.area, &buf);

    try expectRender(testing.allocator, 0, 0, list, "");
    try expectRender(testing.allocator, 1, 1, ExtensionList{}, "N");
}
