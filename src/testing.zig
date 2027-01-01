//! Test harness for widgets and whole applications.
//!
//! Everything here runs against an in-memory `Buffer` — no terminal, no
//! PTY, no raw mode — so app behaviour can be asserted in ordinary unit
//! tests:
//!
//! ```zig
//! var h = try zui.testing.Harness(Model).init(allocator, &model, 40, 10);
//! defer h.deinit();
//! try h.send("jjq");            // feed keystrokes
//! try h.expectVisible("Pasta"); // assert on what was drawn
//! ```

const std = @import("std");

const app = @import("app.zig");
const buffer_mod = @import("buffer.zig");
const event_mod = @import("event.zig");
const geometry = @import("geometry.zig");

const Buffer = buffer_mod.Buffer;
const Cmd = app.Cmd;
const Event = event_mod.Event;
const Frame = app.Frame;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const PointerShape = @import("terminal.zig").PointerShape;
const Position = geometry.Position;
const Rect = geometry.Rect;

/// Renders a buffer as text, one line per row with trailing blanks
/// trimmed. Caller owns the returned slice.
pub fn dump(allocator: std.mem.Allocator, buf: *const Buffer) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);

    var y: u16 = 0;
    while (y < buf.area.height) : (y += 1) {
        const start = out.items.len;
        var x: u16 = 0;
        while (x < buf.area.width) : (x += 1) {
            const cell = buf.getCell(buf.area.x + x, buf.area.y + y);
            // The placeholder under a wide glyph prints nothing; the
            // glyph itself already accounted for both columns.
            if (cell.width == 0) continue;
            try out.appendSlice(allocator, cell.bytes());
        }
        // Trim trailing blanks so expected art doesn't need padding.
        while (out.items.len > start and out.items[out.items.len - 1] == ' ')
            _ = out.pop();
        if (y + 1 < buf.area.height) try out.append(allocator, '\n');
    }
    return out.toOwnedSlice(allocator);
}

/// The text of one row, with trailing blanks trimmed. Caller owns it.
pub fn rowText(allocator: std.mem.Allocator, buf: *const Buffer, y: u16) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);

    var x: u16 = 0;
    while (x < buf.area.width) : (x += 1) {
        const cell = buf.getCell(buf.area.x + x, buf.area.y + y);
        if (cell.width == 0) continue;
        try out.appendSlice(allocator, cell.bytes());
    }
    while (out.items.len > 0 and out.items[out.items.len - 1] == ' ') _ = out.pop();
    return out.toOwnedSlice(allocator);
}

/// Renders a single widget into a fresh buffer of the given size.
/// Caller must `deinit` the returned buffer.
pub fn renderWidget(
    allocator: std.mem.Allocator,
    width: u16,
    height: u16,
    widget: anytype,
) !Buffer {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, width, height));
    errdefer buf.deinit();
    widget.render(buf.area, &buf);
    return buf;
}

/// Renders a widget and compares the result to expected text art.
/// Trailing blanks are trimmed on both sides, so the expected string
/// only needs the visible characters.
pub fn expectRender(
    allocator: std.mem.Allocator,
    width: u16,
    height: u16,
    widget: anytype,
    expected: []const u8,
) !void {
    var buf = try renderWidget(allocator, width, height, widget);
    defer buf.deinit();

    const actual = try dump(allocator, &buf);
    defer allocator.free(actual);

    try std.testing.expectEqualStrings(trimTrailingBlanks(expected), trimTrailingBlanks(actual));
}

/// Trailing blank rows carry no information, so both the expected art
/// and the rendered output are trimmed before comparing. That lets a
/// test describe just the rows it cares about.
fn trimTrailingBlanks(s: []const u8) []const u8 {
    return std.mem.trimEnd(u8, s, " \n");
}

