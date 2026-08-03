//! Demo application: a counter and a scrollable list, showing the
//! Elm-architecture API. Run with `zig build run`.

const std = @import("std");
const zui = @import("zui");

const items = [_][]const u8{
    "Ramen",      "Tomato Soup", "Hamburgers", "Cheeseburgers",
    "Currywurst", "Okonomiyaki", "Pasta",      "Fillet Mignon",
    "Caviar",     "Just Wine",   "Sushi",      "Pierogi",
    "Falafel",    "Pho",         "Bibimbap",   "Tacos",
};

const Model = struct {
    list: zui.List = .{ .items = &items, .selected = 0 },
    ticks: u64 = 0,

    pub fn update(self: *Model, event: zui.Event) zui.Cmd {
        switch (event) {
            .key => |key| {
                if (key.matches('q', .{}) or key.matches('c', .{ .ctrl = true }))
                    return .quit;
                const sel = self.list.selected orelse 0;
                if (key.is(.up) or key.matches('k', .{})) {
                    self.list.selected = sel -| 1;
                } else if (key.is(.down) or key.matches('j', .{})) {
                    self.list.selected = @min(sel + 1, items.len - 1);
                }
            },
            .tick => self.ticks += 1,
            .resize => {},
        }
        return .none;
    }

    pub fn view(self: *Model, frame: *zui.Frame) void {
        const buf = frame.buffer;

        // Layout: header (3), list (rest), gauge (3), footer (1).
        var areas_buf: [4]zui.Rect = undefined;
        var fba_buf: [256]u8 = undefined;
        var fba = std.heap.FixedBufferAllocator.init(&fba_buf);
        const areas = zui.split(fba.allocator(), frame.area, .vertical, &.{
            .{ .length = 3 },
            .fill,
            .{ .length = 3 },
            .{ .length = 1 },
        }) catch &areas_buf;

        // Header
        const header = zui.Block{
            .title = " zui demo ",
            .borders = .rounded,
            .title_style = zui.Style.default.withBold().withFg(.cyan),
        };
        header.render(areas[0], buf);
        const title = zui.Paragraph{
            .text = "What should we have for dinner?",
            .alignment = .center,
            .style = zui.Style.default.withItalic(),
        };
        title.render(header.innerArea(areas[0]), buf);

        // List
        const list_block = zui.Block{ .title = " menu ", .borders = .plain };
        list_block.render(areas[1], buf);
        const list_area = list_block.innerArea(areas[1]);
        self.list.selected_style = zui.Style.default.withBold().withFg(.black).withBg(.cyan);
        self.list.scrollToSelected(list_area.height);
        self.list.render(list_area, buf);

        // Gauge showing selection progress through the list.
        const gauge_block = zui.Block{ .title = " progress ", .borders = .plain };
        gauge_block.render(areas[2], buf);
        const sel = self.list.selected orelse 0;
        const gauge = zui.Gauge{
            .ratio = @as(f32, @floatFromInt(sel + 1)) / @as(f32, @floatFromInt(items.len)),
            .filled_style = zui.Style.default.withBg(.green).withFg(.black),
        };
        gauge.render(gauge_block.innerArea(areas[2]), buf);

        // Footer
        const footer = zui.Paragraph{
            .text = "j/k or ↑/↓ to move · q to quit",
            .alignment = .center,
            .style = zui.Style.default.withDim(),
        };
        footer.render(areas[3], buf);
    }
};

pub fn main(init: std.process.Init) !void {
    var model: Model = .{};
    try zui.run(Model, &model, .{
        .allocator = init.arena.allocator(),
        .io = init.io,
    });
}

/// Renders the demo into an off-screen buffer and returns the plain text
/// of one row, so the view can be asserted on without a terminal.
fn rowText(buf: *const zui.Buffer, y: u16, out: []u8) []const u8 {
    var len: usize = 0;
    var x: u16 = 0;
    while (x < buf.area.width) : (x += 1) {
        const bytes = buf.getCell(x, y).bytes();
        @memcpy(out[len..][0..bytes.len], bytes);
        len += bytes.len;
    }
    return std.mem.trimEnd(u8, out[0..len], " ");
}

test "demo view renders header, list and footer" {
    var buf = try zui.Buffer.init(std.testing.allocator, zui.Rect.init(0, 0, 80, 24));
    defer buf.deinit();

    var model: Model = .{};
    var frame: zui.Frame = .{ .buffer = &buf, .area = buf.area };
    model.view(&frame);

    var line: [512]u8 = undefined;
    try std.testing.expect(std.mem.indexOf(u8, rowText(&buf, 0, &line), "zui demo") != null);
    try std.testing.expect(std.mem.indexOf(u8, rowText(&buf, 1, &line), "dinner?") != null);
    // First menu item sits inside the list block, one row below its border.
    try std.testing.expect(std.mem.indexOf(u8, rowText(&buf, 4, &line), "Ramen") != null);
    try std.testing.expect(std.mem.indexOf(u8, rowText(&buf, 23, &line), "q to quit") != null);
}

test "demo navigation moves and clamps the selection" {
    var model: Model = .{};

    try std.testing.expectEqual(@as(?usize, 0), model.list.selected);
    // Up at the top stays put (saturating), down advances.
    try std.testing.expectEqual(zui.Cmd.none, model.update(.{ .key = .{ .code = .up } }));
    try std.testing.expectEqual(@as(?usize, 0), model.list.selected);
    _ = model.update(.{ .key = .{ .code = .down } });
    _ = model.update(.{ .key = .{ .code = .{ .char = 'j' } } });
    try std.testing.expectEqual(@as(?usize, 2), model.list.selected);

    // Down past the end clamps to the last item.
    for (0..items.len * 2) |_| _ = model.update(.{ .key = .{ .code = .down } });
    try std.testing.expectEqual(@as(?usize, items.len - 1), model.list.selected);

    // Both quit bindings work.
    try std.testing.expectEqual(zui.Cmd.quit, model.update(.{ .key = .{ .code = .{ .char = 'q' } } }));
    try std.testing.expectEqual(zui.Cmd.quit, model.update(.{
        .key = .{ .code = .{ .char = 'c' }, .mods = .{ .ctrl = true } },
    }));
}

test "selected item scrolls into view in a short list area" {
    var model: Model = .{};
    model.list.selected = items.len - 1;
    model.list.scrollToSelected(5);
    try std.testing.expectEqual(items.len - 5, model.list.offset);
}
