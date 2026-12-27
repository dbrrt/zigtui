//! Raw mode, window size and input polling on the Windows console.
//!
//! The console is put in virtual terminal mode, so it takes the same escape
//! sequences for output, and sends the same ones for special keys, as the
//! terminals on other systems. That needs Windows 10 1809 or newer.

const std = @import("std");
const Io = std.Io;
const windows = std.os.windows;
const geometry = @import("../geometry.zig");

const BOOL = windows.BOOL;
const DWORD = windows.DWORD;
const HANDLE = windows.HANDLE;
const Size = geometry.Size;

const utf8_code_page = 65001;

// Input modes.
const ENABLE_PROCESSED_INPUT: DWORD = 0x0001;
const ENABLE_LINE_INPUT: DWORD = 0x0002;
const ENABLE_ECHO_INPUT: DWORD = 0x0004;
const ENABLE_WINDOW_INPUT: DWORD = 0x0008;
const ENABLE_VIRTUAL_TERMINAL_INPUT: DWORD = 0x0200;

// Output modes.
const ENABLE_PROCESSED_OUTPUT: DWORD = 0x0001;
const ENABLE_VIRTUAL_TERMINAL_PROCESSING: DWORD = 0x0004;
const DISABLE_NEWLINE_AUTO_RETURN: DWORD = 0x0008;

const WAIT_OBJECT_0: DWORD = 0;
const WAIT_TIMEOUT: DWORD = 258;

const VK_MENU = 0x12;

const Coord = extern struct { x: i16, y: i16 };
const SmallRect = extern struct { left: i16, top: i16, right: i16, bottom: i16 };

const ScreenBufferInfo = extern struct {
    size: Coord,
    cursor: Coord,
    attributes: u16,
    window: SmallRect,
    maximum_window: Coord,
};

const KeyEvent = extern struct {
    /// A Win32 BOOL.
    down: i32,
    repeat: u16,
    virtual_key: u16,
    scan_code: u16,
    unit: u16,
    control_state: u32,
};

/// INPUT_RECORD. The union is only read as a key event.
const InputRecord = extern struct {
    kind: u16,
    event: extern union { key: KeyEvent, bytes: [16]u8 },

    const key: u16 = 0x0001;
    const resize: u16 = 0x0004;
};

comptime {
    // The layout is part of the Win32 ABI.
    std.debug.assert(@sizeOf(InputRecord) == 20);
    std.debug.assert(@offsetOf(InputRecord, "event") == 4);
    std.debug.assert(@sizeOf(ScreenBufferInfo) == 22);
}

extern "kernel32" fn GetConsoleMode(HANDLE, *DWORD) callconv(.winapi) BOOL;
extern "kernel32" fn SetConsoleMode(HANDLE, DWORD) callconv(.winapi) BOOL;
extern "kernel32" fn GetConsoleCP() callconv(.winapi) DWORD;
extern "kernel32" fn SetConsoleCP(DWORD) callconv(.winapi) BOOL;
extern "kernel32" fn GetConsoleOutputCP() callconv(.winapi) DWORD;
extern "kernel32" fn SetConsoleOutputCP(DWORD) callconv(.winapi) BOOL;
extern "kernel32" fn GetConsoleScreenBufferInfo(HANDLE, *ScreenBufferInfo) callconv(.winapi) BOOL;
extern "kernel32" fn GetNumberOfConsoleInputEvents(HANDLE, *DWORD) callconv(.winapi) BOOL;
extern "kernel32" fn ReadConsoleInputW(HANDLE, [*]InputRecord, DWORD, *DWORD) callconv(.winapi) BOOL;
extern "kernel32" fn WaitForMultipleObjects(DWORD, [*]const HANDLE, BOOL, DWORD) callconv(.winapi) DWORD;
extern "kernel32" fn CreateEventW(?*anyopaque, BOOL, BOOL, ?[*:0]const u16) callconv(.winapi) ?HANDLE;
extern "kernel32" fn SetEvent(HANDLE) callconv(.winapi) BOOL;
extern "kernel32" fn CloseHandle(HANDLE) callconv(.winapi) BOOL;
extern "kernel32" fn GetTickCount64() callconv(.winapi) u64;

fn ok(result: BOOL) bool {
    return result != .FALSE;
}

pub const can_pause = false;

pub fn stopProcess() void {}

