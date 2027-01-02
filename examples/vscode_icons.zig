//! The icons of the activity bar in `vscode.zig`, drawn as smooth outlines.

const std = @import("std");

/// Width and height in pixels.
pub const size = 64;
pub const Pixels = [size * size * 4]u8;

pub const Icon = enum { files, search, git, layers, outline, gear };

const Point = [2]f32;
const Shape = union(enum) {
    /// Lines from point to point.
    path: []const Point,
    circle: struct { center: Point, radius: f32 },
};

/// On a grid of 24 by 24.
fn shapes(icon: Icon) []const Shape {
    return switch (icon) {
        .files => &.{
            .{ .path = &.{ .{ 9, 2.5 }, .{ 16, 2.5 }, .{ 20.5, 7 }, .{ 20.5, 17 }, .{ 9, 17 }, .{ 9, 2.5 } } },
            .{ .path = &.{ .{ 15.5, 2.5 }, .{ 15.5, 7.5 }, .{ 20.5, 7.5 } } },
            .{ .path = &.{ .{ 9, 7 }, .{ 3.5, 7 }, .{ 3.5, 21.5 }, .{ 15, 21.5 }, .{ 15, 17 } } },
        },
        .search => &.{
            .{ .circle = .{ .center = .{ 10, 10 }, .radius = 6.8 } },
            .{ .path = &.{ .{ 15, 15 }, .{ 21.3, 21.3 } } },
        },
        .git => &.{
            .{ .circle = .{ .center = .{ 7, 5 }, .radius = 2.4 } },
            .{ .circle = .{ .center = .{ 7, 19 }, .radius = 2.4 } },
            .{ .circle = .{ .center = .{ 17.5, 8.5 }, .radius = 2.4 } },
            .{ .path = &.{ .{ 7, 7.4 }, .{ 7, 16.6 } } },
            .{ .path = &.{ .{ 17.5, 10.9 }, .{ 17.5, 13.5 }, .{ 14, 15 }, .{ 7, 15 } } },
        },
        .layers => &.{
            .{ .path = &.{ .{ 12, 2.5 }, .{ 21.5, 7.5 }, .{ 12, 12.5 }, .{ 2.5, 7.5 }, .{ 12, 2.5 } } },
            .{ .path = &.{ .{ 2.5, 12 }, .{ 12, 17 }, .{ 21.5, 12 } } },
            .{ .path = &.{ .{ 2.5, 16.5 }, .{ 12, 21.5 }, .{ 21.5, 16.5 } } },
        },
        .outline => &.{
            .{ .circle = .{ .center = .{ 5, 5 }, .radius = 2.3 } },
            .{ .path = &.{ .{ 11, 5 }, .{ 21.5, 5 } } },
            .{ .path = &.{ .{ 5, 7.3 }, .{ 5, 19 }, .{ 9.5, 19 } } },
            .{ .path = &.{ .{ 5, 12 }, .{ 9.5, 12 } } },
            .{ .path = &.{ .{ 13, 12 }, .{ 21.5, 12 } } },
            .{ .path = &.{ .{ 13, 19 }, .{ 21.5, 19 } } },
        },
        .gear => &.{.{ .circle = .{ .center = .{ 12, 12 }, .radius = 3.1 } }},
    };
}

pub fn draw(icon: Icon, color: [3]u8, out: *Pixels) void {
    const scale = 24.0 / @as(f32, size);
    for (0..size) |y| for (0..size) |x| {
        const p: Point = .{ (@as(f32, @floatFromInt(x)) + 0.5) * scale, (@as(f32, @floatFromInt(y)) + 0.5) * scale };
        var distance: f32 = if (icon == .gear) gearDistance(p) else std.math.floatMax(f32);
        for (shapes(icon)) |shape| distance = @min(distance, switch (shape) {
            .circle => |c| @abs(length(.{ p[0] - c.center[0], p[1] - c.center[1] }) - c.radius),
            .path => |points| pathDistance(p, points),
        });
        // Half the width of the line, with an edge one pixel wide.
        const alpha = std.math.clamp((0.85 - distance) / scale + 0.5, 0, 1);
        const pixel = out[(y * size + x) * 4 ..][0..4];
        pixel[0..3].* = color;
        pixel[3] = @intFromFloat(alpha * 255);
    };
}

fn length(p: Point) f32 {
    return @sqrt(p[0] * p[0] + p[1] * p[1]);
}

fn pathDistance(p: Point, points: []const Point) f32 {
    var nearest: f32 = std.math.floatMax(f32);
    for (points[0 .. points.len - 1], points[1..]) |a, b| {
        const ab: Point = .{ b[0] - a[0], b[1] - a[1] };
        const ap: Point = .{ p[0] - a[0], p[1] - a[1] };
        const t = std.math.clamp((ap[0] * ab[0] + ap[1] * ab[1]) / (ab[0] * ab[0] + ab[1] * ab[1]), 0, 1);
        nearest = @min(nearest, length(.{ ap[0] - t * ab[0], ap[1] - t * ab[1] }));
    }
    return nearest;
}

/// To the outline of a wheel with eight teeth.
fn gearDistance(p: Point) f32 {
    const teeth = 8;
    const points_per_tooth = 4;
    const Outline = struct {
        fn at(i: usize) Point {
            // Out, along the tooth, in, and along the gap.
            const offsets = [points_per_tooth]f32{ -0.28, -0.17, 0.17, 0.28 };
            const radii = [points_per_tooth]f32{ 7.2, 9.7, 9.7, 7.2 };
            const tooth: f32 = @floatFromInt(i / points_per_tooth);
            const angle = (tooth + offsets[i % points_per_tooth]) * std.math.tau / @as(f32, teeth);
            const radius = radii[i % points_per_tooth];
            return .{ 12 + radius * @cos(angle), 12 + radius * @sin(angle) };
        }
    };
    var nearest: f32 = std.math.floatMax(f32);
    for (0..teeth * points_per_tooth) |i| nearest = @min(nearest, pathDistance(p, &.{ Outline.at(i), Outline.at(i + 1) }));
    return nearest;
}
