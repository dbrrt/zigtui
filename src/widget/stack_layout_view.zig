//! `StackLayoutView`: active stack-frame byte diagram showing return address,
//! saved frame pointer, stack canary, locals, and red zone.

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

pub const StackSlotKind = enum {
    return_addr,
    saved_fp,
    canary,
    local,
    red_zone,
};

pub const StackFrameSlot = struct {
    offset_bp: i16,
    size_bytes: u16 = 8,
    kind: StackSlotKind = .local,
    label: []const u8,
    value_hex: []const u8 = "",
};

pub const StackLayoutView = struct {
    frame_name: []const u8 = "frame #0",
    slots: []const StackFrameSlot = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_values: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No stack frame slots",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ret_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    canary_success_style: Style = Style.default.withFg(.green).withBold(),
    redzone_danger_style: Style = Style.default.withFg(.red).withBold(),
    local_info_style: Style = Style.default.withFg(.cyan),
    fp_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindBadge(k: StackSlotKind) []const u8 {
        return switch (k) {
            .return_addr => "[RET] ",
            .saved_fp => "[SFP] ",
            .canary => "[CAN] ",
            .local => "[LOC] ",
            .red_zone => "[RED] ",
        };
    }

    pub fn totalFrameBytes(self: StackLayoutView) u32 {
        var sum: u32 = 0;
        for (self.slots) |sl| {
            sum +|= sl.size_bytes;
        }
        return sum;
    }

    pub fn takeInspect(self: *StackLayoutView) ?usize {
        const i = self.inspect_requested;
        self.inspect_requested = null;
        return i;
    }

    pub fn handleKey(self: *StackLayoutView, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('v', .{})) {
            self.show_values = !self.show_values;
            return true;
        }
        const n = self.slots.len;
        if (n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (key.is(.enter) or key.matches('i', .{})) {
            self.inspect_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *StackLayoutView, event: MouseEvent, area: Rect) bool {
        const n = self.slots.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (event.action == .scroll_up) {
            self.selected = cur -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.inspect_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: StackLayoutView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.slots.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ret_st = self.ret_accent_style.over(self.style);
        const can_st = self.canary_success_style.over(self.style);
        const red_st = self.redzone_danger_style.over(self.style);
        const loc_st = self.local_info_style.over(self.style);
        const fp_st = self.fp_warning_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "{d}B · {d} slots", .{ self.totalFrameBytes(), n }, loc_st, buf);
            rows.cut(hdr, self.frame_name, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const sl = self.slots[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const k_st = switch (sl.kind) {
                .return_addr => ret_st,
                .saved_fp => fp_st,
                .canary => can_st,
                .local => loc_st,
                .red_zone => red_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_values and sl.value_hex.len > 0) {
                rem = rows.rightFmt(rem, 4, " {s}", .{sl.value_hex}, meta, buf);
            }
            rem = rows.rightFmt(rem, 4, " ({d}B)", .{sl.size_bytes}, meta, buf);

            const sign: []const u8 = if (sl.offset_bp >= 0) "+" else "";
            var obuf: [20]u8 = undefined;
            const otxt = std.fmt.bufPrint(&obuf, "[fp{s}{d}] ", .{ sign, sl.offset_bp }) catch "";
            rem = rows.left(rem, otxt, meta, buf);
            rem = rows.left(rem, kindBadge(sl.kind), k_st, buf);
            rows.cut(
                rem,
                sl.label,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "stack layout view totals frame size and inspects frame slots" {
    var sv: StackLayoutView = .{
        .frame_name = "whiskBatch",
        .slots = &.{
            .{ .offset_bp = 8, .size_bytes = 8, .kind = .return_addr, .label = "ret -> main+0x44", .value_hex = "0x1002b44" },
            .{ .offset_bp = -8, .size_bytes = 8, .kind = .canary, .label = "__stack_chk_guard", .value_hex = "0x9f2a81c0" },
        },
    };
    try testing.expectEqual(@as(u32, 16), sv.totalFrameBytes());
    try testing.expect(sv.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), sv.selected);
    try testing.expect(sv.handleKey(.{ .code = .{ .char = 'i' } }));
    try testing.expectEqual(@as(?usize, 1), sv.takeInspect());
    try testing.expect(sv.handleKey(.{ .code = .{ .char = 'v' } }));
    try testing.expect(!sv.show_values);
    try testing.expect(sv.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), sv.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    sv.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, sv, "");
    try expectRender(testing.allocator, 1, 1, StackLayoutView{}, "N");
}
