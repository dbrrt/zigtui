//! `KeyRecorder`: a control that takes the next key pressed, for a screen
//! where keys can be chosen.
//!
//! `keymap.chordName` and `keymap.parseChord` turn the key into text and
//! back, for a configuration file.

const keymap = @import("../keymap.zig");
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

pub const KeyRecorder = struct {
    value: ?Key = null,
    /// Waiting for a key.
    recording: bool = false,
    focused: bool = false,
    /// Keys that already do something.
    taken: []const Taken = &.{},
    placeholder: []const u8 = "none",
    prompt: []const u8 = "press a key…",
    style: Style = .{},
    focused_style: Style = Style.default.withReverse(),
    placeholder_style: Style = Style.default.withDim(),
    error_style: Style = Style.default.withFg(.red),

    pub const Taken = struct {
        /// Such as `ctrl+s`, see `keymap.parseChord`.
        key: []const u8,
        /// What it does.
        name: []const u8,
    };

    /// Enter or Space starts recording, and Backspace clears. While
    /// recording every key counts, except Escape, which cancels. Returns
    /// whether the key was consumed.
    pub fn handleKey(self: *KeyRecorder, key: Key) bool {
        if (!self.focused) return false;
        if (self.recording) {
            self.recording = false;
            if (!key.is(.escape)) self.value = key;
            return true;
        }
        if (key.is(.enter) or key.matches(' ', .{})) {
            self.recording = true;
        } else if (key.is(.backspace) or key.is(.delete)) {
            self.value = null;
        } else return false;
        return true;
    }

    /// A left press starts recording. Returns whether the event was
    /// consumed.
    pub fn handleMouse(self: *KeyRecorder, event: MouseEvent, area: Rect) bool {
        if (!event.isLeft(.press) or !area.contains(event.position())) return false;
        self.recording = true;
        return true;
    }

    /// What the chosen key already does, or null when it is free.
    pub fn conflict(self: KeyRecorder) ?[]const u8 {
        const key = self.value orelse return null;
        for (self.taken) |entry| {
            const other = keymap.parseChord(entry.key) orelse continue;
            if (std.meta.eql(other, key)) return entry.name;
        }
        return null;
    }

    pub fn render(self: KeyRecorder, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        var scratch: [32]u8 = undefined;
        const shown = if (self.recording) self.prompt else if (self.value) |key| keymap.chordName(key, &scratch) else self.placeholder;
        const muted = self.recording or self.value == null;
        const base = if (muted) self.placeholder_style.over(self.style) else self.style;
        const st = if (self.focused) self.focused_style.over(base) else base;
        var x = area.x;
        for ([_][]const u8{ "[ ", shown, " ]" }) |part| x = buf.setString(x, area.y, part, area.right() - x, st);
        if (self.recording) return;
        const name = self.conflict() orelse return;
        for ([_][]const u8{ " already: ", name }) |part| x = buf.setString(x, area.y, part, area.right() - x, self.error_style);
    }
};

test "a key is recorded and checked against the others" {
    const testing = std.testing;
    const expectRender = @import("../testing.zig").expectRender;
    var recorder: KeyRecorder = .{ .focused = true, .taken = &.{.{ .key = "ctrl+s", .name = "Save" }} };
    try expectRender(testing.allocator, 30, 1, recorder, "[ none ]");
    try testing.expect(!recorder.handleKey(.{ .code = .tab }));
    _ = recorder.handleKey(.{ .code = .enter });
    try expectRender(testing.allocator, 30, 1, recorder, "[ press a key… ]");
    try testing.expect(recorder.handleKey(.{ .code = .{ .char = 's' }, .mods = .{ .ctrl = true } }));
    try expectRender(testing.allocator, 30, 1, recorder, "[ ctrl+s ] already: Save");
    _ = recorder.handleKey(.{ .code = .{ .char = ' ' } });
    _ = recorder.handleKey(.{ .code = .escape });
    try testing.expectEqualStrings("Save", recorder.conflict().?);
    _ = recorder.handleKey(.{ .code = .enter });
    _ = recorder.handleKey(.{ .code = .tab });
    try testing.expectEqual(null, recorder.conflict());
    _ = recorder.handleKey(.{ .code = .backspace });
    try testing.expectEqual(null, recorder.value);
}
