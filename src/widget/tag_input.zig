//! `TagInput`: several values, entered one after the other and removable.
//!
//! The tags are kept in fixed storage inside of it. The text being typed is
//! in a `TextInput` from your model.

const TextInput = @import("text_input.zig").TextInput;
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Content = rich.Content;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const TagInput = struct {
    input: *TextInput,
    bytes: [max_bytes]u8 = undefined,
    /// Where each tag ends in `bytes`.
    ends: [max_tags]u16 = undefined,
    len: usize = 0,
    /// The tag that Left and Right went to, or null when typing.
    selected: ?usize = null,
    focused: bool = false,
    /// Also ends a tag, besides Enter.
    separator: u21 = ',',
    tag_style: Style = Style.default.withReverse(),
    selected_style: Style = Style.default.withReverse().withBold().withUnderline(),

    pub const max_tags = 32;
    /// Of all tags together.
    pub const max_bytes = 1024;

    pub fn get(self: *const TagInput, i: usize) []const u8 {
        const start = if (i == 0) 0 else self.ends[i - 1];
        return self.bytes[start..self.ends[i]];
    }

    pub fn has(self: *const TagInput, tag: []const u8) bool {
        for (0..self.len) |i| if (std.mem.eql(u8, self.get(i), tag)) return true;
        return false;
    }

    /// Adds a tag, without the blanks around it. Returns false when it is
    /// empty, already there, or too much.
    pub fn add(self: *TagInput, content: []const u8) bool {
        const tag = std.mem.trim(u8, content, " \t\r\n");
        const used: usize = if (self.len == 0) 0 else self.ends[self.len - 1];
        if (tag.len == 0 or self.has(tag) or self.len == max_tags or used + tag.len > max_bytes) return false;
        @memcpy(self.bytes[used..][0..tag.len], tag);
        self.ends[self.len] = @intCast(used + tag.len);
        self.len += 1;
        return true;
    }

    pub fn remove(self: *TagInput, i: usize) void {
        if (i >= self.len) return;
        const start: u16 = if (i == 0) 0 else self.ends[i - 1];
        const size = self.ends[i] - start;
        const used = self.ends[self.len - 1];
        std.mem.copyForwards(u8, self.bytes[start .. used - size], self.bytes[start + size .. used]);
        for (i..self.len - 1) |k| self.ends[k] = self.ends[k + 1] - size;
        self.len -= 1;
        if (self.selected) |s| self.selected = if (self.len == 0) null else @min(s, self.len - 1);
    }

    /// Adds what is typed. Returns whether there was a tag in it.
    pub fn commit(self: *TagInput) bool {
        if (!self.add(self.input.text())) return false;
        self.input.clear();
        return true;
    }

    /// Enter or the separator adds a tag. Left from the start of the text
    /// goes to the tags, where Backspace and Delete remove. Returns whether
    /// the key was consumed.
    pub fn handleKey(self: *TagInput, key: Key) !bool {
        if (!self.focused) return false;
        self.input.focused = true;
        if (self.selected) |i| {
            switch (key.code) {
                .left => self.selected = i -| 1,
                .right => self.selected = if (i +| 1 < self.len) i + 1 else null,
                .home => self.selected = 0,
                .end, .escape => self.selected = null,
                .backspace, .delete => self.remove(i),
                else => {
                    self.selected = null;
                    return self.handleKey(key);
                },
            }
            return true;
        }
        if (key.matches(self.separator, .{})) {
            _ = self.commit();
            return true;
        }
        if (key.is(.enter)) return self.commit();
        if ((key.is(.left) or key.is(.backspace)) and self.input.cursor == 0 and self.input.selected().len == 0 and self.len > 0) {
            // The first Backspace selects, so that the next one is on purpose.
            self.selected = self.len - 1;
            return true;
        }
        return self.input.handleKey(key);
    }

    /// Adds the tags in pasted text, split at separators and line ends.
    pub fn paste(self: *TagInput, content: []const u8) void {
        var separators: [5]u8 = undefined;
        separators[0] = '\n';
        const n = std.unicode.utf8Encode(self.separator, separators[1..]) catch 0;
        var parts = std.mem.tokenizeAny(u8, content, separators[0 .. 1 + n]);
        while (parts.next()) |part| _ = self.add(part);
    }

    /// Columns kept for typing.
    const input_width = 8;

    /// Where the tags and the text go, in rows.
    const Flow = struct {
        area: Rect,
        x: u16,
        y: u32,

        fn next(self: *Flow, width: u16) struct { u16, u32, u16 } {
            const w = @min(width, self.area.width);
            if (self.x > self.area.x and self.x +| w > self.area.right()) {
                self.x = self.area.x;
                self.y += 1;
            }
            defer self.x +|= w +| 1;
            return .{ self.x, self.y, w };
        }
    };

    fn tagWidth(self: *const TagInput, i: usize) u16 {
        // " name × "
        return text.width(self.get(i)) +| 5;
    }

    fn inputArea(self: *const TagInput, area: Rect) Rect {
        var flow: Flow = .{ .area = area, .x = area.x, .y = area.y };
        for (0..self.len) |i| _ = flow.next(self.tagWidth(i));
        const x, const y, _ = flow.next(input_width);
        if (y >= area.bottom() or x >= area.right()) return .{};
        return .init(x, @intCast(y), area.right() - x, 1);
    }

    /// Rows needed at this width.
    pub fn height(self: *const TagInput, width: u16) u16 {
        var flow: Flow = .{ .area = .init(0, 0, width, 0), .x = 0, .y = 0 };
        for (0..self.len) |i| _ = flow.next(self.tagWidth(i));
        _ = flow.next(input_width);
        return @intCast(flow.y + 1);
    }

    /// A press on the × of a tag removes it, and one on its name selects it.
    /// Returns whether the event was consumed.
    pub fn handleMouse(self: *TagInput, event: MouseEvent, area: Rect) bool {
        if (event.isLeft(.press) and area.contains(event.position())) {
            var flow: Flow = .{ .area = area, .x = area.x, .y = area.y };
            for (0..self.len) |i| {
                const x, const y, const w = flow.next(self.tagWidth(i));
                if (y != event.row or event.col < x or event.col >= x + w) continue;
                self.selected = i;
                if (event.col + 3 >= x + w) {
                    self.remove(i);
                    self.selected = null;
                }
                return true;
            }
            self.selected = null;
        }
        return self.input.handleMouse(event, self.inputArea(area));
    }

    pub fn cursorPosition(self: *const TagInput, area: Rect) ?geometry.Position {
        if (!self.focused or self.selected != null) return null;
        return self.input.cursorPosition(self.inputArea(area));
    }

    pub fn render(self: TagInput, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        var flow: Flow = .{ .area = area, .x = area.x, .y = area.y };
        for (0..self.len) |i| {
            const x, const y, const w = flow.next(self.tagWidth(i));
            if (y >= area.bottom()) return;
            const st = if (self.focused and self.selected == i) self.selected_style else self.tag_style;
            const row: u16 = @intCast(y);
            var at = x;
            for ([_][]const u8{ " ", text.truncate(self.get(i), w -| 5), "  × " }) |part|
                at = buf.setString(at, row, part, x + w - at, st);
        }
        const field = self.inputArea(area);
        self.input.focused = self.focused;
        self.input.scrollToCursor(field.width);
        self.input.render(field, buf);
    }
};

