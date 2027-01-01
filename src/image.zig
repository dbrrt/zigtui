//! Pixel images on the screen, through the kitty graphics protocol.

const std = @import("std");
const geometry = @import("geometry.zig");

const Rect = geometry.Rect;
const Writer = std.Io.Writer;

pub const PixelImage = struct {
    width: u32,
    height: u32,
    /// 4 bytes per pixel. Has to stay in place while the image is shown, and
    /// other pixels need another slice: only the address is compared.
    rgba: []const u8,

    /// Whether the terminal is known to show images, from the environment.
    pub fn supported(environ: *const std.process.Environ.Map) bool {
        return fromVariables(.{
            .term = environ.get("TERM") orelse "",
            .program = environ.get("TERM_PROGRAM") orelse "",
            .tmux = environ.get("TMUX") orelse "",
        });
    }

    const Variables = struct { term: []const u8 = "", program: []const u8 = "", tmux: []const u8 = "" };

    fn fromVariables(v: Variables) bool {
        // These do not pass images on.
        if (v.tmux.len > 0) return false;
        for ([_][]const u8{ "screen", "tmux" }) |name|
            if (std.mem.startsWith(u8, v.term, name)) return false;
        for ([_][]const u8{ "kitty", "ghostty" }) |name|
            if (std.mem.indexOf(u8, v.term, name) != null) return true;
        for ([_][]const u8{ "ghostty", "WezTerm" }) |name|
            if (std.mem.eql(u8, v.program, name)) return true;
        return false;
    }
};

/// The images of one frame. They cover the text below them.
pub const Images = struct {
    items: [max]Placed = undefined,
    len: usize = 0,

    pub const max = 16;

    pub const Placed = struct {
        image: PixelImage,
        area: Rect,

        fn eql(a: Placed, b: Placed) bool {
            return a.image.rgba.ptr == b.image.rgba.ptr and a.image.width == b.image.width and
                a.image.height == b.image.height and std.meta.eql(a.area, b.area);
        }
    };

    /// Stretches `image` over `area`. Ignored when there are `max` already.
    pub fn add(self: *Images, image: PixelImage, area: Rect) void {
        std.debug.assert(image.rgba.len == @as(usize, image.width) * image.height * 4);
        if (self.len == max or area.isEmpty()) return;
        self.items[self.len] = .{ .image = image, .area = area };
        self.len += 1;
    }

    /// Writes what changed since `shown`. The cursor stays where it is.
    pub fn write(self: *const Images, w: *Writer, shown: *const Images) !void {
        for (0..@max(self.len, shown.len)) |i| {
            const id = first_id + i;
            if (i >= self.len) {
                try w.print("\x1b_Ga=d,d=I,i={d},q=2\x1b\\", .{id});
            } else if (i >= shown.len or !self.items[i].eql(shown.items[i])) {
                try writeImage(w, id, self.items[i]);
            }
        }
    }

    const first_id = 7001;

    fn writeImage(w: *Writer, id: usize, placed: Placed) !void {
        const area = placed.area;
        try w.print("\x1b7\x1b[{d};{d}H", .{ area.y + 1, area.x + 1 });
        // The protocol takes at most 4096 bytes of base64 at a time.
        var chunks = std.mem.window(u8, placed.image.rgba, 3072, 3072);
        var first = true;
        while (chunks.next()) |chunk| {
            const more: u8 = if (chunks.index != null) '1' else '0';
            if (first) {
                try w.print("\x1b_Ga=T,f=32,s={d},v={d},i={d},p=1,c={d},r={d},C=1,q=2,m={c};", .{
                    placed.image.width, placed.image.height, id, area.width, area.height, more,
                });
            } else try w.print("\x1b_Gm={c},q=2;", .{more});
            first = false;
            var encoded: [4096]u8 = undefined;
            try w.writeAll(std.base64.standard.Encoder.encode(&encoded, chunk));
            try w.writeAll("\x1b\\");
        }
        try w.writeAll("\x1b8");
    }
};

const testing = std.testing;

test "only changed images are written" {
    var out: [256]u8 = undefined;
    const image: PixelImage = .{ .width = 1, .height = 1, .rgba = &.{ 1, 2, 3, 4 } };
    var a: Images = .{};
    a.add(image, .init(2, 1, 4, 2));

    var w: Writer = .fixed(&out);
    try a.write(&w, &.{});
    try testing.expectEqualStrings("\x1b7\x1b[2;3H\x1b_Ga=T,f=32,s=1,v=1,i=7001,p=1,c=4,r=2,C=1,q=2,m=0;AQIDBA==\x1b\\\x1b8", w.buffered());

    w = .fixed(&out);
    try a.write(&w, &a);
    try testing.expectEqualStrings("", w.buffered());

    try (Images{}).write(&w, &a);
    try testing.expectEqualStrings("\x1b_Ga=d,d=I,i=7001,q=2\x1b\\", w.buffered());
}

test "large images are sent in chunks" {
    const pixels: [32 * 32 * 4]u8 = @splat(0);
    var images: Images = .{};
    images.add(.{ .width = 32, .height = 32, .rgba = &pixels }, .init(0, 0, 4, 2));
    var out: [8192]u8 = undefined;
    var w: Writer = .fixed(&out);
    try images.write(&w, &.{});
    try testing.expectEqual(1, std.mem.count(u8, w.buffered(), "m=1;"));
    try testing.expectEqual(1, std.mem.count(u8, w.buffered(), "\x1b_Gm=0,q=2;"));
}

test "image support from the environment" {
    const from = PixelImage.fromVariables;
    try testing.expect(!from(.{ .term = "xterm-256color", .program = "zestty" }));
    try testing.expect(from(.{ .term = "xterm-256color", .program = "WezTerm" }));
    try testing.expect(from(.{ .term = "xterm-kitty" }));
    try testing.expect(!from(.{ .term = "xterm-kitty", .tmux = "/tmp/tmux" }));
    try testing.expect(!from(.{ .term = "xterm-256color", .program = "Apple_Terminal" }));
}
