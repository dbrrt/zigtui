//! `FormatDiffCard`: style-rule preview comparing unformatted and formatted
//! code side-by-side as line width, indent spaces, or wrap mode toggle.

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

pub const FormatWrapMode = enum {
    preserve,
    compact,
    tall,
};

pub const FormatPairLine = struct {
    before: []const u8,
    after: []const u8,
    changed: bool = false,
};

pub const FormatDiffCard = struct {
    title: []const u8 = "Formatter Preview",
    line_width: u16 = 100,
    indent_spaces: u8 = 4,
    wrap_mode: FormatWrapMode = .compact,
    lines: []const FormatPairLine = &.{},
    selected: usize = 0,
    apply_requested: bool = false,
    show_options: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No code sample to format",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    opt_info_style: Style = Style.default.withFg(.cyan),
    before_danger_style: Style = Style.default.withFg(.red),
    after_success_style: Style = Style.default.withFg(.green),
    wrap_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn changedCount(self: FormatDiffCard) usize {
        var count: usize = 0;
        for (self.lines) |ln| {
            if (ln.changed) count += 1;
        }
        return count;
    }

    pub fn takeApply(self: *FormatDiffCard) bool {
        const a = self.apply_requested;
        self.apply_requested = false;
        return a;
    }

    pub fn wrapLabel(m: FormatWrapMode) []const u8 {
        return switch (m) {
            .preserve => "preserve",
            .compact => "compact",
            .tall => "tall",
        };
    }

    pub fn handleKey(self: *FormatDiffCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('o', .{})) {
            self.show_options = !self.show_options;
            return true;
        }
        if (key.matches('w', .{})) {
            self.line_width = switch (self.line_width) {
                80 => 100,
                100 => 120,
                else => 80,
            };
            return true;
        }
        if (key.matches('i', .{})) {
            self.indent_spaces = switch (self.indent_spaces) {
                2 => 4,
                4 => 8,
                else => 2,
            };
            return true;
        }
        if (key.matches('m', .{})) {
            const next: u8 = (@as(u8, @intFromEnum(self.wrap_mode)) + 1) % 3;
            self.wrap_mode = @enumFromInt(next);
            return true;
        }
        if (key.is(.enter) or key.matches('a', .{})) {
            self.apply_requested = true;
            return true;
        }
        const n = self.lines.len;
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
        return false;
    }

    pub fn handleMouse(self: *FormatDiffCard, event: MouseEvent, area: Rect) bool {
        const n = self.lines.len;
        if (area.isEmpty() or !area.contains(event.position())) return false;
        if (n > 0) {
            const cur: usize = @min(self.selected, n - 1);
            if (event.action == .scroll_up) {
                self.selected = cur -| 1;
                return true;
            }
            if (event.action == .scroll_down) {
                self.selected = @min(cur + 1, n - 1);
                return true;
            }
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            if (has_hdr and event.row == area.y) {
                self.apply_requested = true;
                return true;
            }
            if (n == 0) return false;
            const after_hdr = rows.below(area, @intFromBool(has_hdr));
            const has_opts = self.show_options and after_hdr.height > 1;
            const body = rows.below(after_hdr, @intFromBool(has_opts));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const cur: usize = @min(self.selected, n - 1);
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            self.selected = @min(top + (event.row - body.y), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: FormatDiffCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.lines.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const opt_st = self.opt_info_style.over(self.style);
        const bef_st = self.before_danger_style.over(self.style);
        const aft_st = self.after_success_style.over(self.style);
        const wrp_st = self.wrap_accent_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} diff [Enter Apply]",
                .{self.changedCount()},
                aft_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const after_hdr = rows.below(area, @intFromBool(has_hdr));
        if (after_hdr.isEmpty()) return;

        const has_opts = self.show_options and after_hdr.height > 1;
        if (has_opts) {
            var orow = rows.rowRect(after_hdr, 0);
            var obuf: [64]u8 = undefined;
            const otxt = std.fmt.bufPrint(
                &obuf,
                "[w]idth:{d}col  [i]ndent:{d}sp  ",
                .{ self.line_width, self.indent_spaces },
            ) catch "";
            orow = rows.left(orow, otxt, opt_st, buf);
            var wbuf: [24]u8 = undefined;
            const wtxt = std.fmt.bufPrint(&wbuf, "[m]wrap:{s}", .{wrapLabel(self.wrap_mode)}) catch "";
            rows.cut(orow, wtxt, wrp_st, buf);
        }

        const body = rows.below(after_hdr, @intFromBool(has_opts));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const ln = self.lines[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 4) continue;

            const rem_w: u16 = body.width - 2;
            const half: u16 = rem_w / 2;
            var left_r: Rect = .init(body.x + 2, y, half, 1);
            left_r = rows.left(left_r, if (ln.changed) "- " else "  ", if (ln.changed) bef_st else meta, buf);
            rows.cut(
                left_r,
                ln.before,
                if (is_sel) self.selected_style.over(self.style) else if (ln.changed) bef_st else self.label_style.over(self.style),
                buf,
            );

            var right_r: Rect = .init(body.x + 2 + half, y, rem_w - half, 1);
            right_r = rows.left(right_r, if (ln.changed) " │ + " else " │   ", if (ln.changed) aft_st else meta, buf);
            rows.cut(
                right_r,
                ln.after,
                if (is_sel) self.selected_style.over(self.style) else if (ln.changed) aft_st else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "format diff card cycles formatter options and applies formatted preview" {
    var fd: FormatDiffCard = .{
        .line_width = 80,
        .indent_spaces = 4,
        .wrap_mode = .compact,
        .lines = &.{
            .{ .before = "const r={.salt=2,.butter=18};", .after = "const r = .{ .salt = 2, .butter = 18 };", .changed = true },
            .{ .before = "return whisk(r);", .after = "return whisk(r);", .changed = false },
        },
    };
    try testing.expectEqual(@as(usize, 1), fd.changedCount());
    try testing.expect(fd.handleKey(.{ .code = .{ .char = 'w' } }));
    try testing.expectEqual(@as(u16, 100), fd.line_width);
    try testing.expect(fd.handleKey(.{ .code = .{ .char = 'm' } }));
    try testing.expectEqual(FormatWrapMode.tall, fd.wrap_mode);
    try testing.expect(fd.handleKey(.{ .code = .enter }));
    try testing.expect(fd.takeApply());
    try testing.expect(fd.handleKey(.{ .code = .{ .char = 'o' } }));
    try testing.expect(!fd.show_options);
    try testing.expect(fd.handleMouse(.{ .col = 6, .row = 0, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expect(fd.takeApply());
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    fd.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, fd, "");
    try expectRender(testing.allocator, 1, 1, FormatDiffCard{}, "N");
}
