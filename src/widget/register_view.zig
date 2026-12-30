//! `RegisterView`: registers in as many columns as fit, with those that
//! changed marked.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Register = struct {
    name: []const u8,
    value: u64 = 0,
    bits: u8 = 64,
    changed: bool = false,
};

pub const RegisterView = struct {
    registers: []const Register = &.{},
    selected: usize = 0,
    /// First row on screen.
    offset: usize = 0,
    base: enum { hex, decimal, signed } = .hex,
    focused: bool = true,
    style: Style = .{},
    name_style: Style = Style.default.withFg(.cyan),
    zero_style: Style = Style.default.withDim(),
    changed_style: Style = Style.default.withFg(.yellow).withBold(),
    selected_style: Style = Style.default.withReverse(),

    const gap = 2;

    fn valueWidth(self: RegisterView) u16 {
        var bits: u16 = 0;
        for (self.registers) |r| bits = @max(bits, @min(r.bits, 64));
        // 64 bits are 20 decimal digits, or 19 and a sign.
        return if (self.base == .hex) @max(1, (bits + 3) / 4) else bits / 3 + 1;
    }

    fn pitch(self: RegisterView) u16 {
        return rows.widest(self.registers, "name", 12) + 2 + self.valueWidth() + gap;
    }

    fn columns(self: RegisterView, width: u16) usize {
        return @max(1, (width +| gap) / self.pitch());
    }

    fn view(self: RegisterView, area: Rect) rows.Viewport {
        return rows.viewport(self, std.math.divCeil(usize, self.registers.len, self.columns(area.width)) catch 0, area.height);
    }

    /// The arrow keys move, and `x`, `d` and `s` show the values in hex, as
    /// decimals or with a sign.
    pub fn handleKey(self: *RegisterView, key: Key, area: Rect) bool {
        const n = self.registers.len;
        if (!self.focused or n == 0) return false;
        const across = self.columns(area.width);
        const at = @min(self.selected, n - 1);
        if (key.matches('x', .{})) {
            self.base = .hex;
            return true;
        } else if (key.matches('d', .{})) {
            self.base = .decimal;
            return true;
        } else if (key.matches('s', .{})) {
            self.base = .signed;
            return true;
        }
        self.selected = switch (key.code) {
            .left => at -| 1,
            .right => @min(at + 1, n - 1),
            .up => if (at >= across) at - across else at,
            .down => if (at + across < n) at + across else at,
            .home => 0,
            .end => n - 1,
            else => return false,
        };
        self.offset = self.view(area).reveal(self.selected / across);
        return true;
    }

    /// A click selects and the wheel scrolls.
    pub fn handleMouse(self: *RegisterView, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position()) or self.registers.len == 0) return false;
        const v = self.view(area);
        if (event.scrolled(v.offset, v.maxOffset())) |to| {
            self.offset = to;
            return true;
        }
        if (!event.isLeft(.press)) return false;
        const across = self.columns(area.width);
        const column = (event.col - area.x) / self.pitch();
        const i = (v.offset + event.row - area.y) * across + column;
        if (column >= across or i >= self.registers.len) return false;
        self.selected = i;
        return true;
    }

    fn write(self: RegisterView, r: Register, out: []u8) []const u8 {
        const bits: u7 = @intCast(std.math.clamp(r.bits, 1, 64));
        const value = if (bits == 64) r.value else r.value & ((@as(u64, 1) << @intCast(bits)) - 1);
        return switch (self.base) {
            .hex => std.fmt.bufPrint(out, "{[v]x:0>[w]}", .{ .v = value, .w = (@as(usize, bits) + 3) / 4 }),
            .decimal => std.fmt.bufPrint(out, "{d}", .{value}),
            .signed => blk: {
                const shift: u6 = @intCast(64 - bits);
                break :blk std.fmt.bufPrint(out, "{d}", .{@as(i64, @bitCast(value << shift)) >> shift});
            },
        } catch unreachable;
    }

    pub fn render(self: RegisterView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.registers.len == 0) return;
        buf.fill(area, " ", self.style);
        const across = self.columns(area.width);
        const names = rows.widest(self.registers, "name", 12);
        const values = self.valueWidth();
        const v = self.view(area);
        for (v.offset..@min(v.offset + v.height, v.total), 0..) |line, k| {
            for (0..across) |c| {
                const i = line * across + c;
                if (i >= self.registers.len) break;
                const r = self.registers[i];
                const cell = rows.first(rows.skip(rows.rowRect(area, k), c * self.pitch()), self.pitch() - gap);
                const base = rows.start(self, cell, i == @min(self.selected, self.registers.len - 1), buf);
                var scratch: [32]u8 = undefined;
                const st = if (r.changed) self.changed_style else if (r.value == 0) self.zero_style else Style.default;
                const rest = rows.column(cell, r.name, names, self.name_style.over(base), buf);
                if (r.changed) _ = rows.left(rest, "●", st.over(base), buf);
                _ = rows.number(rows.skip(rest, 1), self.write(r, &scratch), values, st.over(base), buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "columns, bases and signs" {
    var view: RegisterView = .{ .registers = &.{
        .{ .name = "r0", .value = 0xff, .bits = 8, .changed = true },
        .{ .name = "r1", .bits = 8 },
        .{ .name = "pc", .value = 0x1a, .bits = 8 },
    } };
    const area: Rect = .init(0, 0, 16, 2);
    try expectRender(testing.allocator, 16, 2, view, "r0 ●ff  r1  00\npc  1a");
    _ = view.handleKey(.{ .code = .{ .char = 's' } }, area);
    _ = view.handleKey(.{ .code = .down }, area);
    try testing.expectEqual(2, view.selected);
    try expectRender(testing.allocator, 16, 2, view, "r0 ● -1  r1    0\npc   26");
}
