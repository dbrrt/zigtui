//! A terminal without a screen: takes what a program writes and keeps the
//! cells it would show.
//!
//! It knows what programs send to `xterm-256color`: colors, cursor movement,
//! scrolling regions, the alternate screen, line drawing and mouse modes. It
//! leaves out links, images and tab stops other than every eighth column.

const std = @import("std");
const buffer_mod = @import("buffer.zig");
const event_mod = @import("event.zig");
const geometry = @import("geometry.zig");
const sgr = @import("sgr.zig");
const style_mod = @import("style.zig");
const text = @import("text.zig");

const Cell = buffer_mod.Cell;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Size = geometry.Size;
const Style = style_mod.Style;

pub const Emulator = struct {
    /// A ring of rows, `stride` cells each.
    cells: []Cell,
    stride: u16,
    size: Size,
    /// The row at the top of the screen. Rows are counted since the start,
    /// so a number keeps its row until that is overwritten.
    top: usize = 0,
    /// The oldest row still there.
    first: usize = 0,
    cursor: Cursor = .{},
    saved: Cursor = .{},
    /// Set in the last column. The next character starts a new row.
    wrap_next: bool = false,
    /// Rows that scroll, the end not included.
    region: [2]u16,
    modes: Modes = .{},
    /// While a full-screen program runs, what to go back to.
    main: ?struct { top: usize, cursor: Cursor } = null,

    title_bytes: [128]u8 = undefined,
    title_len: usize = 0,
    /// For the program to read: keys, and answers to its questions.
    output: [4096]u8 = undefined,
    output_len: usize = 0,

    state: State = .ground,
    /// The sequence being read.
    sequence: [256]u8 = undefined,
    sequence_len: usize = 0,
    /// Bytes of a character that has not arrived whole.
    partial: [4]u8 = undefined,
    partial_len: u3 = 0,
    last: u21 = ' ',

    pub const Cursor = struct {
        x: u16 = 0,
        y: u16 = 0,
        style: Style = .{},
        /// Which of the two sets draw lines, and the one in use.
        lines: [2]bool = .{ false, false },
        set: u1 = 0,
        origin: bool = false,
    };

    pub const Modes = struct {
        wrap: bool = true,
        insert: bool = false,
        newline: bool = false,
        cursor_visible: bool = true,
        cursor_keys: bool = false,
        bracketed_paste: bool = false,
        mouse: enum { off, press, drag, move } = .off,
        mouse_sgr: bool = false,
    };

    const State = enum { ground, escape, charset_0, charset_1, skip, csi, osc, string, osc_escape, string_escape };

    /// `cells` holds the screen and its history, in rows of `max_width`. It
    /// must have room for two screens. The caller keeps it.
    pub fn init(cells: []Cell, max_width: u16, size: Size) Emulator {
        std.debug.assert(max_width > 0 and cells.len / max_width >= 2);
        @memset(cells, Cell.empty);
        var self: Emulator = .{ .cells = cells, .stride = max_width, .size = .{ .width = 1, .height = 1 }, .region = .{ 0, 1 } };
        self.size = self.fitted(size);
        self.region = .{ 0, self.size.height };
        return self;
    }

    fn capacity(self: *const Emulator) usize {
        return self.cells.len / self.stride;
    }

    fn fitted(self: *const Emulator, size: Size) Size {
        return .{
            .width = std.math.clamp(size.width, 1, self.stride),
            .height = @intCast(std.math.clamp(size.height, 1, @min(self.capacity() / 2, std.math.maxInt(u16)))),
        };
    }

    /// A row by its number, from `first` to the end of the screen.
    pub fn row(self: *const Emulator, number: usize) []Cell {
        return self.cells[number % self.capacity() * self.stride ..][0..self.stride];
    }

    fn line(self: *const Emulator, y: u16) []Cell {
        return self.row(self.top + y);
    }

    /// Rows above the screen that can be scrolled to.
    pub fn historyRows(self: *const Emulator) usize {
        return if (self.main == null) self.top - self.first else 0;
    }

    pub fn title(self: *const Emulator) []const u8 {
        return self.title_bytes[0..self.title_len];
    }

    /// Changes the size. Rows are cut, not wrapped again, and come back when
    /// it grows. Tell the program too, see `Pty.resize`.
    pub fn resize(self: *Emulator, wanted: Size) void {
        const size = self.fitted(wanted);
        if (size.width == self.size.width and size.height == self.size.height) return;
        // Full-screen programs draw all again, so only the other one matters.
        const alternate = self.main != null;
        const cursor = self.cursor;
        if (alternate) self.leaveAlternate();
        const old = self.size.height;
        self.size = size;
        var kept = @min(old, size.height);
        if (size.height < old) {
            const lost = (self.cursor.y + 1) -| size.height;
            self.top += lost;
            self.cursor.y -= lost;
        } else {
            const back: u16 = @intCast(@min(size.height - old, self.top - self.first));
            self.top -= back;
            self.cursor.y += back;
            kept += back;
        }
        for (kept..size.height) |y| @memset(self.line(@intCast(y)), Cell.empty);
        self.dropOverwritten();
        self.region = .{ 0, size.height };
        self.wrap_next = false;
        self.clampCursor(&self.cursor);
        self.clampCursor(&self.saved);
        if (alternate) {
            self.enterAlternate();
            self.cursor = cursor;
            self.clampCursor(&self.cursor);
        }
    }

    fn clampCursor(self: *const Emulator, cursor: *Cursor) void {
        cursor.x = @min(cursor.x, self.size.width - 1);
        cursor.y = @min(cursor.y, self.size.height - 1);
    }

    fn dropOverwritten(self: *Emulator) void {
        self.first = @max(self.first, (self.top + self.size.height) -| self.capacity());
    }

    // What goes to the program.

    /// Queues bytes for the program. Returns false, and queues none of them,
    /// when there is no room.
    pub fn send(self: *Emulator, bytes: []const u8) bool {
        if (bytes.len > self.output.len - self.output_len) return false;
        @memcpy(self.output[self.output_len..][0..bytes.len], bytes);
        self.output_len += bytes.len;
        return true;
    }

    /// Bytes for the program to read. Call `sent` with how many it got.
    pub fn pending(self: *const Emulator) []const u8 {
        return self.output[0..self.output_len];
    }

    pub fn sent(self: *Emulator, n: usize) void {
        std.mem.copyForwards(u8, &self.output, self.output[n..self.output_len]);
        self.output_len -= n;
    }

    fn sendPrint(self: *Emulator, comptime format: []const u8, args: anytype) bool {
        var scratch: [64]u8 = undefined;
        return self.send(std.fmt.bufPrint(&scratch, format, args) catch return false);
    }

    pub fn sendKey(self: *Emulator, key: Key) bool {
        const m = key.mods;
        const mods = 1 + @as(u8, @intFromBool(m.shift)) + 2 * @as(u8, @intFromBool(m.alt)) + 4 * @as(u8, @intFromBool(m.ctrl));
        const letter: u8, const number: u8 = switch (key.code) {
            .char => |c| {
                var out: [5]u8 = undefined;
                out[0] = 0x1b;
                var n: usize = undefined;
                if (m.ctrl and controlByte(c) != null) {
                    out[1] = controlByte(c).?;
                    n = 1;
                } else n = std.unicode.utf8Encode(c, out[1..]) catch return false;
                return self.send(if (m.alt) out[0 .. n + 1] else out[1 .. n + 1]);
            },
            .enter => return self.send(if (m.alt) "\x1b\r" else "\r"),
            .tab => return self.send(if (m.shift) "\x1b[Z" else "\t"),
            .backspace => return self.send(if (m.alt) "\x1b\x7f" else "\x7f"),
            .escape => return self.send("\x1b"),
            .up => .{ 'A', 0 },
            .down => .{ 'B', 0 },
            .right => .{ 'C', 0 },
            .left => .{ 'D', 0 },
            .home => .{ 'H', 0 },
            .end => .{ 'F', 0 },
            .insert => .{ 0, 2 },
            .delete => .{ 0, 3 },
            .page_up => .{ 0, 5 },
            .page_down => .{ 0, 6 },
            .f => |f| switch (f) {
                1...4 => .{ 'P' + f - 1, 1 },
                5...12 => .{ 0, ([_]u8{ 15, 17, 18, 19, 20, 21, 23, 24 })[f - 5] },
                else => return false,
            },
        };
        if (letter == 0) return if (mods == 1) self.sendPrint("\x1b[{d}~", .{number}) else self.sendPrint("\x1b[{d};{d}~", .{ number, mods });
        if (mods > 1) return self.sendPrint("\x1b[1;{d}{c}", .{ mods, letter });
        const lead: u8 = if (number == 1 or self.modes.cursor_keys) 'O' else '[';
        return self.sendPrint("\x1b{c}{c}", .{ lead, letter });
    }

    fn controlByte(c: u21) ?u8 {
        return switch (c) {
            'a'...'z', 'A'...'Z', '[', '\\', ']', '^', '_', '@' => @intCast(c & 0x1f),
            ' ' => 0,
            '?' => 0x7f,
            else => null,
        };
    }

    /// Sends a mouse event, whose position is on this screen, if the program
    /// asked for such events. Returns whether it did.
    pub fn sendMouse(self: *Emulator, event: MouseEvent) bool {
        const wanted = switch (self.modes.mouse) {
            .off => false,
            .press => event.action != .drag and event.action != .move,
            .drag => event.action != .move,
            .move => true,
        };
        if (!wanted) return false;
        var code: u8 = switch (event.button) {
            .left => 0,
            .middle => 1,
            .right => 2,
            .none => 3,
        };
        switch (event.action) {
            .scroll_up => code = 64,
            .scroll_down => code = 65,
            .drag, .move => code += 32,
            else => {},
        }
        code += 4 * @as(u8, @intFromBool(event.mods.shift)) + 8 * @as(u8, @intFromBool(event.mods.alt)) + 16 * @as(u8, @intFromBool(event.mods.ctrl));
        const release = event.action == .release;
        if (self.modes.mouse_sgr) {
            _ = self.sendPrint("\x1b[<{d};{d};{d}{c}", .{ code, event.col +| 1, event.row +| 1, @as(u8, if (release) 'm' else 'M') });
        } else if (event.col < 223 and event.row < 223) {
            if (release) code |= 3;
            _ = self.send(&.{ 0x1b, '[', 'M', 32 + code, @intCast(33 + event.col), @intCast(33 + event.row) });
        }
        return true;
    }

    /// Sends pasted text. Returns false when it is too long to queue.
    pub fn paste(self: *Emulator, pasted: []const u8) bool {
        const marks = self.modes.bracketed_paste;
        if (pasted.len + 12 > self.output.len - self.output_len) return false;
        if (marks) _ = self.send("\x1b[200~");
        for (pasted) |byte| switch (byte) {
            // Else the text could end the paste and go on as if typed.
            0x1b => {},
            '\n' => _ = self.send("\r"),
            else => _ = self.send(&.{byte}),
        };
        if (marks) _ = self.send("\x1b[201~");
        return true;
    }

    // What comes from the program.

    /// Takes output of the program, in pieces of any size.
    pub fn write(self: *Emulator, bytes: []const u8) void {
        for (bytes) |byte| self.feed(byte);
    }

    fn feed(self: *Emulator, byte: u8) void {
        switch (self.state) {
            .osc, .string => {
                const osc = self.state == .osc;
                switch (byte) {
                    0x07 => {
                        if (osc) self.endOsc();
                        self.state = .ground;
                    },
                    0x18, 0x1a => self.state = .ground,
                    0x1b => self.state = if (osc) .osc_escape else .string_escape,
                    0...0x06, 0x08...0x17, 0x19, 0x1c...0x1f => {},
                    else => if (osc) self.keep(byte),
                }
                return;
            },
            .osc_escape, .string_escape => {
                if (self.state == .osc_escape) self.endOsc();
                self.state = .escape;
                if (byte == '\\') {
                    self.state = .ground;
                    return;
                }
            },
            else => {},
        }
        if (byte < 0x20) return self.control(byte);
        switch (self.state) {
            .ground => self.character(byte),
            .escape => self.escape(byte),
            .charset_0, .charset_1 => {
                self.cursor.lines[@intFromBool(self.state == .charset_1)] = byte == '0';
                self.state = .ground;
            },
            .skip => self.state = .ground,
            .csi => switch (byte) {
                0x20...0x3f => self.keep(byte),
                0x40...0x7e => {
                    self.state = .ground;
                    // One that was too long is not the one it seems to be.
                    if (self.sequence_len < self.sequence.len) self.command(byte, self.sequence[0..self.sequence_len]);
                },
                else => {},
            },
            .osc, .string, .osc_escape, .string_escape => unreachable,
        }
    }

    fn keep(self: *Emulator, byte: u8) void {
        if (self.sequence_len == self.sequence.len) return;
        self.sequence[self.sequence_len] = byte;
        self.sequence_len += 1;
    }

    fn control(self: *Emulator, byte: u8) void {
        if (self.partial_len > 0) {
            self.partial_len = 0;
            self.print(0xfffd);
        }
        switch (byte) {
            0x08 => {
                self.cursor.x -|= 1;
                self.wrap_next = false;
            },
            '\t' => {
                self.cursor.x = @min((self.cursor.x / 8 + 1) * 8, self.size.width - 1);
            },
            '\n', 0x0b, 0x0c => {
                self.index();
                if (self.modes.newline) self.cursor.x = 0;
            },
            '\r' => {
                self.cursor.x = 0;
                self.wrap_next = false;
            },
            0x0e => self.cursor.set = 1,
            0x0f => self.cursor.set = 0,
            0x18, 0x1a => self.state = .ground,
            0x1b => {
                self.state = .escape;
                self.sequence_len = 0;
            },
            else => {},
        }
    }

    fn character(self: *Emulator, byte: u8) void {
        if (self.partial_len == 0) {
            if (byte < 0x80) {
                if (byte != 0x7f) self.print(byte);
                return;
            }
            self.partial[0] = byte;
            self.partial_len = 1;
            if (std.unicode.utf8ByteSequenceLength(byte)) |_| return else |_| {}
            self.partial_len = 0;
            return self.print(0xfffd);
        }
        if (byte & 0xc0 != 0x80) {
            self.partial_len = 0;
            self.print(0xfffd);
            return self.character(byte);
        }
        self.partial[self.partial_len] = byte;
        self.partial_len += 1;
        const wanted = std.unicode.utf8ByteSequenceLength(self.partial[0]) catch unreachable;
        if (self.partial_len < wanted) return;
        self.partial_len = 0;
        self.print(std.unicode.utf8Decode(self.partial[0..wanted]) catch 0xfffd);
    }

    fn print(self: *Emulator, given: u21) void {
        // Control characters, and the joiner: programs count joined emoji
        // one by one, and the terminal around us must not join them.
        if (given >= 0x7f and given < 0xa0 or given == 0x200d) return;
        const cp = if (self.cursor.lines[self.cursor.set]) lineDrawing(given) else given;
        var bytes: [4]u8 = undefined;
        const symbol = bytes[0 .. std.unicode.utf8Encode(cp, &bytes) catch return];
        const w = text.charWidth(cp);
        if (w == 0) return self.combine(symbol);
        if (w > self.size.width) return;
        self.last = given;

        if (self.wrap_next or self.cursor.x + w > self.size.width) {
            if (self.modes.wrap) {
                self.cursor.x = 0;
                self.index();
            } else self.cursor.x = self.size.width - w;
            self.wrap_next = false;
        }
        if (self.modes.insert) self.insertCells(w);
        const cells = self.line(self.cursor.y);
        const x = self.cursor.x;
        split(cells, x);
        split(cells, x + w);
        cells[x] = .{ .style = self.cursor.style, .width = w };
        cells[x].setSymbol(symbol);
        if (w == 2) {
            cells[x + 1] = .continuation;
            cells[x + 1].style = self.cursor.style;
        }
        if (x + w >= self.size.width) {
            self.cursor.x = self.size.width - 1;
            self.wrap_next = self.modes.wrap;
        } else self.cursor.x = x + w;
    }

    /// Adds an accent to the character before the cursor.
    fn combine(self: *Emulator, mark: []const u8) void {
        const cells = self.line(self.cursor.y);
        var x: usize = self.cursor.x;
        if (!self.wrap_next) {
            if (x == 0) return;
            x -= 1;
        }
        if (cells[x].width == 0 and x > 0) x -= 1;
        const cell = &cells[x];
        if (cell.width == 0 or cell.len + mark.len > Cell.max_symbol) return;
        var joined = cell.*;
        @memcpy(joined.symbol[joined.len..][0..mark.len], mark);
        joined.len += @intCast(mark.len);
        // Some marks make a character wider, which the program did not count.
        var it = text.graphemes(joined.bytes());
        const g = it.next() orelse return;
        if (g.bytes.len == joined.len and g.width == cell.width) cell.* = joined;
    }

    fn lineDrawing(cp: u21) u21 {
        return switch (cp) {
            '`' => '◆',
            'a' => '▒',
            'f' => '°',
            'g' => '±',
            'j' => '┘',
            'k' => '┐',
            'l' => '┌',
            'm' => '└',
            'n' => '┼',
            'o' => '⎺',
            'p' => '⎻',
            'q' => '─',
            'r' => '⎼',
            's' => '⎽',
            't' => '├',
            'u' => '┤',
            'v' => '┴',
            'w' => '┬',
            'x' => '│',
            'y' => '≤',
            'z' => '≥',
            '{' => 'π',
            '|' => '≠',
            '}' => '£',
            '~' => '·',
            else => cp,
        };
    }

    /// Before what is at `x` and what is left of it part, blanks both halves
    /// of a wide character that lies across.
    fn split(cells: []Cell, x: usize) void {
        if (x == 0 or x >= cells.len or cells[x].width != 0) return;
        cells[x - 1] = .{ .style = cells[x - 1].style };
        cells[x] = .{ .style = cells[x].style };
    }

    /// What erasing leaves: the background stays.
    fn blank(self: *const Emulator) Cell {
        return .{ .style = Style.default.withBg(self.cursor.style.bg) };
    }

    fn erase(self: *Emulator, y: u16, from: usize, to: usize) void {
        const cells = self.line(y);
        split(cells, from);
        split(cells, to);
        // Also what a narrow screen hides.
        @memset(cells[from..if (to == self.size.width) cells.len else to], self.blank());
    }

    /// Down a row, scrolling at the end of the region.
    fn index(self: *Emulator) void {
        self.wrap_next = false;
        if (self.cursor.y + 1 == self.region[1]) {
            self.scrollUp(self.region[0], self.region[1], 1);
        } else if (self.cursor.y + 1 < self.size.height) self.cursor.y += 1;
    }

    fn scrollUp(self: *Emulator, from: u16, to: u16, count: u16) void {
        const n = @min(count, to - from);
        if (from == 0 and to == self.size.height and self.main == null) {
            // The rows that leave become history.
            self.top += n;
            self.dropOverwritten();
        } else for (from..to - n) |y| @memcpy(self.line(@intCast(y)), self.line(@intCast(y + n)));
        for (to - n..to) |y| @memset(self.line(@intCast(y)), self.blank());
    }

    fn scrollDown(self: *Emulator, from: u16, to: u16, count: u16) void {
        const n = @min(count, to - from);
        var y = to;
        while (y > from + n) {
            y -= 1;
            @memcpy(self.line(y), self.line(y - n));
        }
        for (from..from + n) |k| @memset(self.line(@intCast(k)), self.blank());
    }

    fn insertCells(self: *Emulator, count: u16) void {
        const cells = self.line(self.cursor.y)[0..self.size.width];
        const x = self.cursor.x;
        const n = @min(count, self.size.width - x);
        split(cells, x);
        split(cells, cells.len - n);
        std.mem.copyBackwards(Cell, cells[x + n ..], cells[x .. cells.len - n]);
        @memset(cells[x..][0..n], self.blank());
    }

    fn deleteCells(self: *Emulator, count: u16) void {
        const cells = self.line(self.cursor.y)[0..self.size.width];
        const x = self.cursor.x;
        const n = @min(count, self.size.width - x);
        split(cells, x);
        split(cells, x + n);
        std.mem.copyForwards(Cell, cells[x..], cells[x + n ..]);
        @memset(cells[cells.len - n ..], self.blank());
    }

    fn enterAlternate(self: *Emulator) void {
        if (self.main != null) return;
        self.main = .{ .top = self.top, .cursor = self.cursor };
        self.top += self.size.height;
        self.dropOverwritten();
        for (0..self.size.height) |y| @memset(self.line(@intCast(y)), Cell.empty);
    }

    fn leaveAlternate(self: *Emulator) void {
        const main = self.main orelse return;
        self.top = main.top;
        self.cursor = main.cursor;
        self.main = null;
        self.wrap_next = false;
    }

    fn reset(self: *Emulator) void {
        self.leaveAlternate();
        self.cursor = .{};
        self.saved = .{};
        self.modes = .{};
        self.region = .{ 0, self.size.height };
        self.wrap_next = false;
        for (0..self.size.height) |y| self.erase(@intCast(y), 0, self.size.width);
    }

    fn endOsc(self: *Emulator) void {
        const sequence = self.sequence[0..self.sequence_len];
        if (!std.mem.startsWith(u8, sequence, "0;") and !std.mem.startsWith(u8, sequence, "2;")) return;
        var name = sequence[2..];
        while (name.len > self.title_bytes.len) name = name[0..text.prevCodepoint(name, name.len)];
        @memcpy(self.title_bytes[0..name.len], name);
        self.title_len = name.len;
    }

    fn escape(self: *Emulator, byte: u8) void {
        self.state = .ground;
        switch (byte) {
            '[' => {
                self.state = .csi;
                self.sequence_len = 0;
            },
            ']' => {
                self.state = .osc;
                self.sequence_len = 0;
            },
            'P', 'X', '^', '_' => self.state = .string,
            '(' => self.state = .charset_0,
            ')' => self.state = .charset_1,
            ' ', '#', '%', '*', '+' => self.state = .skip,
            '7' => self.saved = self.cursor,
            '8' => self.restoreCursor(),
            'D' => self.index(),
            'E' => {
                self.index();
                self.cursor.x = 0;
            },
            'M' => {
                self.wrap_next = false;
                if (self.cursor.y == self.region[0]) self.scrollDown(self.region[0], self.region[1], 1) else self.cursor.y -|= 1;
            },
            'c' => self.reset(),
            else => {},
        }
    }

    fn restoreCursor(self: *Emulator) void {
        self.cursor = self.saved;
        self.clampCursor(&self.cursor);
        self.wrap_next = false;
    }

    /// Numbers between semicolons. One left out is null.
    const Params = struct {
        rest: ?[]const u8,

        fn next(self: *Params) ?u16 {
            const all = self.rest orelse return null;
            const at = std.mem.indexOfScalar(u8, all, ';');
            self.rest = if (at) |i| all[i + 1 ..] else null;
            return std.fmt.parseInt(u16, all[0 .. at orelse all.len], 10) catch null;
        }

        /// A count, where 0 means 1.
        fn count(self: *Params) u16 {
            return @max(self.next() orelse 1, 1);
        }
    };

    fn command(self: *Emulator, final: u8, sequence: []const u8) void {
        if (sequence.len > 0) switch (sequence[0]) {
            '?' => {
                var params: Params = .{ .rest = sequence[1..] };
                if (final == 'h' or final == 'l') while (params.rest != null) self.setMode(params.next() orelse continue, final == 'h');
                return;
            },
            '>' => {
                if (final == 'c') _ = self.send("\x1b[>0;0;0c");
                return;
            },
            '<', '=' => return,
            else => {},
        };
        // Intermediate bytes make it another command.
        for (sequence) |byte| if (byte < 0x30) {
            if (final == 'p' and sequence[0] == '!') {
                self.modes = .{};
                self.region = .{ 0, self.size.height };
                self.cursor.style = .{};
                self.cursor.origin = false;
            }
            return;
        };
        var params: Params = .{ .rest = sequence };
        const width = self.size.width;
        const height = self.size.height;
        const c = &self.cursor;
        const inside = c.y >= self.region[0] and c.y < self.region[1];
        switch (final) {
            'm' => return sgr.apply(&c.style, .{}, sequence),
            'b' => {
                for (0..@min(params.count(), 4096)) |_| self.print(self.last);
                return;
            },
            'n' => {
                switch (params.next() orelse 0) {
                    5 => _ = self.send("\x1b[0n"),
                    6 => _ = self.sendPrint("\x1b[{d};{d}R", .{ c.y - (if (c.origin) self.region[0] else 0) + 1, c.x + 1 }),
                    else => {},
                }
                return;
            },
            'c' => {
                if (params.next() orelse 0 == 0) _ = self.send("\x1b[?62;22c");
                return;
            },
            'h', 'l' => {
                while (params.rest != null) switch (params.next() orelse continue) {
                    4 => self.modes.insert = final == 'h',
                    20 => self.modes.newline = final == 'h',
                    else => {},
                };
                return;
            },
            else => {},
        }
        self.wrap_next = false;
        switch (final) {
            // The region stops the cursor when it is inside.
            'A', 'F' => {
                c.y = @max(c.y -| params.count(), if (c.y >= self.region[0]) self.region[0] else 0);
                if (final == 'F') c.x = 0;
            },
            'B', 'e', 'E' => {
                c.y = @min(c.y +| params.count(), (if (c.y < self.region[1]) self.region[1] else height) - 1);
                if (final == 'E') c.x = 0;
            },
            'C', 'a' => c.x = @min(c.x +| params.count(), width - 1),
            'D' => c.x -|= params.count(),
            'G', '`' => c.x = @min(params.count(), width) - 1,
            'd' => self.moveTo(params.count() - 1, c.x),
            'H', 'f' => {
                const y = params.count() - 1;
                self.moveTo(y, params.count() - 1);
            },
            'I' => for (0..@min(params.count(), width)) |_| self.control('\t'),
            'Z' => for (0..@min(params.count(), width)) |_| {
                c.x = (c.x -| 1) / 8 * 8;
            },
            'J' => switch (params.next() orelse 0) {
                0 => {
                    self.erase(c.y, c.x, width);
                    for (c.y + 1..height) |y| self.erase(@intCast(y), 0, width);
                },
                1 => {
                    for (0..c.y) |y| self.erase(@intCast(y), 0, width);
                    self.erase(c.y, 0, c.x + 1);
                },
                2 => for (0..height) |y| self.erase(@intCast(y), 0, width),
                3 => if (self.main == null) {
                    self.first = self.top;
                },
                else => {},
            },
            'K' => switch (params.next() orelse 0) {
                0 => self.erase(c.y, c.x, width),
                1 => self.erase(c.y, 0, c.x + 1),
                2 => self.erase(c.y, 0, width),
                else => {},
            },
            'L' => if (inside) self.scrollDown(c.y, self.region[1], params.count()),
            'M' => if (inside) self.scrollUpWithin(c.y, params.count()),
            '@' => self.insertCells(params.count()),
            'P' => self.deleteCells(params.count()),
            'X' => self.erase(c.y, c.x, @min(c.x +| params.count(), width)),
            'S' => self.scrollUp(self.region[0], self.region[1], params.count()),
            'T' => self.scrollDown(self.region[0], self.region[1], params.count()),
            'r' => {
                const from = params.count() - 1;
                const to = @min(params.next() orelse height, height);
                self.region = if (from + 1 < to) .{ from, to } else .{ 0, height };
                self.moveTo(0, 0);
            },
            's' => self.saved = c.*,
            'u' => self.restoreCursor(),
            else => {},
        }
    }

    /// Deleted lines never go to the history.
    fn scrollUpWithin(self: *Emulator, from: u16, count: u16) void {
        const to = self.region[1];
        const n = @min(count, to - from);
        for (from..to - n) |y| @memcpy(self.line(@intCast(y)), self.line(@intCast(y + n)));
        for (to - n..to) |y| @memset(self.line(@intCast(y)), self.blank());
    }

    fn moveTo(self: *Emulator, y: u16, x: u16) void {
        self.cursor.x = @min(x, self.size.width - 1);
        self.cursor.y = if (self.cursor.origin) @min(self.region[0] +| y, self.region[1] - 1) else @min(y, self.size.height - 1);
    }

    fn setMode(self: *Emulator, mode: u16, on: bool) void {
        switch (mode) {
            1 => self.modes.cursor_keys = on,
            6 => {
                self.cursor.origin = on;
                self.moveTo(0, 0);
            },
            7 => self.modes.wrap = on,
            25 => self.modes.cursor_visible = on,
            47, 1047, 1049 => {
                // The cursor stays where it is, except that leaving takes it
                // back to where the program started.
                if (on) self.enterAlternate() else self.leaveAlternate();
                self.region = .{ 0, self.size.height };
            },
            1048 => if (on) {
                self.saved = self.cursor;
            } else self.restoreCursor(),
            1000 => self.modes.mouse = if (on) .press else .off,
            1002 => self.modes.mouse = if (on) .drag else .off,
            1003 => self.modes.mouse = if (on) .move else .off,
            1006 => self.modes.mouse_sgr = on,
            2004 => self.modes.bracketed_paste = on,
            else => {},
        }
    }
};

