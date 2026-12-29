//! Input events and the ANSI escape-sequence parser that produces them.

const std = @import("std");
const geometry = @import("geometry.zig");

/// Something that happened while the app was running. `update` receives these.
pub const Event = union(enum) {
    key: Key,
    /// Only sent when mouse reporting is on, see `RunOptions.mouse`.
    mouse: MouseEvent,
    resize: geometry.Size,
    /// Emitted at the configured frame rate when no input arrived.
    tick,
    /// Pasted text, with line ends as `\n`. Only valid during `update`.
    /// Only sent when `RunOptions.paste` is on.
    paste: []const u8,
    /// The terminal window gained or lost focus. Only sent when
    /// `RunOptions.focus_events` is on.
    focus: FocusChange,

    pub fn from(event: Event) Event {
        return event;
    }
};

/// The events of a model that sends itself messages of type `Msg`: those of
/// `Event`, and `message`. See `app.CmdOf`.
pub fn EventOf(comptime Msg: type) type {
    if (Msg == noreturn) return Event;
    return union(enum) {
        key: Key,
        mouse: MouseEvent,
        resize: geometry.Size,
        tick,
        paste: []const u8,
        focus: FocusChange,
        /// Sent by a command.
        message: Msg,

        pub fn from(event: Event) @This() {
            return switch (event) {
                inline else => |payload, tag| @unionInit(@This(), @tagName(tag), payload),
            };
        }
    };
}

pub const FocusChange = enum { gained, lost };

/// One mouse occurrence, at a 0-based terminal cell.
pub const MouseEvent = struct {
    col: u16,
    row: u16,
    /// `none` for the wheel.
    button: Button,
    action: Action,
    mods: Key.Mods = .{},
    /// For a press, how many came quickly one after the other on this cell:
    /// 2 for a double click. `run` counts them.
    clicks: u8 = 1,

    pub const Button = enum { left, middle, right, none };
    pub const Action = enum {
        press,
        release,
        /// Moved with a button held.
        drag,
        /// Moved with no button held. Needs `RunOptions.mouse_motion`.
        move,
        scroll_up,
        scroll_down,
    };

    pub fn position(self: MouseEvent) geometry.Position {
        return .{ .x = self.col, .y = self.row };
    }

    /// Whether this is `action` with the left button.
    pub fn isLeft(self: MouseEvent, action: Action) bool {
        return self.button == .left and self.action == action;
    }

    /// Where the wheel takes a scroll offset, or null when this is not
    /// the wheel.
    pub fn scrolled(self: MouseEvent, offset: usize, max_offset: usize) ?usize {
        return switch (self.action) {
            .scroll_up => @min(offset, max_offset) -| scroll_step,
            .scroll_down => @min(offset +| scroll_step, max_offset),
            else => null,
        };
    }

    /// Rows per wheel event.
    pub const scroll_step = 3;
};

/// Fills in `MouseEvent.clicks`, which terminals do not report.
pub const ClickCounter = struct {
    last: ?MouseEvent = null,
    /// When that was, in milliseconds.
    at: i64 = 0,

    /// The longest time between two presses of a double click.
    pub const patience_ms = 400;

    pub fn count(self: *ClickCounter, event: *MouseEvent, now: i64) void {
        if (event.action != .press) return;
        if (self.last) |last| {
            const same = last.col == event.col and last.row == event.row and last.button == event.button;
            if (same and now - self.at <= patience_ms) event.clicks = last.clicks +| 1;
        }
        self.last = event.*;
        self.at = now;
    }
};

test "presses count as one double click when quick and in one place" {
    var counter: ClickCounter = .{};
    const cases = [_]struct { i64, u16, MouseEvent.Action, u8 }{
        .{ 0, 5, .press, 1 },
        .{ 50, 5, .release, 1 },
        .{ 200, 5, .press, 2 },
        .{ 500, 5, .press, 3 },
        .{ 1000, 5, .press, 1 },
        .{ 1100, 6, .press, 1 },
    };
    for (cases) |case| {
        const now, const col, const action, const expected = case;
        var event: MouseEvent = .{ .col = col, .row = 0, .button = .left, .action = action };
        counter.count(&event, now);
        try std.testing.expectEqual(expected, event.clicks);
    }
}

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

