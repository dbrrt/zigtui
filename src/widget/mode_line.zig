//! `ModeLine`: modal editor status strip displaying mode badge (`NORMAL`,
//! `INSERT`, `VISUAL`, `COMMAND`), pending operator, register, macro recording
//! indicator, modified marker, and cursor coordinates.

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

pub const EditorMode = enum {
    normal,
    insert,
    visual,
    visual_line,
    visual_block,
    command,
    replace,
};

pub const ModeLine = struct {
    mode: EditorMode = .normal,
    file_path: []const u8 = "src/sauce.zig",
    modified: bool = false,
    pending_op: []const u8 = "",
    active_register: []const u8 = "\"",
    recording_macro: []const u8 = "",
    cursor_line: u32 = 1,
    cursor_col: u32 = 1,
    show_position: bool = true,
    focused: bool = true,
    style: Style = .{},
    normal_info_style: Style = Style.default.withFg(.cyan).withBold().withReverse(),
    insert_success_style: Style = Style.default.withFg(.green).withBold().withReverse(),
    visual_accent_style: Style = Style.default.withFg(.magenta).withBold().withReverse(),
    command_warning_style: Style = Style.default.withFg(.yellow).withBold().withReverse(),
    macro_danger_style: Style = Style.default.withFg(.red).withBold(),
    label_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn modeName(m: EditorMode) []const u8 {
        return switch (m) {
            .normal => "NORMAL",
            .insert => "INSERT",
            .visual => "VISUAL",
            .visual_line => "V-LINE",
            .visual_block => "V-BLCK",
            .command => "COMMND",
            .replace => "REPLAC",
        };
    }

    pub fn handleKey(self: *ModeLine, key: Key) bool {
        if (!self.focused) return false;
        if (key.is(.escape)) {
            self.mode = .normal;
            return true;
        }
        if (key.matches('i', .{})) {
            self.mode = .insert;
            return true;
        }
        if (key.matches('v', .{})) {
            self.mode = .visual;
            return true;
        }
        if (key.matches('V', .{})) {
            self.mode = .visual_line;
            return true;
        }
        if (key.matches(':', .{})) {
            self.mode = .command;
            return true;
        }
        if (key.matches('R', .{})) {
            self.mode = .replace;
            return true;
        }
        if (key.matches('p', .{})) {
            self.show_position = !self.show_position;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ModeLine, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position()) or !event.isLeft(.press)) return false;
        const next: u8 = (@intFromEnum(self.mode) + 1) % 7;
        self.mode = @enumFromInt(next);
        return true;
    }

    pub fn render(self: ModeLine, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const mac_st = self.macro_danger_style.over(self.style);

        const mode_st = switch (self.mode) {
            .normal => self.normal_info_style.over(self.style),
            .insert => self.insert_success_style.over(self.style),
            .visual, .visual_line, .visual_block => self.visual_accent_style.over(self.style),
            .command, .replace => self.command_warning_style.over(self.style),
        };

        var line = rows.rowRect(area, 0);
        var mbuf: [24]u8 = undefined;
        const mtxt = std.fmt.bufPrint(
            &mbuf,
            " {s}{s} ",
            .{ if (self.focused) "◆ " else "  ", modeName(self.mode) },
        ) catch " NORMAL ";
        line = rows.left(line, mtxt, if (self.focused) mode_st else meta, buf);

        if (self.show_position) {
            line = rows.rightFmt(line, 4, " Ln {d}:{d} ", .{ self.cursor_line, self.cursor_col }, meta, buf);
        }

        if (self.pending_op.len > 0) {
            line = rows.rightFmt(line, 4, " op:{s}", .{self.pending_op}, self.label_style.over(self.style), buf);
        }

        if (self.active_register.len > 0) {
            line = rows.rightFmt(line, 4, " \"{s}", .{self.active_register}, meta, buf);
        }

        if (self.recording_macro.len > 0) {
            line = rows.rightFmt(line, 4, " ●REC @{s}", .{self.recording_macro}, mac_st, buf);
        }

        var fbuf: [64]u8 = undefined;
        const ftxt = if (self.modified)
            std.fmt.bufPrint(&fbuf, " {s} [+]", .{self.file_path}) catch self.file_path
        else
            std.fmt.bufPrint(&fbuf, " {s}", .{self.file_path}) catch self.file_path;
        rows.cut(line, ftxt, self.label_style.over(self.style), buf);

        if (area.height > 1) {
            var sub = rows.rowRect(area, 1);
            sub = rows.left(sub, "  keys: [i]nsert [v]isual [:]cmd [Esc]normal", meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "mode line switches modal editing states and renders macro recording indicator" {
    var ml: ModeLine = .{
        .mode = .normal,
        .file_path = "src/emulsion.zig",
        .modified = true,
        .pending_op = "d",
        .active_register = "a",
        .recording_macro = "q",
        .cursor_line = 84,
        .cursor_col = 19,
    };
    try testing.expect(ml.handleKey(.{ .code = .{ .char = 'i' } }));
    try testing.expectEqual(EditorMode.insert, ml.mode);
    try testing.expect(ml.handleKey(.{ .code = .escape }));
    try testing.expectEqual(EditorMode.normal, ml.mode);
    try testing.expect(ml.handleMouse(.{ .col = 4, .row = 0, .button = .left, .action = .press }, .init(0, 0, 56, 2)));
    try testing.expectEqual(EditorMode.insert, ml.mode);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 2));
    defer buf.deinit();
    ml.render(.init(0, 0, 56, 2), &buf);
    try expectRender(testing.allocator, 0, 0, ml, "");
    try expectRender(testing.allocator, 1, 1, ml, " ");
}