pub const Input = struct {
    stdin: HANDLE,
    stdout: HANDLE,
    input_mode: DWORD,
    output_mode: DWORD,
    input_code_page: DWORD,
    output_code_page: DWORD,
    decoder: Decoder = .{},
    /// Signalled when `poll` should return early.
    wake_event: HANDLE,

    /// Switches the console to raw mode, remembering how it was.
    pub fn enable(stdin: Io.File, stdout: Io.File) !Input {
        var self: Input = .{
            .stdin = stdin.handle,
            .stdout = stdout.handle,
            .input_mode = undefined,
            .output_mode = undefined,
            .input_code_page = GetConsoleCP(),
            .output_code_page = GetConsoleOutputCP(),
            .wake_event = CreateEventW(null, .FALSE, .FALSE, null) orelse return error.SystemResources,
        };
        errdefer _ = CloseHandle(self.wake_event);
        if (!ok(GetConsoleMode(self.stdin, &self.input_mode))) return error.NotATerminal;
        if (!ok(GetConsoleMode(self.stdout, &self.output_mode))) return error.NotATerminal;
        errdefer self.restoreModes() catch {};

        const cooked = ENABLE_PROCESSED_INPUT | ENABLE_LINE_INPUT | ENABLE_ECHO_INPUT;
        const raw = (self.input_mode & ~cooked) | ENABLE_WINDOW_INPUT | ENABLE_VIRTUAL_TERMINAL_INPUT;
        if (!ok(SetConsoleMode(self.stdin, raw))) return error.VirtualTerminalUnsupported;
        if (!ok(SetConsoleMode(self.stdout, self.output_mode | ENABLE_PROCESSED_OUTPUT |
            ENABLE_VIRTUAL_TERMINAL_PROCESSING | DISABLE_NEWLINE_AUTO_RETURN)))
            return error.VirtualTerminalUnsupported;
        _ = SetConsoleCP(utf8_code_page);
        _ = SetConsoleOutputCP(utf8_code_page);
        return self;
    }

    /// Safe to call from another thread.
    pub fn wake(self: *Input) void {
        _ = SetEvent(self.wake_event);
    }

    pub fn restore(self: *Input) !void {
        _ = CloseHandle(self.wake_event);
        try self.restoreModes();
    }

    fn restoreModes(self: *Input) !void {
        // Every setting is attempted, so one failure leaves less behind.
        const input = ok(SetConsoleMode(self.stdin, self.input_mode));
        const output = ok(SetConsoleMode(self.stdout, self.output_mode));
        _ = SetConsoleCP(self.input_code_page);
        _ = SetConsoleOutputCP(self.output_code_page);
        if (!input or !output) return error.ConsoleModeNotRestored;
    }

    /// Waits up to `timeout_ms` for bytes. Returns 0 on timeout, on `wake`
    /// and when the window was resized.
    pub fn poll(self: *Input, out: []u8, timeout_ms: i32) !usize {
        const forever = timeout_ms < 0;
        const deadline = GetTickCount64() +| @as(u64, @intCast(@max(timeout_ms, 0)));
        while (true) {
            const left = deadline -| GetTickCount64();
            const wait: DWORD = if (forever) std.math.maxInt(DWORD) else @intCast(left);
            const handles = [_]HANDLE{ self.stdin, self.wake_event };
            switch (WaitForMultipleObjects(handles.len, &handles, .FALSE, wait)) {
                WAIT_OBJECT_0 => {},
                WAIT_OBJECT_0 + 1 => return 0,
                WAIT_TIMEOUT => return 0,
                else => return error.InputFailed,
            }

            // Focus, mouse and key release events also signal the handle.
            // Reading records rather than text never blocks on those.
            var pending: DWORD = 0;
            if (!ok(GetNumberOfConsoleInputEvents(self.stdin, &pending))) return error.InputFailed;
            var records: [64]InputRecord = undefined;
            const room = @min(records.len, out.len / Decoder.max_bytes);
            var count: DWORD = 0;
            const want: DWORD = @intCast(@min(pending, room));
            if (want > 0 and !ok(ReadConsoleInputW(self.stdin, &records, want, &count)))
                return error.InputFailed;

            const result = self.decoder.decode(records[0..count], out);
            if (result.len > 0 or result.resized or room == 0) return result.len;
            if (!forever and GetTickCount64() >= deadline) return 0;
        }
    }
};

