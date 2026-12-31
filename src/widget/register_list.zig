//! `RegisterList`: yank and macro register table previewing register slot key,
//! content kind (`char`/`line`/`block`/`macro`), byte size, and first-line snippet.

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

pub const RegisterKind = enum {
    charwise,
    linewise,
    blockwise,
    macro,
};

pub const RegisterEntry = struct {
    slot: []const u8,
    kind: RegisterKind = .charwise,
    byte_len: u32 = 0,
    preview: []const u8 = "",
};

pub const RegisterList = struct {
    title: []const u8 = "Editor Registers",
    entries: []const RegisterEntry = &.{},
    selected: usize = 0,
    paste_requested: ?usize = null,
    show_bytes: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No populated registers",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    reg_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    macro_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    kind_info_style: Style = Style.default.withFg(.cyan),
    count_success_style: Style = Style.default.withFg(.green),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn macroCount(self: RegisterList) usize {
        var count: usize = 0;
        for (self.entries) |e| {
            if (e.kind == .macro) count += 1;
        }
        return count;
    }

    pub fn takePaste(self: *RegisterList) ?usize {
        const p = self.paste_requested;
        self.paste_requested = null;
        return p;
    }

    pub fn kindBadge(k: RegisterKind) []const u8 {
        return switch (k) {
            .charwise => "char ",
            .linewise => "line ",
            .blockwise => "block",
            .macro => "macro",
        };
    }

    pub fn handleKey(self: *RegisterList, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('b', .{})) {
            self.show_bytes = !self.show_bytes;
            return true;
        }
        const n = self.entries.len;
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
        if (key.matches('p', .{}) or key.is(.enter)) {
            self.paste_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *RegisterList, event: MouseEvent, area: Rect) bool {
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
            if (next == cur) self.paste_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: RegisterList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.entries.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const reg_st = self.reg_accent_style.over(self.style);
        const mac_st = self.macro_warning_style.over(self.style);
        const knd_st = self.kind_info_style.over(self.style);
        const cnt_st = self.count_success_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} regs ({d} macro)",
                .{ n, self.macroCount() },
                cnt_st,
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
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_bytes) {
                rem = rows.rightFmt(rem, 4, " {d:>4}B", .{en.byte_len}, meta, buf);
            }

            var sbuf: [16]u8 = undefined;
            const stxt = std.fmt.bufPrint(&sbuf, "{s:<3} ", .{en.slot}) catch en.slot;
            rem = rows.left(rem, stxt, if (en.kind == .macro) mac_st else reg_st, buf);

            var kbuf: [16]u8 = undefined;
            const ktxt = std.fmt.bufPrint(&kbuf, "[{s}] ", .{kindBadge(en.kind)}) catch "";
            rem = rows.left(rem, ktxt, if (en.kind == .macro) mac_st else knd_st, buf);

            rows.cut(
                rem,
                en.preview,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "register list counts macro slots and emits paste requests" {
    var rl: RegisterList = .{
        .title = "Registers",
        .entries = &.{
            .{ .slot = "\"\"", .kind = .linewise, .byte_len = 48, .preview = "pub fn whiskEmulsion(temp_c: f32) !Sauce {" },
            .{ .slot = "\"a", .kind = .charwise, .byte_len = 19, .preview = "clarified_butter_ml" },
            .{ .slot = "@q", .kind = .macro, .byte_len = 14, .preview = "^f:lciw0.75^[j" },
        },
    };
    try testing.expectEqual(@as(usize, 1), rl.macroCount());
    try testing.expect(rl.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), rl.selected);
    try testing.expect(rl.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), rl.takePaste());
    try testing.expect(rl.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!rl.show_bytes);
    try testing.expect(rl.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), rl.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    rl.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, rl, "");
    try expectRender(testing.allocator, 1, 1, RegisterList{}, "N");
}
