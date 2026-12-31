//! `MarkList`: local, global, and numbered file marks table (`a-z`, `A-Z`, `0-9`)
//! displaying file coordinate, line preview, and jump or delete actions.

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

pub const MarkScope = enum {
    local,
    global,
    numbered,
};

pub const MarkEntry = struct {
    slot: []const u8,
    scope: MarkScope = .local,
    file: []const u8 = "",
    line: u32 = 1,
    col: u32 = 1,
    preview: []const u8 = "",
};

pub const MarkList = struct {
    title: []const u8 = "File Marks",
    marks: []const MarkEntry = &.{},
    selected: usize = 0,
    jump_requested: ?usize = null,
    delete_requested: ?usize = null,
    show_location: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No file marks set",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    local_info_style: Style = Style.default.withFg(.cyan).withBold(),
    global_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    num_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    count_success_style: Style = Style.default.withFg(.green),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn globalCount(self: MarkList) usize {
        var count: usize = 0;
        for (self.marks) |m| {
            if (m.scope == .global) count += 1;
        }
        return count;
    }

    pub fn takeJump(self: *MarkList) ?usize {
        const j = self.jump_requested;
        self.jump_requested = null;
        return j;
    }

    pub fn takeDelete(self: *MarkList) ?usize {
        const d = self.delete_requested;
        self.delete_requested = null;
        return d;
    }

    pub fn scopeBadge(sc: MarkScope) []const u8 {
        return switch (sc) {
            .local => "loc",
            .global => "GLB",
            .numbered => "num",
        };
    }

    pub fn handleKey(self: *MarkList, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('l', .{})) {
            self.show_location = !self.show_location;
            return true;
        }
        const n = self.marks.len;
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
        if (key.is(.enter) or key.matches('\'', .{}) or key.matches('g', .{})) {
            self.jump_requested = cur;
            return true;
        }
        if (key.matches('d', .{}) or key.matches('x', .{})) {
            self.delete_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *MarkList, event: MouseEvent, area: Rect) bool {
        const n = self.marks.len;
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
            if (next == cur) self.jump_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: MarkList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.marks.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const loc_st = self.local_info_style.over(self.style);
        const glb_st = self.global_accent_style.over(self.style);
        const num_st = self.num_warning_style.over(self.style);
        const cnt_st = self.count_success_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} marks ({d} global)",
                .{ n, self.globalCount() },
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
            const mk = self.marks[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const sc_st = switch (mk.scope) {
                .local => loc_st,
                .global => glb_st,
                .numbered => num_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_location and mk.file.len > 0) {
                rem = rows.rightFmt(rem, 6, " {s}:{d}:{d}", .{ mk.file, mk.line, mk.col }, meta, buf);
            }

            var sbuf: [20]u8 = undefined;
            const stxt = std.fmt.bufPrint(&sbuf, "'{s:<1} [{s}] ", .{ mk.slot, scopeBadge(mk.scope) }) catch mk.slot;
            rem = rows.left(rem, stxt, sc_st, buf);

            rows.cut(
                rem,
                mk.preview,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "mark list tracks global marks and dispatches jump and delete actions" {
    var ml: MarkList = .{
        .title = "Marks",
        .marks = &.{
            .{ .slot = "a", .scope = .local, .file = "emulsion.zig", .line = 42, .col = 5, .preview = "const ratio: f32 = 0.72;" },
            .{ .slot = "M", .scope = .global, .file = "menu.zig", .line = 18, .col = 1, .preview = "pub const Course = enum {" },
            .{ .slot = "0", .scope = .numbered, .file = "stock.zig", .line = 109, .col = 12, .preview = "try simmer(.gentle, 240);" },
        },
    };
    try testing.expectEqual(@as(usize, 1), ml.globalCount());
    try testing.expect(ml.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ml.selected);
    try testing.expect(ml.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), ml.takeJump());
    try testing.expect(ml.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expectEqual(@as(?usize, 1), ml.takeDelete());
    try testing.expect(ml.handleKey(.{ .code = .{ .char = 'l' } }));
    try testing.expect(!ml.show_location);
    try testing.expect(ml.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), ml.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ml.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ml, "");
    try expectRender(testing.allocator, 1, 1, MarkList{}, "N");
}