const testing = std.testing;

fn expectScreen(emulator: *const Emulator, expected: []const u8) !void {
    var out: [2048]u8 = undefined;
    var w: std.Io.Writer = .fixed(&out);
    for (0..emulator.size.height) |y| {
        if (y > 0) try w.writeByte('\n');
        const start = w.end;
        for (emulator.line(@intCast(y))[0..emulator.size.width]) |*cell| try w.writeAll(cell.bytes());
        while (w.end > start and out[w.end - 1] == ' ') w.end -= 1;
    }
    try testing.expectEqualStrings(expected, std.mem.trimEnd(u8, w.buffered(), "\n"));
}

test "text wraps and scrolls into the history" {
    var cells: [8 * 8]Cell = undefined;
    var term: Emulator = .init(&cells, 8, .{ .width = 6, .height = 3 });
    term.write("one\r\ntwo\r\nthree \xe4");
    term.write("\xb8\x96\r\nfour");
    try expectScreen(&term, "three\n世\nfour");
    try testing.expectEqual(2, term.historyRows());
    try testing.expectEqualStrings("o", term.row(term.first)[0].bytes());
    // A full row does not scroll until something follows it.
    term.write("56");
    try testing.expectEqual(2, term.cursor.y);
    try testing.expectEqual(2, term.historyRows());
    term.write("e\u{301}");
    try expectScreen(&term, "世\nfour56\ne\u{301}");
    for (0..20) |_| term.write("\n");
    try testing.expectEqual(5, term.historyRows());
}

