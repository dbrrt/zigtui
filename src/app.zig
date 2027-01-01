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
const image_mod = @import("image.zig");
const style_mod = @import("style.zig");
const terminal_mod = @import("terminal.zig");

const Buffer = buffer_mod.Buffer;
const ColorLevel = style_mod.ColorLevel;
const Symbols = @import("symbols.zig").Symbols;
const Terminal = terminal_mod.Terminal;

/// What the runtime should do after an `update`.
pub const Cmd = CmdOf(noreturn);

/// The commands of a model that sends itself messages of type `Msg`.
///
/// Declare the type on the model, and use it in `update`:
///
/// ```zig
/// const Model = struct {
///     pub const Msg = union(enum) { loaded: usize, expired };
///
///     pub fn update(self: *Model, event: zui.EventOf(Msg)) zui.CmdOf(Msg) {
///         switch (event) {
///             .key => return .start(self, load),
///             .message => |msg| switch (msg) {
///                 .loaded => |n| { self.count = n; return .later(2000, .expired); },
///                 .expired => self.count = 0,
///             },
///             else => {},
///         }
///         return .none;
///     }
///
///     /// Runs in the background. Only touch what `update` and `view` do not.
///     fn load(self: *Model, io: std.Io) Msg { ... }
/// };
/// ```
pub fn CmdOf(comptime Msg: type) type {
    const has_messages = Msg != noreturn;
    return union(enum) {
        /// Keep running.
        none,
        /// Shut down cleanly.
        quit,
        /// Hand the terminal back to the shell until the user returns with
        /// `fg`. Bind it to Ctrl+Z. Does nothing on Windows.
        pause,
        /// Put this text on the clipboard, if the terminal allows it.
        copy: []const u8,
        /// Put this text above the frame, where it stays in the scrollback.
        /// Only with `RunOptions.inline_rows`.
        print: []const u8,
        /// Call `update` again with this message.
        message: Msg,
        /// Send a message after a delay.
        after: if (has_messages) After else noreturn,
        /// Run a function in the background and send what it returns.
        task: if (has_messages) TaskOf(Msg) else noreturn,
        /// Several commands, in order. Make one with `all`.
        batch: Batch,

        const Self = @This();

        pub const After = struct { ms: u32, message: Msg };

        /// Commands are copied in, so they may live on the stack.
        pub const Batch = struct {
            items: [max]Single = undefined,
            len: usize = 0,

            pub const max = 8;
        };

        /// A command that is not a batch.
        const Single = union(enum) {
            quit,
            pause,
            copy: []const u8,
            print: []const u8,
            message: Msg,
            after: if (has_messages) After else noreturn,
            task: if (has_messages) TaskOf(Msg) else noreturn,
        };

        /// Sends `message` after `ms` milliseconds.
        pub fn later(ms: u32, message: Msg) Self {
            return .{ .after = .{ .ms = ms, .message = message } };
        }

        /// Runs `function(context, io)` in the background and sends its
        /// result. `context` is a pointer that outlives the task.
        ///
        /// Quitting cancels the task and waits for it, so do the waiting
        /// through `io`.
        pub fn start(context: anytype, comptime function: fn (@TypeOf(context), Io) Msg) Self {
            const Erased = struct {
                fn run(pointer: *anyopaque, io: Io) Msg {
                    return function(@ptrCast(@alignCast(pointer)), io);
                }
            };
            return .{ .task = .{ .context = @ptrCast(context), .run = Erased.run } };
        }

        /// Runs several commands. At most `Batch.max`, counting those in
        /// nested batches.
        pub fn all(commands: []const Self) Self {
            var batch: Batch = .{};
            for (commands) |command| {
                if (command == .batch) {
                    for (command.batch.items[0..command.batch.len]) |single| push(&batch, single);
                } else if (command.asSingle()) |single| push(&batch, single);
            }
            return .{ .batch = batch };
        }

        fn push(batch: *Batch, single: Single) void {
            std.debug.assert(batch.len < Batch.max);
            batch.items[batch.len] = single;
            batch.len += 1;
        }

        fn asSingle(self: Self) ?Single {
            if (has_messages) switch (self) {
                .message => |v| return .{ .message = v },
                .after => |v| return .{ .after = v },
                .task => |v| return .{ .task = v },
                else => {},
            };
            return switch (self) {
                .quit => .quit,
                .pause => .pause,
                .copy => |v| .{ .copy = v },
                .print => |v| .{ .print = v },
                else => null,
            };
        }
    };
}

