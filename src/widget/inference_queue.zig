//! `InferenceQueue`: pending generation requests table displaying priority tier,
//! prompt token length, client tag, and queue wait duration.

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

pub const PriorityTier = enum {
    realtime,
    batch,
    background,
};

pub const InferenceRequest = struct {
    id: []const u8,
    tier: PriorityTier = .realtime,
    prompt_tokens: u32 = 0,
    wait_ms: u32 = 0,
    client: []const u8 = "",
};

pub const InferenceQueue = struct {
    title: []const u8 = "Inference Queue",
    requests: []const InferenceRequest = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No pending inference requests",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    realtime_danger_style: Style = Style.default.withFg(.red).withBold(),
    batch_info_style: Style = Style.default.withFg(.cyan),
    bg_muted_style: Style = Style.default.withDim(),
    wait_warning_style: Style = Style.default.withFg(.yellow),
    ok_success_style: Style = Style.default.withFg(.green),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalPromptTokens(self: InferenceQueue) u64 {
        var sum: u64 = 0;
        for (self.requests) |r| sum += r.prompt_tokens;
        return sum;
    }

    pub fn maxWaitMs(self: InferenceQueue) u32 {
        var mx: u32 = 0;
        for (self.requests) |r| mx = @max(mx, r.wait_ms);
        return mx;
    }

    pub fn tierBadge(t: PriorityTier) []const u8 {
        return switch (t) {
            .realtime => "[P0 LIVE ]",
            .batch => "[P1 BATCH]",
            .background => "[P2 BG   ]",
        };
    }

    pub fn handleKey(self: *InferenceQueue, key: Key) bool {
        const n = self.requests.len;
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
        return false;
    }

    pub fn handleMouse(self: *InferenceQueue, event: MouseEvent, area: Rect) bool {
        const n = self.requests.len;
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
            self.selected = @min(top + (event.row - body.y), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: InferenceQueue, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.requests.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const rt_st = self.realtime_danger_style.over(self.style);
        const bt_st = self.batch_info_style.over(self.style);
        const bg_st = self.bg_muted_style.over(self.style);
        const wt_st = self.wait_warning_style.over(self.style);
        const ok_st = self.ok_success_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            const mx_w = self.maxWaitMs();
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} pend  max:{d}ms",
                .{ n, mx_w },
                if (mx_w >= 1000) wt_st else ok_st,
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
            const rq = self.requests[idx];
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
            rem = rows.rightFmt(
                rem,
                4,
                " {d:>4}ms",
                .{rq.wait_ms},
                if (rq.wait_ms >= 1000) wt_st else meta,
                buf,
            );
            rem = rows.rightFmt(rem, 4, " {d:>5}t", .{rq.prompt_tokens}, meta, buf);

            const t_st = switch (rq.tier) {
                .realtime => rt_st,
                .batch => bt_st,
                .background => bg_st,
            };
            var tbuf: [16]u8 = undefined;
            const ttxt = std.fmt.bufPrint(&tbuf, "{s} ", .{tierBadge(rq.tier)}) catch "";
            rem = rows.left(rem, ttxt, t_st, buf);

            var lbuf: [48]u8 = undefined;
            const ltxt = if (rq.client.len > 0)
                std.fmt.bufPrint(&lbuf, "{s} ({s})", .{ rq.id, rq.client }) catch rq.id
            else
                rq.id;
            rows.cut(
                rem,
                ltxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "inference queue sums prompt tokens and tracks max wait time" {
    var iq: InferenceQueue = .{
        .title = "Inference Queue",
        .requests = &.{
            .{ .id = "req-84a", .tier = .realtime, .prompt_tokens = 2400, .wait_ms = 1420, .client = "sommelier-ui" },
            .{ .id = "req-84b", .tier = .batch, .prompt_tokens = 8192, .wait_ms = 390, .client = "menu-translate" },
            .{ .id = "req-84c", .tier = .background, .prompt_tokens = 1520, .wait_ms = 95, .client = "recipe-tagger" },
        },
    };
    try testing.expectEqual(@as(u64, 12_112), iq.totalPromptTokens());
    try testing.expectEqual(@as(u32, 1420), iq.maxWaitMs());
    try testing.expect(iq.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), iq.selected);
    try testing.expect(iq.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), iq.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    iq.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, iq, "");
    try expectRender(testing.allocator, 1, 1, InferenceQueue{}, "N");
}
