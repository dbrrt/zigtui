//! `HpaScalerCard`: horizontal/vertical autoscaler card plotting current vs
//! target replica count, min/max guardrails, metric triggers, and cooldown.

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

pub const ScalerMode = enum {
    steady,
    scaling_up,
    scaling_down,
    cooldown,
};

pub const AutoscalerTrigger = struct {
    metric_name: []const u8,
    current_val: u32 = 0,
    target_val: u32 = 100,
    unit: []const u8 = "%",
};

pub const HpaScalerCard = struct {
    workload_title: []const u8 = "HPA: api-deployment",
    min_replicas: u16 = 2,
    current_replicas: u16 = 4,
    target_replicas: u16 = 6,
    max_replicas: u16 = 12,
    cooldown_secs: u16 = 45,
    mode: ScalerMode = .scaling_up,
    triggers: []const AutoscalerTrigger = &.{},
    selected: usize = 0,
    override_requested: bool = false,
    show_replica_bar: bool = true,
    show_cooldown: bool = true,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    steady_success_style: Style = Style.default.withFg(.green).withBold(),
    scale_info_style: Style = Style.default.withFg(.cyan).withBold(),
    hot_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    cap_danger_style: Style = Style.default.withFg(.red).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn modeBadge(m: ScalerMode) []const u8 {
        return switch (m) {
            .steady => "[=STDY]",
            .scaling_up => "[▲UP]  ",
            .scaling_down => "[▼DOWN]",
            .cooldown => "[~COOL]",
        };
    }

    pub fn visibleRowCount(self: HpaScalerCard) usize {
        const base: usize = @intFromBool(self.show_replica_bar);
        const total = base +| self.triggers.len;
        return @max(total, 1);
    }

    pub fn takeOverride(self: *HpaScalerCard) bool {
        const o = self.override_requested;
        self.override_requested = false;
        return o;
    }

    pub fn handleKey(self: *HpaScalerCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('b', .{})) {
            self.show_replica_bar = !self.show_replica_bar;
            return true;
        }
        if (key.matches('c', .{})) {
            self.show_cooldown = !self.show_cooldown;
            return true;
        }
        if (key.is(.enter) or key.matches('o', .{})) {
            self.override_requested = true;
            return true;
        }
        const n = self.visibleRowCount();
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

    pub fn handleMouse(self: *HpaScalerCard, event: MouseEvent, area: Rect) bool {
        const n = self.visibleRowCount();
        if (area.isEmpty() or !area.contains(event.position())) return false;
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
            if (next == cur) self.override_requested = true;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: HpaScalerCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const std_st = self.steady_success_style.over(self.style);
        const scl_st = self.scale_info_style.over(self.style);
        const hot_st = self.hot_warning_style.over(self.style);
        const cap_st = self.cap_danger_style.over(self.style);
        const trk_st = self.track_style.over(self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.visibleRowCount();
        const sel: usize = @min(self.selected, n - 1);
        const at_cap = self.target_replicas >= self.max_replicas and self.max_replicas > 0;
        const m_st = if (at_cap) cap_st else switch (self.mode) {
            .steady => std_st,
            .scaling_up => hot_st,
            .scaling_down, .cooldown => scl_st,
        };

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            if (self.show_cooldown) {
                hdr = rows.rightFmt(hdr, 6, " cd:{d}s", .{self.cooldown_secs}, meta, buf);
            }
            hdr = rows.rightFmt(
                hdr,
                6,
                " {s} {d}->{d}",
                .{ modeBadge(self.mode), self.current_replicas, self.target_replicas },
                m_st,
                buf,
            );
            rows.cut(hdr, self.workload_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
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
            if (self.show_replica_bar and idx == 0) {
                rem = rows.rightFmt(
                    rem,
                    6,
                    " min:{d} max:{d}",
                    .{ self.min_replicas, self.max_replicas },
                    meta,
                    buf,
                );
                rem = rows.left(
                    rem,
                    "replicas   ",
                    if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                    buf,
                );
                if (rem.width < 4) continue;
                const cap: u64 = @max(self.max_replicas, 1);
                const cur_x: u16 = @intCast(@min((@as(u64, self.current_replicas) * rem.width) / cap, rem.width));
                const tgt_x: u16 = @intCast(@min((@as(u64, self.target_replicas) * rem.width) / cap, rem.width - 1));
                var cx: u16 = 0;
                while (cx < rem.width) : (cx += 1) {
                    if (cx == tgt_x) {
                        _ = buf.setCell(rem.x + cx, y, "▸", hot_st);
                    } else if (cx < cur_x) {
                        _ = buf.setCell(rem.x + cx, y, "█", scl_st);
                    } else {
                        _ = buf.setCell(rem.x + cx, y, "░", trk_st);
                    }
                }
            } else {
                const trig_idx = idx -| @as(usize, @intFromBool(self.show_replica_bar));
                if (trig_idx < self.triggers.len) {
                    const tr = self.triggers[trig_idx];
                    const over_tgt = tr.current_val > tr.target_val;
                    const t_st = if (over_tgt) hot_st else std_st;
                    rem = rows.rightFmt(
                        rem,
                        6,
                        " {d}{s}/{d}{s}",
                        .{ tr.current_val, tr.unit, tr.target_val, tr.unit },
                        t_st,
                        buf,
                    );
                    var mbuf: [18]u8 = undefined;
                    const mtxt = std.fmt.bufPrint(&mbuf, "{s:<10} ", .{tr.metric_name}) catch tr.metric_name;
                    rem = rows.left(
                        rem,
                        mtxt,
                        if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                        buf,
                    );
                    if (rem.width < 4) continue;
                    const scale_max: u64 = @max(@as(u64, tr.target_val) * 2, @max(tr.current_val, 1));
                    const filled: u16 = @intCast(@min((@as(u64, tr.current_val) * rem.width) / scale_max, rem.width));
                    const mark: u16 = @intCast(@min((@as(u64, tr.target_val) * rem.width) / scale_max, rem.width - 1));
                    var cx: u16 = 0;
                    while (cx < rem.width) : (cx += 1) {
                        if (cx == mark) {
                            _ = buf.setCell(rem.x + cx, y, "│", scl_st);
                        } else if (cx < filled) {
                            _ = buf.setCell(rem.x + cx, y, "█", t_st);
                        } else {
                            _ = buf.setCell(rem.x + cx, y, "░", trk_st);
                        }
                    }
                } else {
                    rows.cut(rem, "No autoscaler triggers", meta, buf);
                }
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "hpa scaler card plots replica target and metric triggers and toggles cooldown" {
    var hp: HpaScalerCard = .{
        .workload_title = "HPA: bistro-checkout",
        .min_replicas = 2,
        .current_replicas = 5,
        .target_replicas = 8,
        .max_replicas = 12,
        .cooldown_secs = 30,
        .mode = .scaling_up,
        .triggers = &.{
            .{ .metric_name = "cpu_util", .current_val = 84, .target_val = 65, .unit = "%" },
            .{ .metric_name = "order_rps", .current_val = 420, .target_val = 300, .unit = "/s" },
        },
    };
    try testing.expectEqual(@as(usize, 3), hp.visibleRowCount());
    try testing.expect(hp.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), hp.selected);
    try testing.expect(hp.handleKey(.{ .code = .{ .char = 'o' } }));
    try testing.expect(hp.takeOverride());
    try testing.expect(hp.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!hp.show_replica_bar);
    try testing.expect(hp.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!hp.show_cooldown);
    try testing.expect(hp.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), hp.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    hp.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, hp, "");
    try expectRender(testing.allocator, 1, 1, HpaScalerCard{}, "◆");
}
