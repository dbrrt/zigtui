//! The cell grid widgets draw into, plus double-buffer diffing.

const std = @import("std");
const style_mod = @import("style.zig");
const geometry = @import("geometry.zig");

const Style = style_mod.Style;
const Rect = geometry.Rect;

/// A single terminal cell: one UTF-8 encoded symbol plus a style.
pub const Cell = struct {
    /// UTF-8 bytes of the symbol, padded with zeroes.
    symbol: [4]u8 = .{ ' ', 0, 0, 0 },
    /// Number of meaningful bytes in `symbol`.
    len: u3 = 1,
    style: Style = .{},

    pub const empty: Cell = .{};

    pub fn setSymbol(self: *Cell, utf8: []const u8) void {
        const n = @min(utf8.len, 4);
        @memcpy(self.symbol[0..n], utf8[0..n]);
        self.len = @intCast(n);
    }

    pub fn bytes(self: *const Cell) []const u8 {
        return self.symbol[0..self.len];
    }

    pub fn eql(a: Cell, b: Cell) bool {
        return a.len == b.len and
            std.mem.eql(u8, a.bytes(), b.bytes()) and
            a.style.eql(b.style);
    }
};

/// A rectangular grid of cells covering the whole terminal.
/// Widgets write into it via `setCell` / `setString`; the terminal
/// then diffs it against the previously drawn buffer.
pub const Buffer = struct {
    area: Rect,
    cells: []Cell,
    allocator: std.mem.Allocator,

    pub fn init(allocator: std.mem.Allocator, area: Rect) !Buffer {
        const cells = try allocator.alloc(Cell, area.area());
        @memset(cells, Cell.empty);
        return .{ .area = area, .cells = cells, .allocator = allocator };
    }

    pub fn deinit(self: *Buffer) void {
        self.allocator.free(self.cells);
        self.* = undefined;
    }

    pub fn resize(self: *Buffer, area: Rect) !void {
        if (area.area() != self.area.area()) {
            self.cells = try self.allocator.realloc(self.cells, area.area());
        }
        self.area = area;
        self.reset();
    }

    /// Clears every cell back to the empty state.
    pub fn reset(self: *Buffer) void {
        @memset(self.cells, Cell.empty);
    }

    fn indexOf(self: *const Buffer, x: u16, y: u16) usize {
        std.debug.assert(self.area.contains(.{ .x = x, .y = y }));
        const row = @as(usize, y - self.area.y);
        const col = @as(usize, x - self.area.x);
        return row * self.area.width + col;
    }

    pub fn getCell(self: *const Buffer, x: u16, y: u16) *Cell {
        return &self.cells[self.indexOf(x, y)];
    }

    /// Sets one cell. Out-of-bounds writes are silently ignored so
    /// widgets can draw without bounds arithmetic everywhere.
    pub fn setCell(self: *Buffer, x: u16, y: u16, symbol: []const u8, style: Style) void {
        if (!self.area.contains(.{ .x = x, .y = y })) return;
        const cell = &self.cells[self.indexOf(x, y)];
        cell.setSymbol(symbol);
        cell.style = style;
    }

    /// Writes a UTF-8 string starting at (x, y), clipped to `max_width`
    /// cells and to the buffer bounds. Returns the x position after the
    /// last written cell.
    pub fn setString(self: *Buffer, x: u16, y: u16, text: []const u8, max_width: u16, style: Style) u16 {
        var cx = x;
        const end = @min(@as(u32, x) + max_width, self.area.right());
        var iter = std.unicode.Utf8View.initUnchecked(text).iterator();
        while (iter.nextCodepointSlice()) |cp| {
            if (cx >= end) break;
            self.setCell(cx, y, cp, style);
            cx += 1;
        }
        return cx;
    }

    /// Applies a style to every cell in `area` without touching symbols.
    pub fn setStyle(self: *Buffer, area: Rect, style: Style) void {
        const clipped = self.area.intersection(area);
        var y = clipped.y;
        while (y < clipped.bottom()) : (y += 1) {
            var x = clipped.x;
            while (x < clipped.right()) : (x += 1) {
                self.getCell(x, y).style = style;
            }
        }
    }

    /// Fills `area` with a symbol and style.
    pub fn fill(self: *Buffer, area: Rect, symbol: []const u8, style: Style) void {
        const clipped = self.area.intersection(area);
        var y = clipped.y;
        while (y < clipped.bottom()) : (y += 1) {
            var x = clipped.x;
            while (x < clipped.right()) : (x += 1) {
                self.setCell(x, y, symbol, style);
            }
        }
    }

    pub const Change = struct { x: u16, y: u16, cell: *const Cell };

    /// Calls `emit` for every cell that differs between `self` (the new
    /// frame) and `previous`. Both buffers must have the same area.
    pub fn diff(self: *const Buffer, previous: *const Buffer, context: anytype, comptime emit: fn (@TypeOf(context), Change) anyerror!void) !void {
        std.debug.assert(std.meta.eql(self.area, previous.area));
        for (self.cells, previous.cells, 0..) |new_cell, old_cell, i| {
            if (!new_cell.eql(old_cell)) {
                const x: u16 = self.area.x + @as(u16, @intCast(i % self.area.width));
                const y: u16 = self.area.y + @as(u16, @intCast(i / self.area.width));
                try emit(context, .{ .x = x, .y = y, .cell = &self.cells[i] });
            }
        }
    }
};

test "buffer set and get" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 10, 3));
    defer buf.deinit();

    _ = buf.setString(1, 1, "héllo", 10, Style.default.withBold());
    try std.testing.expectEqualStrings("h", buf.getCell(1, 1).bytes());
    try std.testing.expectEqualStrings("é", buf.getCell(2, 1).bytes());
    try std.testing.expect(buf.getCell(2, 1).style.mods.bold);
}

test "setString clips at max width and bounds" {
    var buf = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 5, 1));
    defer buf.deinit();

    const end = buf.setString(0, 0, "abcdefgh", 3, .{});
    try std.testing.expectEqual(@as(u16, 3), end);
    try std.testing.expectEqualStrings(" ", buf.getCell(3, 0).bytes());
    // Out-of-bounds writes are ignored.
    buf.setCell(99, 0, "x", .{});
}

test "diff reports only changed cells" {
    var old = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 4, 2));
    defer old.deinit();
    var new = try Buffer.init(std.testing.allocator, Rect.init(0, 0, 4, 2));
    defer new.deinit();

    new.setCell(2, 1, "x", .{});

    const Counter = struct {
        changes: std.ArrayList(Buffer.Change),
        alloc: std.mem.Allocator,
        fn emit(self: *@This(), change: Buffer.Change) anyerror!void {
            try self.changes.append(self.alloc, change);
        }
    };
    var counter: Counter = .{ .changes = .empty, .alloc = std.testing.allocator };
    defer counter.changes.deinit(std.testing.allocator);

    try new.diff(&old, &counter, Counter.emit);
    try std.testing.expectEqual(@as(usize, 1), counter.changes.items.len);
    try std.testing.expectEqual(@as(u16, 2), counter.changes.items[0].x);
    try std.testing.expectEqual(@as(u16, 1), counter.changes.items[0].y);
}
