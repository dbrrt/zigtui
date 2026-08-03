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

/// Passed to `view`: the buffer to draw into and the full screen area.
pub const Frame = struct {
    buffer: *Buffer,
    area: geometry.Rect,
};

pub const RunOptions = struct {
    allocator: std.mem.Allocator,
    io: Io,
    /// How long to wait for input before emitting a `.tick` event.
    tick_ms: i32 = 100,
};

/// Runs the application until an `update` returns `.quit`.
///
/// `Model` must declare:
/// - `pub fn update(self: *Model, event: Event) Cmd`
/// - `pub fn view(self: *Model, frame: *Frame) void`
pub fn run(comptime Model: type, model: *Model, options: RunOptions) !void {
    comptime {
        if (!std.meta.hasFn(Model, "update"))
            @compileError(@typeName(Model) ++ " is missing `pub fn update(self: *" ++
                @typeName(Model) ++ ", event: zui.Event) zui.Cmd`");
        if (!std.meta.hasFn(Model, "view"))
            @compileError(@typeName(Model) ++ " is missing `pub fn view(self: *" ++
                @typeName(Model) ++ ", frame: *zui.Frame) void`");
    }

    var terminal = try Terminal.init(options.allocator, options.io);
    defer terminal.deinit();

    try terminal.enter();
    // Restore the terminal even when `view`/`update` fail, so the
    // error trace prints on a sane screen.
    errdefer terminal.exit() catch {};

    var input_buf: [256]u8 = undefined;
    var pending: usize = 0;

    main_loop: while (true) {
        // 1. View: compose the frame and flush the diff.
        const sz = terminal.size();
        var frame: Frame = .{
            .buffer = terminal.frame(),
            .area = .{ .width = sz.width, .height = sz.height },
        };
        model.view(&frame);
        try terminal.draw();

        // 2. Wait for input (or tick).
        const n = try terminal.pollInput(input_buf[pending..], options.tick_ms);
        pending += n;

        // 3. Resize detection (polled; also covers SIGWINCH-less terminals).
        if (try terminal.checkResize()) |new_size| {
            if (dispatch(Model, model, .{ .resize = new_size }) == .quit) break;
        }

        if (n == 0) {
            if (dispatch(Model, model, .tick) == .quit) break;
            continue;
        }

        // 4. Parse and dispatch every complete event in the buffer.
        var start: usize = 0;
        while (start < pending) {
            const result = event_mod.parseKey(input_buf[start..pending]);
            if (result.consumed == 0) break; // incomplete sequence, read more
            start += result.consumed;
            if (result.event) |ev| {
                if (dispatch(Model, model, ev) == .quit) break :main_loop;
            }
        }
        std.mem.copyForwards(u8, &input_buf, input_buf[start..pending]);
        pending -= start;
    }
}

fn dispatch(comptime Model: type, model: *Model, event: Event) Cmd {
    return model.update(event);
}