/// Drives a model through events and rendering with no terminal.
///
/// `Model` must satisfy the same contract as `zui.run`.
pub fn Harness(comptime Model: type) type {
    const Msg = app.MsgOf(Model);
    const has_messages = Msg != noreturn;

    return struct {
        const Self = @This();
        const Loop = app.Loop(Model);
        const Command = Loop.Command;

        allocator: std.mem.Allocator,
        model: *Model,
        loop: Loop,
        buffer: Buffer,
        /// Cursor requested by the last `render`.
        cursor: ?Position = null,
        /// Pointer shape requested by the last `render`.
        pointer: PointerShape = .default,
        /// Result of the most recent `update`.
        last_cmd: Command = .none,
        /// Tasks the model started. They wait here for `runTasks`.
        tasks: std.ArrayList(if (has_messages) app.TaskOf(Msg) else void) = .empty,
        /// What the model last put on the clipboard.
        copied: std.ArrayList(u8) = .empty,
        /// What the model printed above the frame, with a line break after each.
        printed: std.ArrayList(u8) = .empty,
        /// How often the model asked to be paused.
        pauses: usize = 0,
        /// Set once any update returns `.quit`.
        quit: bool = false,

        pub fn init(
            allocator: std.mem.Allocator,
            model: *Model,
            width: u16,
            height: u16,
        ) !Self {
            return .{
                .allocator = allocator,
                .model = model,
                .loop = .{ .allocator = allocator, .model = model },
                .buffer = try Buffer.init(allocator, Rect.init(0, 0, width, height)),
            };
        }

        pub fn deinit(self: *Self) void {
            self.buffer.deinit();
            self.loop.deinit();
            self.tasks.deinit(self.allocator);
            self.copied.deinit(self.allocator);
            self.printed.deinit(self.allocator);
            self.* = undefined;
        }

        /// Dispatches one event and carries out the command it leads to,
        /// recording whether it asked to quit.
        pub fn dispatch(self: *Self, ev: Loop.ModelEvent) Command {
            const cmd = self.loop.dispatch(self, ev) catch @panic("out of memory");
            self.last_cmd = cmd;
            self.quit = self.loop.quit;
            return cmd;
        }

        /// Lets time pass, sending the messages that come due on the way.
        pub fn advance(self: *Self, ms: u32) void {
            const end = self.loop.now + ms;
            while (!self.quit) {
                const due = self.loop.nextDue() orelse break;
                if (due > end) break;
                self.loop.now = @max(self.loop.now, due);
                self.loop.fireTimers(self) catch @panic("out of memory");
                self.quit = self.loop.quit;
            }
            self.loop.now = end;
        }

        /// Runs the waiting tasks to the end and sends their results.
        pub fn runTasks(self: *Self) void {
            while (self.tasks.items.len > 0 and !self.quit) {
                const task = self.tasks.orderedRemove(0);
                _ = self.deliver(task.run(task.context, std.testing.io));
            }
        }

        /// Sends a message, in place of the task or timer that would.
        pub fn deliver(self: *Self, message: Msg) Command {
            return self.dispatch(.{ .message = message });
        }

        // What `Loop` asks of its host.

        pub fn startTask(self: *Self, task: app.TaskOf(Msg)) !void {
            try self.tasks.append(self.allocator, task);
        }

        pub fn pause(self: *Self) !void {
            self.pauses += 1;
        }

        pub fn copy(self: *Self, text: []const u8) !void {
            self.copied.clearRetainingCapacity();
            try self.copied.appendSlice(self.allocator, text);
        }

        pub fn print(self: *Self, text: []const u8) !void {
            try self.printed.appendSlice(self.allocator, text);
            try self.printed.append(self.allocator, '\n');
        }

        /// Parses `input` as raw terminal bytes and dispatches every key
        /// it contains — so `"jjq"` is three keypresses and `"\x1b[A"`
        /// is one arrow key. Stops early if the model quits.
        pub fn send(self: *Self, input: []const u8) !void {
            var decoder: event_mod.Decoder = .init(self.allocator);
            defer decoder.deinit();
            var rest = input;
            while (rest.len > 0) {
                const space = decoder.space();
                const n = @min(space.len, rest.len);
                @memcpy(space[0..n], rest[0..n]);
                decoder.added(n);
                rest = rest[n..];
                while (try decoder.next()) |ev| {
                    // Mouse events go by where things were last drawn.
                    if (ev == .mouse) self.render();
                    _ = self.dispatch(.from(ev));
                    if (self.quit) return;
                }
            }
            if (decoder.pending() == 1) {
                if (decoder.flush()) |ev| _ = self.dispatch(.from(ev));
            }
            if (decoder.pending() > 0 or decoder.pasting) return error.IncompleteInput;
        }

        /// Dispatches a single key by code, e.g. `h.press(.up)`.
        pub fn press(self: *Self, code: Key.Code) Command {
            return self.dispatch(.{ .key = .{ .code = code } });
        }

        /// Dispatches a key with modifiers, e.g. ctrl-c.
        pub fn pressWith(self: *Self, code: Key.Code, mods: Key.Mods) Command {
            return self.dispatch(.{ .key = .{ .code = code, .mods = mods } });
        }

        /// Draws, so the model knows where things are, and dispatches a mouse
        /// event. `send` also accepts raw SGR reports.
        pub fn sendMouse(self: *Self, event: MouseEvent) Command {
            self.render();
            return self.dispatch(.{ .mouse = event });
        }

        /// Pastes text, as `RunOptions.paste` delivers it.
        pub fn paste(self: *Self, text: []const u8) Command {
            return self.dispatch(.{ .paste = text });
        }

        /// Presses and releases the left button on a cell.
        pub fn click(self: *Self, col: u16, row: u16) Command {
            if (self.sendMouse(.{ .col = col, .row = row, .button = .left, .action = .press }) == .quit)
                return .quit;
            return self.sendMouse(.{ .col = col, .row = row, .button = .left, .action = .release });
        }

        /// Clicks twice on a cell, quickly enough for a double click.
        pub fn doubleClick(self: *Self, col: u16, row: u16) Command {
            if (self.click(col, row) == .quit) return .quit;
            if (self.sendMouse(.{ .col = col, .row = row, .button = .left, .action = .press, .clicks = 2 }) == .quit)
                return .quit;
            return self.sendMouse(.{ .col = col, .row = row, .button = .left, .action = .release });
        }

        pub fn tick(self: *Self) Command {
            return self.dispatch(.tick);
        }

        /// Resizes the screen and notifies the model, as the runtime does.
        pub fn resize(self: *Self, width: u16, height: u16) !Command {
            try self.buffer.resize(Rect.init(0, 0, width, height));
            return self.dispatch(.{ .resize = .{ .width = width, .height = height } });
        }

        /// Calls the model's `view`, replacing the buffer contents.
        pub fn render(self: *Self) void {
            self.buffer.reset();
            var frame: Frame = .{ .buffer = &self.buffer, .area = self.buffer.area };
            self.model.view(&frame);
            self.cursor = frame.cursor;
            self.pointer = frame.pointer;
        }

        /// Renders and returns the screen as text. Caller owns it.
        pub fn snapshot(self: *Self) ![]u8 {
            self.render();
            return dump(self.allocator, &self.buffer);
        }

        /// Renders and asserts the whole screen matches the given art.
        pub fn expectScreen(self: *Self, expected: []const u8) !void {
            const actual = try self.snapshot();
            defer self.allocator.free(actual);
            try std.testing.expectEqualStrings(
                trimTrailingBlanks(expected),
                trimTrailingBlanks(actual),
            );
        }

        /// Renders and asserts the text appears somewhere on screen.
        pub fn expectVisible(self: *Self, needle: []const u8) !void {
            const screen = try self.snapshot();
            defer self.allocator.free(screen);
            if (std.mem.indexOf(u8, screen, needle) == null) {
                std.debug.print(
                    "\nexpected to find \"{s}\" on screen, got:\n{s}\n",
                    .{ needle, screen },
                );
                return error.TextNotVisible;
            }
        }

        /// Renders and asserts the text appears nowhere on screen.
        pub fn expectNotVisible(self: *Self, needle: []const u8) !void {
            const screen = try self.snapshot();
            defer self.allocator.free(screen);
            if (std.mem.indexOf(u8, screen, needle) != null) {
                std.debug.print(
                    "\nexpected not to find \"{s}\" on screen, got:\n{s}\n",
                    .{ needle, screen },
                );
                return error.UnexpectedText;
            }
        }

        /// Renders and asserts on one row's text.
        pub fn expectRow(self: *Self, y: u16, expected: []const u8) !void {
            self.render();
            const actual = try rowText(self.allocator, &self.buffer, y);
            defer self.allocator.free(actual);
            try std.testing.expectEqualStrings(std.mem.trimEnd(u8, expected, " "), actual);
        }

        /// Renders and asserts where the terminal cursor was placed.
        pub fn expectCursor(self: *Self, expected: ?Position) !void {
            self.render();
            try std.testing.expectEqual(expected, self.cursor);
        }

        pub fn expectQuit(self: *const Self) !void {
            try std.testing.expect(self.quit);
        }

        pub fn expectStillRunning(self: *const Self) !void {
            try std.testing.expect(!self.quit);
        }

        /// Prints the screen to stderr. For debugging a failing test.
        pub fn debugPrint(self: *Self) void {
            const screen = self.snapshot() catch return;
            defer self.allocator.free(screen);
            std.debug.print("\n--- screen {d}x{d} ---\n{s}\n---\n", .{
                self.buffer.area.width,
                self.buffer.area.height,
                screen,
            });
        }
    };
}

