//! `FileExplorer`: collapsible workspace file tree with indentation guides,
//! git status badges, diagnostic indicators, active-file highlight, and
//! inline path filtering.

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

pub const ExplorerKind = enum {
    dir,
    file,
    symlink,
};

pub const ExplorerGitStatus = enum {
    none,
    modified,
    added,
    deleted,
    untracked,
    ignored,
    conflict,
};

pub const ExplorerAction = enum {
    open,
    toggle_dir,
    new_file,
    rename,
    delete,
};

pub const ExplorerRequest = struct {
    action: ExplorerAction,
    /// Index into `FileExplorer.entries`.
    index: usize,
};

pub const ExplorerEntry = struct {
    name: []const u8,
    path: []const u8 = "",
    depth: u16 = 0,
    kind: ExplorerKind = .file,
    expanded: bool = false,
    git_status: ExplorerGitStatus = .none,
    errors: u16 = 0,
    warnings: u16 = 0,
    dirty: bool = false,
};

pub const FileExplorer = struct {
    title: []const u8 = "EXPLORER",
    entries: []const ExplorerEntry = &.{},
    /// Selected row among currently visible entries.
    selected: usize = 0,
    offset: usize = 0,
    /// Index into `entries` for the currently active editor file.
    active_index: ?usize = null,
    filter: Filter = .{},
    filtering: bool = false,
    show_header: bool = true,
    show_guides: bool = true,
    show_git_status: bool = true,
    show_diagnostics: bool = true,
    request: ?ExplorerRequest = null,
    empty_text: []const u8 = "No files in workspace",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    dir_style: Style = Style.default.withFg(.blue).withBold(),
    file_style: Style = .{},
    active_style: Style = Style.default.withFg(.cyan).withBold(),
    selected_style: Style = Style.default.withReverse(),
    guide_style: Style = Style.default.withDim(),
    git_modified_style: Style = Style.default.withFg(.yellow).withBold(),
    git_added_style: Style = Style.default.withFg(.green).withBold(),
    git_deleted_style: Style = Style.default.withFg(.red).withBold(),
    git_untracked_style: Style = Style.default.withFg(.green),
    git_conflict_style: Style = Style.default.withFg(.magenta).withBold(),
    ignored_style: Style = Style.default.withDim(),
    error_style: Style = Style.default.withFg(.red).withBold(),
    warning_style: Style = Style.default.withFg(.yellow),
    filter_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),

    /// Returns the pending open/toggle/new/rename/delete request, once.
    pub fn takeRequest(self: *FileExplorer) ?ExplorerRequest {
        return rows.take(&self.request);
    }

    const VisibleIter = struct {
        entries: []const ExplorerEntry,
        filter: *const Filter,
        idx: usize = 0,
        skip_depth: ?u16 = null,

        fn next(self: *VisibleIter) ?usize {
            const has_filter = self.filter.len > 0;
            while (self.idx < self.entries.len) {
                const i = self.idx;
                self.idx += 1;
                const e = self.entries[i];

                if (has_filter) {
                    const target = if (e.path.len > 0) e.path else e.name;
                    if (self.filter.matches(e.name) or self.filter.matches(target)) return i;
                    continue;
                }

                if (self.skip_depth) |sd| {
                    if (e.depth > sd) continue;
                    self.skip_depth = null;
                }
                if (e.kind == .dir and !e.expanded) {
                    self.skip_depth = e.depth;
                }
                return i;
            }
            return null;
        }
    };

    fn iter(self: *const FileExplorer) VisibleIter {
        return .{ .entries = self.entries, .filter = &self.filter };
    }

    /// Number of visible rows after folding collapsed directories and filtering.
    pub fn visibleCount(self: *const FileExplorer) usize {
        var it = self.iter();
        var n: usize = 0;
        while (it.next() != null) n += 1;
        return n;
    }

    /// Entry index at visible row `row`, or null if out of range.
    pub fn entryIndexAt(self: *const FileExplorer, row: usize) ?usize {
        var it = self.iter();
        var k: usize = 0;
        while (it.next()) |idx| {
            if (k == row) return idx;
            k += 1;
        }
        return null;
    }

    /// Currently selected entry index into `entries`, if any.
    pub fn selectedEntryIndex(self: *const FileExplorer) ?usize {
        const total = self.visibleCount();
        if (total == 0) return null;
        return self.entryIndexAt(@min(self.selected, total - 1));
    }

    /// Entry index at `pos`, or null when `pos` is outside the visible rows.
    pub fn entryAt(self: *const FileExplorer, pos: geometry.Position, area: Rect) ?usize {
        const total = self.visibleCount();
        if (total == 0 or area.isEmpty() or !area.contains(pos)) return null;
        const body = rows.below(area, self.headerRows(area));
        const row = rows.viewport(self, total, body.height).rowAt(body, pos) orelse return null;
        return self.entryIndexAt(row);
    }

    pub fn gitStatusBadge(status: ExplorerGitStatus) []const u8 {
        return switch (status) {
            .none => "",
            .modified => "M",
            .added => "A",
            .deleted => "D",
            .untracked => "U",
            .ignored => "I",
            .conflict => "!",
        };
    }

    fn gitStyle(self: FileExplorer, status: ExplorerGitStatus) Style {
        return switch (status) {
            .none => self.meta_style,
            .modified => self.git_modified_style,
            .added => self.git_added_style,
            .deleted => self.git_deleted_style,
            .untracked => self.git_untracked_style,
            .ignored => self.ignored_style,
            .conflict => self.git_conflict_style,
        };
    }

    fn headerRows(self: *const FileExplorer, area: Rect) u16 {
        var h: u16 = 0;
        if (self.show_header and area.height > 1) h += 1;
        if ((self.filtering or self.filter.len > 0) and area.height > h + 1) h += 1;
        return h;
    }

    fn findParentVisibleRow(self: *const FileExplorer, cur_row: usize) ?usize {
        const cur_idx = self.entryIndexAt(cur_row) orelse return null;
        const cur_depth = self.entries[cur_idx].depth;
        if (cur_depth == 0) return null;
        var it = self.iter();
        var k: usize = 0;
        var parent_row: ?usize = null;
        while (it.next()) |idx| {
            if (k >= cur_row) break;
            if (self.entries[idx].depth < cur_depth and self.entries[idx].kind == .dir) {
                parent_row = k;
            }
            k += 1;
        }
        return parent_row;
    }

    pub fn handleKey(self: *FileExplorer, key: Key, area: Rect) bool {
        if (!self.focused) return false;

        if (self.filtering) {
            if (key.is(.escape)) {
                self.filtering = false;
                self.filter.clear();
                self.selected = 0;
                self.offset = 0;
                return true;
            }
            if (key.is(.enter)) {
                self.filtering = false;
                return true;
            }
            if (self.filter.handleKey(key)) {
                self.selected = 0;
                self.offset = 0;
                return true;
            }
        }

        if (key.matches('/', .{})) {
            self.filtering = true;
            return true;
        }
        if (key.is(.escape) and self.filter.len > 0) {
            self.filter.clear();
            self.selected = 0;
            self.offset = 0;
            return true;
        }

        const total = self.visibleCount();
        if (total == 0) return false;

        const body = rows.below(area, self.headerRows(area));
        const cur_row = @min(self.selected, total - 1);
        const cur_idx = self.entryIndexAt(cur_row) orelse return false;
        const entry = self.entries[cur_idx];

        if (key.is(.enter) or key.matches(' ', .{})) {
            self.request = .{
                .action = if (entry.kind == .dir) .toggle_dir else .open,
                .index = cur_idx,
            };
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            if (entry.kind == .dir) {
                if (!entry.expanded) {
                    self.request = .{ .action = .toggle_dir, .index = cur_idx };
                } else if (cur_row + 1 < total) {
                    self.selected = cur_row + 1;
                    self.offset = rows.viewport(self, total, body.height).reveal(self.selected);
                }
            } else {
                self.request = .{ .action = .open, .index = cur_idx };
            }
            return true;
        }
        if (key.is(.left) or key.matches('h', .{})) {
            if (entry.kind == .dir and entry.expanded) {
                self.request = .{ .action = .toggle_dir, .index = cur_idx };
                return true;
            }
            if (self.findParentVisibleRow(cur_row)) |p_row| {
                self.selected = p_row;
                self.offset = rows.viewport(self, total, body.height).reveal(self.selected);
                return true;
            }
            return false;
        }
        if (key.matches('n', .{})) {
            self.request = .{ .action = .new_file, .index = cur_idx };
            return true;
        }
        if (key.matches('r', .{})) {
            self.request = .{ .action = .rename, .index = cur_idx };
            return true;
        }
        if (key.matches('d', .{}) or key.is(.delete)) {
            self.request = .{ .action = .delete, .index = cur_idx };
            return true;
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

    pub fn handleMouse(self: *FileExplorer, event: MouseEvent, area: Rect) bool {
        const total = self.visibleCount();
        if (total == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const body = rows.below(area, self.headerRows(area));
        const hit = rows.handleMouse(self, event, body, total);
        if (hit == .row) {
            const idx = self.entryIndexAt(hit.row) orelse return true;
            const entry = self.entries[idx];
            if (entry.kind == .dir) {
                self.request = .{ .action = .toggle_dir, .index = idx };
            } else if (event.clicks >= 2) {
                self.request = .{ .action = .open, .index = idx };
            }
        }
        return hit != .none;
    }

    pub fn render(self: FileExplorer, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        var y_off: u16 = 0;
        if (self.show_header and area.height > 1) {
            var hdr = rows.rowRect(area, y_off);
            hdr = rows.rightFmt(hdr, 4, "{d}", .{self.visibleCount()}, meta, buf);
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
            y_off += 1;
        }
        if ((self.filtering or self.filter.len > 0) and area.height > y_off + 1) {
            var frow = rows.rowRect(area, y_off);
            frow = rows.left(frow, "/", self.filter_style.over(self.style), buf);
            rows.cut(
                frow,
                if (self.filter.len > 0) self.filter.text() else "filter files...",
                if (self.filter.len > 0) self.filter_style.over(self.style) else meta,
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
        var it = self.iter();
        var vis_row: usize = 0;
        var screen_row: u16 = 0;
        const guide_st = self.guide_style.over(self.style);

        while (it.next()) |entry_idx| : (vis_row += 1) {
            if (vis_row < vp.offset) continue;
            if (screen_row >= body.height) break;

            const e = self.entries[entry_idx];
            const is_sel = (vis_row == sel);
            const is_act = (self.active_index != null and self.active_index.? == entry_idx);
            const row = rows.rowRect(body, screen_row);
            const base = rows.start(&self, row, is_sel, buf);
            var rem = row;

            // Right-side git status and diagnostics.
            if (self.show_git_status and e.git_status != .none) {
                const badge = gitStatusBadge(e.git_status);
                rem = rows.right(rem, badge, 4, self.gitStyle(e.git_status).over(base), buf);
            }
            if (self.show_diagnostics and (e.errors > 0 or e.warnings > 0)) {
                if (e.errors > 0) {
                    rem = rows.rightFmt(rem, 4, "E{d}", .{e.errors}, self.error_style.over(base), buf);
                } else {
                    rem = rows.rightFmt(rem, 4, "W{d}", .{e.warnings}, self.warning_style.over(base), buf);
                }
            }
            if (e.dirty) {
                rem = rows.right(rem, "●", 4, self.git_modified_style.over(base), buf);
            }

            // Indentation guides (when not flat-filtering).
            if (self.filter.len == 0) {
                var d: u16 = 0;
                while (d < e.depth and rem.width >= 2) : (d += 1) {
                    rem = rows.left(rem, if (self.show_guides) "│ " else "  ", guide_st.over(base), buf);
                }
            }

            const icon = switch (e.kind) {
                .dir => if (e.expanded) "▾ " else "▸ ",
                .symlink => "↪ ",
                .file => if (is_act) "◆ " else "  ",
            };

            const name_st = blk: {
                if (is_sel and self.focused) break :blk base;
                if (e.git_status == .ignored) break :blk self.ignored_style.over(base);
                if (is_act) break :blk self.active_style.over(base);
                if (e.kind == .dir) break :blk self.dir_style.over(base);
                if (e.errors > 0) break :blk self.error_style.over(base);
                if (e.git_status != .none) break :blk self.gitStyle(e.git_status).over(base);
                break :blk self.file_style.over(base);
            };

            rem = rows.left(rem, icon, name_st, buf);
            const label = if (self.filter.len > 0 and e.path.len > 0) e.path else e.name;
            rows.cut(rem, label, name_st, buf);
            screen_row += 1;
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "file explorer folds directories, filters paths, and emits actions" {
    var entries = [_]ExplorerEntry{
        .{ .name = "src", .path = "src", .depth = 0, .kind = .dir, .expanded = true },
        .{ .name = "main.zig", .path = "src/main.zig", .depth = 1, .kind = .file, .git_status = .modified, .dirty = true },
        .{ .name = "editor.zig", .path = "src/editor.zig", .depth = 1, .kind = .file, .errors = 2 },
        .{ .name = "docs", .path = "docs", .depth = 0, .kind = .dir, .expanded = false },
        .{ .name = "guide.md", .path = "docs/guide.md", .depth = 1, .kind = .file },
        .{ .name = "build.zig", .path = "build.zig", .depth = 0, .kind = .file, .git_status = .untracked },
    };

    var exp: FileExplorer = .{
        .entries = &entries,
        .active_index = 1,
    };

    // Collapsed `docs/` hides `guide.md` -> 5 visible rows.
    try testing.expectEqual(@as(usize, 5), exp.visibleCount());
    const area = Rect.init(0, 0, 30, 8);

    // Move down to `main.zig` and open it.
    try testing.expect(exp.handleKey(.{ .code = .down }, area));
    try testing.expectEqual(@as(?usize, 1), exp.selectedEntryIndex());
    try testing.expect(exp.handleKey(.{ .code = .enter }, area));
    const open_req = exp.takeRequest().?;
    try testing.expectEqual(ExplorerAction.open, open_req.action);
    try testing.expectEqual(@as(usize, 1), open_req.index);

    // Left jumps up to parent `src/`.
    try testing.expect(exp.handleKey(.{ .code = .left }, area));
    try testing.expectEqual(@as(?usize, 0), exp.selectedEntryIndex());

    // Inline filter finds hidden `guide.md`.
    try testing.expect(exp.handleKey(.{ .code = .{ .char = '/' } }, area));
    for ("guide") |c| try testing.expect(exp.handleKey(.{ .code = .{ .char = c } }, area));
    try testing.expectEqual(@as(usize, 1), exp.visibleCount());
    try testing.expectEqual(@as(?usize, 4), exp.selectedEntryIndex());
    try testing.expect(exp.handleKey(.{ .code = .escape }, area));
    try testing.expectEqual(@as(usize, 5), exp.visibleCount());

    // Mouse click on collapsed `docs` requests toggle_dir.
    try testing.expectEqual(@as(?usize, null), exp.entryAt(.{ .x = 3, .y = 0 }, area));
    try testing.expectEqual(@as(?usize, 3), exp.entryAt(.{ .x = 3, .y = 4 }, area));
    try testing.expectEqual(@as(?usize, null), exp.entryAt(.{ .x = 3, .y = 8 }, area));
    try testing.expect(exp.handleMouse(.{ .col = 3, .row = 4, .button = .left, .action = .press }, area));
    const toggle_req = exp.takeRequest().?;
    try testing.expectEqual(ExplorerAction.toggle_dir, toggle_req.action);
    try testing.expectEqual(@as(usize, 3), toggle_req.index);

    // Wide UTF-8 filename renders cleanly.
    var wide_entries = [_]ExplorerEntry{.{ .name = "日本語.zig", .depth = 0, .kind = .file }};
    const wide_exp: FileExplorer = .{ .entries = &wide_entries };
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 16, 3));
    defer buf.deinit();
    wide_exp.render(buf.area, &buf);

    try expectRender(testing.allocator, 0, 0, exp, "");
    try expectRender(testing.allocator, 1, 1, FileExplorer{}, "N");
}
