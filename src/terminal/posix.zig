//! Raw mode, window size and input polling on Linux and macOS.

const std = @import("std");
const Io = std.Io;
const posix = std.posix;
const geometry = @import("../geometry.zig");

const Size = geometry.Size;

pub const can_pause = true;

/// Stops until the shell continues the process.
pub fn stopProcess() void {
    posix.raise(.TSTP) catch {};
}

/// The write end of the current `Input`'s wake pipe, for the signal
/// handler.
var resize_pipe: std.atomic.Value(posix.fd_t) = .init(-1);

fn onResize(_: posix.SIG) callconv(.c) void {
    const fd = resize_pipe.load(.monotonic);
    if (fd >= 0) _ = posix.system.write(fd, "r", 1);
}

pub const Input = struct {
    stdin: Io.File,
    orig: posix.termios,
    /// Written to when `poll` should return early.
    pipe: [2]posix.fd_t,
    old_action: posix.Sigaction,

    /// Switches the terminal to raw mode, remembering how it was.
    pub fn enable(stdin: Io.File, stdout: Io.File) !Input {
        _ = stdout;
        const pipe = try openPipe();
        errdefer closePipe(pipe);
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

        var old: posix.Sigaction = undefined;
        resize_pipe.store(pipe[1], .monotonic);
        posix.sigaction(.WINCH, &.{
            .handler = .{ .handler = onResize },
            .mask = posix.sigemptyset(),
            .flags = posix.SA.RESTART,
        }, &old);
        return .{ .stdin = stdin, .orig = orig, .pipe = pipe, .old_action = old };
    }

    pub fn restore(self: *Input) !void {
        posix.sigaction(.WINCH, &self.old_action, null);
        resize_pipe.store(-1, .monotonic);
        closePipe(self.pipe);
        try posix.tcsetattr(self.stdin.handle, .FLUSH, self.orig);
    }

    /// Safe to call from another thread, and from a signal handler.
    pub fn wake(self: *Input) void {
        _ = posix.system.write(self.pipe[1], "w", 1);
    }

    fn openPipe() ![2]posix.fd_t {
        var fds: [2]posix.fd_t = undefined;
        if (posix.errno(posix.system.pipe(&fds)) != .SUCCESS) return error.SystemResources;
        // A full pipe must not block the writer: it is awake already.
        for (fds) |fd| {
            const flags: u32 = @bitCast(posix.O{ .NONBLOCK = true });
            _ = posix.system.fcntl(fd, posix.F.SETFL, @as(usize, flags));
            _ = posix.system.fcntl(fd, posix.F.SETFD, @as(usize, posix.FD_CLOEXEC));
        }
        return fds;
    }

    fn closePipe(pipe: [2]posix.fd_t) void {
        for (pipe) |fd| _ = posix.system.close(fd);
    }

    /// Waits up to `timeout_ms` for bytes. Returns 0 on timeout, on `wake`
    /// and when the window was resized.
    pub fn poll(self: *Input, out: []u8, timeout_ms: i32) !usize {
        var fds = [_]posix.pollfd{
            .{ .fd = self.stdin.handle, .events = posix.POLL.IN, .revents = 0 },
            .{ .fd = self.pipe[0], .events = posix.POLL.IN, .revents = 0 },
        };
        const ready = try posix.poll(&fds, timeout_ms);
        if (ready == 0) return 0;
        if (fds[1].revents != 0) {
            var drained: [64]u8 = undefined;
            while ((posix.read(self.pipe[0], &drained) catch 0) == drained.len) {}
        }
        if (fds[0].revents == 0) return 0;
        const n = posix.read(self.stdin.handle, out) catch |err| switch (err) {
            error.WouldBlock => return 0,
            else => return err,
        };
        // Readable with nothing to read: the terminal is gone.
        if (n == 0) return error.InputClosed;
        return n;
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
