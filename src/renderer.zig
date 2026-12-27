//! Writes the difference between two frames as escape sequences.

const std = @import("std");
const buffer_mod = @import("buffer.zig");
const geometry = @import("geometry.zig");
const style_mod = @import("style.zig");
const symbols_mod = @import("symbols.zig");

const Buffer = buffer_mod.Buffer;
const ColorLevel = style_mod.ColorLevel;
const Position = geometry.Position;
const Style = style_mod.Style;
const Writer = std.Io.Writer;

pub const Renderer = struct {
    colors: ColorLevel = .truecolor,
    symbols: symbols_mod.Symbols = .unicode,
    /// Where the last frame left the visible cursor, or null when hidden.
    cursor: ?Position = null,
    /// Draw below what is on the normal screen, where the row numbers of the
    /// terminal are not known. All moves then count from the current row.
    relative: bool = false,
    /// The row of the terminal's cursor in the drawn area, when `relative`.
    row: u16 = 0,

    fn moveTo(self: *Renderer, w: *Writer, x: u16, y: u16) !void {
        if (!self.relative) return w.print("\x1b[{d};{d}H", .{ y + 1, x + 1 });
        try w.writeByte('\r');
        if (y > self.row) try w.print("\x1b[{d}B", .{y - self.row});
        if (y < self.row) try w.print("\x1b[{d}A", .{self.row - y});
        if (x > 0) try w.print("\x1b[{d}C", .{x});
        self.row = y;
    }

    /// Makes room for `rows` below the cursor, which has to be at the start
    /// of a row. What is above moves up when needed.
    pub fn reserve(self: *Renderer, w: *Writer, rows: u16) !void {
        std.debug.assert(self.relative);
        for (1..@max(rows, 1)) |_| try w.writeAll("\r\n");
        self.row = rows -| 1;
        try self.moveTo(w, 0, 0);
    }

    /// Clears the drawn area and leaves the cursor at its start.
    pub fn erase(self: *Renderer, w: *Writer) !void {
        std.debug.assert(self.relative);
        try w.writeAll("\x1b[0m");
        try self.moveTo(w, 0, 0);
        try w.writeAll("\x1b[J");
    }

    /// Puts `content` above the drawn area, where it stays. The area is
    /// blank after this.
    pub fn printAbove(self: *Renderer, w: *Writer, content: []const u8, rows: u16) !void {
        try self.erase(w);
        var lines = std.mem.splitScalar(u8, std.mem.trimEnd(u8, content, "\r\n"), '\n');
        while (lines.next()) |line| {
            try w.writeAll(std.mem.trimEnd(u8, line, "\r"));
            try w.writeAll("\x1b[0m\r\n");
        }
        try self.reserve(w, rows);
    }

    /// Leaves the cursor on the row after the last one of `shown` that is
    /// not blank.
    pub fn finish(self: *Renderer, w: *Writer, shown: *const Buffer) !void {
        std.debug.assert(self.relative);
        const width = shown.area.width;
        var used: u16 = shown.area.height;
        rows: while (used > 0) : (used -= 1) {
            for (shown.cells[(used - 1) * @as(usize, width) ..][0..width]) |*cell| if (!cell.eql(.empty)) break :rows;
        }
        try w.writeAll("\x1b[0m");
        try self.moveTo(w, 0, used -| 1);
        if (used > 0) try w.writeAll("\r\n");
        try w.writeAll("\x1b[J");
        self.row = 0;
    }

    /// Writes what changed from `previous` to `current`, then places the
    /// cursor. A frame without changes writes nothing.
    pub fn write(self: *Renderer, w: *Writer, current: *const Buffer, previous: *const Buffer, cursor: ?Position) !void {
        var emitter: Emitter = .{ .renderer = self, .w = w, .colors = self.colors, .buffer = current };
        try current.diff(previous, &emitter, Emitter.emit);
        try emitter.setLink(0);
        if (emitter.started) try w.writeAll("\x1b[0m");

        // Drawing moved the terminal's cursor, so it goes back even when
        // its own position is the same.
        if (cursor) |pos| {
            const moved = self.cursor == null or !std.meta.eql(self.cursor.?, pos);
            if (moved or emitter.started) try self.moveTo(w, pos.x, pos.y);
            if (self.cursor == null) try w.writeAll("\x1b[?25h");
        } else if (self.cursor != null) try w.writeAll("\x1b[?25l");
        self.cursor = cursor;

        if (emitter.started) try w.writeAll("\x1b[?2026l");
    }

    const Emitter = struct {
        renderer: *Renderer,
        w: *Writer,
        colors: ColorLevel,
        buffer: *const Buffer,
        link: u32 = 0,
        started: bool = false,
        last_style: ?Style = null,
        /// Where the terminal's cursor is after the last write, if known.
        at: ?Position = null,

        fn emit(self: *Emitter, change: Buffer.Change) anyerror!void {
            // The placeholder under a wide glyph's right half must not be
            // printed; the glyph itself already covered that column.
            if (change.cell.width == 0) return;

            if (!self.started) {
                self.started = true;
                // Terminals that know this show the frame in one go. Others
                // ignore it.
                try self.w.writeAll("\x1b[?2026h");
            }
            const here = self.at != null and self.at.?.x == change.x and self.at.?.y == change.y;
            if (!here) try self.renderer.moveTo(self.w, change.x, change.y);

            const style = change.cell.style.reduce(self.colors);
            if (self.last_style == null or !self.last_style.?.eql(style)) {
                try style.writeSgr(self.w);
                self.last_style = style;
            }
            try self.setLink(change.cell.link);
            const plain: ?u8 = if (self.renderer.symbols == .ascii) symbols_mod.toAscii(change.cell.bytes()) else null;
            const bytes = if (plain) |*c| c[0..1] else change.cell.bytes();
            try self.w.writeAll(bytes);
            // How far a cluster of several codepoints moves the cursor
            // depends on the terminal, so the next cell positions itself.
            const single = bytes.len == std.unicode.utf8ByteSequenceLength(bytes[0]) catch 1;
            self.at = if (single) .{ .x = change.x + change.cell.width, .y = change.y } else null;
        }

        /// Starts or ends an OSC 8 link. The id ties together the parts of
        /// one that is drawn in several places.
        fn setLink(self: *Emitter, id: u32) !void {
            if (self.link == id) return;
            self.link = id;
            const url = self.buffer.linkUrl(id) orelse return self.w.writeAll("\x1b]8;;\x1b\\");
            try self.w.print("\x1b]8;id={x};{s}\x1b\\", .{ id, url });
        }
    };
};

