//! `BranchHotspots`: disassembly annotated with branch misprediction rates,
//! loop trip counts, and sampled cycle shares.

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

pub const BranchInstructionRow = struct {
    pc_addr: u64,
    mnemonic: []const u8,
    mispredict_tenths_pct: u16 = 0,
    trip_count: u32 = 0,
    cycle_share_pct: u8 = 0,
};

pub const BranchHotspots = struct {
    symbol_name: []const u8 = "hotLoop",
    branches: []const BranchInstructionRow = &.{},
    selected: usize = 0,
    jump_requested: ?usize = null,
    show_trips: bool = true,
    show_cycles: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No branch samples recorded",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    hot_danger_style: Style = Style.default.withFg(.red).withBold(),
    warm_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    ok_success_style: Style = Style.default.withFg(.green),
    addr_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn peakMispredictTenths(self: BranchHotspots) u16 {
        var peak: u16 = 0;
        for (self.branches) |b| {
            if (b.mispredict_tenths_pct > peak) peak = b.mispredict_tenths_pct;
        }
        return @min(peak, 1000);
    }

    pub fn takeJump(self: *BranchHotspots) ?usize {
        const j = self.jump_requested;
        self.jump_requested = null;
        return j;
    }

    pub fn handleKey(self: *BranchHotspots, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('t', .{})) {
            self.show_trips = !self.show_trips;
            return true;
        }
        if (key.matches('c', .{})) {
            self.show_cycles = !self.show_cycles;
            return true;
        }
        const n = self.branches.len;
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
        if (key.is(.enter) or key.matches('g', .{})) {
            self.jump_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *BranchHotspots, event: MouseEvent, area: Rect) bool {
        const n = self.branches.len;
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
            if (next == cur) self.jump_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: BranchHotspots, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.branches.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const hot_st = self.hot_danger_style.over(self.style);
        const wrm_st = self.warm_warning_style.over(self.style);
        const ok_st = self.ok_success_style.over(self.style);
        const adr_st = self.addr_info_style.over(self.style);
        const peak = self.peakMispredictTenths();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} br · peak {d}.{d}%",
                .{ n, peak / 10, peak % 10 },
                if (peak >= 100) hot_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.symbol_name, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const br = self.branches[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const tenths: u16 = @min(br.mispredict_tenths_pct, 1000);
            const m_st = if (tenths >= 100) hot_st else if (tenths >= 30) wrm_st else ok_st;
            const mark: []const u8 = if (tenths >= 100) "✕" else if (tenths >= 30) "!" else "✓";

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_cycles) {
                rem = rows.rightFmt(rem, 6, " {d:>2}%cyc", .{@min(br.cycle_share_pct, 100)}, meta, buf);
            }
            if (self.show_trips) {
                rem = rows.rightFmt(rem, 6, " x{d}", .{br.trip_count}, meta, buf);
            }

            var abuf: [16]u8 = undefined;
            const atxt = std.fmt.bufPrint(&abuf, "0x{x:0>4} ", .{br.pc_addr & 0xffff}) catch "";
            rem = rows.left(rem, atxt, adr_st, buf);

            var mbuf: [20]u8 = undefined;
            const mtxt = std.fmt.bufPrint(&mbuf, "[{s}{d:>2}.{d}%] ", .{ mark, tenths / 10, tenths % 10 }) catch "";
            rem = rows.left(rem, mtxt, m_st, buf);

            rows.cut(
                rem,
                br.mnemonic,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "branch hotspots finds peak misprediction rate and jumps to instruction" {
    var bh: BranchHotspots = .{
        .symbol_name = "whiskSimd+branch",
        .branches = &.{
            .{ .pc_addr = 0x1042, .mnemonic = "jb .clamp_brix", .mispredict_tenths_pct = 184, .trip_count = 4096, .cycle_share_pct = 38 },
            .{ .pc_addr = 0x105c, .mnemonic = "jne .loop_lane", .mispredict_tenths_pct = 8, .trip_count = 65536, .cycle_share_pct = 12 },
        },
    };
    try testing.expectEqual(@as(u16, 184), bh.peakMispredictTenths());
    try testing.expect(bh.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), bh.selected);
    try testing.expect(bh.handleKey(.{ .code = .{ .char = 'g' } }));
    try testing.expectEqual(@as(?usize, 1), bh.takeJump());
    try testing.expect(bh.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!bh.show_trips);
    try testing.expect(bh.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!bh.show_cycles);
    try testing.expect(bh.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), bh.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    bh.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, bh, "");
    try expectRender(testing.allocator, 1, 1, BranchHotspots{}, "N");
}
