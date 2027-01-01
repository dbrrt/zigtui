//! `MergeEditor`: VS Code-style interactive 3-way merge conflict editor showing
//! Current (`HEAD`) vs Incoming (`branch`) hunks side-by-side or stacked, with
//! conflict navigation and Accept Current / Incoming / Both / Reset actions.

const std = @import("std");
const Buffer = @import("../buffer.zig").Buffer;
const Rect = @import("../geometry.zig").Rect;
const Style = @import("../style.zig").Style;
const Key = @import("../event.zig").Key;
const MouseEvent = @import("../event.zig").MouseEvent;
const rows = @import("../rows.zig");

/// Resolution state of one merge conflict hunk.
pub const MergeChoice = enum {
    unresolved,
    current,
    incoming,
    both,
};

/// One conflict hunk between `current` (ours) and `incoming` (theirs).
pub const MergeConflict = struct {
    /// 1-based starting line in the file.
    line: u32 = 1,
    /// Optional symbol or section hint.
    context: []const u8 = "",
    /// Lines from the current (`HEAD`) side.
    current: []const []const u8 = &.{},
    /// Lines from the incoming branch side.
    incoming: []const []const u8 = &.{},
    choice: MergeChoice = .unresolved,
};

/// User intent emitted by `MergeEditor`.
pub const MergeAction = enum {
    accept_current,
    accept_incoming,
    accept_both,
    reset,
    complete_merge,
};

/// Action paired with the target conflict index (0 for `complete_merge`).
pub const MergeRequest = struct {
    action: MergeAction,
    index: usize,
};

