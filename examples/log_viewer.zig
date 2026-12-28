//! Follows a log file, or makes up a log when started without one:
//! `zig build example-log_viewer -- /var/log/syslog`.

const std = @import("std");
const zui = @import("zui");

const Level = zui.LogLevel;
const tick_ms = 250;

const Model = struct {
    io: std.Io,
    file: ?std.Io.File = null,
    name: []const u8 = "a made up shop",
    offset: u64 = 0,
    /// The start of a line whose end has not been written yet.
    partial: [4096]u8 = undefined,
    partial_len: usize = 0,

    ring: zui.LogRing,
    log: zui.LogView,
    counts: [std.enums.values(Level).len]u64 = @splat(0),
    /// Lines per tick, for the chart.
    rates: [120]u64 = @splat(0),
    failed: ?anyerror = null,
    ticks: u64 = 0,
    log_area: zui.Rect = .{},

    fn init(self: *Model, io: std.Io, bytes: []u8, entries: []zui.LogEntry) void {
        self.* = .{ .io = io, .ring = .{ .bytes = bytes, .entries = entries }, .log = .{ .ring = &self.ring } };
    }

    /// Starts near the end of a long file.
    fn open(self: *Model, name: []const u8) !void {
        const file = try std.Io.Dir.cwd().openFile(self.io, name, .{});
        self.file = file;
        self.name = name;
        self.offset = try file.length(self.io) -| self.ring.bytes.len / 2;
        try self.readFile(file);
        self.rates = @splat(0);
    }

    fn readFile(self: *Model, file: std.Io.File) !void {
        // Shorter than before means that a new one has been started.
        if (try file.length(self.io) < self.offset) {
            self.offset = 0;
            self.partial_len = 0;
        }
        while (true) {
            const n = try file.readPositionalAll(self.io, self.partial[self.partial_len..], self.offset);
            if (n == 0) return;
            self.offset += n;
            self.partial_len += n;
            var rest: []const u8 = self.partial[0..self.partial_len];
            while (std.mem.indexOfScalar(u8, rest, '\n')) |end| {
                self.add(rest[0..end]);
                rest = rest[end + 1 ..];
            }
            // A line that fills all of it is cut.
            if (rest.len == self.partial.len) {
                self.add(rest);
                rest = "";
            }
            std.mem.copyForwards(u8, &self.partial, rest);
            self.partial_len = rest.len;
        }
    }

    fn add(self: *Model, line: []const u8) void {
        const level = levelOf(line);
        // The view writes the level in front already.
        const word = @tagName(level);
        const named = std.ascii.startsWithIgnoreCase(line, word) and level != .err or std.ascii.startsWithIgnoreCase(line, "error");
        const end = if (named) std.mem.indexOfScalar(u8, line, ' ') orelse 0 else 0;
        self.ring.push(level, std.mem.trimStart(u8, line[end..], " "));
        self.counts[@intFromEnum(level)] += 1;
        self.rates[self.rates.len - 1] += 1;
    }

    fn makeUp(self: *Model) void {
        var prng: std.Random.DefaultPrng = .init(self.ticks);
        const random = prng.random();
        const lines = [_][]const u8{ "INFO order {d} paid", "DEBUG kitchen queue: {d}", "INFO table {d} seated", "WARN order {d} is late", "ERROR printer {d} has no paper" };
        for (0..random.uintLessThan(usize, 4)) |_| {
            var scratch: [80]u8 = undefined;
            const number = random.uintLessThan(u16, 90);
            const line = switch (random.weightedIndex(u8, &.{ 8, 5, 6, 2, 1 })) {
                inline 0...4 => |i| std.fmt.bufPrint(&scratch, lines[i], .{number}) catch unreachable,
                else => unreachable,
            };
            self.add(line);
        }
    }

    pub fn update(self: *Model, event: zui.Event) zui.Cmd {
        switch (event) {
            .key => |key| {
                if (key.matches('c', .{ .ctrl = true })) return .quit;
                if (self.log.handleKey(key, self.log_area)) return .none;
                if (key.code != .char) return .none;
                switch (key.code.char) {
                    'q' => return .quit,
                    '1'...'5' => |c| self.log.min_level = @enumFromInt(c - '1'),
                    else => {},
                }
            },
            .mouse => |mouse| _ = self.log.handleMouse(mouse, self.log_area),
            .tick => {
                self.ticks += 1;
                std.mem.copyForwards(u64, self.rates[0 .. self.rates.len - 1], self.rates[1..]);
                self.rates[self.rates.len - 1] = 0;
                if (self.file) |file| {
                    self.failed = if (self.readFile(file)) |_| null else |err| err;
                } else self.makeUp();
            },
            else => {},
        }
        return .none;
    }

    pub fn view(self: *Model, frame: *zui.Frame) void {
        const buf = frame.buffer;
        const rows = zui.areas(4, frame.area, .vertical, .{ .{ .length = 1 }, .{ .length = 3 }, .fill, .{ .length = 1 } }, .{});

        const warnings = self.counts[@intFromEnum(Level.warn)];
        const errors = self.counts[@intFromEnum(Level.err)];
        var x = buf.setString(rows[0].x, rows[0].y, self.name, rows[0].width, zui.Style.default.withBold()) +| 1;
        for ([_]zui.Badge{
            .{ .label = "warnings", .count = warnings, .level = .warning },
            .{ .label = "errors", .count = errors, .level = .danger },
        }) |badge| {
            if (badge.count.? == 0) continue;
            badge.render(rows[0].intersection(.init(x, rows[0].y, badge.width(), 1)), buf);
            x +|= badge.width() + 1;
        }
        if (self.failed) |err| _ = buf.setString(x, rows[0].y, @errorName(err), rows[0].right() -| x, zui.Style.default.withFg(.red));

        const shown = @min(self.rates.len, rows[1].width);
        (zui.Sparkline{ .data = self.rates[self.rates.len - shown ..], .style = zui.Style.default.withFg(.blue) }).render(rows[1], buf);

        self.log_area = rows[2];
        self.log.render(rows[2], buf);

        var scratch: [32]u8 = undefined;
        (zui.KeyHints{ .hints = &.{
            .{ .key = "/", .description = "search" },
            .{ .key = "1-5", .description = std.fmt.bufPrint(&scratch, "from {s}", .{@tagName(self.log.min_level)}) catch "" },
            .{ .key = "End", .description = if (self.log.follow) "following" else "follow" },
            .{ .key = "q", .description = "quit" },
        } }).render(rows[3], buf);
    }
};