/// Turns console input records into the UTF-8 bytes a terminal would send.
const Decoder = struct {
    /// First half of a surrogate pair whose second half has not arrived.
    high_surrogate: ?u16 = null,

    /// The most bytes one record can add without repeats.
    const max_bytes = 4;

    const Result = struct { len: usize, resized: bool };

    /// `out` must have `max_bytes` of room per record. Auto-repeat counts
    /// beyond what fits are dropped.
    fn decode(self: *Decoder, records: []const InputRecord, out: []u8) Result {
        var len: usize = 0;
        var resized = false;
        for (records, 1..) |record, seen| {
            if (record.kind == InputRecord.resize) resized = true;
            if (record.kind != InputRecord.key) continue;
            const key = record.event.key;
            if (key.unit == 0) continue;
            // A character typed as Alt+numpad arrives when Alt is released.
            if (key.down == 0 and key.virtual_key != VK_MENU) continue;

            var bytes: [4]u8 = undefined;
            const n = self.encode(key.unit, &bytes) orelse continue;
            const reserved = (records.len - seen) * max_bytes;
            for (0..@max(key.repeat, 1)) |_| {
                if (len + n + reserved > out.len) break;
                @memcpy(out[len..][0..n], bytes[0..n]);
                len += n;
            }
        }
        return .{ .len = len, .resized = resized };
    }

    fn encode(self: *Decoder, unit: u16, bytes: *[4]u8) ?usize {
        const high = self.high_surrogate;
        self.high_surrogate = null;
        if (std.unicode.utf16IsHighSurrogate(unit)) {
            self.high_surrogate = unit;
            return null;
        }
        if (std.unicode.utf16IsLowSurrogate(unit)) {
            const cp = std.unicode.utf16DecodeSurrogatePair(&.{ high orelse return null, unit }) catch return null;
            return std.unicode.utf8Encode(cp, bytes) catch null;
        }
        return std.unicode.utf8Encode(unit, bytes) catch null;
    }
};

pub fn querySize(stdout: Io.File) error{NotATerminal}!Size {
    var info: ScreenBufferInfo = undefined;
    if (!ok(GetConsoleScreenBufferInfo(stdout.handle, &info))) return error.NotATerminal;
    // The buffer can be taller than the window, so measure the window.
    const width = @as(i32, info.window.right) - info.window.left + 1;
    const height = @as(i32, info.window.bottom) - info.window.top + 1;
    return .{
        .width = if (width <= 0) 80 else @intCast(width),
        .height = if (height <= 0) 24 else @intCast(height),
    };
}

// The tests cover decoding, which is the same on every system.

const testing = std.testing;

fn press(unit: u16) InputRecord {
    return keyRecord(1, 1, 0, unit);
}

fn keyRecord(down: i32, repeat: u16, virtual_key: u16, unit: u16) InputRecord {
    return .{ .kind = InputRecord.key, .event = .{ .key = .{
        .down = down,
        .repeat = repeat,
        .virtual_key = virtual_key,
        .scan_code = 0,
        .unit = unit,
        .control_state = 0,
    } } };
}

fn expectDecoded(expected: []const u8, records: []const InputRecord) !void {
    var decoder: Decoder = .{};
    var out: [64]u8 = undefined;
    const result = decoder.decode(records, &out);
    try testing.expectEqualStrings(expected, out[0..result.len]);
}

test "key presses become UTF-8" {
    try expectDecoded("aé€", &.{ press('a'), press(0xe9), press(0x20ac) });
    // Special keys arrive as the characters of their escape sequence.
    try expectDecoded("\x1b[A", &.{ press(0x1b), press('['), press('A') });
}

test "releases and bare modifiers are ignored" {
    try expectDecoded("", &.{ keyRecord(0, 1, 'A', 'a'), keyRecord(1, 1, 0x10, 0) });
    try expectDecoded("é", &.{keyRecord(0, 1, VK_MENU, 0xe9)});
}

test "a surrogate pair is joined, even across reads" {
    try expectDecoded("😀", &.{ press(0xd83d), press(0xde00) });
    var decoder: Decoder = .{};
    var out: [8]u8 = undefined;
    try testing.expectEqual(0, decoder.decode(&.{press(0xd83d)}, &out).len);
    const rest = decoder.decode(&.{press(0xde00)}, &out);
    try testing.expectEqualStrings("😀", out[0..rest.len]);
    try expectDecoded("x", &.{ press(0xde00), press('x') });
}

test "repeats are expanded but never crowd out later keys" {
    try expectDecoded("jjj", &.{keyRecord(1, 3, 'J', 'j')});
    var decoder: Decoder = .{};
    var out: [8]u8 = undefined;
    const result = decoder.decode(&.{ keyRecord(1, 100, 'J', 'j'), press('q') }, &out);
    try testing.expectEqualStrings("jjjjq", out[0..result.len]);
}

test "a resize is reported" {
    var decoder: Decoder = .{};
    var out: [8]u8 = undefined;
    const record: InputRecord = .{ .kind = InputRecord.resize, .event = .{ .bytes = @splat(0) } };
    const result = decoder.decode(&.{record}, &out);
    try testing.expect(result.resized);
    try testing.expectEqual(0, result.len);
}