/// Parses the next key or mouse event from raw terminal input.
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
                // Escape followed at once by the mouse. There is no Alt+mouse.
                if (ev != .key) return .{ .event = ev, .consumed = 1 + inner.consumed };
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

    if (params.len > 0 and params[0] == '<') {
        const mouse = parseSgrMouse(params[1..], final);
        return .{ .event = if (mouse) |m| .{ .mouse = m } else null, .consumed = consumed };
    }

    // Parse `;`-separated numeric parameters.
    var nums: [4]u16 = .{ 0, 0, 0, 0 };
    var num_count: usize = 0;
    var it = std.mem.splitScalar(u8, params, ';');
    while (it.next()) |part| {
        if (num_count >= nums.len) break;
        // `:` starts sub-parameters, which only add detail.
        const main = part[0 .. std.mem.indexOfScalar(u8, part, ':') orelse part.len];
        nums[num_count] = std.fmt.parseInt(u16, main, 10) catch 0;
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
        'I' => .{ .event = .{ .focus = .gained }, .consumed = consumed },
        'O' => .{ .event = .{ .focus = .lost }, .consumed = consumed },
        'u' => if (kittyCode(nums[0])) |code|
            keyEvent(code, mods, consumed)
        else
            .{ .event = null, .consumed = consumed },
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

/// The key for a codepoint in the kitty keyboard protocol.
fn kittyCode(n: u16) ?Key.Code {
    return switch (n) {
        0 => null,
        9 => .tab,
        13, 57414 => .enter,
        27 => .escape,
        127 => .backspace,
        // The keypad.
        57399...57408 => .{ .char = '0' + @as(u21, n - 57399) },
        57409 => .{ .char = '.' },
        57410 => .{ .char = '/' },
        57411 => .{ .char = '*' },
        57412 => .{ .char = '-' },
        57413 => .{ .char = '+' },
        57415 => .{ .char = '=' },
        57417 => .left,
        57418 => .right,
        57419 => .up,
        57420 => .down,
        57421 => .page_up,
        57422 => .page_down,
        57423 => .home,
        57424 => .end,
        57425 => .insert,
        57426 => .delete,
        // The rest of the private use area is modifiers and media keys.
        0xe000...57398, 57416, 57427...0xf8ff => null,
        else => .{ .char = n },
    };
}

/// Turns raw terminal bytes into events, across reads that split them.
pub const Decoder = struct {
    allocator: std.mem.Allocator,
    input: [4096]u8 = undefined,
    start: usize = 0,
    end: usize = 0,
    pasted: std.ArrayList(u8) = .empty,
    pasting: bool = false,

    const paste_start = "\x1b[200~";
    const paste_end = "\x1b[201~";

    pub fn init(allocator: std.mem.Allocator) Decoder {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *Decoder) void {
        self.pasted.deinit(self.allocator);
    }

    /// Where to read bytes into. Call `added` with how many arrived.
    pub fn space(self: *Decoder) []u8 {
        std.mem.copyForwards(u8, &self.input, self.input[self.start..self.end]);
        self.end -= self.start;
        self.start = 0;
        // A full buffer that parsed to nothing is garbage rather than the
        // start of a sequence. Drop it instead of wedging.
        if (self.end == self.input.len) self.end = 0;
        return self.input[self.end..];
    }

    pub fn added(self: *Decoder, n: usize) void {
        self.end += n;
    }

    /// Bytes that do not make up an event yet.
    pub fn pending(self: *const Decoder) usize {
        return self.end - self.start;
    }

    /// The next complete event, or null when more bytes are needed.
    pub fn next(self: *Decoder) !?Event {
        while (self.start < self.end) {
            const bytes = self.input[self.start..self.end];
            if (self.pasting) {
                if (std.mem.indexOf(u8, bytes, paste_end)) |at| {
                    try self.pasted.appendSlice(self.allocator, bytes[0..at]);
                    self.start += at + paste_end.len;
                    self.pasting = false;
                    return .{ .paste = normalizeNewlines(self.pasted.items) };
                }
                // Hold back what may be the start of the end marker.
                const safe = bytes.len -| (paste_end.len - 1);
                try self.pasted.appendSlice(self.allocator, bytes[0..safe]);
                self.start += safe;
                return null;
            }
            if (std.mem.startsWith(u8, bytes, paste_start)) {
                self.start += paste_start.len;
                self.pasted.clearRetainingCapacity();
                self.pasting = true;
                continue;
            }
            // Either the Escape key or the start of a sequence. `flush`
            // decides once it is clear that nothing follows.
            if (bytes.len == 1 and bytes[0] == 0x1b) return null;
            const result = parseKey(bytes);
            if (result.consumed == 0) return null;
            self.start += result.consumed;
            if (result.event) |event| return event;
        }
        return null;
    }

    /// How long to wait for the rest of a sequence before `flush`.
    pub const patience_ms = 25;

    /// Whether `flush` would settle something.
    pub fn undecided(self: *const Decoder) bool {
        return !self.pasting and self.start < self.end and self.input[self.start] == 0x1b;
    }

    /// Call when input has gone quiet. A lone escape was the key, and the
    /// start of a sequence that never continued was Alt with that key.
    pub fn flush(self: *Decoder) ?Event {
        if (!self.undecided()) return null;
        const bytes = self.input[self.start..self.end];
        self.start = self.end;
        if (bytes.len == 1) return .{ .key = .{ .code = .escape } };
        const char = bytes[1];
        return .{ .key = .{ .code = .{ .char = char }, .mods = .{ .alt = true } } };
    }

    /// Terminals send pasted line ends as `\r`.
    fn normalizeNewlines(text: []u8) []const u8 {
        var out: usize = 0;
        var prev: u8 = 0;
        for (text) |c| {
            defer prev = c;
            if (c == '\n' and prev == '\r') continue;
            text[out] = if (c == '\r') '\n' else c;
            out += 1;
        }
        return text[0..out];
    }
};

fn feed(decoder: *Decoder, bytes: []const u8) void {
    @memcpy(decoder.space()[0..bytes.len], bytes);
    decoder.added(bytes.len);
}

test "a paste is one event, however the reads split it" {
    const input = "a\x1b[200~x\r\ny\rz\x1b[A\x1b[201~b";
    for (1..input.len) |step| {
        var decoder: Decoder = .init(std.testing.allocator);
        defer decoder.deinit();
        var i: usize = 0;
        var seen: usize = 0;
        while (i < input.len) : (i += step) {
            feed(&decoder, input[i..@min(i + step, input.len)]);
            while (try decoder.next()) |event| : (seen += 1) switch (event) {
                .paste => |text| try std.testing.expectEqualStrings("x\ny\nz\x1b[A", text),
                .key => |key| try std.testing.expect(key.matches(if (seen == 0) 'a' else 'b', .{})),
                else => return error.UnexpectedEvent,
            };
        }
        try std.testing.expectEqual(3, seen);
    }
}

test "a quiet spell turns an unfinished sequence into alt" {
    var decoder: Decoder = .init(std.testing.allocator);
    defer decoder.deinit();
    feed(&decoder, "\x1b[");
    try std.testing.expectEqual(null, try decoder.next());
    try std.testing.expect(decoder.flush().?.key.matches('[', .{ .alt = true }));
    try std.testing.expectEqual(0, decoder.pending());
}

test "focus changes and kitty keys" {
    try std.testing.expectEqual(.gained, parseKey("\x1b[I").event.?.focus);
    try std.testing.expectEqual(.lost, parseKey("\x1b[O").event.?.focus);
    try std.testing.expect(parseKey("\x1b[105;5u").event.?.key.matches('i', .{ .ctrl = true }));
    try std.testing.expect(parseKey("\x1b[27u").event.?.key.is(.escape));
    try std.testing.expect(parseKey("\x1b[97:65;6:1u").event.?.key.matches('a', .{ .ctrl = true, .shift = true }));
    try std.testing.expectEqual(null, parseKey("\x1b[57441u").event);
}

/// Parses an SGR mouse report: `ESC [ < button ; column ; row`, then `M`,
/// or `m` for a release.
fn parseSgrMouse(params: []const u8, final: u8) ?MouseEvent {
    if (final != 'M' and final != 'm') return null;
    var it = std.mem.splitScalar(u8, params, ';');
    var nums: [3]u16 = undefined;
    for (&nums) |*n| n.* = std.fmt.parseInt(u16, it.next() orelse return null, 10) catch return null;
    if (it.next() != null) return null;
    const code, const col, const row = nums;
    if (col == 0 or row == 0) return null; // reported positions start at 1

    var event: MouseEvent = .{ .col = col - 1, .row = row - 1, .button = .none, .action = .press };
    // Bits 2-4 are shift, alt and ctrl. Terminals keep most Shift clicks
    // for their own text selection.
    event.mods = .{ .shift = code & 4 != 0, .alt = code & 8 != 0, .ctrl = code & 16 != 0 };
    switch (code & ~@as(u16, 0b11100)) {
        64 => event.action = .scroll_up,
        65 => event.action = .scroll_down,
        35 => event.action = .move,
        0...2, 32...34 => |c| {
            event.button = @enumFromInt(c & 0b11);
            event.action = if (final == 'm') .release else if (c >= 32) .drag else .press;
        },
        else => return null, // extra buttons
    }
    return event;
}

test "parse mouse press, drag, release and wheel" {
    const cases = [_]struct { []const u8, MouseEvent }{
        .{ "\x1b[<0;10;5M", .{ .col = 9, .row = 4, .button = .left, .action = .press } },
        .{ "\x1b[<2;1;1M", .{ .col = 0, .row = 0, .button = .right, .action = .press } },
        .{ "\x1b[<32;11;5M", .{ .col = 10, .row = 4, .button = .left, .action = .drag } },
        .{ "\x1b[<0;300;5m", .{ .col = 299, .row = 4, .button = .left, .action = .release } },
        .{ "\x1b[<64;2;3M", .{ .col = 1, .row = 2, .button = .none, .action = .scroll_up } },
        .{ "\x1b[<65;2;3M", .{ .col = 1, .row = 2, .button = .none, .action = .scroll_down } },
        // Ctrl held.
        .{ "\x1b[<16;1;1M", .{ .col = 0, .row = 0, .button = .left, .action = .press, .mods = .{ .ctrl = true } } },
    };
    for (cases) |case| {
        const r = parseKey(case[0]);
        try std.testing.expectEqual(case[1], r.event.?.mouse);
        try std.testing.expectEqual(case[0].len, r.consumed);
    }
}

test "malformed mouse reports are consumed without an event" {
    for ([_][]const u8{
        "\x1b[<0;0;5M", "\x1b[<0;5M",    "\x1b[<0;1;2;3M", "\x1b[<?;1;1M", "\x1b[<0;99999;1M",
        "\x1b[<0;1;1A", "\x1b[<66;1;1M", "\x1b[<128;1;1M",
    }) |input| {
        const r = parseKey(input);
        try std.testing.expect(r.event == null);
        try std.testing.expectEqual(input.len, r.consumed);
    }
}

test "incomplete mouse report requests more bytes" {
    try std.testing.expectEqual(@as(usize, 0), parseKey("\x1b[<0;10").consumed);
}

test "escape right before a mouse report" {
    const r = parseKey("\x1b\x1b[<0;1;1M");
    try std.testing.expect(r.event.?.mouse.isLeft(.press));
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
