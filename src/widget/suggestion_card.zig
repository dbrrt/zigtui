//! `SuggestionCard`: inline proposed-edit review comment rendering applyable
//! line diff, author note, and batch-commit checkbox.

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

pub const SuggestionAction = enum {
    apply_now,
    toggle_batch,
};

pub const SuggestionCard = struct {
    author: []const u8 = "reviewer",
    file_line: []const u8 = "file.zig:1",
    note: []const u8 = "",
    old_lines: []const []const u8 = &.{},
    new_lines: []const []const u8 = &.{},
    batched: bool = false,
    applied: bool = false,
    action_requested: ?SuggestionAction = null,
    show_note: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "Empty review suggestion",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    add_success_style: Style = Style.default.withFg(.green).withBold(),
    rem_danger_style: Style = Style.default.withFg(.red),
    batch_info_style: Style = Style.default.withFg(.cyan).withBold(),
    note_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeAction(self: *SuggestionCard) ?SuggestionAction {
        const a = self.action_requested;
        self.action_requested = null;
        return a;
    }

    pub fn handleKey(self: *SuggestionCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('n', .{})) {
            self.show_note = !self.show_note;
            return true;
        }
        if (key.is(.enter) or key.matches('a', .{})) {
            self.applied = true;
            self.action_requested = .apply_now;
            return true;
        }
        if (key.matches('b', .{}) or key.matches(' ', .{})) {
            self.batched = !self.batched;
            self.action_requested = .toggle_batch;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *SuggestionCard, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        if (event.isLeft(.press)) {
            if (self.show_header and event.row == area.y and event.col >= area.x + area.width / 2) {
                self.batched = !self.batched;
                self.action_requested = .toggle_batch;
            } else {
                self.applied = true;
                self.action_requested = .apply_now;
            }
            return true;
        }
        return false;
    }

    pub fn render(self: SuggestionCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.old_lines.len == 0 and self.new_lines.len == 0 and self.note.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const add_st = self.add_success_style.over(self.style);
        const rem_st = self.rem_danger_style.over(self.style);
        const bat_st = self.batch_info_style.over(self.style);
        const not_st = self.note_muted_style.over(self.style);

        var cur_y: u16 = 0;
        if (self.show_header and cur_y < area.height) {
            var hdr = rows.rowRect(area, cur_y);
            _ = buf.setCell(
                hdr.x,
                hdr.y,
                if (self.focused) "◆" else " ",
                if (self.focused) self.selected_style.over(self.style) else self.style,
            );
            if (hdr.width > 2) {
                hdr = .init(hdr.x + 2, hdr.y, hdr.width - 2, 1);
                if (self.applied) {
                    hdr = rows.right(hdr, " [✓ APPLIED]", 6, add_st, buf);
                } else {
                    hdr = rows.right(
                        hdr,
                        if (self.batched) " [✓ batch] [a]pply" else " [ ] batch [a]pply",
                        6,
                        bat_st,
                        buf,
                    );
                }
                var tbuf: [64]u8 = undefined;
                const ttxt = std.fmt.bufPrint(&tbuf, "@{s} on {s}", .{ self.author, self.file_line }) catch self.author;
                rows.cut(hdr, ttxt, self.header_style.over(self.style), buf);
            }
            cur_y += 1;
        }

        if (self.show_note and self.note.len > 0 and cur_y < area.height) {
            var nr = rows.rowRect(area, cur_y);
            nr = rows.left(nr, "  \"", meta, buf);
            rows.cut(nr, self.note, not_st, buf);
            cur_y += 1;
        }

        for (self.old_lines) |ol| {
            if (cur_y >= area.height) break;
            var lr = rows.rowRect(area, cur_y);
            lr = rows.left(lr, "  - ", rem_st, buf);
            rows.cut(lr, ol, rem_st, buf);
            cur_y += 1;
        }

        for (self.new_lines) |nl| {
            if (cur_y >= area.height) break;
            var lr = rows.rowRect(area, cur_y);
            lr = rows.left(lr, "  + ", add_st, buf);
            rows.cut(lr, nl, add_st, buf);
            cur_y += 1;
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "suggestion card toggles batch commit checkbox and applies proposed edit" {
    var sc: SuggestionCard = .{
        .author = "auguste",
        .file_line = "sauce.zig:48",
        .note = "Keep hollandaise below coagulation threshold",
        .old_lines = &.{"const max_temp: f32 = 72.0;"},
        .new_lines = &.{"const max_temp: f32 = 68.5;"},
    };
    try testing.expect(sc.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(sc.batched);
    try testing.expectEqual(@as(?SuggestionAction, .toggle_batch), sc.takeAction());
    try testing.expect(sc.handleKey(.{ .code = .{ .char = 'a' } }));
    try testing.expect(sc.applied);
    try testing.expectEqual(@as(?SuggestionAction, .apply_now), sc.takeAction());
    try testing.expect(sc.handleKey(.{ .code = .{ .char = 'n' } }));
    try testing.expect(!sc.show_note);
    try testing.expect(sc.handleMouse(.{ .col = 4, .row = 2, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    sc.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, sc, "");
    try expectRender(testing.allocator, 1, 1, SuggestionCard{}, "E");
}
