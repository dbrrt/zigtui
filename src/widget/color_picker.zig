//! `ColorPicker`: a color from a palette, by its red, green and blue, or by
//! its hex code, with a preview.

const Color = style_mod.Color;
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

pub const ColorPicker = struct {
    value: Color.Rgb = .{ .r = 0, .g = 0, .b = 0 },
    /// Up to 32 colors, 8 to a row.
    palette: []const Color.Rgb = &default_palette,
    /// What the keys act on. Up and Down change it.
    part: Part = .palette,
    /// Color of the palette that the cursor is on.
    cursor: usize = 0,
    /// Digits typed into the hex code so far.
    digits: [6]u8 = undefined,
    n_digits: usize = 0,
    focused: bool = false,
    label_style: Style = .{},
    focused_style: Style = Style.default.withReverse(),
    unfilled_style: Style = Style.default.withDim(),

    pub const Part = enum { palette, red, green, blue, hex };

    pub const default_palette = [16]Color.Rgb{
        hex(0x000000), hex(0x7f1d1d), hex(0x78350f), hex(0x14532d), hex(0x164e63), hex(0x1e3a8a), hex(0x581c87), hex(0x525252),
        hex(0xffffff), hex(0xef4444), hex(0xf59e0b), hex(0x22c55e), hex(0x06b6d4), hex(0x3b82f6), hex(0xa855f7), hex(0xa3a3a3),
    };

    fn hex(n: u24) Color.Rgb {
        return .{ .r = @intCast(n >> 16), .g = @intCast(n >> 8 & 0xff), .b = @intCast(n & 0xff) };
    }

    const per_row = 8;
    const cell_width = 3;

    fn colors(self: *const ColorPicker) []const Color.Rgb {
        return self.palette[0..@min(self.palette.len, 32)];
    }

    fn paletteRows(self: *const ColorPicker) u16 {
        return @intCast((self.colors().len + per_row - 1) / per_row);
    }

    pub fn height(self: *const ColorPicker) u16 {
        return self.paletteRows() + 4;
    }

    pub fn color(self: *const ColorPicker) Color {
        return .{ .rgb = self.value };
    }

    fn channel(self: *ColorPicker, part: Part) ?*u8 {
        return switch (part) {
            .red => &self.value.r,
            .green => &self.value.g,
            .blue => &self.value.b,
            else => null,
        };
    }

    fn goTo(self: *ColorPicker, part: Part) void {
        self.part = part;
        self.n_digits = 0;
    }

    /// Up and Down go through the parts. In the palette, arrows move and
    /// Enter or Space takes the color. Left and Right change a channel,
    /// paging by 16. In the hex code, type six digits. Returns whether the
    /// key was consumed.
    pub fn handleKey(self: *ColorPicker, key: Key) bool {
        if (!self.focused or key.mods.ctrl or key.mods.alt) return false;
        const n = self.colors().len;
        if (self.part == .palette) {
            switch (key.code) {
                .left => self.cursor -|= 1,
                .right => self.cursor = @min(self.cursor +| 1, n -| 1),
                .up => self.cursor = if (self.cursor >= per_row) self.cursor - per_row else self.cursor,
                .down => if (self.cursor +| per_row < n) {
                    self.cursor += per_row;
                } else self.goTo(.red),
                else => {
                    if (!key.is(.enter) and !key.matches(' ', .{})) return false;
                    if (self.cursor < n) self.value = self.colors()[self.cursor];
                },
            }
            return true;
        }
        if (key.is(.up)) {
            self.goTo(@enumFromInt(@intFromEnum(self.part) - 1));
            return true;
        }
        if (key.is(.down)) {
            if (self.part != .hex) self.goTo(@enumFromInt(@intFromEnum(self.part) + 1));
            return true;
        }
        if (self.channel(self.part)) |c| {
            c.* = switch (key.code) {
                .left => c.* -| 1,
                .right => c.* +| 1,
                .page_down => c.* -| 16,
                .page_up => c.* +| 16,
                .home => 0,
                .end => 255,
                else => return false,
            };
            return true;
        }
        switch (key.code) {
            .backspace => self.n_digits -|= 1,
            .char => |c| {
                if (c >= 0x80 or !std.ascii.isHex(@intCast(c))) return c == '#';
                self.digits[self.n_digits] = @intCast(c);
                self.n_digits += 1;
                if (self.n_digits == 6) _ = self.setHex(&self.digits);
            },
            else => return false,
        }
        return true;
    }

    /// Reads `#rrggbb` or `rrggbb`. Returns whether it is one.
    pub fn setHex(self: *ColorPicker, code: []const u8) bool {
        const bare = if (std.mem.startsWith(u8, code, "#")) code[1..] else code;
        if (bare.len != 6) return false;
        for (bare) |c| if (!std.ascii.isHex(c)) return false;
        self.value = hex(std.fmt.parseInt(u24, bare, 16) catch return false);
        self.n_digits = 0;
        return true;
    }

    /// Columns before and after the bar of a channel.
    const bar_start = 2;
    const bar_end = 4;

    fn barArea(area: Rect, y: u16) Rect {
        if (area.width <= bar_start + bar_end or y >= area.bottom()) return .{};
        return .init(area.x + bar_start, y, area.width - bar_start - bar_end, 1);
    }

    /// A press on a color takes it, and one on a bar, or a drag along it,
    /// sets that channel. Returns whether the event was consumed.
    pub fn handleMouse(self: *ColorPicker, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position()) or !(event.isLeft(.press) or event.isLeft(.drag))) return false;
        const row = event.row - area.y;
        const rows = self.paletteRows();
        if (row < rows) {
            const i = row * per_row + (event.col - area.x) / cell_width;
            if ((event.col - area.x) / cell_width >= per_row or i >= self.colors().len) return false;
            self.goTo(.palette);
            self.cursor = i;
            self.value = self.colors()[i];
            return true;
        }
        if (row > rows + 3) return false;
        self.goTo(@enumFromInt(row - rows + 1));
        const c = self.channel(self.part) orelse return true;
        const bar = barArea(area, event.row);
        if (!bar.contains(event.position())) return true;
        c.* = if (bar.width == 1) 255 else @intCast(@as(u32, event.col - bar.x) * 255 / (bar.width - 1));
        return true;
    }

    pub fn render(self: ColorPicker, area: Rect, buf: *Buffer) void {
        for (self.colors(), 0..) |c, i| {
            const x = area.x +| @as(u16, @intCast(i % per_row * cell_width));
            const y = area.y +| @as(u16, @intCast(i / per_row));
            const cell = area.intersection(.init(x, y, cell_width, 1));
            const swatch = Style.default.withBg(.{ .rgb = c });
            buf.fill(cell, " ", swatch);
            const on_cursor = self.focused and self.part == .palette and i == self.cursor;
            if (on_cursor and cell.width == cell_width) {
                const bright = @as(u32, c.r) * 3 + @as(u32, c.g) * 6 + c.b > 1280;
                _ = buf.setCell(x + 1, y, "●", swatch.withFg(if (bright) .black else .bright_white));
            }
        }
        var y = area.y +| self.paletteRows();
        for ([_]Part{ .red, .green, .blue }, [_][]const u8{ "R", "G", "B" }, [_]u8{ self.value.r, self.value.g, self.value.b }) |part, name, level| {
            if (y >= area.bottom()) return;
            _ = buf.setString(area.x, y, name, area.width, self.labelStyle(part));
            const bar = barArea(area, y);
            buf.fill(bar, "─", self.unfilled_style);
            const tint: Color = switch (part) {
                .red => .{ .rgb = .{ .r = 255, .g = 60, .b = 60 } },
                .green => .{ .rgb = .{ .r = 60, .g = 200, .b = 60 } },
                else => .{ .rgb = .{ .r = 80, .g = 120, .b = 255 } },
            };
            buf.fill(.init(bar.x, bar.y, @intCast((@as(u32, bar.width) * level + 127) / 255), bar.height), "━", Style.default.withFg(tint));
            var scratch: [4]u8 = undefined;
            if (!bar.isEmpty()) _ = buf.setString(bar.right() + 1, y, std.fmt.bufPrint(&scratch, "{d:>3}", .{level}) catch unreachable, 3, self.label_style);
            y += 1;
        }
        if (y >= area.bottom()) return;
        var scratch: [8]u8 = undefined;
        var code = std.fmt.bufPrint(&scratch, "#{x:0>2}{x:0>2}{x:0>2}", .{ self.value.r, self.value.g, self.value.b }) catch unreachable;
        if (self.part == .hex and self.n_digits > 0) {
            @memset(code[1..], '_');
            @memcpy(code[1..][0..self.n_digits], self.digits[0..self.n_digits]);
        }
        const x = buf.setString(area.x, y, code, area.width, self.labelStyle(.hex));
        buf.fill(area.intersection(.init(x +| 1, y, 8, 1)), " ", Style.default.withBg(.{ .rgb = self.value }));
    }

    fn labelStyle(self: ColorPicker, part: Part) Style {
        return if (self.focused and self.part == part) self.focused_style else self.label_style;
    }
};

