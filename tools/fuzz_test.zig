//! Random sizes and random input for every widget. Nothing may panic, and
//! nothing may draw outside its area.

const std = @import("std");
const samples = @import("samples");
const zui = @import("zui");

const Buffer = zui.Buffer;
const Rect = zui.Rect;
const testing = std.testing;

const margin = 3;
const marked = "¤";

/// A sample in the middle of a buffer whose other cells are marked.
const Trial = struct {
    arena: std.heap.ArenaAllocator,
    buf: Buffer,
    stage: samples.Stage,
    sample: samples.Sample,

    fn init(self: *Trial, sample: samples.Sample, width: u16, height: u16) !void {
        self.arena = .init(testing.allocator);
        self.sample = sample;
        self.buf = try .init(testing.allocator, .init(0, 0, width + 2 * margin, height + 2 * margin));
        self.stage = .{ .arena = self.arena.allocator(), .io = testing.io, .buf = &self.buf, .area = .{}, .name = sample.name };
        self.place(width, height);
    }

    fn deinit(self: *Trial) void {
        self.arena.deinit();
        self.buf.deinit();
    }

    fn place(self: *Trial, width: u16, height: u16) void {
        self.stage.area = .init(margin, margin, width, height);
    }

    fn run(self: *Trial, event: ?zui.Event) !void {
        const area = self.stage.area;
        try self.buf.resize(.init(0, 0, area.width + 2 * margin, area.height + 2 * margin));
        self.buf.fill(self.buf.area, marked, .{});
        try self.stage.run(self.sample, event);
        for (0..self.buf.area.height) |y| for (0..self.buf.area.width) |x| {
            const at: zui.Position = .{ .x = @intCast(x), .y = @intCast(y) };
            if (area.contains(at)) continue;
            const cell = self.buf.getCell(at.x, at.y);
            if (std.mem.eql(u8, cell.bytes(), marked) and cell.style.eql(.{})) continue;
            std.debug.print("{s} at {d}x{d} drew \"{s}\" at column {d}, row {d}\n", .{ self.sample.name, area.width, area.height, cell.bytes(), @as(i32, at.x) - margin, @as(i32, at.y) - margin });
            return error.DrewOutside;
        };
    }
};

test "every widget draws at every size, and only in its area" {
    var failed: usize = 0;
    for (samples.all) |sample| {
        sizes: for ([_]u16{ 0, 1, 2, 3, 4, 5, 7, 10, 16, 27, 50, 90 }) |width| {
            for ([_]u16{ 0, 1, 2, 3, 4, 6, 9, 15, 30 }) |height| {
                var trial: Trial = undefined;
                try trial.init(sample, width, height);
                defer trial.deinit();
                trial.run(null) catch |err| switch (err) {
                    error.DrewOutside => {
                        failed += 1;
                        break :sizes;
                    },
                    else => return err,
                };
            }
        }
    }
    try testing.expectEqual(0, failed);
}

test "every widget draws the same frame twice" {
    for (samples.all) |sample| {
        var trial: Trial = undefined;
        try trial.init(sample, sample.size.width, sample.size.height);
        defer trial.deinit();
        try trial.run(null);
        const before = try testing.allocator.dupe(zui.Cell, trial.buf.cells);
        defer testing.allocator.free(before);
        try trial.run(null);
        for (before, trial.buf.cells) |a, b| if (!a.eql(b)) {
            std.debug.print("{s} changed by itself\n", .{sample.name});
            return error.Changed;
        };
    }
}

fn randomKey(random: std.Random) zui.Key {
    const letters = "abcdnopqrtuxyz0123456789/?.,-+ [](){}\"'\\";
    const code: zui.Key.Code = switch (random.uintLessThan(u8, 24)) {
        0...6 => .{ .char = letters[random.uintLessThan(usize, letters.len)] },
        7 => .{ .char = ([_]u21{ 'é', '世', 0x1f642, 0x301, 0x200d, 0x7f, 1, 0x5d0, 0x627, 0x661 })[random.uintLessThan(usize, 10)] },
        8, 9 => .up,
        10, 11 => .down,
        12, 13 => .left,
        14, 15 => .right,
        16 => .home,
        17 => .end,
        18 => .page_up,
        19 => .page_down,
        20 => .enter,
        21 => if (random.boolean()) .tab else .escape,
        22 => .backspace,
        else => if (random.boolean()) .delete else .{ .f = random.intRangeAtMost(u8, 1, 12) },
    };
    const plain = random.uintLessThan(u8, 4) != 0;
    return .{ .code = code, .mods = if (plain) .{} else @bitCast(random.int(u3)) };
}

fn randomEvent(random: std.Random, area: Rect) zui.Event {
    if (random.uintLessThan(u8, 3) != 0) return .{ .key = randomKey(random) };
    return .{ .mouse = .{
        .col = random.uintAtMost(u16, area.right() + margin),
        .row = random.uintAtMost(u16, area.bottom() + margin),
        .button = random.enumValue(zui.MouseEvent.Button),
        .action = random.enumValue(zui.MouseEvent.Action),
        .mods = if (random.uintLessThan(u8, 5) == 0) @bitCast(random.int(u3)) else .{},
    } };
}