test "cursor movement, erasing and regions" {
    var cells: [10 * 10]Cell = undefined;
    var term: Emulator = .init(&cells, 10, .{ .width = 10, .height = 4 });
    term.write("aaaa\r\nbbbb\r\ncccc\r\ndddd\x1b[2;3H\x1b[K\x1b[1;2HX\x1b[1P\x1b[1@");
    try expectScreen(&term, "aX a\nbb\ncccc\ndddd");
    term.write("\x1b[2;3r\x1b[3;1H\nnew\x1b[1;1H\x1bM");
    try expectScreen(&term, "aX a\ncccc\nnew\ndddd");
    try testing.expectEqual(0, term.historyRows());
    term.write("\x1b[r\x1b[2;1H\x1b[L\x1b[1;1H\x1b[M\x1b[41m\x1b[4;4H\x1b[1J");
    try expectScreen(&term, "");
    try testing.expect(term.line(3)[0].style.bg.eql(.red));
    term.write("\x1b[m\x1b[H\x1b(0lqk\x1b(B\x1b[2b\x1b]0;tea\x07");
    try expectScreen(&term, "┌─┐kk");
    try testing.expectEqualStrings("tea", term.title());
}

test "half a wide character does not stay" {
    var cells: [6 * 4]Cell = undefined;
    var term: Emulator = .init(&cells, 6, .{ .width = 6, .height = 2 });
    term.write("世界\x1b[1;2Hx");
    try expectScreen(&term, " x界");
    term.write("\x1b[1;4H\x1b[P");
    try expectScreen(&term, " x");
}

