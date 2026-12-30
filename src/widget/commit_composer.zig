//! `CommitComposer`: a subject and a body for a commit, with a sign where the
//! subject gets too long and a line that says so.

const std = @import("std");
const TextArea = @import("text_area.zig").TextArea;
const TextInput = @import("text_input.zig").TextInput;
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

const Focus = enum { subject, body };

pub const CommitComposer = struct {
    subject: *TextInput,
    body: *TextArea,
    part: Focus = .subject,
    /// Longer subjects are cut by many tools. 0 is without a limit.
    subject_limit: u16 = 50,
    sent: bool = false,
    focused: bool = true,
    /// What to say about the commit, such as the number of files.
    note: []const u8 = "",
    style: Style = .{},
    label_style: Style = Style.default.withDim(),
    over_style: Style = Style.default.withFg(.red).withUnderline(),

    /// Whether to commit, once.
    pub fn takeSent(self: *CommitComposer) bool {
        defer self.sent = false;
        return self.sent;
    }

    /// How many columns the subject is too long.
    pub fn excess(self: CommitComposer) u16 {
        return if (self.subject_limit == 0) 0 else text.width(self.subject.text()) -| self.subject_limit;
    }

    fn subjectArea(area: Rect) Rect {
        return rows.first(rows.rowRect(area, 0), if (area.height == 0) 0 else area.width);
    }

    fn bodyArea(area: Rect) Rect {
        return .init(area.x, area.y + @min(area.height, 2), area.width, area.height -| 3);
    }

    /// Enter and Down go from the subject to the body, and Up at its top goes
    /// back. Tab switches, and Ctrl+S commits when there is a subject.
    pub fn handleKey(self: *CommitComposer, key: Key) !bool {
        if (!self.focused) return false;
        if (key.matches('s', .{ .ctrl = true })) {
            if (std.mem.trim(u8, self.subject.text(), " ").len == 0) {
                self.part = .subject;
            } else self.sent = true;
            return true;
        }
        if (key.is(.tab)) {
            self.part = if (self.part == .subject) .body else .subject;
            return true;
        }
        if (self.part == .subject) {
            if (key.is(.enter) or key.is(.down)) {
                self.part = .body;
                return true;
            }
            return self.subject.handleKey(key);
        }
        if (key.is(.up) and self.body.cursorRowCol().row == 0) {
            self.part = .subject;
            return true;
        }
        return self.body.handleKey(key);
    }

    /// Goes to the part that is clicked.
    pub fn handleMouse(self: *CommitComposer, event: MouseEvent, area: Rect) bool {
        const top = subjectArea(area);
        self.subject.scrollToCursor(top.width);
        if (self.subject.handleMouse(event, top)) {
            self.part = .subject;
            return true;
        }
        const below = bodyArea(area);
        self.body.fit(below);
        if (!self.body.handleMouse(event, below)) return false;
        self.part = .body;
        return true;
    }

    /// Where the terminal cursor belongs.
    pub fn cursorPosition(self: CommitComposer, area: Rect) ?geometry.Position {
        if (!self.focused) return null;
        if (self.part == .subject) {
            var shown = self.subject.*;
            shown.scrollToCursor(area.width);
            return shown.cursorPosition(subjectArea(area));
        }
        var shown = self.body.*;
        shown.fit(bodyArea(area));
        return shown.cursorPosition(bodyArea(area));
    }

    pub fn render(self: CommitComposer, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const top = subjectArea(area);
        var subject = self.subject.*;
        subject.focused = self.focused and self.part == .subject;
        subject.scrollToCursor(top.width);
        subject.render(top, buf);
        if (self.excess() > 0) {
            const start = self.subject_limit -| subject.offset;
            const end = @min(text.width(self.subject.text()) -| subject.offset, top.width);
            if (start < end) buf.restyle(.init(top.x + start, top.y, end - start, 1), self.over_style);
        }
        if (area.height < 2) return;
        self.renderRule(top.width, subject.offset, rows.rowRect(area, 1), buf);
        if (area.height < 4) return;
        var body = self.body.*;
        body.focused = self.focused and self.part == .body;
        body.fit(bodyArea(area));
        body.render(bodyArea(area), buf);
        rows.cut(rows.rowRect(area, area.height - 1), self.note, self.label_style.over(self.style), buf);
    }

    /// A line below the subject with a mark at the limit.
    fn renderRule(self: CommitComposer, width: u16, offset: u16, row: Rect, buf: *Buffer) void {
        const st = self.label_style.over(self.style);
        buf.fill(row, "─", st);
        const over = self.excess();
        if (over > 0) {
            _ = rows.rightFmt(row, 4, " {d} too long ", .{over}, self.over_style.over(self.style), buf);
        } else if (self.subject_limit > 0 and self.subject_limit >= offset and self.subject_limit - offset < width) {
            _ = buf.setString(row.x + self.subject_limit - offset, row.y, "┴", 1, st);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "a long subject, and going between the parts" {
    var subject: TextInput = .init(testing.allocator);
    defer subject.deinit();
    var body: TextArea = .init(testing.allocator);
    defer body.deinit();
    var composer: CommitComposer = .{ .subject = &subject, .body = &body, .subject_limit = 8, .note = "2 files" };
    try testing.expect(try composer.handleKey(.{ .code = .{ .char = 's' }, .mods = .{ .ctrl = true } }));
    try testing.expect(!composer.takeSent());
    try subject.setText("Add soup");
    _ = try composer.handleKey(.{ .code = .enter });
    _ = try composer.handleKey(.{ .code = .{ .char = 'x' } });
    try expectRender(testing.allocator, 20, 4, composer, "Add soup\n────────┴───────────\nx\n2 files");
    _ = try composer.handleKey(.{ .code = .up });
    try testing.expectEqual(.subject, composer.part);
    try subject.setText("Add soup too");
    try expectRender(testing.allocator, 20, 2, composer, "Add soup too\n──────── 4 too long");
    _ = try composer.handleKey(.{ .code = .{ .char = 's' }, .mods = .{ .ctrl = true } });
    try testing.expect(composer.takeSent());
}
