//! `TrailerEditor`: structured commit-footer editor (`Co-authored-by`,
//! `Fixes`, `Signed-off-by`, `Reviewed-by`) with contact completion hint.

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

pub const CommitTrailerRow = struct {
    key: []const u8,
    value: []const u8,
    verified: bool = true,
};

pub const TrailerEditor = struct {
    title: []const u8 = "Commit Trailers",
    trailers: []const CommitTrailerRow = &.{},
    suggestion: []const u8 = "",
    selected: usize = 0,
    insert_requested: ?usize = null,
    show_suggestion: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No commit trailers",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    key_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    val_info_style: Style = Style.default.withFg(.cyan),
    ok_success_style: Style = Style.default.withFg(.green).withBold(),
    hint_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeInsert(self: *TrailerEditor) ?usize {
        const i = self.insert_requested;
        self.insert_requested = null;
        return i;
    }

    pub fn handleKey(self: *TrailerEditor, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('h', .{})) {
            self.show_suggestion = !self.show_suggestion;
            return true;
        }
        const n = self.trailers.len;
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
        if (key.is(.enter) or key.is(.tab)) {
            self.insert_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *TrailerEditor, event: MouseEvent, area: Rect) bool {
        const n = self.trailers.len;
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
            if (next == cur) self.insert_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: TrailerEditor, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.trailers.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const key_st = self.key_accent_style.over(self.style);
        const val_st = self.val_info_style.over(self.style);
        const ok_st = self.ok_success_style.over(self.style);
        const hnt_st = self.hint_muted_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            if (self.show_suggestion and self.suggestion.len > 0) {
                hdr = rows.rightFmt(hdr, 6, "Tab: {s}", .{self.suggestion}, hnt_st, buf);
            } else {
                hdr = rows.rightFmt(hdr, 6, "{d} trailers", .{n}, meta, buf);
            }
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const tr = self.trailers[idx];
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
            if (tr.verified) {
                rem = rows.right(rem, " ✓", 4, ok_st, buf);
            }

            rem = rows.left(
                rem,
                tr.key,
                if (is_sel) self.selected_style.over(self.style) else key_st,
                buf,
            );
            rem = rows.left(rem, ": ", meta, buf);
            rows.cut(rem, tr.value, val_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "trailer editor navigates structured git footers and accepts tab completion" {
    var te: TrailerEditor = .{
        .suggestion = "Marie <marie@bistro.dev>",
        .trailers = &.{
            .{ .key = "Signed-off-by", .value = "Auguste <auguste@bistro.dev>", .verified = true },
            .{ .key = "Co-authored-by", .value = "Marie <marie@", .verified = false },
            .{ .key = "Fixes", .value = "#412" },
        },
    };
    try testing.expect(te.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), te.selected);
    try testing.expect(te.handleKey(.{ .code = .tab }));
    try testing.expectEqual(@as(?usize, 1), te.takeInsert());
    try testing.expect(te.handleKey(.{ .code = .{ .char = 'h' } }));
    try testing.expect(!te.show_suggestion);
    try testing.expect(te.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), te.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    te.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, te, "");
    try expectRender(testing.allocator, 1, 1, TrailerEditor{}, "N");
}