test "a full-screen program leaves things as they were" {
    var cells: [8 * 12]Cell = undefined;
    var term: Emulator = .init(&cells, 8, .{ .width = 8, .height = 3 });
    term.write("1\r\n2\r\n3\r\n4$");
    term.write("\x1b[?1049h\x1b[2J\x1b[Hvim\r\n\n\n\nend");
    try expectScreen(&term, "\n\nend");
    try testing.expectEqual(0, term.historyRows());
    term.resize(.{ .width = 6, .height = 5 });
    try expectScreen(&term, "");
    term.write("\x1b[?1049l");
    try expectScreen(&term, "1\n2\n3\n4$");
    try testing.expectEqual(2, term.cursor.x);
    term.resize(.{ .width = 8, .height = 2 });
    try expectScreen(&term, "3\n4$");
    try testing.expectEqual(2, term.historyRows());
}

test "keys, answers and pasted text" {
    var cells: [8 * 4]Cell = undefined;
    var term: Emulator = .init(&cells, 8, .{ .width = 8, .height = 2 });
    try testing.expect(term.sendKey(.{ .code = .up }));
    term.write("\x1b[?1h\x1b[2;3H\x1b[6n");
    _ = term.sendKey(.{ .code = .up });
    _ = term.sendKey(.{ .code = .right, .mods = .{ .ctrl = true } });
    _ = term.sendKey(.{ .code = .{ .char = 'c' }, .mods = .{ .ctrl = true } });
    _ = term.sendKey(.{ .code = .{ .char = 'é' }, .mods = .{ .alt = true } });
    _ = term.sendKey(.{ .code = .{ .f = 5 } });
    try testing.expectEqualStrings("\x1b[A\x1b[2;3R\x1bOA\x1b[1;5C\x03\x1bé\x1b[15~", term.pending());
    term.sent(3);
    try testing.expect(std.mem.startsWith(u8, term.pending(), "\x1b[2;3R"));
    term.sent(term.pending().len);

    try testing.expect(!term.sendMouse(.{ .col = 1, .row = 1, .button = .left, .action = .press }));
    term.write("\x1b[?1000;1006;2004h");
    try testing.expect(term.sendMouse(.{ .col = 1, .row = 1, .button = .left, .action = .press }));
    try testing.expect(term.paste("a\n\x1b[201~b"));
    try testing.expectEqualStrings("\x1b[<0;2;2M\x1b[200~a\r[201~b\x1b[201~", term.pending());
    try testing.expect(!term.paste(&@as([4096]u8, @splat('x'))));
}

test "any bytes are fine" {
    var cells: [12 * 14]Cell = undefined;
    var term: Emulator = .init(&cells, 12, .{ .width = 12, .height = 5 });
    var prng: std.Random.DefaultPrng = .init(7);
    const random = prng.random();
    const parts = [_][]const u8{ "\x1b[", ";", "?", "\x1b", "世", "é", "\x1b]0;", "\x07", "\n", "\r", "\x1b[?1049h", "\x1b[?1049l", "\x1b[2;4r", "65535", "9", "\u{301}", "\x1b(0" };
    for (0..60_000) |i| {
        if (random.boolean()) term.write(parts[random.uintLessThan(usize, parts.len)]) else term.write(&.{random.int(u8)});
        if (random.boolean()) term.write(&.{random.intRangeAtMost(u8, 0x40, 0x7e)});
        if (i % 50 == 0) term.resize(.{ .width = random.uintAtMost(u16, 14), .height = random.uintAtMost(u16, 9) });
        term.sent(term.pending().len);
        try testing.expect(term.cursor.x < term.size.width and term.cursor.y < term.size.height);
        try testing.expect(term.first <= term.top and term.top + term.size.height - term.first <= 14);
    }
}
