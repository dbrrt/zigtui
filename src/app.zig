//! The Elm-architecture runtime, in the spirit of Bubbletea.
//!
//! Your model provides `update` and `view`; the runtime owns the
//! terminal, the event loop and the render cycle:
//!
//! ```zig
//! const Model = struct {
//!     count: i64 = 0,
//!
//!     pub fn update(self: *Model, event: zui.Event) zui.Cmd {
//!         switch (event) {
//!             .key => |key| {
//!                 if (key.matches('q', .{})) return .quit;
//!                 if (key.is(.up)) self.count += 1;
//!             },
//!             else => {},
//!         }
//!         return .none;
//!     }
//!
//!     pub fn view(self: *Model, frame: *zui.Frame) void {
//!         // render widgets into frame.buffer over frame.area
//!     }
//! };
//!
//! try zui.run(Model, &model, .{ .allocator = gpa, .io = io });
//! ```
//!
//! To test a model without a terminal, drive it with `zui.testing.Harness`
//! instead of `run`.

const std = @import("std");
const Io = std.Io;

const buffer_mod = @import("buffer.zig");
const event_mod = @import("event.zig");
const geometry = @import("geometry.zig");
const terminal_mod = @import("terminal.zig");

const Buffer = buffer_mod.Buffer;
const Event = event_mod.Event;
const Terminal = terminal_mod.Terminal;

/// What the runtime should do after an `update`.
pub const Cmd = enum {
    /// Keep running.
    none,
    /// Shut down cleanly.
    quit,
};

/// Passed to `view`: the buffer to draw into and the screen area.
pub const Frame = struct {
    buffer: *Buffer,
    area: geometry.Rect,
    /// Where to park the terminal cursor, or null to keep it hidden.
    /// Widgets like `TextInput` supply this via `cursorPosition`.
    cursor: ?geometry.Position = null,

    pub fn setCursor(self: *Frame, pos: ?geometry.Position) void {
        self.cursor = pos;
    }
};

pub const RunOptions = struct {
    allocator: std.mem.Allocator,
    io: Io,
    /// How long to wait for input before emitting a `.tick` event.
    tick_ms: i32 = 100,
    /// Send `.mouse` events. Off by default, because it takes over the
    /// terminal's own text selection.
    mouse: bool = false,
};

/// Compile-time check that a model can drive the runtime. Called by
/// both `run` and the test harness so they reject the same types.
pub fn assertIsModel(comptime Model: type) void {
    if (!std.meta.hasFn(Model, "update"))
        @compileError(@typeName(Model) ++ " is missing `pub fn update(self: *" ++
            @typeName(Model) ++ ", event: zui.Event) zui.Cmd`");
    if (!std.meta.hasFn(Model, "view"))
        @compileError(@typeName(Model) ++ " is missing `pub fn view(self: *" ++
            @typeName(Model) ++ ", frame: *zui.Frame) void`");
}

/// Runs the application until an `update` returns `.quit`.
pub fn run(comptime Model: type, model: *Model, options: RunOptions) !void {
    comptime assertIsModel(Model);

    var terminal = try Terminal.init(options.allocator, options.io);
    defer terminal.deinit();

    try terminal.enter();
    // Restore the terminal even when `view`/`update` fail, so the error
    // trace prints on a sane screen.
    errdefer terminal.exit() catch {};
    if (options.mouse) try terminal.enableMouse();

    var input_buf: [1024]u8 = undefined;
    var pending: usize = 0;

    main_loop: while (true) {
        // 1. View: compose the frame and flush the diff.
        const sz = terminal.size();
        var frame: Frame = .{
            .buffer = terminal.frame(),
            .area = .{ .width = sz.width, .height = sz.height },
        };
        model.view(&frame);
        try terminal.draw(frame.cursor);

        // 2. Wait for input (or tick).
        const n = try terminal.pollInput(input_buf[pending..], options.tick_ms);
        pending += n;

        // 3. Resize detection (polled, so it lands on the next tick).
        if (try terminal.checkResize()) |new_size| {
            if (model.update(.{ .resize = new_size }) == .quit) break;
        }

        if (n == 0) {
            if (model.update(.tick) == .quit) break;
            continue;
        }

        // 4. Parse and dispatch every complete event in the buffer.
        var start: usize = 0;
        while (start < pending) {
            const result = event_mod.parseKey(input_buf[start..pending]);
            if (result.consumed == 0) break; // incomplete sequence, read more
            start += result.consumed;
            if (result.event) |ev| {
                if (model.update(ev) == .quit) break :main_loop;
            }
        }

        // Retain the incomplete tail for the next read.
        std.mem.copyForwards(u8, &input_buf, input_buf[start..pending]);
        pending -= start;

        // A full buffer that parsed nothing means the tail is garbage
        // rather than a partial sequence; drop it instead of wedging.
        if (pending == input_buf.len) pending = 0;
    }
}