test "no state is shown by color alone" {
    var failed: usize = 0;
    for (samples.all) |sample| {
        var trial: Trial = undefined;
        try trial.init(sample, sample.size.width, sample.size.height);
        defer trial.deinit();
        try trial.run(null);
        const subject = trial.stage.subject orelse continue;
        const before = try testing.allocator.dupe(zui.Cell, trial.buf.cells);
        defer testing.allocator.free(before);
        for (subject.options) |option| {
            // It is meant to be outside.
            if (std.mem.eql(u8, option.name, "shadow")) continue;
            const count: i64 = switch (option.kind) {
                .flag => 2,
                .choice => |names| @intCast(names.len),
                .number => continue,
            };
            const was = option.get(subject.pointer);
            defer option.set(subject.pointer, was);
            for (0..@intCast(count)) |to| {
                option.set(subject.pointer, @intCast(to));
                try trial.run(null);
                var colors = false;
                var others = false;
                for (before, trial.buf.cells) |a, b| {
                    colors = colors or !a.style.fg.eql(b.style.fg) or !a.style.bg.eql(b.style.bg);
                    others = others or !std.mem.eql(u8, a.bytes(), b.bytes()) or a.style.mods != b.style.mods;
                }
                if (!colors or others) continue;
                std.debug.print("{s}.{s} changes nothing but colors\n", .{ sample.name, option.name });
                failed += 1;
            }
        }
    }
    try testing.expectEqual(0, failed);
}

test "every widget takes any input" {
    var failed: usize = 0;
    samples: for (samples.all, 0..) |sample, n| {
        var prng: std.Random.DefaultPrng = .init(n);
        const random = prng.random();
        for (0..4) |_| {
            var trial: Trial = undefined;
            try trial.init(sample, sample.size.width, sample.size.height);
            defer trial.deinit();
            try trial.run(null);
            for (0..150) |i| {
                // Options change too, and so does the size.
                if (i % 7 == 0) if (trial.stage.subject) |subject| if (subject.options.len > 0) {
                    const option = subject.options[random.uintLessThan(usize, subject.options.len)];
                    // A shadow is meant to be outside.
                    if (!std.mem.eql(u8, option.name, "shadow")) option.set(subject.pointer, switch (option.kind) {
                        .flag => random.uintLessThan(u8, 2),
                        .choice => |names| random.uintLessThan(u8, @intCast(names.len)),
                        .number => |range| random.intRangeAtMost(i64, range.min, range.max),
                    });
                };
                if (i % 25 == 24) trial.place(random.uintAtMost(u16, 60), random.uintAtMost(u16, 20));
                const event = randomEvent(random, trial.stage.area);
                trial.run(event) catch |err| switch (err) {
                    error.DrewOutside => {
                        failed += 1;
                        continue :samples;
                    },
                    else => return err,
                };
            }
        }
    }
    try testing.expectEqual(0, failed);
}

test "every widget takes any numbers" {
    var failed: usize = 0;
    samples: for (samples.all, 0..) |sample, n| {
        var prng: std.Random.DefaultPrng = .init(n);
        const random = prng.random();
        for (0..60) |_| {
            var trial: Trial = undefined;
            try trial.init(sample, sample.size.width, sample.size.height);
            defer trial.deinit();
            trial.stage.scramble = random;
            for (0..8) |i| {
                const event = if (i == 0) null else randomEvent(random, trial.stage.area);
                trial.run(event) catch |err| switch (err) {
                    error.DrewOutside => {
                        failed += 1;
                        continue :samples;
                    },
                    else => return err,
                };
            }
        }
    }
    try testing.expectEqual(0, failed);
}

test "any bytes from the terminal are read" {
    var prng: std.Random.DefaultPrng = .init(141);
    const random = prng.random();
    var decoder: zui.event.Decoder = .init(testing.allocator);
    defer decoder.deinit();
    const parts = [_][]const u8{ "\x1b[", "\x1b[<", "\x1b", "\x1bO", ";", "M", "m", "~", "u", "99999999999", "\x1b[200~", "\x1b[201~", "\x1b]", "\x07", "é", "\xf0\x9f" };
    for (0..30_000) |_| {
        const space = decoder.space();
        const chunk: []const u8 = if (random.boolean()) parts[random.uintLessThan(usize, parts.len)] else &.{random.int(u8)};
        const n = @min(chunk.len, space.len);
        @memcpy(space[0..n], chunk[0..n]);
        decoder.added(n);
        while (try decoder.next()) |_| {}
        if (random.uintLessThan(u8, 20) == 0) _ = decoder.flush();
    }
}

test "every widget has a sample" {
    @setEvalBranchQuota(400_000);
    var missing: usize = 0;
    inline for (comptime std.meta.declarations(zui.widget)) |decl| {
        const T = @field(zui.widget, decl.name);
        if (@TypeOf(T) != type or @typeInfo(T) != .@"struct" or !@hasDecl(T, "render")) continue;
        for (samples.all) |sample| {
            if (std.mem.eql(u8, sample.name, decl.name)) break;
        } else {
            std.debug.print("{s} has no sample\n", .{decl.name});
            missing += 1;
        }
    }
    try testing.expectEqual(0, missing);
}