test "a color by palette, channel and hex code" {
    const testing = std.testing;
    var picker: ColorPicker = .{ .focused = true };
    const area: Rect = .init(0, 0, 24, 6);
    for ([_]Key.Code{ .down, .right, .enter }) |code| try testing.expect(picker.handleKey(.{ .code = code }));
    try testing.expectEqual(Color.Rgb{ .r = 0xef, .g = 0x44, .b = 0x44 }, picker.value);
    for ([_]Key.Code{ .down, .end, .down, .page_up }) |code| _ = picker.handleKey(.{ .code = code });
    try testing.expectEqual(Color.Rgb{ .r = 255, .g = 0x54, .b = 0x44 }, picker.value);
    _ = picker.handleKey(.{ .code = .down });
    _ = picker.handleKey(.{ .code = .down });
    for ("#00Ff") |c| try testing.expect(picker.handleKey(.{ .code = .{ .char = c } }));
    try @import("../testing.zig").expectRender(testing.allocator, 24, 6, picker,
        \\
        \\
        \\R ━━━━━━━━━━━━━━━━━━ 255
        \\G ━━━━━━────────────  84
        \\B ━━━━━─────────────  68
        \\#00Ff__
    );
    for ("7f") |c| _ = picker.handleKey(.{ .code = .{ .char = c } });
    try testing.expectEqual(Color.Rgb{ .r = 0, .g = 255, .b = 127 }, picker.value);
    try testing.expect(picker.handleMouse(.{ .col = 19, .row = 2, .button = .left, .action = .press }, area));
    try testing.expectEqual(255, picker.value.r);
    try testing.expect(picker.handleMouse(.{ .col = 4, .row = 1, .button = .left, .action = .press }, area));
    try testing.expectEqual(9, picker.cursor);
    try testing.expect(!picker.setHex("#12345g"));
    for (0..10) |w| for (0..7) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        picker.render(buf.area, &buf);
    };
}