const testing = std.testing;

/// A minimal model used to exercise the harness itself.
const CounterModel = struct {
    count: i32 = 0,
    ticks: u32 = 0,
    width: u16 = 0,
    show_cursor: bool = false,
    last_mouse: ?MouseEvent = null,

    pub fn update(self: *CounterModel, ev: Event) Cmd {
        switch (ev) {
            .key => |key| {
                if (key.matches('q', .{})) return .quit;
                if (key.is(.up)) self.count += 1;
                if (key.is(.down)) self.count -= 1;
                if (key.matches('c', .{})) self.show_cursor = !self.show_cursor;
            },
            .mouse => |mouse| self.last_mouse = mouse,
            .tick => self.ticks += 1,
            .resize => |sz| self.width = sz.width,
            .paste, .focus => {},
        }
        return .none;
    }

    pub fn view(self: *CounterModel, frame: *Frame) void {
        var buf: [32]u8 = undefined;
        const line = std.fmt.bufPrint(&buf, "count={d}", .{self.count}) catch return;
        _ = frame.buffer.setString(0, 0, line, frame.area.width, .{});
        if (self.show_cursor) frame.setCursor(.{ .x = 3, .y = 0 });
    }
};

test "harness feeds raw bytes as keystrokes" {
    var model: CounterModel = .{};
    var h = try Harness(CounterModel).init(testing.allocator, &model, 20, 2);
    defer h.deinit();

    // Three up-arrow escape sequences and one down.
    try h.send("\x1b[A\x1b[A\x1b[A\x1b[B");
    try testing.expectEqual(@as(i32, 2), model.count);
    try h.expectRow(0, "count=2");
}

