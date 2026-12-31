//! `LoraAdapterList`: hot-swappable LoRA adapters table displaying base model,
//! rank `r`, scaling `alpha`, resident VRAM footprint, and active toggles.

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

pub const LoraAdapter = struct {
    name: []const u8,
    base_model: []const u8 = "llama-3-8b",
    rank: u16 = 16,
    alpha: u16 = 32,
    vram_mb: u32 = 0,
    active: bool = false,
};

pub const LoraAdapterList = struct {
    title: []const u8 = "LoRA Adapters",
    adapters: []const LoraAdapter = &.{},
    selected: usize = 0,
    toggle_requested: ?usize = null,
    show_header: bool = true,
    empty_text: []const u8 = "No LoRA adapters loaded",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green).withBold(),
    inactive_muted_style: Style = Style.default.withDim(),
    rank_accent_style: Style = Style.default.withFg(.magenta),
    base_info_style: Style = Style.default.withFg(.cyan),
    vram_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn activeCount(self: LoraAdapterList) usize {
        var count: usize = 0;
        for (self.adapters) |a| {
            if (a.active) count += 1;
        }
        return count;
    }

    pub fn activeVramMb(self: LoraAdapterList) u64 {
        var sum: u64 = 0;
        for (self.adapters) |a| {
            if (a.active) sum += a.vram_mb;
        }
        return sum;
    }

    pub fn takeToggle(self: *LoraAdapterList) ?usize {
        const t = self.toggle_requested;
        self.toggle_requested = null;
        return t;
    }

    pub fn handleKey(self: *LoraAdapterList, key: Key) bool {
        const n = self.adapters.len;
        if (!self.focused or n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (key.matches(' ', .{}) or key.is(.enter)) {
            self.toggle_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *LoraAdapterList, event: MouseEvent, area: Rect) bool {
        const n = self.adapters.len;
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
            if (next == cur) self.toggle_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: LoraAdapterList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.adapters.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const on_st = self.active_success_style.over(self.style);
        const off_st = self.inactive_muted_style.over(self.style);
        const rnk_st = self.rank_accent_style.over(self.style);
        const bse_st = self.base_info_style.over(self.style);
        const vrm_st = self.vram_warning_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} active ({d}MB)",
                .{ self.activeCount(), n, self.activeVramMb() },
                on_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const ad = self.adapters[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 4, "{d:>4}MB", .{ad.vram_mb}, vrm_st, buf);
            rem = rows.rightFmt(rem, 4, " r{d}/a{d} ", .{ ad.rank, ad.alpha }, rnk_st, buf);
            rem = rows.rightFmt(rem, 4, " {s}", .{ad.base_model}, bse_st, buf);

            rem = rows.left(
                rem,
                if (ad.active) "[●] " else "[·] ",
                if (ad.active) on_st else off_st,
                buf,
            );

            rows.cut(
                rem,
                ad.name,
                if (is_sel) self.selected_style.over(self.style) else if (!ad.active) off_st else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "lora adapter list sums active vram and emits hot-swap toggle requests" {
    var lal: LoraAdapterList = .{
        .title = "LoRA Adapters",
        .adapters = &.{
            .{ .name = "french-pastry-v3", .base_model = "llama3-8b", .rank = 32, .alpha = 64, .vram_mb = 164, .active = true },
            .{ .name = "sommelier-notes", .base_model = "llama3-8b", .rank = 16, .alpha = 32, .vram_mb = 82, .active = true },
            .{ .name = "allergen-strict", .base_model = "qwen2-7b", .rank = 8, .alpha = 16, .vram_mb = 44, .active = false },
        },
    };
    try testing.expectEqual(@as(usize, 2), lal.activeCount());
    try testing.expectEqual(@as(u64, 246), lal.activeVramMb());
    try testing.expect(lal.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), lal.selected);
    try testing.expect(lal.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), lal.takeToggle());
    try testing.expect(lal.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), lal.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    lal.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, lal, "");
    try expectRender(testing.allocator, 1, 1, LoraAdapterList{}, "N");
}
