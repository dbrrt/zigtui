//! `CodeLensBar`: inline actionable annotations (`3 references`, `Run test`,
//! `Debug`, `2 implementations`) rendered above a source declaration.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const CodeLensKind = enum {
    references,
    run_test,
    debug,
    implementations,
    action,
};

pub const CodeLensItem = struct {
    label: []const u8,
    kind: CodeLensKind = .references,
    enabled: bool = true,
};

pub const CodeLensBar = struct {
    declaration: []const u8 = "",
    line_no: u32 = 1,
    items: []const CodeLensItem = &.{},
    selected: usize = 0,
    activated: ?usize = null,
    show_declaration: bool = true,
    empty_text: []const u8 = "No code lenses",
    focused: bool = true,
    style: Style = .{},
    ref_info_style: Style = Style.default.withFg(.cyan),
    run_success_style: Style = Style.default.withFg(.green).withBold(),
    debug_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    impl_accent_style: Style = Style.default.withFg(.magenta),
    gutter_style: Style = Style.default.withDim(),
    label_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindGlyph(k: CodeLensKind) []const u8 {
        return switch (k) {
            .references => "•",
            .run_test => "▸",
            .debug => "*",
            .implementations => "+",
            .action => "~",
        };
    }

    pub fn takeActivated(self: *CodeLensBar) ?usize {
        const a = self.activated;
        self.activated = null;
        return a;
    }

    pub fn handleKey(self: *CodeLensBar, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('d', .{})) {
            self.show_declaration = !self.show_declaration;
            return true;
        }
        const n = self.items.len;
        if (n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{}) or key.is(.tab)) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (key.is(.enter) or key.matches(' ', .{})) {
            if (self.items[cur].enabled) self.activated = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *CodeLensBar, event: MouseEvent, area: Rect) bool {
        const n = self.items.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position()) or !event.isLeft(.press)) return false;
        if (event.row != area.y) return false;
        const cur: usize = @min(self.selected, n - 1);
        var x_cursor: u16 = area.x + 6;
        for (self.items, 0..) |it, idx| {
            const w: u16 = @intCast(@min(text.width(it.label) + 4, 255));
            if (event.col < x_cursor +| w or idx + 1 == n) {
                self.selected = idx;
                if (idx == cur and it.enabled) self.activated = idx;
                return true;
            }
            x_cursor +|= w + 3;
        }
        return false;
    }

    pub fn render(self: CodeLensBar, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const gut_st = self.gutter_style.over(self.style);

        const n = self.items.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        var lrow = rows.rowRect(area, 0);
        if (lrow.width > 8) {
            lrow = rows.left(lrow, "    │ ", gut_st, buf);
        }

        for (self.items, 0..) |it, idx| {
            if (lrow.isEmpty()) break;
            if (idx > 0) {
                lrow = rows.left(lrow, " │ ", meta, buf);
                if (lrow.isEmpty()) break;
            }
            const is_sel = (idx == sel) and self.focused;
            const k_st = if (!it.enabled) meta else switch (it.kind) {
                .references => self.ref_info_style.over(self.style),
                .run_test => self.run_success_style.over(self.style),
                .debug => self.debug_warning_style.over(self.style),
                .implementations, .action => self.impl_accent_style.over(self.style),
            };
            const st = if (is_sel) self.selected_style.over(self.style) else k_st;

            var pbuf: [64]u8 = undefined;
            const ptxt = if (is_sel)
                std.fmt.bufPrint(&pbuf, "◆ {s} {s}", .{ kindGlyph(it.kind), it.label }) catch it.label
            else
                std.fmt.bufPrint(&pbuf, "{s} {s}", .{ kindGlyph(it.kind), it.label }) catch it.label;

            if (idx + 1 == n) {
                rows.cut(lrow, ptxt, st, buf);
            } else {
                lrow = rows.left(lrow, ptxt, st, buf);
            }
        }

        if (self.show_declaration and area.height > 1 and self.declaration.len > 0) {
            var drow = rows.rowRect(area, 1);
            var gbuf: [16]u8 = undefined;
            const gtxt = std.fmt.bufPrint(&gbuf, "{d:>3} │ ", .{self.line_no}) catch "  1 │ ";
            if (drow.width > 8) {
                drow = rows.left(drow, gtxt, gut_st, buf);
            }
            rows.cut(drow, self.declaration, self.label_style.over(self.style), buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "code lens bar navigates inline lenses and activates runnable annotations" {
    var cl: CodeLensBar = .{
        .line_no = 42,
        .declaration = "test \"hollandaise holds at 61C\" {",
        .items = &.{
            .{ .label = "▸ Run test", .kind = .run_test },
            .{ .label = "Debug", .kind = .debug },
            .{ .label = "4 references", .kind = .references },
        },
    };
    try testing.expect(cl.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), cl.selected);
    try testing.expect(cl.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), cl.takeActivated());
    try testing.expect(cl.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!cl.show_declaration);
    try testing.expect(cl.handleMouse(.{ .col = 8, .row = 0, .button = .left, .action = .press }, .init(0, 0, 56, 3)));
    try testing.expectEqual(@as(usize, 0), cl.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 3));
    defer buf.deinit();
    cl.render(.init(0, 0, 56, 3), &buf);
    try expectRender(testing.allocator, 0, 0, cl, "");
    try expectRender(testing.allocator, 1, 1, CodeLensBar{}, "N");
}
