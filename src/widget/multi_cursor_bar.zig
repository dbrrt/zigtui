//! `MultiCursorBar`: compact HUD counting active cursors, primary cursor index,
//! total selection byte span, alignment mode, and collapse-to-primary shortcut.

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

pub const CursorAlignMode = enum {
    none,
    column,
    token,
    delimiter,
};

pub const MultiCursorBar = struct {
    cursor_count: u32 = 1,
    primary_index: u32 = 1,
    selection_bytes: u32 = 0,
    align_mode: CursorAlignMode = .none,
    collapse_shortcut: []const u8 = "Esc",
    collapse_requested: bool = false,
    show_hints: bool = true,
    focused: bool = true,
    style: Style = .{},
    badge_accent_style: Style = Style.default.withFg(.magenta).withBold().withReverse(),
    align_info_style: Style = Style.default.withFg(.cyan).withBold(),
    span_success_style: Style = Style.default.withFg(.green),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    label_style: Style = Style.default.withBold(),
    hint_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn alignLabel(m: CursorAlignMode) []const u8 {
        return switch (m) {
            .none => "free",
            .column => "column",
            .token => "token",
            .delimiter => "delim",
        };
    }

    pub fn takeCollapse(self: *MultiCursorBar) bool {
        const c = self.collapse_requested;
        self.collapse_requested = false;
        return c;
    }

    pub fn handleKey(self: *MultiCursorBar, key: Key) bool {
        if (!self.focused) return false;
        if (key.is(.escape)) {
            self.cursor_count = 1;
            self.primary_index = 1;
            self.collapse_requested = true;
            return true;
        }
        if (key.matches('a', .{})) {
            const next: u8 = (@as(u8, @intFromEnum(self.align_mode)) + 1) % 4;
            self.align_mode = @enumFromInt(next);
            return true;
        }
        if (key.matches('n', .{}) or key.is(.right)) {
            if (self.cursor_count > 0) {
                self.primary_index = (self.primary_index % self.cursor_count) + 1;
            }
            return true;
        }
        if (key.matches('+', .{})) {
            self.cursor_count +|= 1;
            return true;
        }
        if (key.matches('h', .{})) {
            self.show_hints = !self.show_hints;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *MultiCursorBar, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position()) or !event.isLeft(.press)) return false;
        const next: u8 = (@as(u8, @intFromEnum(self.align_mode)) + 1) % 4;
        self.align_mode = @enumFromInt(next);
        return true;
    }

    pub fn render(self: MultiCursorBar, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const badge_st = self.badge_accent_style.over(self.style);
        const align_st = self.align_info_style.over(self.style);
        const span_st = self.span_success_style.over(self.style);
        const warn_st = self.warn_warning_style.over(self.style);

        const total: u32 = @max(self.cursor_count, 1);
        const prim: u32 = std.math.clamp(self.primary_index, 1, total);

        var line = rows.rowRect(area, 0);
        var bbuf: [32]u8 = undefined;
        const btxt = std.fmt.bufPrint(
            &bbuf,
            " {s}{d} CURSORS ",
            .{ if (self.focused) "◆ " else "  ", total },
        ) catch " CURSORS ";
        line = rows.left(line, btxt, if (self.focused) badge_st else meta, buf);

        if (self.collapse_shortcut.len > 0) {
            line = rows.rightFmt(line, 4, " [{s}] collapse", .{self.collapse_shortcut}, warn_st, buf);
        }

        var pbuf: [24]u8 = undefined;
        const ptxt = std.fmt.bufPrint(&pbuf, " #{d}/{d}", .{ prim, total }) catch "";
        line = rows.left(line, ptxt, self.label_style.over(self.style), buf);

        var sbuf: [24]u8 = undefined;
        const stxt = std.fmt.bufPrint(&sbuf, "  sel:{d}B", .{self.selection_bytes}) catch "";
        line = rows.left(line, stxt, span_st, buf);

        var abuf: [24]u8 = undefined;
        const atxt = std.fmt.bufPrint(&abuf, "  align:{s}", .{alignLabel(self.align_mode)}) catch "";
        rows.cut(line, atxt, align_st, buf);

        if (self.show_hints and area.height > 1) {
            var sub = rows.rowRect(area, 1);
            sub = rows.left(sub, "  keys: [+]add [n]cycle-primary [a]lign [Esc]single", self.hint_style.over(self.style), buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "multi cursor bar cycles alignment and collapses to primary cursor" {
    var mc: MultiCursorBar = .{
        .cursor_count = 6,
        .primary_index = 2,
        .selection_bytes = 144,
        .align_mode = .column,
    };
    try testing.expect(mc.handleKey(.{ .code = .{ .char = 'a' } }));
    try testing.expectEqual(CursorAlignMode.token, mc.align_mode);
    try testing.expect(mc.handleKey(.{ .code = .{ .char = 'n' } }));
    try testing.expectEqual(@as(u32, 3), mc.primary_index);
    try testing.expect(mc.handleKey(.{ .code = .escape }));
    try testing.expectEqual(@as(u32, 1), mc.cursor_count);
    try testing.expect(mc.takeCollapse());
    try testing.expect(mc.handleKey(.{ .code = .{ .char = 'h' } }));
    try testing.expect(!mc.show_hints);
    try testing.expect(mc.handleMouse(.{ .col = 4, .row = 0, .button = .left, .action = .press }, .init(0, 0, 56, 3)));
    try testing.expectEqual(CursorAlignMode.delimiter, mc.align_mode);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 3));
    defer buf.deinit();
    mc.render(.init(0, 0, 56, 3), &buf);
    try expectRender(testing.allocator, 0, 0, mc, "");
    try expectRender(testing.allocator, 1, 1, MultiCursorBar{}, " ");
}
