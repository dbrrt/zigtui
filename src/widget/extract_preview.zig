//! `ExtractPreview`: refactoring preview displaying extracted function name,
//! inferred parameters, return type, and call-site replacement diff lines.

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

pub const ExtractLineKind = enum {
    context,
    removed,
    added,
};

pub const ExtractDiffLine = struct {
    kind: ExtractLineKind = .context,
    text: []const u8,
};

pub const ExtractPreview = struct {
    title: []const u8 = "Extract Function",
    fn_name: []const u8 = "",
    params: []const []const u8 = &.{},
    return_type: []const u8 = "void",
    diff_lines: []const ExtractDiffLine = &.{},
    selected: usize = 0,
    apply_requested: bool = false,
    show_signature: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "Nothing selected to extract",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    sig_info_style: Style = Style.default.withFg(.cyan).withBold(),
    param_accent_style: Style = Style.default.withFg(.magenta),
    added_success_style: Style = Style.default.withFg(.green),
    removed_danger_style: Style = Style.default.withFg(.red),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeApply(self: *ExtractPreview) bool {
        const a = self.apply_requested;
        self.apply_requested = false;
        return a;
    }

    pub fn handleKey(self: *ExtractPreview, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('s', .{})) {
            self.show_signature = !self.show_signature;
            return true;
        }
        if (key.is(.enter) or key.matches('a', .{})) {
            self.apply_requested = true;
            return true;
        }
        const n = self.diff_lines.len;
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

    pub fn handleMouse(self: *ExtractPreview, event: MouseEvent, area: Rect) bool {
        const n = self.diff_lines.len;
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
            const has_sig = self.show_signature and self.fn_name.len > 0 and after_hdr.height > 1;
            const body = rows.below(after_hdr, @intFromBool(has_sig));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const cur: usize = @min(self.selected, n - 1);
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            self.selected = @min(top + (event.row - body.y), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: ExtractPreview, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.diff_lines.len;
        if (n == 0 and self.fn_name.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sig_st = self.sig_info_style.over(self.style);
        const prm_st = self.param_accent_style.over(self.style);
        const add_st = self.added_success_style.over(self.style);
        const rem_st = self.removed_danger_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s}",
                .{if (self.focused) "[Enter Apply]" else " Enter Apply "},
                if (self.focused) self.selected_style.over(self.style) else meta,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const after_hdr = rows.below(area, @intFromBool(has_hdr));
        if (after_hdr.isEmpty()) return;

        const has_sig = self.show_signature and self.fn_name.len > 0 and after_hdr.height > 1;
        if (has_sig) {
            var srow = rows.rowRect(after_hdr, 0);
            srow = rows.left(srow, "fn ", meta, buf);
            srow = rows.left(srow, self.fn_name, sig_st, buf);
            srow = rows.left(srow, "(", meta, buf);
            for (self.params, 0..) |p, idx| {
                if (idx > 0) srow = rows.left(srow, ", ", meta, buf);
                srow = rows.left(srow, p, prm_st, buf);
            }
            srow = rows.left(srow, ") ", meta, buf);
            rows.cut(srow, self.return_type, sig_st, buf);
        }

        const body = rows.below(after_hdr, @intFromBool(has_sig));
        if (body.isEmpty() or n == 0) return;

        const sel: usize = @min(self.selected, n - 1);
        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const dl = self.diff_lines[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const prefix = switch (dl.kind) {
                .context => "  ",
                .removed => "- ",
                .added => "+ ",
            };
            const line_st = switch (dl.kind) {
                .context => self.label_style.over(self.style),
                .removed => rem_st,
                .added => add_st,
            };

            var lrow: Rect = .init(body.x + 2, y, body.width - 2, 1);
            lrow = rows.left(lrow, prefix, line_st, buf);
            rows.cut(
                lrow,
                dl.text,
                if (is_sel) self.selected_style.over(self.style) else line_st,
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "extract preview formats signature and triggers apply action" {
    var ep: ExtractPreview = .{
        .title = "Extract Function",
        .fn_name = "temperYolks",
        .params = &.{ "yolks: u8", "butter_c: f32" },
        .return_type = "!Emulsion",
        .diff_lines = &.{
            .{ .kind = .removed, .text = "const base = try whiskRaw(yolks, butter_c);" },
            .{ .kind = .added, .text = "const base = try temperYolks(yolks, butter_c);" },
            .{ .kind = .context, .text = "return season(base, .lemon);" },
        },
    };
    try testing.expect(ep.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ep.selected);
    try testing.expect(ep.handleKey(.{ .code = .enter }));
    try testing.expect(ep.takeApply());
    try testing.expect(ep.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!ep.show_signature);
    try testing.expect(ep.handleMouse(.{ .col = 4, .row = 0, .button = .left, .action = .press }, .init(0, 0, 56, 6)));
    try testing.expect(ep.takeApply());
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 6));
    defer buf.deinit();
    ep.render(.init(0, 0, 56, 6), &buf);
    try expectRender(testing.allocator, 0, 0, ep, "");
    try expectRender(testing.allocator, 1, 1, ExtractPreview{}, "N");
}
