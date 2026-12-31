//! `SavedQueriesTree`: shared and personal SQL snippets browser with folder
//! tags, bind-variable count badges, and last-execution duration indicator.

const std = @import("std");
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

pub const QuerySnippetScope = enum {
    shared_team,
    personal,
};

pub const SavedQueryRow = struct {
    folder_tag: []const u8,
    query_title: []const u8,
    scope: QuerySnippetScope = .shared_team,
    bind_var_count: u8 = 0,
    last_run_ms: u32 = 0,
};

pub const SavedQueriesTree = struct {
    workspace_name: []const u8 = "Saved SQL Snippets",
    slow_threshold_ms: u32 = 1_000,
    queries: []const SavedQueryRow = &.{},
    selected: usize = 0,
    run_requested: ?usize = null,
    show_folders: bool = true,
    show_durations: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No saved SQL queries",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    fast_success_style: Style = Style.default.withFg(.green),
    slow_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    folder_accent_style: Style = Style.default.withFg(.magenta),
    bind_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn sharedQueryCount(self: SavedQueriesTree) usize {
        var count: usize = 0;
        for (self.queries) |sq| {
            if (sq.scope == .shared_team) count += 1;
        }
        return count;
    }

    pub fn takeRun(self: *SavedQueriesTree) ?usize {
        const req = self.run_requested;
        self.run_requested = null;
        return req;
    }

    pub fn handleKey(self: *SavedQueriesTree, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('f', .{})) {
            self.show_folders = !self.show_folders;
            return true;
        }
        if (key.matches('d', .{})) {
            self.show_durations = !self.show_durations;
            return true;
        }
        const n = self.queries.len;
        if (n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (key.is(.enter)) {
            self.run_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *SavedQueriesTree, event: MouseEvent, area: Rect) bool {
        const n = self.queries.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (event.action == .scroll_up) {
            self.selected = cur -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.run_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: SavedQueriesTree, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.queries.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const fst_st = self.fast_success_style.over(self.style);
        const slw_st = self.slow_warning_style.over(self.style);
        const fld_st = self.folder_accent_style.over(self.style);
        const bnd_st = self.bind_info_style.over(self.style);
        const shared = self.sharedQueryCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} team / {d} total",
                .{ shared, n },
                bnd_st,
                buf,
            );
            rows.cut(hdr, self.workspace_name, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const sq = self.queries[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_durations) {
                const dur_st = if (sq.last_run_ms >= self.slow_threshold_ms) slw_st else fst_st;
                rem = rows.rightFmt(rem, 6, " {d}ms", .{sq.last_run_ms}, dur_st, buf);
            }
            if (sq.bind_var_count > 0) {
                rem = rows.rightFmt(rem, 6, " ${d}", .{sq.bind_var_count}, bnd_st, buf);
            }

            rem = rows.left(
                rem,
                if (sq.scope == .shared_team) "[T] " else "[P] ",
                meta,
                buf,
            );
            if (self.show_folders and sq.folder_tag.len > 0) {
                var fbuf: [28]u8 = undefined;
                const ftxt = std.fmt.bufPrint(&fbuf, "{s}/", .{sq.folder_tag}) catch "";
                rem = rows.left(rem, ftxt, fld_st, buf);
            }

            rows.cut(
                rem,
                sq.query_title,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "saved queries tree counts shared snippets and toggles folders and durations" {
    var sqt: SavedQueriesTree = .{
        .queries = &.{
            .{ .folder_tag = "finance", .query_title = "food_cost_margin", .scope = .shared_team, .bind_var_count = 2, .last_run_ms = 145 },
            .{ .folder_tag = "chef", .query_title = "spoilage_outliers", .scope = .personal, .bind_var_count = 1, .last_run_ms = 1_640 },
        },
    };
    try testing.expectEqual(@as(usize, 1), sqt.sharedQueryCount());
    try testing.expect(sqt.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), sqt.selected);
    try testing.expect(sqt.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), sqt.takeRun());
    try testing.expect(sqt.handleKey(.{ .code = .{ .char = 'f' } }));
    try testing.expect(!sqt.show_folders);
    try testing.expect(sqt.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!sqt.show_durations);
    try testing.expect(sqt.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), sqt.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    sqt.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, sqt, "");
    try expectRender(testing.allocator, 1, 1, SavedQueriesTree{}, "N");
}
