//! Bytes written and time taken per frame, for every widget. Fails when a
//! frame that changed nothing writes anything, or when one key press writes
//! far more than drawing the screen again would.

const std = @import("std");
const samples = @import("samples");
const zui = @import("zui");

const Buffer = zui.Buffer;

const width = 120;
const height = 40;
const rounds = 200;

const Screen = struct {
    shown: Buffer,
    next: Buffer,
    renderer: zui.Renderer = .{},
    out: []u8,

    fn frame(self: *Screen) !usize {
        var w: std.Io.Writer = .fixed(self.out);
        try self.renderer.write(&w, &self.next, &self.shown, null);
        std.mem.swap(Buffer, &self.shown, &self.next);
        return w.end;
    }
};

fn micros(io: std.Io, start: std.Io.Timestamp, n: u64) f64 {
    const spent: f64 = @floatFromInt(start.durationTo(.now(io, .awake)).toNanoseconds());
    return spent / 1000 / @as(f64, @floatFromInt(n));
}

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    var out_buf: [16 * 1024]u8 = undefined;
    var stdout: std.Io.File.Writer = .init(.stdout(), init.io, &out_buf);
    const w = &stdout.interface;
    try w.print("{d}x{d} cells, times in microseconds\n\n{s:<20}{s:>10}{s:>10}{s:>10}{s:>10}{s:>10}\n", .{ width, height, "", "first", "same", "a key", "draw", "write" });
    var failed = false;
    var total: [3]usize = @splat(0);
    var times: [2]f64 = @splat(0);
    for (samples.all) |sample| {
        var screen: Screen = .{
            .shown = try .init(arena, .init(0, 0, width, height)),
            .next = try .init(arena, .init(0, 0, width, height)),
            .out = try arena.alloc(u8, 1 << 20),
        };
        defer {
            screen.shown.deinit();
            screen.next.deinit();
            arena.free(screen.out);
        }
        var stage: samples.Stage = .{ .arena = arena, .io = init.io, .buf = &screen.next, .area = screen.next.area, .name = sample.name };
        var bytes: [3]usize = @splat(0);

        try stage.run(sample, null);
        bytes[0] = try screen.frame();
        var spent: [2]f64 = @splat(0);
        var start: std.Io.Timestamp = .now(init.io, .awake);
        for (0..rounds) |_| {
            screen.next.reset();
            try stage.run(sample, null);
        }
        spent[0] = micros(init.io, start, rounds);
        start = .now(init.io, .awake);
        for (0..rounds) |_| bytes[1] += try screen.frame();
        spent[1] = micros(init.io, start, rounds);

        // The first key that the widget takes.
        for ([_]zui.Key.Code{ .down, .right, .enter, .{ .char = 'a' } }) |code| {
            screen.next.reset();
            try stage.run(sample, .{ .key = .{ .code = code } });
            bytes[2] = try screen.frame();
            if (bytes[2] > 0) break;
        }

        try w.print("{s:<20}{d:>10}{d:>10}{d:>10}{d:>10.1}{d:>10.1}\n", .{ sample.name, bytes[0], bytes[1], bytes[2], spent[0], spent[1] });
        if (bytes[1] > 0) {
            try w.print("  ^ wrote {d} bytes for frames without a change\n", .{bytes[1]});
            failed = true;
        }
        // What moves is erased in one place and drawn in another.
        if (bytes[2] > 2 * bytes[0] + 200) {
            try w.print("  ^ a key wrote more than twice the whole frame\n", .{});
            failed = true;
        }
        for (&total, bytes) |*sum, n| sum.* += n;
        for (&times, spent) |*sum, n| sum.* += n;
    }
    const n: f64 = @floatFromInt(samples.all.len);
    try w.print("\n{s:<20}{d:>10}{d:>10}{d:>10}{d:>10.1}{d:>10.1}\n", .{ "average", total[0] / samples.all.len, total[1] / samples.all.len, total[2] / samples.all.len, times[0] / n, times[1] / n });
    try w.flush();
    if (failed) std.process.exit(1);
}
