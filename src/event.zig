//! Input events and the ANSI escape-sequence parser that produces them.

const std = @import("std");
const geometry = @import("geometry.zig");

/// Something that happened while the app was running. `update` receives these.
pub const Event = union(enum) {
    key: Key,
    resize: geometry.Size,
    /// Emitted at the configured frame rate when no input arrived.
    tick,
};

pub const Key = struct {
    code: Code,
    mods: Mods = .{},

    pub const Code = union(enum) {
        /// A printable character (unicode codepoint).
        char: u21,
        enter,
        tab,
        backspace,
        escape,
        up,
        down,
        left,
        right,
        home,
        end,
        page_up,
        page_down,
        insert,
        delete,
        f: u8,
    };

    pub const Mods = packed struct(u3) {
        ctrl: bool = false,
        alt: bool = false,
        shift: bool = false,
    };

    /// Convenience for `update` handlers: `if (key.matches('q', .{}))`.
    pub fn matches(self: Key, char: u21, mods: Mods) bool {
        return self.code == .char and self.code.char == char and
            @as(u3, @bitCast(self.mods)) == @as(u3, @bitCast(mods));
    }

    pub fn is(self: Key, code: std.meta.Tag(Code)) bool {
        return self.code == code;
    }
};

pub const ParseResult = struct {
    /// The parsed event, or null if the bytes are incomplete/unrecognized.
    event: ?Event,
    /// How many bytes were consumed from the input.
    consumed: usize,
};

/// Parses the next key event from raw terminal input.
///
/// Returns `consumed == 0` when `input` holds an incomplete sequence
/// (caller should read more bytes before retrying). Unrecognized escape
/// sequences are consumed and yield a null event.
pub fn parseKey(input: []const u8) ParseResult {
    if (input.len == 0) return .{ .event = null, .consumed = 0 };

    const b = input[0];
    switch (b) {
        0x1b => return parseEscape(input),
        '\r', '\n' => return keyEvent(.enter, .{}, 1),
        '\t' => return keyEvent(.tab, .{}, 1),
        0x7f, 0x08 => return keyEvent(.backspace, .{}, 1),
        0x01...0x07, 0x0b, 0x0c, 0x0e...0x1a => {
            // Ctrl+letter is sent as the letter's index in the alphabet.
            return keyEvent(.{ .char = 'a' + @as(u21, b) - 1 }, .{ .ctrl = true }, 1);
        },
        else => {
            const len = std.unicode.utf8ByteSequenceLength(b) catch {
                return .{ .event = null, .consumed = 1 };
            };
            if (input.len < len) return .{ .event = null, .consumed = 0 };
            const cp = std.unicode.utf8Decode(input[0..len]) catch {
                return .{ .event = null, .consumed = len };
            };
            return keyEvent(.{ .char = cp }, .{}, len);
        },
    }
}

fn keyEvent(code: Key.Code, mods: Key.Mods, consumed: usize) ParseResult {
    return .{ .event = .{ .key = .{ .code = code, .mods = mods } }, .consumed = consumed };
}

fn parseEscape(input: []const u8) ParseResult {
    std.debug.assert(input[0] == 0x1b);

    // A lone ESC byte is the escape key.
    if (input.len == 1) return keyEvent(.escape, .{}, 1);

    switch (input[1]) {
        '[' => return parseCsi(input),
        'O' => {
            // SS3 sequences: F1-F4 on many terminals.
            if (input.len < 3) return .{ .event = null, .consumed = 0 };
            return switch (input[2]) {
                'P' => keyEvent(.{ .f = 1 }, .{}, 3),
                'Q' => keyEvent(.{ .f = 2 }, .{}, 3),
                'R' => keyEvent(.{ .f = 3 }, .{}, 3),
                'S' => keyEvent(.{ .f = 4 }, .{}, 3),
                'H' => keyEvent(.home, .{}, 3),
                'F' => keyEvent(.end, .{}, 3),
                else => .{ .event = null, .consumed = 3 },
            };
        },
        else => {
            // ESC followed by a regular key: Alt+key.
            const inner = parseKey(input[1..]);
            if (inner.consumed == 0) return .{ .event = null, .consumed = 0 };
            if (inner.event) |ev| {
                var key = ev.key;
                key.mods.alt = true;
                return .{ .event = .{ .key = key }, .consumed = 1 + inner.consumed };
            }
            return .{ .event = null, .consumed = 1 + inner.consumed };
        },
    }
}

