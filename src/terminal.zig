//! The terminal backend: raw mode, alternate screen, and diff-based
//! rendering of `Buffer` frames as ANSI escape sequences.
//!
//! What differs between systems is in `terminal/posix.zig` (Linux, macOS)
//! and `terminal/windows.zig`.

const std = @import("std");
const builtin = @import("builtin");
const Io = std.Io;

const buffer_mod = @import("buffer.zig");
const geometry = @import("geometry.zig");
const Renderer = @import("renderer.zig").Renderer;

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Size = geometry.Size;

const backend = if (builtin.os.tag == .windows)
    @import("terminal/windows.zig")
else
    @import("terminal/posix.zig");

/// What to ask the terminal to report. Terminals ignore what they do not
/// know.
pub const Modes = struct {
    mouse: bool = false,
    mouse_motion: bool = false,
    paste: bool = false,
    focus: bool = false,
    kitty_keys: bool = false,

    fn write(self: Modes, w: *Io.Writer, on: bool) !void {
        const c: u8 = if (on) 'h' else 'l';
        if (self.mouse or self.mouse_motion) try w.print("\x1b[?1000{c}\x1b[?1002{c}", .{ c, c });
        if (self.mouse_motion) try w.print("\x1b[?1003{c}", .{c});
        if (self.mouse or self.mouse_motion) try w.print("\x1b[?1006{c}", .{c});
        if (self.paste) try w.print("\x1b[?2004{c}", .{c});
        if (self.focus) try w.print("\x1b[?1004{c}", .{c});
        if (self.kitty_keys) try w.writeAll(if (on) "\x1b[>1u" else "\x1b[<u");
    }
};

pub const Terminal = struct {
    allocator: std.mem.Allocator,
    io: Io,
    stdin: Io.File,
    stdout_writer: Io.File.Writer,
    write_buffer: []u8,
    /// Set while in raw mode.
    input: ?backend.Input = null,
    renderer: Renderer = .{},
    /// What `enter` asks the terminal to report. Set before calling it.
    modes: Modes = .{},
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
        self.input = try .enable(self.stdin, .stdout());

        const w = self.writer();
        try w.writeAll("\x1b[?1049h"); // alternate screen
        try w.writeAll("\x1b[?25l"); // hide cursor
        try w.writeAll("\x1b[2J"); // clear
        try self.modes.write(w, true);
        try w.flush();
        // The screen is blank now, whatever was on it before.
        self.previous.reset();
        self.renderer.cursor = null;
    }

    /// Restores the terminal to its original state. Safe to call twice.
    pub fn exit(self: *Terminal) !void {
        if (self.input) |*input| {
            const w = self.writer();
            try self.modes.write(w, false);
            try w.writeAll("\x1b[0m"); // reset style
            try w.writeAll("\x1b[?25h"); // show cursor
            try w.writeAll("\x1b[?1049l"); // main screen
            try w.flush();
            try input.restore();
            self.input = null;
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
    ///
    /// `cursor` positions the hardware cursor and makes it visible; pass
    /// null to keep it hidden (the usual case for non-input UIs).
    pub fn draw(self: *Terminal, cursor: ?geometry.Position) !void {
        const w = self.writer();
        try self.renderer.write(w, &self.current, &self.previous, cursor);
        try w.flush();

        // Swap: current becomes the on-screen state, old previous is reused.
        std.mem.swap(Buffer, &self.current, &self.previous);
        self.current.reset();
    }

    /// Gives the terminal back to the shell and stops the process, as
    /// Ctrl+Z does elsewhere. Returns once it is brought to the front
    /// again. Does nothing on Windows, which has no such thing.
    pub fn pause(self: *Terminal) !void {
        if (!backend.can_pause) return;
        try self.exit();
        backend.stopProcess();
        try self.enter();
    }

    /// Puts text on the clipboard through the terminal (OSC 52), which
    /// also works over SSH. Some terminals ignore it or ask first.
    pub fn copy(self: *Terminal, text: []const u8) !void {
        const w = self.writer();
        try w.writeAll("\x1b]52;c;");
        try std.base64.standard.Encoder.encodeWriter(w, text);
        try w.writeAll("\x1b\\");
        try w.flush();
    }

    /// Makes a `pollInput` in another thread return early.
    pub fn wake(self: *Terminal) void {
        if (self.input) |*input| input.wake();
    }

    /// Waits up to `timeout_ms` for input bytes, or for good if negative.
    /// Returns the number of bytes read into `out`: 0 on timeout, on
    /// `wake`, and when the window was resized.
    pub fn pollInput(self: *Terminal, out: []u8, timeout_ms: i32) !usize {
        if (self.input) |*input| return input.poll(out, timeout_ms);
        return error.NotInRawMode;
    }

    /// Returned when stdout is not a terminal, e.g. when the program is
    /// run with its output piped or redirected to a file.
    pub const SizeError = error{NotATerminal};

    fn querySize(file: Io.File) SizeError!Size {
        return backend.querySize(file);
    }
};

test {
    // Its tests do not need Windows.
    _ = @import("terminal/windows.zig");
}
