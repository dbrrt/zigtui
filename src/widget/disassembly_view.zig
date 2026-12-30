//! `DisassemblyView`: machine code with its jumps drawn as arrows at the
//! left.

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

pub const Instruction = struct {
    address: u64,
    /// The bytes, as they are in memory.
    bytes: []const u8 = "",
    mnemonic: []const u8,
    operands: []const u8 = "",
    /// Where it jumps to.
    target: ?u64 = null,
};

pub const DisassemblyView = struct {
    /// Ordered by their address.
    instructions: []const Instruction = &.{},
    selected: usize = 0,
    offset: usize = 0,
    /// The address of the next one to run.
    counter: ?u64 = null,
    show_bytes: bool = true,
    focused: bool = true,
    style: Style = .{},
    address_style: Style = Style.default.withDim(),
    bytes_style: Style = Style.default.withDim(),
    mnemonic_style: Style = Style.default.withFg(.cyan),
    jump_style: Style = Style.default.withFg(.yellow),
    counter_style: Style = Style.default.withFg(.green).withBold(),
    selected_style: Style = Style.default.withReverse(),

    /// Arrows side by side. More of them at one place are left out.
    const lanes = 3;

    fn indexOf(self: DisassemblyView, address: u64) ?usize {
        for (self.instructions, 0..) |ins, i| if (ins.address == address) return i;
        return null;
    }

    /// Enter goes to the target of a jump. The arrow and paging keys move.
    pub fn handleKey(self: *DisassemblyView, key: Key, area: Rect) bool {
        const n = self.instructions.len;
        if (!self.focused or n == 0) return false;
        if (!key.is(.enter)) return rows.handleKey(self, key, n, area.height);
        const target = self.instructions[@min(self.selected, n - 1)].target orelse return false;
        self.selected = self.indexOf(target) orelse return false;
        self.offset = rows.viewport(self, n, area.height).reveal(self.selected);
        return true;
    }

    /// A click selects, and the wheel scrolls.
    pub fn handleMouse(self: *DisassemblyView, event: MouseEvent, area: Rect) bool {
        return rows.handleMouse(self, event, area, self.instructions.len) != .none;
    }

    pub fn render(self: DisassemblyView, area: Rect, buf: *Buffer) void {
        const n = self.instructions.len;
        if (area.isEmpty() or n == 0) return;
        buf.fill(area, " ", self.style);
        const with_arrows = area.width >= 30;
        const v = rows.viewport(self, n, area.height);
        var most: usize = 0;
        for (self.instructions) |ins| most = @max(most, @min(ins.bytes.len, 8));
        const byte_width: u16 = if (self.show_bytes and most > 0 and area.width >= 48) @intCast(most * 2) else 0;

        var it = rows.visible(self, n, area);
        while (it.next()) |row| {
            const ins = self.instructions[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, n - 1), buf);
            const here = self.counter != null and self.counter.? == ins.address;
            var rest = rows.left(row.rect, if (here) "▶ " else "  ", self.counter_style.over(base), buf);
            if (with_arrows) rest = rows.skip(rest, lanes + 2);
            rest = rows.leftFmt(rest, "{x:0>6}", .{ins.address}, self.address_style.over(base), buf);
            rest = rows.skip(rest, 2);
            if (byte_width > 0) {
                var hex = rows.first(rest, byte_width);
                for (ins.bytes[0..@min(ins.bytes.len, 8)]) |byte| hex = rows.leftFmt(hex, "{x:0>2}", .{byte}, self.bytes_style.over(base), buf);
                rest = rows.skip(rest, byte_width + 2);
            }
            rest = rows.column(rest, ins.mnemonic, 6, self.mnemonic_style.over(base), buf);
            rows.cut(rest, ins.operands, base, buf);
        }
        if (with_arrows) self.renderArrows(v, area, buf);
    }

    fn renderArrows(self: DisassemblyView, v: rows.Viewport, area: Rect, buf: *Buffer) void {
        // The last row each lane is in use for, one more than its index.
        var used: [lanes]usize = @splat(0);
        const x = area.x + 2;
        for (self.instructions, 0..) |ins, from| {
            const to = self.indexOf(ins.target orelse continue) orelse continue;
            const top = @min(from, to);
            const bottom = @max(from, to);
            if (top == bottom or bottom < v.offset or top >= v.offset + v.height) continue;
            const lane = for (0..lanes) |i| {
                if (used[i] <= top) break i;
            } else continue;
            used[lane] = bottom + 1;
            const col = x + @as(u16, @intCast(lanes - 1 - lane));
            for (@max(top, v.offset)..@min(bottom + 1, v.offset + v.height)) |i| {
                const y = area.y + @as(u16, @intCast(i - v.offset));
                const old = buf.getCell(col, y).style;
                if (i != top and i != bottom) {
                    if (std.mem.eql(u8, buf.getCell(col, y).bytes(), " ")) _ = buf.setString(col, y, "│", 1, self.jump_style.over(old));
                    continue;
                }
                buf.fill(.init(col + 1, y, x + lanes - col, 1), "─", self.jump_style.over(old));
                _ = buf.setString(col, y, if (i == top) "╭" else "╰", 1, self.jump_style.over(old));
                if (i == to) _ = buf.setString(x + lanes, y, "▸", 1, self.jump_style.over(old));
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "a jump is an arrow, and Enter follows it" {
    var view: DisassemblyView = .{ .counter = 0x10, .selected = 2, .instructions = &.{
        .{ .address = 0x10, .mnemonic = "add", .operands = "x0, x0, 1" },
        .{ .address = 0x14, .mnemonic = "cmp", .operands = "x0, 9" },
        .{ .address = 0x18, .mnemonic = "b.ne", .operands = "0x10", .target = 0x10 },
        .{ .address = 0x1c, .mnemonic = "ret" },
    } };
    try expectRender(testing.allocator, 34, 4, view,
        \\▶   ╭▸ 000010  add    x0, x0, 1
        \\    │  000014  cmp    x0, 9
        \\    ╰─ 000018  b.ne   0x10
        \\       00001c  ret
    );
    _ = view.handleKey(.{ .code = .enter }, .init(0, 0, 34, 4));
    try testing.expectEqual(0, view.selected);
}