test "harness stops dispatching once the model quits" {
    var model: CounterModel = .{};
    var h = try Harness(CounterModel).init(testing.allocator, &model, 20, 2);
    defer h.deinit();

    try h.expectStillRunning();
    // The 'q' quits, so the trailing up-arrow must not be applied.
    try h.send("q\x1b[A");
    try h.expectQuit();
    try testing.expectEqual(@as(i32, 0), model.count);
}

test "harness reports the whole screen as text art" {
    var model: CounterModel = .{ .count = 7 };
    var h = try Harness(CounterModel).init(testing.allocator, &model, 12, 3);
    defer h.deinit();

    // Trailing blank rows are ignored, so only row 0 needs describing.
    try h.expectScreen("count=7");
    try h.expectVisible("count=7");
    try h.expectNotVisible("count=8");
}

test "harness surfaces tick and resize events" {
    var model: CounterModel = .{};
    var h = try Harness(CounterModel).init(testing.allocator, &model, 10, 2);
    defer h.deinit();

    _ = h.tick();
    _ = h.tick();
    try testing.expectEqual(@as(u32, 2), model.ticks);

    _ = try h.resize(40, 5);
    try testing.expectEqual(@as(u16, 40), model.width);
    try testing.expectEqual(@as(u16, 40), h.buffer.area.width);
}

