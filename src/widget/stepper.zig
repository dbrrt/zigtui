//! `Stepper`: the steps of a process, and how far it is.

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

pub const Step = struct {
    label: []const u8,
    /// A second line, in a vertical stepper.
    detail: []const u8 = "",
    failed: bool = false,
};

pub const Stepper = struct {
    steps: []const Step,
    /// The step at work. Those before it are done, and all of them once this
    /// is past the last.
    current: usize = 0,
    direction: geometry.Direction = .horizontal,
    style: Style = .{},
    success_style: Style = Style.default.withFg(.green),
    accent_style: Style = Style.default.withFg(.blue).withBold(),
    error_style: Style = Style.default.withFg(.red),
    disabled_style: Style = Style.default.withDim(),

    pub fn height(self: Stepper) u16 {
        if (self.direction == .horizontal) return @intFromBool(self.steps.len > 0);
        var rows: u16 = 0;
        for (0..self.steps.len) |i| rows +|= self.rowsOf(i);
        return rows;
    }

    /// Rows of a vertical step: label, detail, and a line to the next.
    fn rowsOf(self: Stepper, i: usize) u16 {
        return 1 + @as(u16, @intFromBool(self.steps[i].detail.len > 0)) + @intFromBool(i + 1 < self.steps.len);
    }

    fn look(self: Stepper, i: usize, out: []u8) struct { []const u8, Style } {
        if (self.steps[i].failed) return .{ "✗", self.error_style };
        if (i < self.current) return .{ "✓", self.success_style };
        const number = std.fmt.bufPrint(out, "{d}", .{i + 1}) catch unreachable;
        return .{ number, if (i == self.current) self.accent_style else self.disabled_style };
    }

    pub fn render(self: Stepper, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        var scratch: [20]u8 = undefined;
        if (self.direction == .vertical) {
            var y = area.y;
            for (self.steps, 0..) |step, i| {
                if (y >= area.bottom()) return;
                const symbol, const st = self.look(i, &scratch);
                const x = buf.setString(area.x, y, symbol, area.width, st);
                const label_style = if (i > self.current) self.disabled_style else self.style;
                _ = buf.setString(@max(x + 1, area.x + 2), y, step.label, area.width -| 2, label_style);
                const rows = self.rowsOf(i);
                if (i + 1 < self.steps.len)
                    buf.fill(.init(area.x, y + 1, 1, @min(rows - 1, area.bottom() - y - 1)), "│", self.disabled_style);
                if (step.detail.len > 0 and y + 1 < area.bottom())
                    _ = buf.setString(area.x + 2, y + 1, step.detail, area.width -| 2, self.disabled_style);
                y +|= rows;
            }
            return;
        }

        // Labels where they all fit, else only that of the current step.
        var needed: u32 = 0;
        for (self.steps, 0..) |step, i| needed += text.width(self.look(i, &scratch)[0]) + 1 + text.width(step.label) + 4;
        const all_labels = needed -| 4 <= area.width;
        var x = area.x;
        for (self.steps, 0..) |step, i| {
            if (i > 0) x = buf.setString(x, area.y, if (all_labels) " ── " else " ─ ", area.right() - x, self.disabled_style);
            const symbol, const st = self.look(i, &scratch);
            x = buf.setString(x, area.y, symbol, area.right() - x, st);
            if (!all_labels and i != self.current) continue;
            x = buf.setString(x, area.y, " ", area.right() - x, self.style);
            x = buf.setString(x, area.y, step.label, area.right() - x, if (i > self.current) self.disabled_style else self.style);
        }
    }
};

test "steps in a row and in a column" {
    const expectRender = @import("../testing.zig").expectRender;
    const gpa = std.testing.allocator;
    var stepper: Stepper = .{ .steps = &.{ .{ .label = "Cart" }, .{ .label = "Pay", .detail = "card" }, .{ .label = "Eat" } }, .current = 1 };
    try expectRender(gpa, 26, 1, stepper, "✓ Cart ── 2 Pay ── 3 Eat");
    try expectRender(gpa, 16, 1, stepper, "✓ ─ 2 Pay ─ 3");
    stepper.direction = .vertical;
    try expectRender(gpa, 8, 7, stepper, "✓ Cart\n│\n2 Pay\n│ card\n│\n3 Eat");
    try std.testing.expectEqual(6, stepper.height());
    try expectRender(gpa, 1, 3, stepper, "✓\n│\n2");
    try expectRender(gpa, 4, 1, Stepper{ .steps = &.{} }, "");
}