const testing = std.testing;

const Screen = struct {
    current: Buffer,
    previous: Buffer,
    storage: [4096]u8 = undefined,
    renderer: Renderer = .{},

    fn init() !Screen {
        return .{
            .current = try .init(testing.allocator, .init(0, 0, 10, 2)),
            .previous = try .init(testing.allocator, .init(0, 0, 10, 2)),
        };
    }

    fn deinit(self: *Screen) void {
        self.current.deinit();
        self.previous.deinit();
    }

    fn frame(self: *Screen, cursor: ?Position) ![]const u8 {
        var w: Writer = .fixed(&self.storage);
        try self.renderer.write(&w, &self.current, &self.previous, cursor);
        @memcpy(self.previous.cells, self.current.cells);
        return w.buffered();
    }
};

test "an unchanged frame writes nothing" {
    var s = try Screen.init();
    defer s.deinit();
    try testing.expectEqualStrings("", try s.frame(null));
    _ = s.current.setString(0, 0, "hello", 10, .{});
    _ = try s.frame(.{ .x = 2, .y = 0 });
    try testing.expectEqualStrings("", try s.frame(.{ .x = 2, .y = 0 }));
    try testing.expectEqualStrings("\x1b[1;4H", try s.frame(.{ .x = 3, .y = 0 }));
    try testing.expectEqualStrings("\x1b[?25l", try s.frame(null));
}

test "neighbouring cells share one move and one style" {
    var s = try Screen.init();
    defer s.deinit();
    _ = s.current.setString(1, 1, "a世b", 10, Style.default.withFg(.red));
    try testing.expectEqualStrings(
        "\x1b[?2026h\x1b[2;2H\x1b[0;31ma世b\x1b[0m\x1b[?2026l",
        try s.frame(null),
    );
}

test "the cell after a joined cluster positions itself" {
    var s = try Screen.init();
    defer s.deinit();
    _ = s.current.setString(0, 0, "👍🏽x", 10, .{});
    try testing.expect(std.mem.indexOf(u8, try s.frame(null), "👍🏽\x1b[1;3Hx") != null);
}