test "harness captures the requested cursor position" {
    var model: CounterModel = .{};
    var h = try Harness(CounterModel).init(testing.allocator, &model, 10, 2);
    defer h.deinit();

    try h.expectCursor(null);
    _ = h.press(.{ .char = 'c' });
    try h.expectCursor(.{ .x = 3, .y = 0 });
}

test "expectRender compares widget output to text art" {
    const Block = @import("widget/block.zig").Block;
    try expectRender(testing.allocator, 6, 3, Block{ .borders = .plain },
        \\┌────┐
        \\│    │
        \\└────┘
    );
}

test "harness delivers mouse events, typed or raw" {
    var model: CounterModel = .{};
    var h = try Harness(CounterModel).init(testing.allocator, &model, 20, 3);
    defer h.deinit();

    _ = h.click(4, 1);
    try testing.expect(model.last_mouse.?.isLeft(.release));
    try h.send("\x1b[<64;5;2M");
    try testing.expectEqual(
        MouseEvent{ .col = 4, .row = 1, .button = .none, .action = .scroll_up },
        model.last_mouse.?,
    );
}

const Loader = struct {
    pub const Msg = union(enum) { loaded: u32, expired: u8 };

    value: u32 = 0,
    log: [8]u8 = undefined,
    len: usize = 0,

    pub fn update(self: *Loader, ev: event_mod.EventOf(Msg)) app.CmdOf(Msg) {
        switch (ev) {
            .key => |key| switch (key.code.char) {
                'l' => return .start(self, load),
                't' => return .all(&.{ .later(50, .{ .expired = 'b' }), .later(20, .{ .expired = 'a' }), .later(50, .{ .expired = 'c' }) }),
                'm' => return .{ .message = .{ .expired = 'm' } },
                'c' => return .{ .copy = "copied text" },
                'P' => return .{ .print = "a line" },
                'z' => return .pause,
                'q' => return .all(&.{ .none, .all(&.{.quit}) }),
                else => {},
            },
            .message => |msg| switch (msg) {
                .loaded => |v| self.value = v,
                .expired => |c| {
                    self.log[self.len] = c;
                    self.len += 1;
                },
            },
            .paste => |text| self.value = @intCast(text.len),
            else => {},
        }
        return .none;
    }

    fn load(self: *Loader, _: std.Io) Msg {
        return .{ .loaded = self.value + 42 };
    }

    pub fn view(_: *Loader, _: *Frame) void {}
};

test "tasks, timers and messages reach the model" {
    var model: Loader = .{};
    var h = try Harness(Loader).init(testing.allocator, &model, 4, 1);
    defer h.deinit();

    try h.send("l");
    try testing.expectEqual(0, model.value);
    h.runTasks();
    try testing.expectEqual(42, model.value);

    try h.send("t");
    h.advance(19);
    try testing.expectEqual(0, model.len);
    h.advance(1);
    try testing.expectEqualStrings("a", model.log[0..model.len]);
    h.advance(100);
    try testing.expectEqualStrings("abc", model.log[0..model.len]);

    try h.send("m");
    try testing.expectEqualStrings("abcm", model.log[0..model.len]);

    try h.send("cz\x1b[200~four\x1b[201~");
    try testing.expectEqualStrings("copied text", h.copied.items);
    try h.send("PP");
    try testing.expectEqualStrings("a line\na line\n", h.printed.items);
    try testing.expectEqual(1, h.pauses);
    try testing.expectEqual(4, model.value);

    try h.send("q");
    try h.expectQuit();
}
