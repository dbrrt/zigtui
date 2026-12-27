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
    comptime app.assertIsModel(Model);

    return struct {
        const Self = @This();

        allocator: std.mem.Allocator,
        model: *Model,
        buffer: Buffer,
        /// Cursor requested by the last `render`.
        cursor: ?Position = null,
        /// Result of the most recent `update`.
        last_cmd: Cmd = .none,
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
                .buffer = try Buffer.init(allocator, Rect.init(0, 0, width, height)),
            };
        }

        pub fn deinit(self: *Self) void {
            self.buffer.deinit();
            self.* = undefined;
        }

        /// Dispatches one event, recording whether it asked to quit.
        pub fn dispatch(self: *Self, ev: Event) Cmd {
            const cmd = self.model.update(ev);
            self.last_cmd = cmd;
            if (cmd == .quit) self.quit = true;
            return cmd;
        }

        /// Parses `input` as raw terminal bytes and dispatches every key
        /// it contains — so `"jjq"` is three keypresses and `"\x1b[A"`
        /// is one arrow key. Stops early if the model quits.
        pub fn send(self: *Self, input: []const u8) !void {
            var i: usize = 0;
            while (i < input.len) {
                const result = event_mod.parseKey(input[i..]);
                if (result.consumed == 0) return error.IncompleteInput;
                i += result.consumed;
                if (result.event) |ev| {
                    if (self.dispatch(ev) == .quit) return;
                }
            }
        }

        /// Dispatches a single key by code, e.g. `h.press(.up)`.
        pub fn press(self: *Self, code: Key.Code) Cmd {
            return self.dispatch(.{ .key = .{ .code = code } });
        }

        /// Dispatches a key with modifiers, e.g. ctrl-c.
        pub fn pressWith(self: *Self, code: Key.Code, mods: Key.Mods) Cmd {
            return self.dispatch(.{ .key = .{ .code = code, .mods = mods } });
        }

        /// Dispatches a mouse event. `send` also accepts raw SGR reports.
        pub fn sendMouse(self: *Self, event: MouseEvent) Cmd {
            return self.dispatch(.{ .mouse = event });
        }

        /// Presses and releases the left button on a cell.
        pub fn click(self: *Self, col: u16, row: u16) Cmd {
            if (self.sendMouse(.{ .col = col, .row = row, .button = .left, .action = .press }) == .quit)
                return .quit;
            return self.sendMouse(.{ .col = col, .row = row, .button = .left, .action = .release });
        }

        pub fn tick(self: *Self) Cmd {
            return self.dispatch(.tick);
        }

        /// Resizes the screen and notifies the model, as the runtime does.
        pub fn resize(self: *Self, width: u16, height: u16) !Cmd {
            try self.buffer.resize(Rect.init(0, 0, width, height));
            return self.dispatch(.{ .resize = .{ .width = width, .height = height } });
        }

        /// Calls the model's `view`, replacing the buffer contents.
        pub fn render(self: *Self) void {
            self.buffer.reset();
            var frame: Frame = .{ .buffer = &self.buffer, .area = self.buffer.area };
            self.model.view(&frame);
            self.cursor = frame.cursor;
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
