//! `LogView`: the last lines of a log, by level, with a filter.
//!
//! The lines live in a `LogRing`, in memory you give it. When that is full
//! the oldest go:
//!
//! ```zig
//! var bytes: [64 * 1024]u8 = undefined;
//! var entries: [1000]zui.LogEntry = undefined;
//! var ring: zui.LogRing = .{ .bytes = &bytes, .entries = &entries };
//! ring.push(.info, "listening on :8080");
//! ```

const Filter = @import("../filter.zig").Filter;
const Viewport = @import("../viewport.zig").Viewport;
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Content = rich.Content;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const LogLevel = enum {
    trace,
    debug,
    info,
    warn,
    err,

    pub fn from(level: std.log.Level) LogLevel {
        return switch (level) {
            inline else => |l| @field(LogLevel, @tagName(l)),
        };
    }
};

pub const LogEntry = struct {
    level: LogLevel,
    start: usize,
    len: usize,
};

/// A fixed number of lines, numbered from 0 as they come in.
pub const LogRing = struct {
    /// Holds the text. A longer line than this is cut.
    bytes: []u8,
    /// Holds one element per line.
    entries: []LogEntry,
    /// The oldest line still there, and the next one to come.
    first: u64 = 0,
    next: u64 = 0,
    write: usize = 0,

    /// Adds text, one entry per line of it.
    pub fn push(self: *LogRing, level: LogLevel, content: []const u8) void {
        var lines = std.mem.splitScalar(u8, std.mem.trimEnd(u8, content, "\r\n"), '\n');
        while (lines.next()) |line| self.pushLine(level, std.mem.trimEnd(u8, line, "\r"));
    }

    fn pushLine(self: *LogRing, level: LogLevel, whole: []const u8) void {
        if (self.entries.len == 0) return;
        const line = if (whole.len > self.bytes.len) whole[0..text.prevBoundary(whole, self.bytes.len + 1)] else whole;
        if (self.next - self.first == self.entries.len) self.first += 1;
        if (self.write + line.len > self.bytes.len) {
            // Start over at the front. What is behind here is the oldest.
            while (self.first < self.next and self.slot(self.first).start >= self.write) self.first += 1;
            self.write = 0;
        }
        const end = self.write + line.len;
        while (self.first < self.next) {
            const oldest = self.slot(self.first);
            if (oldest.start >= end or oldest.start + @max(oldest.len, 1) <= self.write) break;
            self.first += 1;
        }
        @memcpy(self.bytes[self.write..end], line);
        self.slot(self.next).* = .{ .level = level, .start = self.write, .len = line.len };
        self.write = end;
        self.next += 1;
    }

    pub fn clear(self: *LogRing) void {
        self.first = self.next;
        self.write = 0;
    }

    fn slot(self: *const LogRing, number: u64) *LogEntry {
        return &self.entries[@intCast(number % self.entries.len)];
    }

    pub const Line = struct { level: LogLevel, text: []const u8 };

    /// The line with this number, or null when it is gone or yet to come.
    pub fn get(self: *const LogRing, number: u64) ?Line {
        if (number < self.first or number >= self.next) return null;
        const entry = self.slot(number);
        return .{ .level = entry.level, .text = self.bytes[entry.start..][0..entry.len] };
    }
};

