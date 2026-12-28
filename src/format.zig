//! Short forms of durations, sizes and numbers. Each writes into `out` and
//! returns the part it used. 32 bytes are always enough.

const std = @import("std");

fn print(out: []u8, comptime fmt: []const u8, args: anytype) []const u8 {
    return std.fmt.bufPrint(out, fmt, args) catch out[0..0];
}

/// `850ms`, `12s`, `1m 05s`, `2h 03m` or `3d 04h`.
pub fn duration(ms: u64, out: []u8) []const u8 {
    const s = ms / 1000;
    if (s == 0) return print(out, "{d}ms", .{ms});
    if (s < 60) return print(out, "{d}s", .{s});
    if (s < 3600) return print(out, "{d}m {d:0>2}s", .{ s / 60, s % 60 });
    if (s < 86400) return print(out, "{d}h {d:0>2}m", .{ s / 3600, s / 60 % 60 });
    return print(out, "{d}d {d:0>2}h", .{ s / 86400, s / 3600 % 24 });
}

/// `512 B`, `1.5 KiB`, `20 GiB`.
pub fn size(bytes: u64, out: []u8) []const u8 {
    if (bytes < 1024) return print(out, "{d} B", .{bytes});
    const units = [_][]const u8{ "KiB", "MiB", "GiB", "TiB", "PiB", "EiB" };
    var value = @as(f64, @floatFromInt(bytes)) / 1024;
    var unit: usize = 0;
    // 1023.95 would round to 1024.0.
    while (value >= 1023.95 and unit + 1 < units.len) : (unit += 1) value /= 1024;
    if (value < 9.95) return print(out, "{d:.1} {s}", .{ value, units[unit] });
    return print(out, "{d:.0} {s}", .{ value, units[unit] });
}

/// `950`, `1.2k`, `35M`. Negative numbers keep their sign.
pub fn compact(value: f64, out: []u8) []const u8 {
    if (!std.math.isFinite(value)) return print(out, "{d}", .{value});
    const units = [_][]const u8{ "", "k", "M", "G", "T", "P", "E" };
    var v = @abs(value);
    var unit: usize = 0;
    while (v >= 999.5 and unit + 1 < units.len) : (unit += 1) v /= 1000;
    const sign = if (value < 0) "-" else "";
    const tenths = @round(v * 10);
    if (v < 9.95 and @mod(tenths, 10) != 0) return print(out, "{s}{d:.1}{s}", .{ sign, v, units[unit] });
    if (v >= 1e6) return print(out, "{e:.1}", .{value});
    return print(out, "{s}{d:.0}{s}", .{ sign, v, units[unit] });
}

/// A round step, 1, 2 or 5 times a power of ten, that divides `span` into
/// at most `count` parts.
pub fn niceStep(span: f64, count: u16) f64 {
    if (!(span > 0) or !std.math.isFinite(span)) return 1;
    const raw = span / @as(f64, @floatFromInt(@max(count, 1)));
    const power = std.math.pow(f64, 10, @floor(std.math.log10(raw)));
    if (power == 0) return 1;
    for ([_]f64{ 1, 2, 5 }) |m| {
        if (m * power >= raw * 0.999999) return m * power;
    }
    return 10 * power;
}

/// `value` with as many decimals as the steps between ticks need.
pub fn tick(value: f64, step: f64, out: []u8) []const u8 {
    if (@abs(value) >= 1e6 or (step < 1e-6 and value != 0)) return compact(value, out);
    var decimals: u8 = 0;
    var s = step;
    while (decimals < 6 and @abs(s - @round(s)) > 1e-6 * s) : (decimals += 1) s *= 10;
    const shown = if (@abs(value) < step * 1e-6) 0 else value;
    return switch (decimals) {
        inline 0...6 => |d| print(out, std.fmt.comptimePrint("{{d:.{d}}}", .{d}), .{shown}),
        else => unreachable,
    };
}

test "durations, sizes and numbers" {
    var out: [32]u8 = undefined;
    const eq = std.testing.expectEqualStrings;
    try eq("0ms", duration(0, &out));
    try eq("59s", duration(59_999, &out));
    try eq("1m 05s", duration(65_000, &out));
    try eq("2h 03m", duration(7_380_000, &out));
    try eq("1d 01h", duration(90_000_000, &out));
    try eq("1023 B", size(1023, &out));
    try eq("1.5 KiB", size(1536, &out));
    try eq("1.0 MiB", size(1024 * 1024 - 1, &out));
    try eq("16 EiB", size(std.math.maxInt(u64), &out));
    try eq("950", compact(950, &out));
    try eq("-1.2k", compact(-1234, &out));
    try eq("1M", compact(999_999, &out));
    try eq("0.5", compact(0.5, &out));
    try eq("0.25", tick(0.25, 0.05, &out));
    try eq("-3", tick(-3, 1, &out));
    try std.testing.expectEqual(20, niceStep(100, 5));
    try std.testing.expectEqual(25, 5 * niceStep(22, 5));
    try std.testing.expectEqual(1, niceStep(0, 5));
    _ = compact(1e300, &out);
    _ = tick(1e-9, 1e-9, &out);
}