pub fn TaskOf(comptime Msg: type) type {
    return struct {
        context: *anyopaque,
        run: *const fn (*anyopaque, Io) Msg,
    };
}

/// The message type of a model, `noreturn` when it declares none.
pub fn MsgOf(comptime Model: type) type {
    return if (@hasDecl(Model, "Msg")) Model.Msg else noreturn;
}

/// Passed to `view`: the buffer to draw into and the screen area.
pub const Frame = struct {
    buffer: *Buffer,
    area: geometry.Rect,
    /// Where to park the terminal cursor, or null to keep it hidden.
    /// Widgets like `TextInput` supply this via `cursorPosition`.
    cursor: ?geometry.Position = null,
    /// The shape of the mouse pointer. To change it on hover, set
    /// `RunOptions.mouse_motion`.
    pointer: terminal_mod.PointerShape = .default,
    /// Filled by `addImage`.
    images: image_mod.Images = .{},

    /// Shows an image over `area`, on top of the text. Only do this when
    /// `PixelImage.supported` says so. Not with `RunOptions.inline_rows`.
    pub fn addImage(self: *Frame, image: image_mod.PixelImage, area: geometry.Rect) void {
        self.images.add(image, area);
    }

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
    /// Draw in this many rows of the normal screen, below what is there, and
    /// leave the last frame behind. For prompts and progress in a command
    /// line tool. There are no mouse events then.
    inline_rows: ?u16 = null,
    /// Also report movement with no button held, for hovering. That is a
    /// lot of events. Implies `mouse`.
    mouse_motion: bool = false,
    /// Send pasted text as one `.paste` event instead of as keys.
    paste: bool = false,
    /// Send `.focus` when the terminal window gains or loses it.
    focus_events: bool = false,
    /// Ask for the kitty keyboard protocol, which tells apart keys that
    /// otherwise look the same, such as Tab and Ctrl+I. Terminals without it
    /// go on as before.
    kitty_keys: bool = false,
    /// Colors to send. Get it from `ColorLevel.detect`.
    colors: ColorLevel = .truecolor,
    /// Draw lines, blocks and signs with ASCII. Get it from `Symbols.detect`.
    symbols: Symbols = .unicode,
    /// Hold spinners and other animations still.
    reduced_motion: bool = false,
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

/// Carries events to a model and carries out the commands it returns.
/// Shared by `run` and the test harness, which differ only in the `host`:
/// what starts tasks, pauses and copies.
pub fn Loop(comptime Model: type) type {
    assertIsModel(Model);
    const Msg = MsgOf(Model);
    const has_messages = Msg != noreturn;

    return struct {
        const Self = @This();
        pub const Command = CmdOf(Msg);
        pub const ModelEvent = event_mod.EventOf(Msg);

        allocator: std.mem.Allocator,
        model: *Model,
        /// Milliseconds on whatever clock the owner keeps.
        now: i64 = 0,
        quit: bool = false,
        timers: std.ArrayList(Timer) = .empty,
        /// Messages from `.message` commands, oldest first.
        queue: std.ArrayList(Stored) = .empty,

        // A list cannot hold `noreturn`.
        const Stored = if (has_messages) Msg else void;
        const Timer = struct { due: i64, message: Stored };

        pub fn deinit(self: *Self) void {
            self.timers.deinit(self.allocator);
            self.queue.deinit(self.allocator);
        }

        /// Calls `update`, then carries out what it returned, and whatever
        /// that leads to. Returns the first command.
        pub fn dispatch(self: *Self, host: anytype, event: ModelEvent) !Command {
            const cmd = self.model.update(event);
            try self.perform(host, cmd);
            if (has_messages) while (!self.quit and self.queue.items.len > 0) {
                const message = self.queue.orderedRemove(0);
                try self.perform(host, self.model.update(.{ .message = message }));
            };
            return cmd;
        }

        fn perform(self: *Self, host: anytype, cmd: Command) !void {
            if (cmd == .batch) {
                for (cmd.batch.items[0..cmd.batch.len]) |single| try self.performSingle(host, single);
            } else if (cmd.asSingle()) |single| try self.performSingle(host, single);
        }

        fn performSingle(self: *Self, host: anytype, single: Command.Single) !void {
            if (has_messages) switch (single) {
                .message => |m| return self.queue.append(self.allocator, m),
                .after => |a| return self.timers.append(self.allocator, .{ .due = self.now + a.ms, .message = a.message }),
                .task => |t| return host.startTask(t),
                else => {},
            };
            switch (single) {
                .quit => self.quit = true,
                .pause => try host.pause(),
                .copy => |text| try host.copy(text),
                .print => |text| try host.print(text),
                else => unreachable,
            }
        }

        /// When the next timer is due, or null.
        pub fn nextDue(self: *const Self) ?i64 {
            var due: ?i64 = null;
            for (self.timers.items) |timer| due = @min(due orelse timer.due, timer.due);
            return due;
        }

        /// Sends the messages whose time has come by `now`, in order.
        pub fn fireTimers(self: *Self, host: anytype) !void {
            if (!has_messages) return;
            // A timer set while this runs waits for the next call, so one
            // that keeps setting itself cannot hold up the loop.
            const until = self.now;
            var left = self.timers.items.len;
            while (left > 0 and !self.quit) : (left -= 1) {
                var first: usize = 0;
                for (self.timers.items, 0..) |timer, i| {
                    if (timer.due < self.timers.items[first].due) first = i;
                }
                if (self.timers.items[first].due > until) return;
                const timer = self.timers.orderedRemove(first);
                _ = try self.dispatch(host, .{ .message = timer.message });
            }
        }
    };
}

/// Runs the application until an `update` returns `.quit`.
pub fn run(comptime Model: type, model: *Model, options: RunOptions) !void {
    var terminal = try Terminal.init(options.allocator, options.io);
    defer terminal.deinit();
    terminal.renderer.colors = options.colors;
    terminal.renderer.symbols = options.symbols;
    terminal.current.reduced_motion = options.reduced_motion;
    terminal.previous.reduced_motion = options.reduced_motion;
    terminal.modes = .{
        // Positions count from the top of the screen, and where the rows are
        // on it is not known.
        .mouse = options.mouse and options.inline_rows == null,
        .mouse_motion = options.mouse_motion and options.inline_rows == null,
        .paste = options.paste,
        .focus = options.focus_events,
        .kitty_keys = options.kitty_keys,
    };

    terminal.inline_rows = if (options.inline_rows) |rows| @max(rows, 1) else null;

    try terminal.enter();
    // Restore the terminal even when `view`/`update` fail, so the error
    // trace prints on a sane screen.
    errdefer terminal.exit() catch {};

    var host: Host(MsgOf(Model)) = .{ .terminal = &terminal, .io = options.io, .allocator = options.allocator };
    defer host.deinit();
    var loop: Loop(Model) = .{ .allocator = options.allocator, .model = model, .now = milliseconds(options.io) };
    defer loop.deinit();
    var decoder: event_mod.Decoder = .init(options.allocator);
    defer decoder.deinit();
    var clicks: event_mod.ClickCounter = .{};

    var next_tick = loop.now + options.tick_ms;
    while (!loop.quit) {
        // 1. View: compose the frame and flush the diff.
        try drawFrame(Model, model, &terminal);

        // 2. Wait for input, a timer, a finished task, a resize or a tick.
        var due = loop.nextDue();
        if (options.tick_ms >= 0) due = @min(due orelse next_tick, next_tick);
        if (decoder.undecided()) due = @min(due orelse std.math.maxInt(i64), loop.now + event_mod.Decoder.patience_ms);
        const wait: i32 = if (due) |at| @intCast(std.math.clamp(at - loop.now, 0, std.math.maxInt(i32))) else -1;
        const n = try terminal.pollInput(decoder.space(), wait);
        decoder.added(n);
        loop.now = milliseconds(options.io);

        // 3. Pass on everything that happened.
        if (try terminal.checkResize()) |new_size| {
            _ = try loop.dispatch(&host, .{ .resize = new_size });
        }
        while (!loop.quit) {
            var event = try decoder.next() orelse break;
            if (event == .mouse) clicks.count(&event.mouse, loop.now);
            _ = try loop.dispatch(&host, .from(event));
        }
        if (n > 0) {
            next_tick = loop.now + options.tick_ms;
        } else if (decoder.flush()) |event| {
            if (!loop.quit) _ = try loop.dispatch(&host, .from(event));
        }
        try host.deliver(Model, &loop);
        if (!loop.quit) try loop.fireTimers(&host);

        if (!loop.quit and options.tick_ms >= 0 and loop.now >= next_tick) {
            next_tick = loop.now + options.tick_ms;
            _ = try loop.dispatch(&host, .tick);
        }
    }
    // What stays behind has to show how it ended.
    if (options.inline_rows != null) try drawFrame(Model, model, &terminal);
}

fn drawFrame(comptime Model: type, model: *Model, terminal: *Terminal) !void {
    const sz = terminal.size();
    var frame: Frame = .{
        .buffer = terminal.frame(),
        .area = .{ .width = sz.width, .height = sz.height },
    };
    model.view(&frame);
    try terminal.setPointer(frame.pointer);
    try terminal.setImages(&frame.images);
    try terminal.draw(frame.cursor);
}

fn milliseconds(io: Io) i64 {
    return Io.Clock.awake.now(io).toMilliseconds();
}

/// Carries out commands on a real terminal.
fn Host(comptime Msg: type) type {
    const has_messages = Msg != noreturn;
    return struct {
        const Self = @This();

        terminal: *Terminal,
        io: Io,
        allocator: std.mem.Allocator,
        group: Io.Group = .init,
        /// Guards `finished`.
        mutex: Io.Mutex = .init,
        /// Results of tasks. Always has room for those still running, so
        /// that they never allocate.
        finished: std.ArrayList(if (has_messages) Msg else void) = .empty,
        running: usize = 0,

        fn deinit(self: *Self) void {
            self.group.cancel(self.io);
            self.finished.deinit(self.allocator);
        }

        pub fn startTask(self: *Self, task: TaskOf(Msg)) !void {
            {
                self.mutex.lockUncancelable(self.io);
                defer self.mutex.unlock(self.io);
                try self.finished.ensureUnusedCapacity(self.allocator, self.running + 1);
                self.running += 1;
            }
            // Without threads to spare it runs right here instead.
            self.group.concurrent(self.io, runTask, .{ self, task }) catch runTask(self, task);
        }

        fn runTask(self: *Self, task: TaskOf(Msg)) void {
            const message = task.run(task.context, self.io);
            self.mutex.lockUncancelable(self.io);
            self.finished.appendAssumeCapacity(message);
            self.running -= 1;
            self.mutex.unlock(self.io);
            self.terminal.wake();
        }

        /// Passes on the results that have come in.
        fn deliver(self: *Self, comptime Model: type, loop: *Loop(Model)) !void {
            if (!has_messages) return;
            while (!loop.quit) {
                self.mutex.lockUncancelable(self.io);
                const message = if (self.finished.items.len > 0) self.finished.orderedRemove(0) else null;
                self.mutex.unlock(self.io);
                _ = try loop.dispatch(self, .{ .message = message orelse return });
            }
        }

        pub fn pause(self: *Self) !void {
            try self.terminal.pause();
        }

        pub fn copy(self: *Self, text: []const u8) !void {
            try self.terminal.copy(text);
        }

        pub fn print(self: *Self, text: []const u8) !void {
            try self.terminal.print(text);
        }
    };
}
