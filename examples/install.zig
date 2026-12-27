//! Progress in a few rows of the normal screen, as a package manager shows
//! it. What is finished moves up into the scrollback.

const std = @import("std");
const zui = @import("zui");

const packages = [_][]const u8{ "broth", "noodles", "nori", "egg", "chili oil", "spring onion" };

const Model = struct {
    done: usize = 0,
    /// Of the package being installed, in percent.
    part: u8 = 0,
    elapsed_ms: u64 = 0,
    stopped: bool = false,
    line: [64]u8 = undefined,

    pub fn update(self: *Model, event: zui.Event) zui.Cmd {
        switch (event) {
            .key => |key| if (key.matches('q', .{}) or key.matches('c', .{ .ctrl = true })) {
                self.stopped = true;
                return .quit;
            },
            .tick => {
                self.elapsed_ms += tick_ms;
                self.part += 20;
                if (self.part < 100) return .none;
                self.part = 0;
                self.done += 1;
                const line = std.fmt.bufPrint(&self.line, "\x1b[32m✓\x1b[m {s}", .{packages[self.done - 1]}) catch return .none;
                return if (self.done == packages.len) .all(&.{ .{ .print = line }, .quit }) else .{ .print = line };
            },
            else => {},
        }
        return .none;
    }

    pub fn view(self: *Model, frame: *zui.Frame) void {
        const area = frame.area;
        const top: zui.Rect = .init(area.x, area.y, area.width, @min(1, area.height));
        if (self.stopped or self.done == packages.len) {
            var line: [64]u8 = undefined;
            const text = std.fmt.bufPrint(&line, "{s} {d} of {d} packages in {d}.{d} s", .{
                if (self.stopped) "Stopped after" else "Installed", self.done, packages.len, self.elapsed_ms / 1000, self.elapsed_ms % 1000 / 100,
            }) catch return;
            return (zui.Paragraph{ .content = text }).render(top, frame.buffer);
        }
        (zui.Spinner{ .label = packages[self.done], .elapsed_ms = self.elapsed_ms }).render(top, frame.buffer);
        const total: f32 = @floatFromInt(packages.len * 100);
        (zui.LineGauge{
            .ratio = @as(f32, @floatFromInt(self.done * 100 + self.part)) / total,
            .show_percentage = true,
            .filled_style = zui.Style.default.withFg(.green),
        }).render(area.intersection(.init(area.x, area.y + 1, area.width, 1)), frame.buffer);
    }
};

const tick_ms = 80;

pub fn main(init: std.process.Init) !void {
    var model: Model = .{};
    try zui.run(Model, &model, .{ .allocator = init.gpa, .io = init.io, .tick_ms = tick_ms, .inline_rows = 2 });
}

test "it installs everything" {
    var model: Model = .{};
    var h = try zui.testing.Harness(Model).init(std.testing.allocator, &model, 40, 2);
    defer h.deinit();
    try h.expectVisible("broth");
    for (0..5 * packages.len) |_| _ = h.tick();
    try std.testing.expect(h.quit);
    try std.testing.expect(std.mem.indexOf(u8, h.printed.items, "✓\x1b[m nori\n") != null);
    try h.expectVisible("Installed 6 of 6 packages in 2.4 s");
}