const testing = std.testing;

test "tags are added, selected and removed" {
    var input: TextInput = .init(testing.allocator);
    defer input.deinit();
    var tags: TagInput = .{ .input = &input, .focused = true };
    for ("egg,nori,egg") |c| try testing.expect(try tags.handleKey(.{ .code = .{ .char = c } }));
    try testing.expect(!try tags.handleKey(.{ .code = .enter }));
    try testing.expectEqualStrings("egg", input.text());
    input.clear();
    tags.paste("miso, corn\n,egg");
    try testing.expectEqual(4, tags.len);
    try @import("../testing.zig").expectRender(testing.allocator, 20, 3, tags, " egg  ×   nori  ×\n miso  ×   corn  ×");
    try testing.expectEqual(3, tags.height(20));

    _ = try tags.handleKey(.{ .code = .backspace });
    try testing.expectEqual(3, tags.selected);
    _ = try tags.handleKey(.{ .code = .home });
    _ = try tags.handleKey(.{ .code = .right });
    _ = try tags.handleKey(.{ .code = .delete });
    try testing.expectEqualStrings("miso", tags.get(1));
    try testing.expectEqualStrings("corn", tags.get(2));
    _ = try tags.handleKey(.{ .code = .{ .char = 'x' } });
    try testing.expectEqualStrings("x", input.text());

    const area: Rect = .init(0, 0, 20, 3);
    try testing.expect(tags.handleMouse(.{ .col = 6, .row = 0, .button = .left, .action = .press }, area));
    try testing.expectEqualStrings("miso", tags.get(0));
    for (0..40) |i| {
        var name: [40]u8 = @splat('a');
        name[0] = @intCast('A' + i % 26);
        name[1] = @intCast('0' + i / 26);
        _ = tags.add(&name);
    }
    try testing.expect(tags.len <= TagInput.max_tags);
    for (0..9) |w| for (0..3) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        tags.render(buf.area, &buf);
        _ = tags.cursorPosition(buf.area);
    };
}
