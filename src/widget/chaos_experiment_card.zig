//! `ChaosExperimentCard`: fault-injection control card (`latency`,
//! `packet_loss`, `pod_kill`, `disk_stress`) with blast-radius guard, abort key,
//! and experiment countdown timer.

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

pub const ChaosFaultKind = enum {
    latency,
    packet_loss,
    pod_kill,
    disk_stress,
};

pub const ChaosFaultStep = struct {
    kind: ChaosFaultKind = .latency,
    target_selector: []const u8,
    intensity: []const u8 = "+180ms",
    affected_pods: u16 = 2,
    max_blast_pods: u16 = 4,
    active: bool = true,
};

pub const ChaosExperimentCard = struct {
    experiment_title: []const u8 = "Chaos: checkout-resilience",
    elapsed_secs: u16 = 75,
    duration_secs: u16 = 300,
    faults: []const ChaosFaultStep = &.{},
    selected: usize = 0,
    abort_requested: bool = false,
    show_blast_radius: bool = true,
    show_timer: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No chaos faults armed",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    safe_success_style: Style = Style.default.withFg(.green),
    active_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    breach_danger_style: Style = Style.default.withFg(.red).withBold(),
    fault_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn faultTag(k: ChaosFaultKind) []const u8 {
        return switch (k) {
            .latency => "[LAT]  ",
            .packet_loss => "[LOSS] ",
            .pod_kill => "[KILL] ",
            .disk_stress => "[DISK] ",
        };
    }

    pub fn blastBreachCount(self: ChaosExperimentCard) usize {
        var count: usize = 0;
        for (self.faults) |ft| {
            if (ft.affected_pods > ft.max_blast_pods) count += 1;
        }
        return count;
    }

    pub fn takeAbort(self: *ChaosExperimentCard) bool {
        const a = self.abort_requested;
        self.abort_requested = false;
        return a;
    }

    pub fn handleKey(self: *ChaosExperimentCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('b', .{})) {
            self.show_blast_radius = !self.show_blast_radius;
            return true;
        }
        if (key.matches('t', .{})) {
            self.show_timer = !self.show_timer;
            return true;
        }
        if (key.matches('x', .{}) or key.is(.enter)) {
            self.abort_requested = true;
            return true;
        }
        const n = self.faults.len;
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
        return false;
    }

    pub fn handleMouse(self: *ChaosExperimentCard, event: MouseEvent, area: Rect) bool {
        const n = self.faults.len;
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
            if (next == cur) self.abort_requested = true;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ChaosExperimentCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.faults.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const saf_st = self.safe_success_style.over(self.style);
        const act_st = self.active_warning_style.over(self.style);
        const brc_st = self.breach_danger_style.over(self.style);
        const flt_st = self.fault_info_style.over(self.style);
        const breaches = self.blastBreachCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.right(hdr, " [x:ABORT]", 6, if (breaches > 0) brc_st else act_st, buf);
            if (self.show_timer) {
                hdr = rows.rightFmt(hdr, 6, " {d}s/{d}s", .{ self.elapsed_secs, self.duration_secs }, flt_st, buf);
            }
            rows.cut(hdr, self.experiment_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const ft = self.faults[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const breached = ft.affected_pods > ft.max_blast_pods;
            const row_st = if (breached) brc_st else if (ft.active) act_st else saf_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_blast_radius) {
                rem = rows.rightFmt(
                    rem,
                    6,
                    " blast:{d}/{d}",
                    .{ ft.affected_pods, ft.max_blast_pods },
                    if (breached) brc_st else saf_st,
                    buf,
                );
            }
            rem = rows.rightFmt(rem, 6, " {s}", .{ft.intensity}, row_st, buf);

            rem = rows.left(rem, if (ft.active) "[!LIVE] " else "[·IDLE] ", row_st, buf);
            rem = rows.left(rem, faultTag(ft.kind), flt_st, buf);
            rows.cut(
                rem,
                ft.target_selector,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "chaos experiment card detects blast radius breaches and triggers abort" {
    var ce: ChaosExperimentCard = .{
        .experiment_title = "Chaos: dinner-rush",
        .faults = &.{
            .{ .kind = .latency, .target_selector = "app=order-api", .intensity = "+220ms", .affected_pods = 2, .max_blast_pods = 3, .active = true },
            .{ .kind = .pod_kill, .target_selector = "app=oven-bridge", .intensity = "1/30s", .affected_pods = 3, .max_blast_pods = 2, .active = true },
        },
    };
    try testing.expectEqual(@as(usize, 1), ce.blastBreachCount());
    try testing.expect(ce.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ce.selected);
    try testing.expect(ce.handleKey(.{ .code = .{ .char = 'x' } }));
    try testing.expect(ce.takeAbort());
    try testing.expect(ce.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!ce.show_blast_radius);
    try testing.expect(ce.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!ce.show_timer);
    try testing.expect(ce.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ce.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ce.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ce, "");
    try expectRender(testing.allocator, 1, 1, ChaosExperimentCard{}, "N");
}
