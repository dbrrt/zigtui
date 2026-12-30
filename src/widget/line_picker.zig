//! `LinePicker`: a hunk of a diff of which only some lines are taken, as with
//! `git add --patch` but line by line.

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

pub const PickLine = struct {
    kind: enum { context, added, removed } = .context,
    text: []const u8,
};

pub const LinePicker = struct {
    lines: []const PickLine = &.{},
    /// Whether each line is taken, in memory of the caller, as long as
    /// `lines`. It says nothing for lines of context.
    picked: []bool = &.{},
    selected: usize = 0,
    offset: usize = 0,
    done: bool = false,
    focused: bool = true,
    style: Style = .{},
    added_style: Style = Style.default.withFg(.green),
    removed_style: Style = Style.default.withFg(.red),
    context_style: Style = Style.default.withDim(),
    mark_style: Style = Style.default.withBold(),
    selected_style: Style = Style.default.withReverse(),

    /// Whether Enter was pressed, once.
    pub fn takeDone(self: *LinePicker) bool {
        defer self.done = false;
        return self.done;
    }

    fn isChange(self: LinePicker, i: usize) bool {
        return i < @min(self.lines.len, self.picked.len) and self.lines[i].kind != .context;
    }

    pub fn count(self: LinePicker) usize {
        var n: usize = 0;
        for (0..self.lines.len) |i| n += @intFromBool(self.isChange(i) and self.picked[i]);
        return n;
    }

    /// Up and Down go to the next changed line. Space takes a line, `b` its
    /// block of changes and `a` all, or takes them back.
    pub fn handleKey(self: *LinePicker, key: Key, area: Rect) bool {
        if (!self.focused or self.lines.len == 0) return false;
        const at = @min(self.selected, self.lines.len - 1);
        if (key.is(.enter)) {
            self.done = true;
        } else if (key.matches(' ', .{})) {
            if (!self.isChange(at)) return false;
            self.picked[at] = !self.picked[at];
        } else if (key.matches('b', .{})) {
            if (!self.isChange(at)) return false;
            var from = at;
            while (from > 0 and self.isChange(from - 1)) from -= 1;
            var to = at + 1;
            while (self.isChange(to)) to += 1;
            self.toggle(from, to);
        } else if (key.matches('a', .{})) {
            self.toggle(0, self.lines.len);
        } else if (key.is(.up) or key.is(.down)) {
            var to = at;
            while (true) {
                if (if (key.is(.up)) to == 0 else to + 1 >= self.lines.len) return true;
                if (key.is(.up)) to -= 1 else to += 1;
                if (self.isChange(to)) break;
            }
            self.selected = to;
            self.offset = rows.viewport(self, self.lines.len, area.height).reveal(to);
        } else return rows.handleKey(self, key, self.lines.len, area.height);
        return true;
    }

    /// Takes all of them, unless they were all taken.
    fn toggle(self: *LinePicker, from: usize, to: usize) void {
        var all = true;
        for (from..to) |i| all = all and (!self.isChange(i) or self.picked[i]);
        for (from..to) |i| if (self.isChange(i)) {
            self.picked[i] = !all;
        };
    }

    /// A click takes a line or gives it back, and the wheel scrolls.
    pub fn handleMouse(self: *LinePicker, event: MouseEvent, area: Rect) bool {
        switch (rows.handleMouse(self, event, area, self.lines.len)) {
            .none => return false,
            .scrolled => {},
            .row => |row| if (self.isChange(row)) {
                self.picked[row] = !self.picked[row];
            },
        }
        return true;
    }

    pub fn render(self: LinePicker, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.lines.len == 0) return;
        buf.fill(area, " ", self.style);
        var it = rows.visible(self, self.lines.len, area);
        while (it.next()) |row| {
            const line = self.lines[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.lines.len - 1), buf);
            const taken = self.isChange(row.index) and self.picked[row.index];
            if (self.isChange(row.index)) _ = rows.left(row.rect, if (taken) "[✓]" else "[ ]", self.mark_style.over(base), buf);
            const st = switch (line.kind) {
                .context => self.context_style,
                .added => self.added_style,
                .removed => self.removed_style,
            }.over(base);
            const rest = rows.left(rows.skip(row.rect, 4), switch (line.kind) {
                .context => "  ",
                .added => "+ ",
                .removed => "- ",
            }, st, buf);
            rows.cut(rest, line.text, st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "lines and blocks are taken" {
    var picked: [5]bool = @splat(false);
    var picker: LinePicker = .{ .picked = &picked, .lines = &.{
        .{ .text = "pot" },
        .{ .text = "tea", .kind = .removed },
        .{ .text = "soup", .kind = .added },
        .{ .text = "lid" },
        .{ .text = "spoon", .kind = .added },
    } };
    const area: Rect = .init(0, 0, 14, 5);
    _ = picker.handleKey(.{ .code = .down }, area);
    try testing.expectEqual(1, picker.selected);
    _ = picker.handleKey(.{ .code = .{ .char = 'b' } }, area);
    try testing.expectEqual(2, picker.count());
    try expectRender(testing.allocator, 14, 5, picker,
        \\      pot
        \\[✓] - tea
        \\[✓] + soup
        \\      lid
        \\[ ] + spoon
    );
    _ = picker.handleKey(.{ .code = .{ .char = 'a' } }, area);
    try testing.expectEqual(3, picker.count());
    _ = picker.handleKey(.{ .code = .{ .char = 'a' } }, area);
    try testing.expectEqual(0, picker.count());
}
