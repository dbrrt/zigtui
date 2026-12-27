//! Raw mode, window size and input polling on Linux and macOS.

const std = @import("std");
const Io = std.Io;
const posix = std.posix;
const geometry = @import("../geometry.zig");

const Size = geometry.Size;

pub const Input = struct {
    stdin: Io.File,
    orig: posix.termios,

    /// Switches the terminal to raw mode, remembering how it was.
    pub fn enable(stdin: Io.File, stdout: Io.File) !Input {
        _ = stdout;
        const orig = try posix.tcgetattr(stdin.handle);
        var raw = orig;
        // Standard "raw mode" flags, cf. termios(3) cfmakeraw.
        raw.iflag.BRKINT = false;
        raw.iflag.ICRNL = false;
        raw.iflag.INPCK = false;
        raw.iflag.ISTRIP = false;
        raw.iflag.IXON = false;
        raw.oflag.OPOST = false;
        raw.lflag.ECHO = false;
        raw.lflag.ICANON = false;
        raw.lflag.IEXTEN = false;
        raw.lflag.ISIG = false;
        raw.cflag.CSIZE = .CS8;
        raw.cc[@intFromEnum(posix.V.MIN)] = 0;
        raw.cc[@intFromEnum(posix.V.TIME)] = 0;
        try posix.tcsetattr(stdin.handle, .FLUSH, raw);
        return .{ .stdin = stdin, .orig = orig };
    }

    pub fn restore(self: *Input) !void {
        try posix.tcsetattr(self.stdin.handle, .FLUSH, self.orig);
    }

    /// Waits up to `timeout_ms` for bytes. Returns 0 on timeout.
    pub fn poll(self: *Input, out: []u8, timeout_ms: i32) !usize {
        var fds = [_]posix.pollfd{.{
            .fd = self.stdin.handle,
            .events = posix.POLL.IN,
            .revents = 0,
        }};
        const ready = try posix.poll(&fds, timeout_ms);
        if (ready == 0) return 0;
        return posix.read(self.stdin.handle, out) catch |err| switch (err) {
            error.WouldBlock => 0,
            else => err,
        };
    }
};

pub fn querySize(stdout: Io.File) error{NotATerminal}!Size {
    var ws: posix.winsize = undefined;
    const rc = posix.system.ioctl(stdout.handle, posix.T.IOCGWINSZ, @intFromPtr(&ws));
    if (posix.errno(rc) != .SUCCESS) return error.NotATerminal;
    // Some terminals report zeroes; fall back to the classic default
    // rather than allocating an empty buffer.
    return .{
        .width = if (ws.col == 0) 80 else ws.col,
        .height = if (ws.row == 0) 24 else ws.row,
    };
}
