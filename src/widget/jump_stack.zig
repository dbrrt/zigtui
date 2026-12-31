//! `JumpStack`: backward and forward cursor-jump history list marking the
//! current active stack frame, relative step delta, file coordinate, and snippet.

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

pub const JumpEntry = struct {
    file: []const u8,
    line: u32 = 1,
    col: u32 = 1,
    snippet: []const u8 = "",
};

pub const JumpStack = struct {
    title: []const u8 = "Jump List",
    entries: []const JumpEntry = &.{},
    current: usize = 0,
    selected: usize = 0,
    jump_requested: ?usize = null,
    show_delta: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "Jump stack empty",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    current_success_style: Style = Style.default.withFg(.green).withBold(),
    back_info_style: Style = Style.default.withFg(.cyan),
    fwd_warning_style: Style = Style.default.withFg(.yellow),
    path_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeJump(self: *JumpStack) ?usize {
        const j = self.jump_requested;
        self.jump_requested = null;
        return j;
    }

    pub fn handleKey(self: *JumpStack, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('d', .{})) {
            self.show_delta = !self.show_delta;
            return true;
        }
        const n = self.entries.len;
        if (n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        const pos: usize = @min(self.current, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (key.matches('[', .{}) or key.matches('o', .{})) {
            const next = pos -| 1;
            self.current = next;
            self.selected = next;
            self.jump_requested = next;
            return true;
        }
        if (key.matches(']', .{}) or key.matches('i', .{})) {
            const next = @min(pos + 1, n - 1);
            self.current = next;
            self.selected = next;
            self.jump_requested = next;
            return true;
        }
        if (key.is(.enter)) {
            self.current = cur;
            self.jump_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *JumpStack, event: MouseEvent, area: Rect) bool {
        const n = self.entries.len;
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
            if (next == cur) {
                self.current = cur;
                self.jump_requested = cur;
            }
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: JumpStack, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.entries.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const cur_idx: usize = @min(self.current, n - 1);
        const cur_st = self.current_success_style.over(self.style);
        const back_st = self.back_info_style.over(self.style);
        const fwd_st = self.fwd_warning_style.over(self.style);
        const path_st = self.path_accent_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "pos {d}/{d}",
                .{ cur_idx + 1, n },
                cur_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const en = self.entries[idx];
            const is_sel = (idx == sel) and self.focused;
            const is_cur = idx == cur_idx;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else if (is_cur) "▸" else " ",
                if (is_sel) self.selected_style.over(self.style) else if (is_cur) cur_st else self.style,
            );
            if (body.width <= 2) continue;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);

            if (self.show_delta) {
                var dbuf: [12]u8 = undefined;
                if (idx == cur_idx) {
                    const dtxt = std.fmt.bufPrint(&dbuf, "● 0  ", .{}) catch "● 0  ";
                    rem = rows.left(rem, dtxt, cur_st, buf);
                } else if (idx < cur_idx) {
                    const diff = cur_idx - idx;
                    const dtxt = std.fmt.bufPrint(&dbuf, "-{d:<2}  ", .{diff}) catch "-1   ";
                    rem = rows.left(rem, dtxt, back_st, buf);
                } else {
                    const diff = idx - cur_idx;
                    const dtxt = std.fmt.bufPrint(&dbuf, "+{d:<2}  ", .{diff}) catch "+1   ";
                    rem = rows.left(rem, dtxt, fwd_st, buf);
                }
            }

            var pbuf: [40]u8 = undefined;
            const ptxt = std.fmt.bufPrint(&pbuf, "{s}:{d}:{d} ", .{ en.file, en.line, en.col }) catch en.file;
            rem = rows.left(rem, ptxt, if (is_cur) cur_st else path_st, buf);

            rows.cut(
                rem,
                en.snippet,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "jump stack steps backward and forward through cursor history" {
    var js: JumpStack = .{
        .title = "Jump Stack",
        .current = 2,
        .selected = 2,
        .entries = &.{
            .{ .file = "stock.zig", .line = 14, .col = 5, .snippet = "pub fn mirepoixRatio() Vec3 {" },
            .{ .file = "sauce.zig", .line = 62, .col = 9, .snippet = "const base = try reduce(stock, 0.5);" },
            .{ .file = "emulsion.zig", .line = 88, .col = 17, .snippet = "return whisk(base, butter_c);" },
            .{ .file = "plate.zig", .line = 31, .col = 3, .snippet = "try garnish(.chives);" },
        },
    };
    try testing.expect(js.handleKey(.{ .code = .{ .char = '[' } }));
    try testing.expectEqual(@as(usize, 1), js.current);
    try testing.expectEqual(@as(?usize, 1), js.takeJump());
    try testing.expect(js.handleKey(.{ .code = .{ .char = ']' } }));
    try testing.expectEqual(@as(usize, 2), js.current);
    try testing.expect(js.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!js.show_delta);
    try testing.expect(js.handleMouse(.{ .col = 6, .row = 4, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 3), js.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    js.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, js, "");
    try expectRender(testing.allocator, 1, 1, JumpStack{}, "J");
}
