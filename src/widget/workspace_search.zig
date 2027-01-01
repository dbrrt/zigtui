//! `WorkspaceSearch`: VS Code-style Search sidebar header (`Ctrl+Shift+F`)
//! with query and collapsible replace inputs, Match Case (`Aa`), Whole Word
//! (`ab`), and Regex (`.*`) toggles, include/exclude globs, and match summary.

const std = @import("std");
const Buffer = @import("../buffer.zig").Buffer;
const Rect = @import("../geometry.zig").Rect;
const Style = @import("../style.zig").Style;
const Key = @import("../event.zig").Key;
const MouseEvent = @import("../event.zig").MouseEvent;
const Filter = @import("../filter.zig").Filter;
const rows = @import("../rows.zig");

/// Active input field inside `WorkspaceSearch`.
pub const SearchField = enum {
    query,
    replace,
    include,
    exclude,
};

/// User intent emitted by `WorkspaceSearch`.
pub const WorkspaceSearchAction = enum {
    search,
    replace_all,
    clear,
};

/// Search & Replace sidebar form for workspace-wide text search.
pub const WorkspaceSearch = struct {
    query: Filter = .{},
    replace: Filter = .{},
    include: Filter = .{},
    exclude: Filter = .{},
    active_field: SearchField = .query,
    show_replace: bool = false,
    show_files: bool = false,
    match_case: bool = false,
    whole_word: bool = false,
    use_regex: bool = false,
    /// Match count reported by the caller after running a search.
    match_count: usize = 0,
    /// File count reported by the caller after running a search.
    file_count: usize = 0,
    show_header: bool = true,
    focused: bool = true,
    pending: ?WorkspaceSearchAction = null,

    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_style: Style = Style.default.withFg(.cyan).withBold(),
    on_style: Style = Style.default.withFg(.black).withBg(.cyan).withBold(),
    off_style: Style = Style.default.withDim(),
    placeholder_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),

    /// Returns the last search/replace/clear request, once.
    pub fn takeAction(self: *WorkspaceSearch) ?WorkspaceSearchAction {
        return rows.take(&self.pending);
    }

    fn currentFilter(self: *WorkspaceSearch) *Filter {
        return switch (self.active_field) {
            .query => &self.query,
            .replace => &self.replace,
            .include => &self.include,
            .exclude => &self.exclude,
        };
    }

    fn nextField(self: WorkspaceSearch) SearchField {
        return switch (self.active_field) {
            .query => if (self.show_replace) .replace else if (self.show_files) .include else .query,
            .replace => if (self.show_files) .include else .query,
            .include => .exclude,
            .exclude => .query,
        };
    }

    pub fn handleKey(self: *WorkspaceSearch, key: Key, area: Rect) bool {
        _ = area;
        if (!self.focused) return false;

        if (key.is(.tab)) {
            self.active_field = self.nextField();
            return true;
        }
        if (key.matches('c', .{ .alt = true })) {
            self.match_case = !self.match_case;
            self.pending = .search;
            return true;
        }
        if (key.matches('w', .{ .alt = true })) {
            self.whole_word = !self.whole_word;
            self.pending = .search;
            return true;
        }
        if (key.matches('r', .{ .alt = true })) {
            self.use_regex = !self.use_regex;
            self.pending = .search;
            return true;
        }
        if (key.matches('h', .{ .ctrl = true })) {
            self.show_replace = !self.show_replace;
            if (self.show_replace) self.active_field = .replace else if (self.active_field == .replace) self.active_field = .query;
            return true;
        }
        if (key.matches('f', .{ .alt = true })) {
            self.show_files = !self.show_files;
            if (!self.show_files and (self.active_field == .include or self.active_field == .exclude)) {
                self.active_field = .query;
            }
            return true;
        }
        if (key.is(.enter)) {
            if (self.active_field == .replace and key.mods.ctrl) {
                self.pending = .replace_all;
            } else {
                self.pending = .search;
            }
            return true;
        }
        if (key.is(.escape)) {
            if (self.query.len > 0 or self.replace.len > 0) {
                self.query.clear();
                self.replace.clear();
                self.pending = .clear;
                return true;
            }
            return false;
        }
        if (self.currentFilter().handleKey(key)) {
            self.pending = .search;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *WorkspaceSearch, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position()) or !event.isLeft(.press)) return false;
        const rel = event.row - area.y;
        const q_row: u16 = if (self.show_header and area.height > 1) 1 else 0;

        if (rel == q_row) {
            if (event.col < area.x +| 2) {
                self.show_replace = !self.show_replace;
                return true;
            }
            if (area.width >= 20 and event.col >= area.right() -| 11) {
                const off = event.col - (area.right() -| 11);
                if (off < 3) {
                    self.match_case = !self.match_case;
                } else if (off < 7) {
                    self.whole_word = !self.whole_word;
                } else {
                    self.use_regex = !self.use_regex;
                }
                self.pending = .search;
                return true;
            }
            self.active_field = .query;
            return true;
        }
        if (self.show_replace and rel == q_row +| 1) {
            self.active_field = .replace;
            return true;
        }
        return false;
    }

    fn drawInputRow(
        self: WorkspaceSearch,
        row: Rect,
        prefix: []const u8,
        flt: Filter,
        placeholder: []const u8,
        active: bool,
        buf: *Buffer,
    ) void {
        var rem = row;
        const pref_st = if (active) self.active_style.over(self.style) else self.meta_style.over(self.style);
        rem = rows.left(rem, prefix, pref_st, buf);
        if (flt.len > 0) {
            rows.cut(rem, flt.text(), self.style, buf);
        } else {
            rows.cut(rem, placeholder, self.placeholder_style.over(self.style), buf);
        }
    }

    pub fn render(self: WorkspaceSearch, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);

        const meta = self.meta_style.over(self.style);
        var y: u16 = 0;

        if (self.show_header and area.height > 1) {
            var hdr = rows.rowRect(area, y);
            if (self.match_count > 0 or self.file_count > 0) {
                hdr = rows.rightFmt(hdr, 22, "{d} in {d} files", .{ self.match_count, self.file_count }, meta, buf);
            }
            rows.cut(hdr, "SEARCH", self.header_style.over(self.style), buf);
            y += 1;
        }

        if (y >= area.height) return;
        // Query row + option pills.
        var qrow = rows.rowRect(area, y);
        const on_st = self.on_style.over(self.style);
        const off_st = self.off_style.over(self.style);
        if (qrow.width >= 20) {
            qrow = rows.right(qrow, ".*", 3, if (self.use_regex) on_st else off_st, buf);
            qrow = rows.right(qrow, "ab", 3, if (self.whole_word) on_st else off_st, buf);
            qrow = rows.right(qrow, "Aa", 3, if (self.match_case) on_st else off_st, buf);
        }
        const chev = if (self.show_replace) "▾ " else "▸ ";
        self.drawInputRow(qrow, chev, self.query, "Search", self.active_field == .query, buf);
        y += 1;

        if (self.show_replace and y < area.height) {
            var rrow = rows.rowRect(area, y);
            if (rrow.width >= 20) {
                rrow = rows.right(rrow, "[All]", 6, meta, buf);
            }
            self.drawInputRow(rrow, "  ", self.replace, "Replace", self.active_field == .replace, buf);
            y += 1;
        }

        if (self.show_files and y < area.height) {
            self.drawInputRow(rows.rowRect(area, y), "+ ", self.include, "files to include", self.active_field == .include, buf);
            y += 1;
        }
        if (self.show_files and y < area.height) {
            self.drawInputRow(rows.rowRect(area, y), "- ", self.exclude, "files to exclude", self.active_field == .exclude, buf);
            y += 1;
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "workspace search toggles options, edits query/replace, and emits actions" {
    var ws: WorkspaceSearch = .{
        .match_count = 14,
        .file_count = 4,
    };
    const area = Rect.init(0, 0, 44, 6);

    // Type "foo" -> updates query and emits .search.
    try testing.expect(ws.handleKey(.{ .code = .{ .char = 'f' } }, area));
    try testing.expect(ws.handleKey(.{ .code = .{ .char = 'o' } }, area));
    try testing.expect(ws.handleKey(.{ .code = .{ .char = 'o' } }, area));
    try testing.expectEqualStrings("foo", ws.query.text());
    try testing.expectEqual(WorkspaceSearchAction.search, ws.takeAction().?);

    // Alt+C toggles match case, Alt+R toggles regex.
    try testing.expect(ws.handleKey(.{ .code = .{ .char = 'c' }, .mods = .{ .alt = true } }, area));
    try testing.expect(ws.match_case);
    try testing.expect(ws.handleKey(.{ .code = .{ .char = 'r' }, .mods = .{ .alt = true } }, area));
    try testing.expect(ws.use_regex);

    // Ctrl+H reveals replace input; Ctrl+Enter triggers replace_all.
    try testing.expect(ws.handleKey(.{ .code = .{ .char = 'h' }, .mods = .{ .ctrl = true } }, area));
    try testing.expect(ws.show_replace);
    try testing.expectEqual(SearchField.replace, ws.active_field);
    try testing.expect(ws.handleKey(.{ .code = .enter, .mods = .{ .ctrl = true } }, area));
    try testing.expectEqual(WorkspaceSearchAction.replace_all, ws.takeAction().?);

    // Esc clears query and emits .clear.
    try testing.expect(ws.handleKey(.{ .code = .escape }, area));
    try testing.expectEqual(@as(usize, 0), ws.query.len);
    try testing.expectEqual(WorkspaceSearchAction.clear, ws.takeAction().?);

    try expectRender(testing.allocator, 0, 0, ws, "");
    try expectRender(testing.allocator, 1, 1, WorkspaceSearch{}, "▸");
}
