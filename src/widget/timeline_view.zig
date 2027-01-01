//! `TimelineView`: VS Code-style Explorer "TIMELINE" pane displaying
//! chronological git commits, local file saves, and milestones for the
//! active file with diff, open, and restore requests.

const std = @import("std");
const Buffer = @import("../buffer.zig").Buffer;
const Rect = @import("../geometry.zig").Rect;
const Style = @import("../style.zig").Style;
const Key = @import("../event.zig").Key;
const MouseEvent = @import("../event.zig").MouseEvent;
const rows = @import("../rows.zig");

/// Origin of a timeline event.
pub const TimelineSource = enum {
    git_commit,
    local_save,
    tag,
    test_run,
};

/// One chronological entry for the active file.
pub const TimelineEvent = struct {
    /// Summary message or save label (e.g. `"fix: clamp viewport"` or `"File Saved"`).
    label: []const u8,
    /// Relative timestamp (e.g. `"2m ago"`, `"yesterday"`).
    when: []const u8 = "",
    /// Short author name, commit hash, or detail.
    detail: []const u8 = "",
    source: TimelineSource = .git_commit,
};

/// Source filter for `TimelineView`.
pub const TimelineFilter = enum {
    all,
    git_only,
    local_only,
};

/// User intent emitted by `TimelineView`.
pub const TimelineAction = enum {
    diff,
    open,
    restore,
};

/// Action paired with the target index in `events`.
pub const TimelineRequest = struct {
    action: TimelineAction,
    index: usize,
};