/// Interactive VS Code-style 3-way merge conflict resolver.
pub const MergeEditor = struct {
    file_path: []const u8 = "",
    current_label: []const u8 = "Current (HEAD)",
    incoming_label: []const u8 = "Incoming",
    conflicts: []const MergeConflict = &.{},
    selected: usize = 0,
    scroll: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No merge conflicts",
    focused: bool = true,
    pending: ?MergeRequest = null,

    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    added_style: Style = Style.default.withFg(.green),
    accent_style: Style = Style.default.withFg(.cyan),
    warning_style: Style = Style.default.withFg(.yellow).withBold(),
    success_style: Style = Style.default.withFg(.green).withBold(),
    border_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),

    /// Returns the last merge resolution request, once.
    pub fn takeRequest(self: *MergeEditor) ?MergeRequest {
        return rows.take(&self.pending);
    }

    /// Number of conflicts that have a chosen resolution.
    pub fn resolvedCount(self: MergeEditor) usize {
        var n: usize = 0;
        for (self.conflicts) |c| {
            if (c.choice != .unresolved) n += 1;
        }
        return n;
    }

    fn choiceBadge(ch: MergeChoice) []const u8 {
        return switch (ch) {
            .unresolved => "UNRESOLVED",
            .current => "CURRENT",
            .incoming => "INCOMING",
            .both => "BOTH",
        };
    }

    pub fn handleKey(self: *MergeEditor, key: Key, area: Rect) bool {
        _ = area;
        if (!self.focused or self.conflicts.len == 0) return false;
        const n = self.conflicts.len;
        const cur = @min(self.selected, n - 1);

        if (key.is(.left) or key.matches('p', .{}) or key.matches('[', .{})) {
            self.selected = cur -| 1;
            self.scroll = 0;
            return true;
        }
        if (key.is(.right) or key.matches('n', .{}) or key.matches(']', .{})) {
            self.selected = @min(cur +| 1, n - 1);
            self.scroll = 0;
            return true;
        }
        if (key.is(.up) or key.matches('k', .{})) {
            self.scroll = self.scroll -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.scroll = self.scroll +| 1;
            return true;
        }
        if (key.matches('c', .{})) {
            self.pending = .{ .action = .accept_current, .index = cur };
            return true;
        }
        if (key.matches('i', .{})) {
            self.pending = .{ .action = .accept_incoming, .index = cur };
            return true;
        }
        if (key.matches('b', .{})) {
            self.pending = .{ .action = .accept_both, .index = cur };
            return true;
        }
        if (key.matches('u', .{}) or key.matches('r', .{})) {
            self.pending = .{ .action = .reset, .index = cur };
            return true;
        }
        if (key.is(.enter)) {
            self.pending = .{ .action = .complete_merge, .index = 0 };
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *MergeEditor, event: MouseEvent, area: Rect) bool {
        if (self.conflicts.len == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        if (event.action == .scroll_up) {
            self.scroll = self.scroll -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.scroll = self.scroll +| 1;
            return true;
        }
        if (event.isLeft(.press) and area.width >= 20) {
            const cur = @min(self.selected, self.conflicts.len - 1);
            const mid = area.x + area.width / 2;
            if (event.row > area.y) {
                self.pending = .{
                    .action = if (event.col < mid) .accept_current else .accept_incoming,
                    .index = cur,
                };
                return true;
            }
        }
        return false;
    }

    pub fn render(self: MergeEditor, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);

        const meta = self.meta_style.over(self.style);
        const n = self.conflicts.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const cur = @min(self.selected, n - 1);
        const c = self.conflicts[cur];
        const resolved = self.resolvedCount();
        var y_off: u16 = 0;

        if (self.show_header and area.height > 1) {
            var hdr = rows.rowRect(area, 0);
            const st = if (resolved == n) self.success_style.over(self.style) else self.warning_style.over(self.style);
            hdr = rows.rightFmt(hdr, 18, "{d}/{d} resolved", .{ resolved, n }, st, buf);
            hdr = rows.leftFmt(hdr, "MERGE {d}/{d}", .{ cur + 1, n }, self.header_style.over(self.style), buf);
            if (self.file_path.len > 0 and !hdr.isEmpty()) {
                hdr = rows.left(hdr, "  ", meta, buf);
                rows.cut(hdr, self.file_path, meta, buf);
            }
            y_off = 1;
        }

        const body = rows.below(area, y_off);
        if (body.isEmpty()) return;

        // Reserve bottom row for action bar when tall enough.
        const has_footer = body.height >= 4;
        const pane_h: u16 = if (has_footer) body.height - 1 else body.height;
        const panes_rect = Rect.init(body.x, body.y, body.width, pane_h);

        const side_by_side = panes_rect.width >= 30;
        const max_lines = @max(c.current.len, c.incoming.len);
        const skip = if (max_lines > 0) @min(self.scroll, max_lines - 1) else 0;

        if (side_by_side) {
            const left_w = (panes_rect.width - 1) / 2;
            const right_w = panes_rect.width - left_w - 1;
            const left_pane = Rect.init(panes_rect.x, panes_rect.y, left_w, panes_rect.height);
            const div_x = panes_rect.x + left_w;
            const right_pane = Rect.init(div_x + 1, panes_rect.y, right_w, panes_rect.height);

            // Vertical divider.
            var y = panes_rect.y;
            while (y < panes_rect.bottom()) : (y += 1) {
                _ = buf.setCell(div_x, y, "│", self.border_style.over(self.style));
            }

            // Sub-headers.
            const cur_hdr_st = if (c.choice == .current or c.choice == .both) self.success_style.over(self.style) else self.added_style.over(self.style);
            const inc_hdr_st = if (c.choice == .incoming or c.choice == .both) self.success_style.over(self.style) else self.accent_style.over(self.style);
            rows.cut(rows.rowRect(left_pane, 0), self.current_label, cur_hdr_st, buf);
            rows.cut(rows.rowRect(right_pane, 0), self.incoming_label, inc_hdr_st, buf);

            // Code lines.
            var r: u16 = 1;
            while (r < panes_rect.height) : (r += 1) {
                const li = skip +| (r - 1);
                if (li < c.current.len) {
                    var lr = rows.rowRect(left_pane, r);
                    lr = rows.left(lr, "│ ", cur_hdr_st, buf);
                    rows.cut(lr, c.current[li], self.style, buf);
                }
                if (li < c.incoming.len) {
                    var rr = rows.rowRect(right_pane, r);
                    rr = rows.left(rr, "│ ", inc_hdr_st, buf);
                    rows.cut(rr, c.incoming[li], self.style, buf);
                }
            }
        } else {
            // Narrow fallback: show status and current lines.
            var r: u16 = 0;
            rows.cut(rows.rowRect(panes_rect, r), self.current_label, self.added_style.over(self.style), buf);
            r += 1;
            while (r < panes_rect.height and skip +| (r - 1) < c.current.len) : (r += 1) {
                rows.cut(rows.rowRect(panes_rect, r), c.current[skip +| (r - 1)], self.style, buf);
            }
        }

        if (has_footer) {
            var foot = rows.rowRect(body, body.height - 1);
            const ch_st = if (c.choice == .unresolved) self.warning_style.over(self.style) else self.success_style.over(self.style);
            foot = rows.right(foot, choiceBadge(c.choice), 11, ch_st, buf);
            rows.cut(foot, "[c]urrent [i]ncoming [b]oth [u]ndo [Enter]complete", meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "merge editor navigates conflicts and emits resolution choices" {
    var me: MergeEditor = .{
        .file_path = "src/main.zig",
        .conflicts = &.{
            .{
                .line = 42,
                .current = &.{ "const limit = 64;", "return limit;" },
                .incoming = &.{ "const limit = 128;", "return limit;" },
                .choice = .unresolved,
            },
            .{
                .line = 88,
                .current = &.{"try flush();"},
                .incoming = &.{"try flushAll();"},
                .choice = .incoming,
            },
        },
    };
    const area = Rect.init(0, 0, 64, 8);

    try testing.expectEqual(@as(usize, 1), me.resolvedCount());

    // `c` -> accept_current on conflict 0.
    try testing.expect(me.handleKey(.{ .code = .{ .char = 'c' } }, area));
    const r1 = me.takeRequest().?;
    try testing.expectEqual(MergeAction.accept_current, r1.action);
    try testing.expectEqual(@as(usize, 0), r1.index);

    // Move to next conflict (`n`), then `b` -> accept_both on conflict 1.
    try testing.expect(me.handleKey(.{ .code = .{ .char = 'n' } }, area));
    try testing.expectEqual(@as(usize, 1), me.selected);
    try testing.expect(me.handleKey(.{ .code = .{ .char = 'b' } }, area));
    const r2 = me.takeRequest().?;
    try testing.expectEqual(MergeAction.accept_both, r2.action);
    try testing.expectEqual(@as(usize, 1), r2.index);

    // `u` -> reset, Enter -> complete_merge.
    try testing.expect(me.handleKey(.{ .code = .{ .char = 'u' } }, area));
    try testing.expectEqual(MergeAction.reset, me.takeRequest().?.action);
    try testing.expect(me.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(MergeAction.complete_merge, me.takeRequest().?.action);

    // Wide UTF-8 conflict lines render safely.
    const wide: MergeEditor = .{
        .file_path = "日本語.zig",
        .conflicts = &.{.{ .current = &.{"const メッセージ = \"現在\";"}, .incoming = &.{"const メッセージ = \"受信\";"} }},
    };
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 44, 6));
    defer buf.deinit();
    wide.render(buf.area, &buf);

    try expectRender(testing.allocator, 0, 0, me, "");
    try expectRender(testing.allocator, 1, 1, MergeEditor{}, "N");
}