/// The first word that names a level.
fn levelOf(line: []const u8) Level {
    const names = [_]struct { []const u8, Level }{
        .{ "error", .err }, .{ "fatal", .err },   .{ "critical", .err }, .{ "warning", .warn }, .{ "warn", .warn },
        .{ "info", .info }, .{ "notice", .info }, .{ "debug", .debug },  .{ "trace", .trace },
    };
    var words = std.mem.tokenizeAny(u8, line, " \t[]():=\"<>|,");
    while (words.next()) |word| {
        for (names) |entry| if (std.ascii.eqlIgnoreCase(word, entry[0])) return entry[1];
    }
    return .info;
}

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    const args = try init.minimal.args.toSlice(arena);
    var model: Model = undefined;
    model.init(init.io, try arena.alloc(u8, 4 << 20), try arena.alloc(zui.LogEntry, 50_000));
    if (args.len > 1) try model.open(args[1]);
    defer if (model.file) |file| file.close(init.io);
    try zui.run(Model, &model, .{ .allocator = init.gpa, .io = init.io, .tick_ms = tick_ms, .mouse = true, .colors = .detect(init.environ_map) });
}

const testing = std.testing;

test "it follows a file, and starts over with a new one" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var file = try tmp.dir.createFile(testing.io, "a.log", .{ .read = true });
    defer file.close(testing.io);
    var bytes: [2048]u8 = undefined;
    var entries: [32]zui.LogEntry = undefined;
    var model: Model = undefined;
    model.init(testing.io, &bytes, &entries);
    model.file = file;
    var h = try zui.testing.Harness(Model).init(testing.allocator, &model, 50, 12);
    defer h.deinit();

    try file.writeStreamingAll(testing.io, "[info] started\n2027-01-01 WARN: hot\nERR");
    _ = h.tick();
    try h.expectVisible("started");
    try h.expectVisible("warnings 1");
    try h.expectNotVisible("ERR");
    try file.writeStreamingAll(testing.io, "OR no paper\n");
    _ = h.tick();
    try h.expectVisible("ERROR no paper");
    try h.expectVisible("errors 1");
    try h.send("5");
    try h.expectNotVisible("started");

    try file.setLength(testing.io, 0);
    try file.writePositionalAll(testing.io, "error again\n", 0);
    _ = h.tick();
    try h.expectVisible("ERROR again");
    try h.expectVisible("errors 2");
}

test "levels are found in common formats" {
    try testing.expectEqual(.err, levelOf("2027-03-01T10:00:00Z level=error msg=\"no paper\""));
    try testing.expectEqual(.warn, levelOf("<Warning> disk"));
    try testing.expectEqual(.info, levelOf("the errors page"));
}
