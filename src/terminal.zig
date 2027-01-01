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
const Images = @import("image.zig").Images;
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

/// The shape of the mouse pointer. Terminals that cannot change it keep
/// their own.
pub const PointerShape = enum {
    default,
    /// A hand, for what can be clicked.
    pointer,
    text,
    /// For a divider that moves left and right.
    ew_resize,
    /// For a divider that moves up and down.
    ns_resize,

    /// Writes it as OSC 22, with the names of CSS.
    fn write(self: PointerShape, w: *Io.Writer) !void {
        try w.writeAll(switch (self) {
            // No name gives back the terminal's own shape, but some only
            // know the name.
            .default => "\x1b]22;default\x1b\\\x1b]22;\x1b\\",
            .pointer => "\x1b]22;pointer\x1b\\",
            .text => "\x1b]22;text\x1b\\",
            .ew_resize => "\x1b]22;ew-resize\x1b\\",
            .ns_resize => "\x1b]22;ns-resize\x1b\\",
        });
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
    /// The pointer shape the terminal was last asked for.
    pointer: PointerShape = .default,
    /// The images on screen right now.
    images: Images = .{},
    /// The frame being composed (widgets draw here).
    current: Buffer,
    /// What is on screen right now (diff target).
    previous: Buffer,
    size_cache: Size,
    /// Draw in this many rows of the normal screen instead of taking it all.
    /// Set before calling `enter`.
    inline_rows: ?u16 = null,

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
        try w.writeAll("\x1b[?25l"); // hide cursor
        if (self.inline_rows != null) {
            self.renderer.relative = true;
            const sz = self.size();
            try self.current.resize(.init(0, 0, sz.width, sz.height));
            try self.previous.resize(.init(0, 0, sz.width, sz.height));
            try self.renderer.reserve(w, sz.height);
        } else {
            try w.writeAll("\x1b[?1049h"); // alternate screen
            try w.writeAll("\x1b[2J"); // clear
        }
        // Right-to-left text is in order already (ECMA-48 BDSM, explicit).
        try w.writeAll("\x1b[8l");
        try self.modes.write(w, true);
        try w.flush();
        // The screen is blank now, whatever was on it before.
        self.previous.reset();
        self.images = .{};
        self.renderer.cursor = null;
    }

    /// Restores the terminal to its original state. Safe to call twice.
    pub fn exit(self: *Terminal) !void {
        if (self.input) |*input| {
            const w = self.writer();
            try self.changePointer(w, .default);
            try (Images{}).write(w, &self.images);
            self.images = .{};
            try self.modes.write(w, false);
            try w.writeAll("\x1b[8h");
            if (self.inline_rows != null) {
                try self.renderer.finish(w, &self.previous);
            } else {
                try w.writeAll("\x1b[0m"); // reset style
                try w.writeAll("\x1b[?1049l"); // main screen
            }
            try w.writeAll("\x1b[?25h"); // show cursor
            try w.flush();
            try input.restore();
            self.input = null;
        }
    }

    /// The size of a frame (cached; refreshed by `checkResize`): that of the
    /// terminal, or less with `inline_rows`.
    pub fn size(self: *const Terminal) Size {
        const all = self.size_cache;
        return .{ .width = all.width, .height = @min(self.inline_rows orelse all.height, all.height) };
    }

    /// Re-queries the terminal size. Returns the new size if it changed,
    /// resizing the internal buffers accordingly.
    pub fn checkResize(self: *Terminal) !?Size {
        const sz = try querySize(.stdout());
        if (sz.width == self.size_cache.width and sz.height == self.size_cache.height)
            return null;
        self.size_cache = sz;
        const shown = self.size();
        const area = Rect.init(0, 0, shown.width, shown.height);
        try self.current.resize(area);
        try self.previous.resize(area);
        // Force a full redraw: previous no longer matches the screen.
        const w = self.writer();
        if (self.inline_rows != null) {
            try self.renderer.erase(w);
            try self.renderer.reserve(w, shown.height);
        } else {
            try (Images{}).write(w, &self.images);
            self.images = .{};
            try w.writeAll("\x1b[2J");
        }
        return shown;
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

    /// Changes the shape of the mouse pointer.
    pub fn setPointer(self: *Terminal, shape: PointerShape) !void {
        if (shape == self.pointer) return;
        const w = self.writer();
        try self.changePointer(w, shape);
        try w.flush();
    }

    /// Changes the images on screen. They go out with the next `draw`.
    pub fn setImages(self: *Terminal, images: *const Images) !void {
        if (self.inline_rows != null) return;
        try images.write(self.writer(), &self.images);
        self.images = images.*;
    }

    fn changePointer(self: *Terminal, w: *Io.Writer, shape: PointerShape) !void {
        if (shape == self.pointer) return;
        try shape.write(w);
        self.pointer = shape;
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

    /// Puts text above the frame, where it stays in the scrollback. Only
    /// with `inline_rows`: a full screen has no place for it.
    pub fn print(self: *Terminal, text: []const u8) !void {
        if (self.inline_rows == null or self.input == null) return;
        const w = self.writer();
        try self.renderer.printAbove(w, text, self.size().height);
        self.previous.reset();
        // The next frame places it again.
        if (self.renderer.cursor != null) try w.writeAll("\x1b[?25l");
        self.renderer.cursor = null;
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

test "pointer shapes are written as OSC 22" {
    var out: [64]u8 = undefined;
    var w: Io.Writer = .fixed(&out);
    try PointerShape.ew_resize.write(&w);
    try PointerShape.default.write(&w);
    try std.testing.expectEqualStrings("\x1b]22;ew-resize\x1b\\\x1b]22;default\x1b\\\x1b]22;\x1b\\", w.buffered());
}

test {
    // Its tests do not need Windows.
    _ = @import("terminal/windows.zig");
}