pub const LogView = struct {
    ring: *const LogRing,
    /// Lines below this level are hidden.
    min_level: LogLevel = .trace,
    filter: Filter = .{},
    /// Whether keys go to the filter. `/` starts that.
    searching: bool = false,
    /// Stay at the end as lines come in.
    follow: bool = true,
    /// Number of the line at the top, while not following.
    top: u64 = 0,
    focused: bool = true,
    /// Write the level before each line.
    show_level: bool = true,
    style: Style = .{},
    debug_style: Style = Style.default.withDim(),
    info_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    error_style: Style = Style.default.withFg(.red).withBold(),
    match_style: Style = Style.default.withReverse(),
    help_style: Style = Style.default.withDim(),

    fn shows(self: *const LogView, number: u64) bool {
        const line = self.ring.get(number) orelse return false;
        return @intFromEnum(line.level) >= @intFromEnum(self.min_level) and self.filter.matches(line.text);
    }

    fn hasFilterRow(self: *const LogView) bool {
        return self.searching or self.filter.len > 0;
    }

    fn body(self: *const LogView, area: Rect) Rect {
        const used: u16 = if (self.hasFilterRow() and area.height > 1) 1 else 0;
        return .init(area.x, area.y, area.width, area.height - used);
    }

    /// The line `n` shown lines above `from`, or the first one shown.
    fn above(self: *const LogView, from: u64, n: usize) u64 {
        var at = from;
        var found = from;
        var left = n;
        while (left > 0 and at > self.ring.first) {
            at -= 1;
            if (!self.shows(at)) continue;
            found = at;
            left -= 1;
        }
        return found;
    }

    fn below(self: *const LogView, from: u64, n: usize) u64 {
        var at = from;
        var found = from;
        var left = n;
        while (left > 0 and at + 1 < self.ring.next) {
            at += 1;
            if (!self.shows(at)) continue;
            found = at;
            left -= 1;
        }
        return found;
    }

    /// The top line that still fills the window.
    fn lastTop(self: *const LogView, height: u16) u64 {
        return self.above(self.ring.next, height);
    }

    fn currentTop(self: *const LogView, height: u16) u64 {
        const last = self.lastTop(height);
        return if (self.follow) last else @min(@max(self.top, self.ring.first), last);
    }

    /// Lines that the level and the filter let through.
    pub fn count(self: *const LogView) usize {
        var n: usize = 0;
        var at = self.ring.first;
        while (at < self.ring.next) : (at += 1) n += @intFromBool(self.shows(at));
        return n;
    }

    /// Up, Down, paging, Home and End scroll, and going to the end follows
    /// it again. `/` types a filter, Enter keeps it and Escape drops it.
    /// Returns whether the key was consumed.
    pub fn handleKey(self: *LogView, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.is(.escape) and self.hasFilterRow()) {
            self.searching = false;
            self.filter.clear();
            return true;
        }
        if (self.searching) {
            if (key.is(.enter)) {
                self.searching = false;
                return true;
            }
            if (self.filter.handleKey(key)) return true;
        } else if (key.matches('/', .{})) {
            self.searching = true;
            return true;
        }
        const height = @max(self.body(area).height, 1);
        const top = self.currentTop(height);
        self.scrollTo(switch (Viewport.Move.fromKey(key) orelse return false) {
            .up => self.above(top, 1),
            .down => self.below(top, 1),
            .page_up => self.above(top, height),
            .page_down => self.below(top, height),
            .first => self.ring.first,
            .last => self.ring.next,
        }, height);
        return true;
    }

    fn scrollTo(self: *LogView, top: u64, height: u16) void {
        const last = self.lastTop(height);
        self.top = @min(top, last);
        self.follow = top >= last;
    }

    /// The wheel scrolls. Returns whether the event was consumed.
    pub fn handleMouse(self: *LogView, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position())) return false;
        const height = @max(self.body(area).height, 1);
        const top = self.currentTop(height);
        switch (event.action) {
            .scroll_up => self.scrollTo(self.above(top, MouseEvent.scroll_step), height),
            .scroll_down => self.scrollTo(self.below(top, MouseEvent.scroll_step), height),
            else => return false,
        }
        return true;
    }

    fn levelStyle(self: LogView, level: LogLevel) Style {
        return switch (level) {
            .trace, .debug => self.debug_style,
            .info => self.info_style,
            .warn => self.warning_style,
            .err => self.error_style,
        };
    }

    pub fn render(self: LogView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const rows = self.body(area);
        var y = rows.y;
        var at = self.currentTop(rows.height);
        while (at < self.ring.next and y < rows.bottom()) : (at += 1) {
            if (!self.shows(at)) continue;
            const line = self.ring.get(at).?;
            var x = area.x;
            if (self.show_level) {
                const name = switch (line.level) {
                    .trace => "TRACE ",
                    .debug => "DEBUG ",
                    .info => "INFO  ",
                    .warn => "WARN  ",
                    .err => "ERROR ",
                };
                x = buf.setString(x, y, name, area.width, self.levelStyle(line.level).over(self.style));
            }
            self.renderText(.init(x, y, area.right() - x, 1), line.text, buf);
            y += 1;
        }
        if (rows.height == area.height) return;
        const row = rows.bottom();
        var x = buf.setString(area.x, row, "/", area.width, self.help_style);
        x = buf.setString(x, row, self.filter.text(), area.right() - x, self.style);
        if (self.searching and x < area.right()) x += buf.setCell(x, row, " ", self.match_style);
        var scratch: [32]u8 = undefined;
        const shown = std.fmt.bufPrint(&scratch, "{d} of {d}", .{ self.count(), self.ring.next - self.ring.first }) catch unreachable;
        const w = text.width(shown);
        if (x + 1 + w <= area.right()) _ = buf.setString(area.right() - w, row, shown, w, self.help_style);
    }

    /// The text of a line, with what the filter found.
    fn renderText(self: LogView, area: Rect, line: []const u8, buf: *Buffer) void {
        var x = area.x;
        var rest = line;
        const needle = self.filter.text();
        while (needle.len > 0 and x < area.right()) {
            const at = std.ascii.indexOfIgnoreCase(rest, needle) orelse break;
            x = buf.setString(x, area.y, rest[0..at], area.right() - x, self.style);
            x = buf.setString(x, area.y, rest[at..][0..needle.len], area.right() - x, self.match_style.over(self.style));
            rest = rest[at + needle.len ..];
        }
        _ = buf.setString(x, area.y, rest, area.right() - x, self.style);
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "the ring keeps the newest lines whole" {
    var bytes: [16]u8 = undefined;
    var entries: [4]LogEntry = undefined;
    var ring: LogRing = .{ .bytes = &bytes, .entries = &entries };
    ring.push(.info, "one\ntwo\n");
    ring.push(.err, "a line that is far too long");
    try testing.expectEqualStrings("a line that is f", ring.get(2).?.text);
    try testing.expectEqual(2, ring.first);

    var random: std.Random.DefaultPrng = .init(2);
    for (0..3000) |i| {
        const line = [_]u8{@intCast('a' + i % 26)} ** 9;
        ring.push(.info, line[0..random.random().uintAtMost(usize, 9)]);
        // Every line that is left has only its own letter, and the newest
        // two always fit unless they are long.
        var letters: usize = 0;
        for (ring.first..ring.next) |number| {
            const kept = ring.get(number).?.text;
            letters += kept.len;
            for (kept) |c| try testing.expectEqual('a' + (number - 3) % 26, c);
        }
        try testing.expect(letters <= bytes.len and ring.next - ring.first <= entries.len);
        try testing.expect(ring.first < ring.next);
    }
}

test "levels, a filter and following the end" {
    var bytes: [256]u8 = undefined;
    var entries: [16]LogEntry = undefined;
    var ring: LogRing = .{ .bytes = &bytes, .entries = &entries };
    var view: LogView = .{ .ring = &ring };
    const area: Rect = .init(0, 0, 22, 2);
    ring.push(.debug, "cache warm");
    ring.push(.info, "listening");
    ring.push(.warn, "slow query");
    ring.push(.err, "query failed");
    try expectRender(testing.allocator, 22, 2, view, "WARN  slow query\nERROR query failed");
    try testing.expect(view.handleKey(.{ .code = .up }, area));
    ring.push(.info, "retry");
    try expectRender(testing.allocator, 22, 2, view, "INFO  listening\nWARN  slow query");
    _ = view.handleKey(.{ .code = .end }, area);
    try testing.expect(view.follow);
    view.min_level = .warn;
    try testing.expectEqual(2, view.count());

    for ([_]Key.Code{ .{ .char = '/' }, .{ .char = 'Q' }, .{ .char = 'U' }, .enter }) |code| try testing.expect(view.handleKey(.{ .code = code }, area));
    try expectRender(testing.allocator, 22, 3, view, "WARN  slow query\nERROR query failed\n/QU             2 of 5");
    try testing.expect(view.handleKey(.{ .code = .escape }, area));
    try testing.expect(!view.handleKey(.{ .code = .escape }, area));
    view.min_level = .trace;
    try testing.expect(view.handleMouse(.{ .col = 0, .row = 0, .button = .none, .action = .scroll_up }, area));
    try testing.expectEqual(0, view.top);
    ring.clear();
    try expectRender(testing.allocator, 22, 2, view, "");
}
