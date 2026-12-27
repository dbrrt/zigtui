//! Writes the difference between two frames as escape sequences.

const std = @import("std");
const buffer_mod = @import("buffer.zig");
const geometry = @import("geometry.zig");
const style_mod = @import("style.zig");

const Buffer = buffer_mod.Buffer;
const ColorLevel = style_mod.ColorLevel;
const Position = geometry.Position;
const Style = style_mod.Style;
const Writer = std.Io.Writer;

pub const Renderer = struct {
    colors: ColorLevel = .truecolor,
    /// Where the last frame left the visible cursor, or null when hidden.
    cursor: ?Position = null,

    /// Writes what changed from `previous` to `current`, then places the
    /// cursor. A frame without changes writes nothing.
    pub fn write(self: *Renderer, w: *Writer, current: *const Buffer, previous: *const Buffer, cursor: ?Position) !void {
        var emitter: Emitter = .{ .w = w, .colors = self.colors, .buffer = current };
        try current.diff(previous, &emitter, Emitter.emit);
        try emitter.setLink(0);
        if (emitter.started) try w.writeAll("\x1b[0m");

        // Drawing moved the terminal's cursor, so it goes back even when
        // its own position is the same.
        if (cursor) |pos| {
            const moved = self.cursor == null or !std.meta.eql(self.cursor.?, pos);
            if (moved or emitter.started) try w.print("\x1b[{d};{d}H", .{ pos.y + 1, pos.x + 1 });
            if (self.cursor == null) try w.writeAll("\x1b[?25h");
        } else if (self.cursor != null) try w.writeAll("\x1b[?25l");
        self.cursor = cursor;

        if (emitter.started) try w.writeAll("\x1b[?2026l");
    }

    const Emitter = struct {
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
            if (!here) try self.w.print("\x1b[{d};{d}H", .{ change.y + 1, change.x + 1 });

            const style = change.cell.style.reduce(self.colors);
            if (self.last_style == null or !self.last_style.?.eql(style)) {
                try style.writeSgr(self.w);
                self.last_style = style;
            }
            try self.setLink(change.cell.link);
            const bytes = change.cell.bytes();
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
