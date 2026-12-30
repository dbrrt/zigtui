//! `ContextPillBar`: removable attachment chips (`@file`, `#symbol`, `/dir`)
//! above or below a prompt, with optional token weights.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const ContextPill = struct {
    label: []const u8,
    kind: Kind = .file,
    tokens: ?u64 = null,

    pub const Kind = enum {
        file,
        symbol,
        folder,
        web,
        image,

        pub fn prefix(self: Kind) []const u8 {
            return switch (self) {
                .file => "@",
                .symbol => "#",
                .folder => "/",
                .web => "~",
                .image => "▣ ",
            };
        }
    };
};

pub const ContextPillBar = struct {
    pills: []const ContextPill = &.{},
    selected: usize = 0,
    removed: ?usize = null,
    show_tokens: bool = true,
    focused: bool = false,
    gap: u16 = 1,
    style: Style = .{},
    accent_style: Style = Style.default.withFg(.cyan),
    badge_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Index of the pill the user asked to remove, once.
    pub fn takeRemoved(self: *ContextPillBar) ?usize {
        defer self.removed = null;
        return self.removed;
    }

    fn current(self: *const ContextPillBar) usize {
        return @min(self.selected, self.pills.len -| 1);
    }

    fn formatPill(self: *const ContextPillBar, pill: ContextPill, out: []u8) []const u8 {
        var tok_buf: [32]u8 = undefined;
        if (self.show_tokens) {
            if (pill.tokens) |t| {
                const tok = format.compact(@floatFromInt(t), &tok_buf);
                return std.fmt.bufPrint(out, "[{s}{s} {s} ×]", .{ pill.kind.prefix(), pill.label, tok }) catch pill.label;
            }
        }
        return std.fmt.bufPrint(out, "[{s}{s} ×]", .{ pill.kind.prefix(), pill.label }) catch pill.label;
    }

    fn pillWidth(self: *const ContextPillBar, pill: ContextPill, max_width: u16) u16 {
        var scratch: [160]u8 = undefined;
        const w = text.width(self.formatPill(pill, &scratch));
        return @min(w, max_width);
    }

    /// Rows needed to wrap all pills at `width`.
    pub fn height(self: ContextPillBar, width: u16) u16 {
        if (self.pills.len == 0 or width == 0) return 1;
        const step_gap = @min(self.gap, width);
        var rows: u16 = 1;
        var x: u16 = 0;
        for (self.pills) |pill| {
            const w = self.pillWidth(pill, width);
            if (x > 0 and x +| step_gap +| w > width) {
                rows +|= 1;
                x = w;
            } else {
                x = if (x == 0) w else x +| step_gap +| w;
            }
        }
        return rows;
    }

    /// Left and Right move across pills; Backspace, Delete and `x` remove the
    /// selected pill.
    pub fn handleKey(self: *ContextPillBar, key: Key) bool {
        if (!self.focused or self.pills.len == 0) return false;
        const cur = self.current();
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selected = @min(cur + 1, self.pills.len - 1);
            return true;
        }
        if (key.is(.home)) {
            self.selected = 0;
            return true;
        }
        if (key.is(.end)) {
            self.selected = self.pills.len - 1;
            return true;
        }
        if (key.is(.backspace) or key.is(.delete) or key.matches('x', .{})) {
            self.removed = cur;
            return true;
        }
        return false;
    }

    /// Clicking a pill selects it; clicking its `×` end removes it.
    pub fn handleMouse(self: *ContextPillBar, event: MouseEvent, area: Rect) bool {
        if (!event.isLeft(.press) or !area.contains(event.position()) or self.pills.len == 0 or area.width == 0) return false;
        const step_gap = @min(self.gap, area.width);
        var x: u16 = 0;
        var y: u16 = 0;
        for (self.pills, 0..) |pill, i| {
            const w = self.pillWidth(pill, area.width);
            if (x > 0 and x +| step_gap +| w > area.width) {
                y +|= 1;
                x = 0;
            } else if (x > 0) {
                x +|= step_gap;
            }
            if (y >= area.height) break;
            const rect: Rect = .init(area.x + x, area.y + y, w, 1);
            if (rect.contains(event.position())) {
                self.selected = i;
                if (w >= 3 and event.col >= rect.right() - 2) self.removed = i;
                return true;
            }
            x +|= w;
        }
        return false;
    }

    pub fn render(self: ContextPillBar, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.pills.len == 0) return;

        const cur = self.current();
        const step_gap = @min(self.gap, area.width);
        var x: u16 = 0;
        var y: u16 = 0;
        for (self.pills, 0..) |pill, i| {
            var scratch: [160]u8 = undefined;
            const full = self.formatPill(pill, &scratch);
            const w = @min(text.width(full), area.width);
            if (x > 0 and x +| step_gap +| w > area.width) {
                y +|= 1;
                x = 0;
            } else if (x > 0) {
                x +|= step_gap;
            }
            if (y >= area.height) break;

            const is_sel = i == cur and self.focused;
            const st = if (is_sel)
                self.selected_style.over(self.style)
            else if (i == cur)
                self.accent_style.over(self.style)
            else
                self.badge_style.over(self.style);
            _ = buf.setString(area.x + x, area.y + y, full, w, st);
            x +|= w;
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "pills wrap, move focus and emit removal" {
    var bar: ContextPillBar = .{
        .pills = &.{
            .{ .label = "orders.zig", .tokens = 900 },
            .{ .label = "Order", .kind = .symbol, .tokens = 120 },
        },
        .focused = true,
    };
    try testing.expectEqual(1, bar.height(40));
    try expectRender(testing.allocator, 36, 1, bar, "[@orders.zig 900 ×] [#Order 120 ×]");
    try testing.expect(bar.handleKey(.{ .code = .right }));
    try testing.expectEqual(1, bar.selected);
    try testing.expect(bar.handleKey(.{ .code = .backspace }));
    try testing.expectEqual(1, bar.takeRemoved());
    try testing.expectEqual(null, bar.takeRemoved());
}

test "every size" {
    const bar: ContextPillBar = .{
        .pills = &.{
            .{ .label = "menu.md", .tokens = 1400 },
            .{ .label = "src", .kind = .folder },
            .{ .label = "shot.png", .kind = .image },
        },
        .focused = true,
    };
    for (0..22) |w| for (0..4) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        bar.render(buf.area, &buf);
    };
}