test "symbols are ASCII on request" {
    var s = try Screen.init();
    defer s.deinit();
    s.renderer.symbols = .ascii;
    _ = s.current.setString(0, 0, "╭─é█", 10, .{});
    try testing.expect(std.mem.indexOf(u8, try s.frame(null), "+-é#") != null);
}

test "colors are reduced on the way out" {
    var s = try Screen.init();
    defer s.deinit();
    s.renderer.colors = .none;
    _ = s.current.setString(0, 0, "x", 10, Style.default.withFg(.rgbOf(1, 2, 3)));
    try testing.expect(std.mem.indexOf(u8, try s.frame(null), "38;2") == null);
}

test "links start and end around their cells" {
    const gpa = std.testing.allocator;
    var a = try Buffer.init(gpa, .init(0, 0, 6, 1));
    defer a.deinit();
    var b = try Buffer.init(gpa, a.area);
    defer b.deinit();
    _ = a.setString(0, 0, "go x", 6, .{});
    a.setLink(.init(0, 0, 2, 1), "https://zig.guide");
    a.setLink(.init(3, 0, 1, 1), "bad\x1burl");
    var out: Writer.Allocating = .init(gpa);
    defer out.deinit();
    var renderer: Renderer = .{};
    try renderer.write(&out.writer, &a, &b, null);
    const written = out.written();
    const start = std.mem.indexOf(u8, written, ";https://zig.guide\x1b\\go").?;
    const closed = std.mem.indexOfPos(u8, written, start, "\x1b]8;;\x1b\\").?;
    try std.testing.expect(closed < std.mem.lastIndexOfScalar(u8, written, 'x').?);
    try std.testing.expect(std.mem.indexOf(u8, written, "bad") == null);

    // Drawing over a link removes it, and that alone is a change.
    b.reset();
    _ = b.setString(0, 0, "go x", 6, .{});
    out.clearRetainingCapacity();
    try renderer.write(&out.writer, &b, &a, null);
    try std.testing.expect(out.written().len > 0);
    try std.testing.expect(std.mem.indexOf(u8, out.written(), "]8;") == null);
}

test "relative drawing stays below what is on the screen" {
    const Emulator = @import("emulator.zig").Emulator;
    var cells: [10 * 12]buffer_mod.Cell = undefined;
    var emulator: Emulator = .init(&cells, 10, .{ .width = 10, .height = 5 });
    emulator.write("one\r\ntwo\r\nthree\r\n");

    var s = try Screen.init();
    defer s.deinit();
    s.renderer.relative = true;
    var w: Writer = .fixed(&s.storage);
    try s.renderer.reserve(&w, 2);
    emulator.write(w.buffered());

    const Check = struct {
        fn screen(e: *Emulator, expected: []const u8) !void {
            var buf: Buffer = try .init(testing.allocator, .init(0, 0, 10, 5));
            defer buf.deinit();
            (@import("widget/terminal_pane.zig").TerminalPane{ .emulator = e }).render(buf.area, &buf);
            const shown = try @import("testing.zig").dump(testing.allocator, &buf);
            defer testing.allocator.free(shown);
            try testing.expectEqualStrings(expected, shown);
        }
    };
    _ = s.current.setString(0, 0, "0123456789", 10, .{});
    _ = s.current.setString(2, 1, "42%", 8, .{});
    emulator.write(try s.frame(.{ .x = 5, .y = 1 }));
    try Check.screen(&emulator, "one\ntwo\nthree\n0123456789\n  42%");
    // Going up from the cursor, and down again.
    _ = s.current.setString(0, 0, "ab", 10, .{});
    _ = s.current.setString(2, 1, "43", 8, .{});
    emulator.write(try s.frame(.{ .x = 0, .y = 0 }));
    try Check.screen(&emulator, "one\ntwo\nthree\nab23456789\n  43%");

    // More text goes above, and moves up what was there.
    w = .fixed(&s.storage);
    try s.renderer.printAbove(&w, "four\nfive\n", 2);
    emulator.write(w.buffered());
    s.previous.reset();
    emulator.write(try s.frame(null));
    try Check.screen(&emulator, "three\nfour\nfive\nab23456789\n  43%");

    // The end leaves the frame, without its blank rows.
    s.current.reset();
    _ = s.current.setString(0, 0, "done", 10, .{});
    emulator.write(try s.frame(null));
    w = .fixed(&s.storage);
    try s.renderer.finish(&w, &s.previous);
    emulator.write(w.buffered());
    emulator.write("$ ");
    try Check.screen(&emulator, "three\nfour\nfive\ndone\n$");
}