/// Parses CSI sequences: `ESC [ params final`.
fn parseCsi(input: []const u8) ParseResult {
    // Find the final byte (0x40-0x7e).
    var i: usize = 2;
    while (i < input.len) : (i += 1) {
        if (input[i] >= 0x40 and input[i] <= 0x7e) break;
    } else return .{ .event = null, .consumed = 0 };

    const final = input[i];
    const params = input[2..i];
    const consumed = i + 1;

    // Parse `;`-separated numeric parameters.
    var nums: [4]u16 = .{ 0, 0, 0, 0 };
    var num_count: usize = 0;
    var it = std.mem.splitScalar(u8, params, ';');
    while (it.next()) |part| {
        if (num_count >= nums.len) break;
        nums[num_count] = std.fmt.parseInt(u16, part, 10) catch 0;
        num_count += 1;
    }

    // xterm encodes modifiers as `1 + bitmask` in the second parameter.
    var mods: Key.Mods = .{};
    if (num_count >= 2 and nums[1] > 0) {
        const m = nums[1] - 1;
        mods.shift = m & 1 != 0;
        mods.alt = m & 2 != 0;
        mods.ctrl = m & 4 != 0;
    }

    return switch (final) {
        'A' => keyEvent(.up, mods, consumed),
        'B' => keyEvent(.down, mods, consumed),
        'C' => keyEvent(.right, mods, consumed),
        'D' => keyEvent(.left, mods, consumed),
        'H' => keyEvent(.home, mods, consumed),
        'F' => keyEvent(.end, mods, consumed),
        'Z' => keyEvent(.tab, .{ .shift = true }, consumed),
        '~' => switch (nums[0]) {
            1, 7 => keyEvent(.home, mods, consumed),
            2 => keyEvent(.insert, mods, consumed),
            3 => keyEvent(.delete, mods, consumed),
            4, 8 => keyEvent(.end, mods, consumed),
            5 => keyEvent(.page_up, mods, consumed),
            6 => keyEvent(.page_down, mods, consumed),
            11...15 => keyEvent(.{ .f = @intCast(nums[0] - 10) }, mods, consumed),
            17...21 => keyEvent(.{ .f = @intCast(nums[0] - 11) }, mods, consumed),
            23, 24 => keyEvent(.{ .f = @intCast(nums[0] - 12) }, mods, consumed),
            else => .{ .event = null, .consumed = consumed },
        },
        else => .{ .event = null, .consumed = consumed },
    };
}

test "parse plain characters" {
    const r = parseKey("q");
    try std.testing.expect(r.event.?.key.matches('q', .{}));
    try std.testing.expectEqual(@as(usize, 1), r.consumed);
}

test "parse utf8 character" {
    const r = parseKey("é");
    try std.testing.expect(r.event.?.key.matches(0xe9, .{}));
    try std.testing.expectEqual(@as(usize, 2), r.consumed);
}

test "parse ctrl-c" {
    const r = parseKey(&.{0x03});
    try std.testing.expect(r.event.?.key.matches('c', .{ .ctrl = true }));
}

test "parse arrow keys" {
    const r = parseKey("\x1b[A");
    try std.testing.expect(r.event.?.key.is(.up));
    try std.testing.expectEqual(@as(usize, 3), r.consumed);
}

test "parse modified arrow" {
    const r = parseKey("\x1b[1;5C"); // ctrl+right
    const key = r.event.?.key;
    try std.testing.expect(key.is(.right));
    try std.testing.expect(key.mods.ctrl);
}

test "parse alt+key" {
    const r = parseKey("\x1bx");
    try std.testing.expect(r.event.?.key.matches('x', .{ .alt = true }));
}

test "lone escape is the escape key" {
    const r = parseKey("\x1b");
    try std.testing.expect(r.event.?.key.is(.escape));
}

test "incomplete csi requests more bytes" {
    const r = parseKey("\x1b[1;5");
    try std.testing.expectEqual(@as(usize, 0), r.consumed);
    try std.testing.expect(r.event == null);
}

test "function keys" {
    try std.testing.expectEqual(@as(u8, 1), parseKey("\x1bOP").event.?.key.code.f);
    try std.testing.expectEqual(@as(u8, 5), parseKey("\x1b[15~").event.?.key.code.f);
}
