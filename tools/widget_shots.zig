//! Draws the sample of each widget and writes one JSON object per widget to
//! stdout. `tools/render_shots.py` turns those frames into the screenshots in
//! the docs.

const std = @import("std");
const samples = @import("samples");
const zui = @import("zui");

const Buffer = zui.Buffer;

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    var out_buf: [64 * 1024]u8 = undefined;
    var stdout: std.Io.File.Writer = .init(.stdout(), init.io, &out_buf);
    for (samples.all) |sample| {
        var buf = try Buffer.init(arena, .init(0, 0, sample.size.width, sample.size.height));
        var stage: samples.Stage = .{ .arena = arena, .io = init.io, .buf = &buf, .area = buf.area, .name = sample.name };
        try stage.run(sample, null);
        var name: [64]u8 = undefined;
        try dump(&stdout.interface, snakeCase(sample.name, &name), &buf);
    }
}

fn snakeCase(name: []const u8, out: []u8) []const u8 {
    var n: usize = 0;
    for (name, 0..) |c, i| {
        if (i > 0 and std.ascii.isUpper(c)) {
            out[n] = '_';
            n += 1;
        }
        out[n] = std.ascii.toLower(c);
        n += 1;
    }
    return out[0..n];
}

fn dump(w: *std.Io.Writer, name: []const u8, buf: *const Buffer) !void {
    try w.print("{{\"name\":\"{s}\",\"w\":{d},\"h\":{d},\"cells\":[", .{
        name,
        buf.area.width,
        buf.area.height,
    });
    var y: u16 = 0;
    var first = true;
    while (y < buf.area.height) : (y += 1) {
        var x: u16 = 0;
        while (x < buf.area.width) : (x += 1) {
            const cell = buf.getCell(buf.area.x + x, buf.area.y + y);
            if (!first) try w.writeAll(",");
            first = false;
            try w.writeAll("{\"t\":");
            try writeJsonString(w, cell.bytes());
            try w.writeAll(",\"w\":");
            try w.print("{d}", .{cell.width});
            try w.writeAll(",\"fg\":");
            try writeColor(w, cell.style.fg);
            try w.writeAll(",\"bg\":");
            try writeColor(w, cell.style.bg);
            try w.print(",\"m\":{d}}}", .{@as(u8, @bitCast(cell.style.mods))});
        }
    }
    try w.writeAll("]}\n");
    try w.flush();
}

fn writeJsonString(w: *std.Io.Writer, s: []const u8) !void {
    try w.writeAll("\"");
    for (s) |c| {
        switch (c) {
            '"' => try w.writeAll("\\\""),
            '\\' => try w.writeAll("\\\\"),
            '\n' => try w.writeAll("\\n"),
            '\r' => try w.writeAll("\\r"),
            '\t' => try w.writeAll("\\t"),
            else => {
                if (c < 0x20) {
                    try w.print("\\u{x:0>4}", .{c});
                } else {
                    try w.writeByte(c);
                }
            },
        }
    }
    try w.writeAll("\"");
}

fn writeColor(w: *std.Io.Writer, color: zui.Color) !void {
    switch (color) {
        .default => try w.writeAll("\"default\""),
        .black => try w.writeAll("\"black\""),
        .red => try w.writeAll("\"red\""),
        .green => try w.writeAll("\"green\""),
        .yellow => try w.writeAll("\"yellow\""),
        .blue => try w.writeAll("\"blue\""),
        .magenta => try w.writeAll("\"magenta\""),
        .cyan => try w.writeAll("\"cyan\""),
        .white => try w.writeAll("\"white\""),
        .bright_black => try w.writeAll("\"bright_black\""),
        .bright_red => try w.writeAll("\"bright_red\""),
        .bright_green => try w.writeAll("\"bright_green\""),
        .bright_yellow => try w.writeAll("\"bright_yellow\""),
        .bright_blue => try w.writeAll("\"bright_blue\""),
        .bright_magenta => try w.writeAll("\"bright_magenta\""),
        .bright_cyan => try w.writeAll("\"bright_cyan\""),
        .bright_white => try w.writeAll("\"bright_white\""),
        .indexed => |i| try w.print("\"i{d}\"", .{i}),
        .rgb => |c| try w.print("\"#{x:0>2}{x:0>2}{x:0>2}\"", .{ c.r, c.g, c.b }),
    }
}
