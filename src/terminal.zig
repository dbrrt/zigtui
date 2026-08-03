//! The terminal backend: raw mode, alternate screen, and diff-based
//! rendering of `Buffer` frames as ANSI escape sequences.
//!
//! POSIX-only for now (Linux, macOS).

const std = @import("std");
const Io = std.Io;
const posix = std.posix;

const buffer_mod = @import("buffer.zig");
const geometry = @import("geometry.zig");
const style_mod = @import("style.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Size = geometry.Size;
const Style = style_mod.Style;

pub const Terminal = struct {
    allocator: std.mem.Allocator,
    io: Io,
    stdin: Io.File,
    stdout_writer: Io.File.Writer,
    write_buffer: []u8,
    orig_termios: ?posix.termios = null,
    /// The frame being composed (widgets draw here).
    current: Buffer,
    /// What is on screen right now (diff target).
    previous: Buffer,
    size_cache: Size,

    pub fn init(allocator: std.mem.Allocator, io: Io) !Terminal {
        const write_buffer = try allocator.alloc(u8, 32 * 1024);
        errdefer allocator.free(write_buffer);

        const stdout = Io.File.stdout();
        const sz = try querySize(stdout);
        const area = Rect.init(0, 0, sz.width, sz.height);

        var current = try Buffer.init(allocator, area);
        errdefer current.deinit();
        var previous = try Buffer.init(allocator, area);
        errdefer previous.deinit();

        return .{
            .allocator = allocator,
            .io = io,
            .stdin = Io.File.stdin(),
            .stdout_writer = .init(stdout, io, write_buffer),
            .write_buffer = write_buffer,
            .current = current,
            .previous = previous,
            .size_cache = sz,
        };
    }

    pub fn deinit(self: *Terminal) void {
        self.exit() catch {};
        self.current.deinit();
        self.previous.deinit();
        self.allocator.free(self.write_buffer);
        self.* = undefined;
    }

    fn writer(self: *Terminal) *Io.Writer {
        return &self.stdout_writer.interface;
    }

    /// Enters raw mode and the alternate screen, hides the cursor.
    pub fn enter(self: *Terminal) !void {
        const fd = self.stdin.handle;
        const orig = try posix.tcgetattr(fd);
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
        try posix.tcsetattr(fd, .FLUSH, raw);
        self.orig_termios = orig;

        const w = self.writer();
        try w.writeAll("\x1b[?1049h"); // alternate screen
        try w.writeAll("\x1b[?25l"); // hide cursor
        try w.writeAll("\x1b[2J"); // clear
        try w.flush();
    }

    /// Restores the terminal to its original state. Safe to call twice.
    pub fn exit(self: *Terminal) !void {
        if (self.orig_termios) |orig| {
            const w = self.writer();
            try w.writeAll("\x1b[0m"); // reset style
            try w.writeAll("\x1b[?25h"); // show cursor
            try w.writeAll("\x1b[?1049l"); // main screen
            try w.flush();
            try posix.tcsetattr(self.stdin.handle, .FLUSH, orig);
            self.orig_termios = null;
        }
    }

    /// The current terminal size (cached; refreshed by `checkResize`).
    pub fn size(self: *const Terminal) Size {
        return self.size_cache;
    }

    /// Re-queries the terminal size. Returns the new size if it changed,
    /// resizing the internal buffers accordingly.
    pub fn checkResize(self: *Terminal) !?Size {
        const sz = try querySize(.stdout());
        if (sz.width == self.size_cache.width and sz.height == self.size_cache.height)
            return null;
        self.size_cache = sz;
        const area = Rect.init(0, 0, sz.width, sz.height);
        try self.current.resize(area);
        try self.previous.resize(area);
        // Force a full redraw: previous no longer matches the screen.
        try self.writer().writeAll("\x1b[2J");
        return sz;
    }

    /// Gives access to the frame buffer for the next draw.
    /// Cleared at the start of every frame.
    pub fn frame(self: *Terminal) *Buffer {
        return &self.current;
    }

    /// Flushes the difference between the composed frame and the screen,
    /// then swaps buffers and clears the new frame.
    pub fn draw(self: *Terminal) !void {
        const w = self.writer();

        const Emitter = struct {
            w: *Io.Writer,
            last_style: ?Style = null,
            last_pos: ?geometry.Position = null,

            fn emit(ctx: *@This(), change: Buffer.Change) anyerror!void {
                // Only move the cursor when the cell isn't adjacent.
                const adjacent = if (ctx.last_pos) |p|
                    change.y == p.y and change.x == p.x + 1
                else
                    false;
                if (!adjacent)
                    try ctx.w.print("\x1b[{d};{d}H", .{ change.y + 1, change.x + 1 });
                ctx.last_pos = .{ .x = change.x, .y = change.y };

                const st = change.cell.style;
                if (ctx.last_style == null or !ctx.last_style.?.eql(st)) {
                    try st.writeSgr(ctx.w);
                    ctx.last_style = st;
                }
                try ctx.w.writeAll(change.cell.bytes());
            }
        };

        var emitter: Emitter = .{ .w = w };
        try self.current.diff(&self.previous, &emitter, Emitter.emit);
        try w.writeAll("\x1b[0m");
        try w.flush();

        // Swap: current becomes the on-screen state, old previous is reused.
        std.mem.swap(Buffer, &self.current, &self.previous);
        self.current.reset();
    }

    /// Waits up to `timeout_ms` for input bytes. Returns the number of
    /// bytes read into `out` (0 on timeout).
    pub fn pollInput(self: *Terminal, out: []u8, timeout_ms: i32) !usize {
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

    /// Returned when stdout is not a terminal, e.g. when the program is
    /// run with its output piped or redirected to a file.
    pub const SizeError = error{NotATerminal};

    fn querySize(file: Io.File) SizeError!Size {
        var ws: posix.winsize = undefined;
        const rc = posix.system.ioctl(file.handle, posix.T.IOCGWINSZ, @intFromPtr(&ws));
        if (posix.errno(rc) != .SUCCESS) return error.NotATerminal;
        // Some terminals report zeroes; fall back to the classic default
        // rather than allocating an empty buffer.
        return .{
            .width = if (ws.col == 0) 80 else ws.col,
            .height = if (ws.row == 0) 24 else ws.row,
        };
    }
};
