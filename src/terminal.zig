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
const style_mod = @import("style.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Size = geometry.Size;
const Style = style_mod.Style;

const backend = if (builtin.os.tag == .windows)
    @import("terminal/windows.zig")
else
    @import("terminal/posix.zig");

pub const Terminal = struct {
    allocator: std.mem.Allocator,
    io: Io,
    stdin: Io.File,
    stdout_writer: Io.File.Writer,
    write_buffer: []u8,
    /// Set while in raw mode.
    input: ?backend.Input = null,
    cursor_visible: bool = false,
    mouse_enabled: bool = false,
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
        try w.flush();
    }

    /// Asks the terminal to report clicks, drags and the wheel, in SGR
    /// form. While this is on, most terminals only select text with Shift
    /// held. `exit` turns it off. Call after `enter`.
    pub fn enableMouse(self: *Terminal) !void {
        // Set first, so `exit` also cleans up after a partial write.
        self.mouse_enabled = true;
        const w = self.writer();
        try w.writeAll("\x1b[?1000h\x1b[?1002h\x1b[?1006h");
        try w.flush();
    }

    /// Restores the terminal to its original state. Safe to call twice.
    pub fn exit(self: *Terminal) !void {
        if (self.input) |*input| {
            const w = self.writer();
            if (self.mouse_enabled) {
                try w.writeAll("\x1b[?1006l\x1b[?1002l\x1b[?1000l");
                self.mouse_enabled = false;
            }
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

        const Emitter = struct {
            w: *Io.Writer,
            last_style: ?Style = null,
            /// Column the terminal cursor sits at after the last write.
            next_x: ?geometry.Position = null,

            fn emit(ctx: *@This(), change: Buffer.Change) anyerror!void {
                // The placeholder under a wide glyph's right half must not
                // be printed; the glyph itself already covered that column.
                if (change.cell.width == 0) return;

                // Skip the cursor-move sequence when the terminal cursor
                // already sits where this cell goes.
                const adjacent = if (ctx.next_x) |p|
                    change.y == p.y and change.x == p.x
                else
                    false;
                if (!adjacent)
                    try ctx.w.print("\x1b[{d};{d}H", .{ change.y + 1, change.x + 1 });

                const st = change.cell.style;
                if (ctx.last_style == null or !ctx.last_style.?.eql(st)) {
                    try st.writeSgr(ctx.w);
                    ctx.last_style = st;
                }
                try ctx.w.writeAll(change.cell.bytes());
                // Printing advances the cursor by the glyph's width. How
                // far a cluster moves it depends on the terminal, so the
                // next cell then positions itself.
                const cell_bytes = change.cell.bytes();
                const single = cell_bytes.len == std.unicode.utf8ByteSequenceLength(cell_bytes[0]) catch 1;
                ctx.next_x = if (single) .{ .x = change.x + change.cell.width, .y = change.y } else null;
            }
        };

        var emitter: Emitter = .{ .w = w };
        try self.current.diff(&self.previous, &emitter, Emitter.emit);
        try w.writeAll("\x1b[0m");

        if (cursor) |pos| {
            try w.print("\x1b[{d};{d}H", .{ pos.y + 1, pos.x + 1 });
            if (!self.cursor_visible) {
                try w.writeAll("\x1b[?25h");
                self.cursor_visible = true;
            }
        } else if (self.cursor_visible) {
            try w.writeAll("\x1b[?25l");
            self.cursor_visible = false;
        }

        try w.flush();

        // Swap: current becomes the on-screen state, old previous is reused.
        std.mem.swap(Buffer, &self.current, &self.previous);
        self.current.reset();
    }

    /// Waits up to `timeout_ms` for input bytes. Returns the number of
    /// bytes read into `out` (0 on timeout).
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