/// Chronological file history & local save timeline pane.
pub const TimelineView = struct {
    /// Active file name displayed in the header.
    file_name: []const u8 = "",
    events: []const TimelineEvent = &.{},
    filter: TimelineFilter = .all,
    selected: usize = 0,
    offset: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No timeline entries",
    focused: bool = true,
    pending: ?TimelineRequest = null,

    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    selected_style: Style = Style.default.withReverse(),
    accent_style: Style = Style.default.withFg(.cyan),
    success_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),

    /// Returns the last timeline action request, once.
    pub fn takeRequest(self: *TimelineView) ?TimelineRequest {
        return rows.take(&self.pending);
    }

    fn matches(self: TimelineView, ev: TimelineEvent) bool {
        return switch (self.filter) {
            .all => true,
            .git_only => ev.source == .git_commit or ev.source == .tag,
            .local_only => ev.source == .local_save,
        };
    }

    /// Number of events visible under the active source filter.
    pub fn visibleCount(self: TimelineView) usize {
        var n: usize = 0;
        for (self.events) |ev| {
            if (self.matches(ev)) n += 1;
        }
        return n;
    }

    /// Original index in `events` for visible row `vis_row`.
    pub fn eventIndexAt(self: TimelineView, vis_row: usize) ?usize {
        var k: usize = 0;
        for (self.events, 0..) |ev, i| {
            if (!self.matches(ev)) continue;
            if (k == vis_row) return i;
            k += 1;
        }
        return null;
    }

    fn sourceGlyph(src: TimelineSource) []const u8 {
        return switch (src) {
            .git_commit => "● ",
            .local_save => "○ ",
            .tag => "◆ ",
            .test_run => "▸ ",
        };
    }

    fn filterTag(f: TimelineFilter) []const u8 {
        return switch (f) {
            .all => "all",
            .git_only => "git",
            .local_only => "local",
        };
    }

    pub fn handleKey(self: *TimelineView, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.matches('f', .{})) {
            self.filter = switch (self.filter) {
                .all => .git_only,
                .git_only => .local_only,
                .local_only => .all,
            };
            self.selected = 0;
            self.offset = 0;
            return true;
        }

        const total = self.visibleCount();
        if (total == 0) return false;
        const cur = @min(self.selected, total - 1);
        const body = rows.below(area, if (self.show_header and area.height > 1) 1 else 0);

        if (key.is(.enter) or key.matches('d', .{})) {
            if (self.eventIndexAt(cur)) |idx| {
                self.pending = .{ .action = .diff, .index = idx };
            }
            return true;
        }
        if (key.matches('o', .{})) {
            if (self.eventIndexAt(cur)) |idx| {
                self.pending = .{ .action = .open, .index = idx };
            }
            return true;
        }
        if (key.matches('r', .{})) {
            if (self.eventIndexAt(cur)) |idx| {
                self.pending = .{ .action = .restore, .index = idx };
            }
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

    pub fn handleMouse(self: *TimelineView, event: MouseEvent, area: Rect) bool {
        const total = self.visibleCount();
        if (total == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const body = rows.below(area, if (self.show_header and area.height > 1) 1 else 0);
        const hit = rows.handleMouse(self, event, body, total);
        if (hit == .row and event.clicks >= 2) {
            if (self.eventIndexAt(hit.row)) |idx| {
                self.pending = .{ .action = .diff, .index = idx };
            }
        }
        return hit != .none;
    }

    pub fn render(self: TimelineView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);

        const meta = self.meta_style.over(self.style);
        var y_off: u16 = 0;

        if (self.show_header and area.height > 1) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 10, "[{s}]", .{filterTag(self.filter)}, meta, buf);
            hdr = rows.left(hdr, "TIMELINE", self.header_style.over(self.style), buf);
            if (self.file_name.len > 0 and !hdr.isEmpty()) {
                hdr = rows.left(hdr, "  ", meta, buf);
                rows.cut(hdr, self.file_name, meta, buf);
            }
            y_off = 1;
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
        for (self.events) |ev| {
            if (!self.matches(ev)) continue;
            defer vis_row += 1;
            if (vis_row < vp.offset) continue;
            if (screen_row >= body.height) break;

            const is_sel = (vis_row == sel);
            const row_st = if (is_sel) self.selected_style.over(self.style) else self.style;
            var rem = rows.rowRect(body, screen_row);
            buf.fill(rem, " ", row_st);

            const glyph_st = if (is_sel) row_st else switch (ev.source) {
                .git_commit => self.accent_style.over(row_st),
                .local_save => self.success_style.over(row_st),
                .tag => self.warning_style.over(row_st),
                .test_run => meta,
            };
            rem = rows.left(rem, sourceGlyph(ev.source), glyph_st, buf);

            if (ev.when.len > 0 and rem.width >= 16) {
                rem = rows.right(rem, ev.when, @min(@as(u16, 10), rem.width / 3), if (is_sel) row_st else meta, buf);
            }
            if (ev.detail.len > 0 and rem.width >= 26) {
                rem = rows.right(rem, ev.detail, @min(@as(u16, 10), rem.width / 3), if (is_sel) row_st else meta, buf);
            }
            rows.cut(rem, ev.label, row_st, buf);
            screen_row += 1;
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "timeline view filters by source and emits diff, open, and restore" {
    var tl: TimelineView = .{
        .file_name = "code_editor.zig",
        .events = &.{
            .{ .label = "File Saved", .when = "2m ago", .detail = "local", .source = .local_save },
            .{ .label = "feat: add multi-cursor", .when = "1h ago", .detail = "a3f9c12", .source = .git_commit },
            .{ .label = "v1.0.0", .when = "3d ago", .detail = "release", .source = .tag },
        },
    };
    const area = Rect.init(0, 0, 56, 6);

    try testing.expectEqual(@as(usize, 3), tl.visibleCount());

    // Enter -> diff on index 0.
    try testing.expect(tl.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(TimelineAction.diff, tl.takeRequest().?.action);

    // Filter to git_only with `f`.
    try testing.expect(tl.handleKey(.{ .code = .{ .char = 'f' } }, area));
    try testing.expectEqual(@as(usize, 2), tl.visibleCount());

    // `r` -> restore on index 1 (first git commit).
    try testing.expect(tl.handleKey(.{ .code = .{ .char = 'r' } }, area));
    const req = tl.takeRequest().?;
    try testing.expectEqual(TimelineAction.restore, req.action);
    try testing.expectEqual(@as(usize, 1), req.index);

    // `o` -> open.
    try testing.expect(tl.handleKey(.{ .code = .{ .char = 'o' } }, area));
    try testing.expectEqual(TimelineAction.open, tl.takeRequest().?.action);

    // Wide UTF-8 label renders safely.
    const wide: TimelineView = .{
        .file_name = "設定.zig",
        .events = &.{.{ .label = "ファイルを保存", .when = "今", .source = .local_save }},
    };
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 26, 3));
    defer buf.deinit();
    wide.render(buf.area, &buf);

    try expectRender(testing.allocator, 0, 0, tl, "");
    try expectRender(testing.allocator, 1, 1, TimelineView{}, "N");
}
