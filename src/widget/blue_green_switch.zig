//! `BlueGreenSwitch`: dual-environment slot card comparing active `Blue` and
//! staged `Green` versions, health probes, warm-up readiness, and swap action.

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

pub const DeployColorSlot = enum {
    blue,
    green,
};

pub const SlotEnvironment = struct {
    version: []const u8,
    ready_pods: u16 = 6,
    desired_pods: u16 = 6,
    probe_ok: bool = true,
    smoke_passed: bool = true,
    p95_ms: u16 = 22,
};

pub const BlueGreenSwitch = struct {
    service_name: []const u8 = "Blue/Green: checkout-svc",
    active_slot: DeployColorSlot = .blue,
    focused_slot: DeployColorSlot = .green,
    blue: SlotEnvironment = .{ .version = "v2.8.4" },
    green: SlotEnvironment = .{ .version = "v2.9.0" },
    swap_requested: bool = false,
    show_probes: bool = true,
    show_latency: bool = true,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    live_success_style: Style = Style.default.withFg(.green).withBold(),
    staged_info_style: Style = Style.default.withFg(.cyan).withBold(),
    unready_danger_style: Style = Style.default.withFg(.red).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stagedEnv(self: BlueGreenSwitch) SlotEnvironment {
        return switch (self.active_slot) {
            .blue => self.green,
            .green => self.blue,
        };
    }

    pub fn canSafeSwap(self: BlueGreenSwitch) bool {
        const stg = self.stagedEnv();
        return stg.probe_ok and stg.smoke_passed and stg.ready_pods >= stg.desired_pods and stg.desired_pods > 0;
    }

    pub fn takeSwap(self: *BlueGreenSwitch) bool {
        const s = self.swap_requested;
        self.swap_requested = false;
        return s;
    }

    pub fn handleKey(self: *BlueGreenSwitch, key: Key) bool {
        if (!self.focused) return false;
        if (key.is(.up) or key.is(.down) or key.matches('j', .{}) or key.matches('k', .{})) {
            self.focused_slot = if (self.focused_slot == .blue) .green else .blue;
            return true;
        }
        if (key.matches('p', .{})) {
            self.show_probes = !self.show_probes;
            return true;
        }
        if (key.matches('l', .{})) {
            self.show_latency = !self.show_latency;
            return true;
        }
        if (key.is(.enter) or key.matches('s', .{})) {
            self.swap_requested = true;
            self.active_slot = if (self.active_slot == .blue) .green else .blue;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *BlueGreenSwitch, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        if (event.action == .scroll_up or event.action == .scroll_down) {
            self.focused_slot = if (self.focused_slot == .blue) .green else .blue;
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const clicked: DeployColorSlot = if (event.row == body.y) .blue else .green;
            if (clicked == self.focused_slot) {
                self.swap_requested = true;
                self.active_slot = if (self.active_slot == .blue) .green else .blue;
            } else {
                self.focused_slot = clicked;
            }
            return true;
        }
        return false;
    }

    fn renderSlotRow(
        self: BlueGreenSwitch,
        row: Rect,
        slot: DeployColorSlot,
        env: SlotEnvironment,
        buf: *Buffer,
    ) void {
        const is_live = (self.active_slot == slot);
        const is_sel = (self.focused_slot == slot) and self.focused;
        const liv_st = self.live_success_style.over(self.style);
        const stg_st = self.staged_info_style.over(self.style);
        const bad_st = self.unready_danger_style.over(self.style);
        const meta = self.meta_style.over(self.style);

        _ = buf.setCell(
            row.x,
            row.y,
            if (is_sel) "◆" else " ",
            if (is_sel) self.selected_style.over(self.style) else self.style,
        );
        if (row.width <= 2) return;

        const healthy = env.probe_ok and env.smoke_passed and env.ready_pods >= env.desired_pods;
        var rem: Rect = .init(row.x + 2, row.y, row.width - 2, 1);

        if (self.show_latency) {
            rem = rows.rightFmt(rem, 6, " p95:{d}ms", .{env.p95_ms}, meta, buf);
        }
        if (self.show_probes) {
            const p_txt = if (!env.probe_ok) " [✕PROBE]" else if (!env.smoke_passed) " [~SMOKE]" else " [✓READY]";
            rem = rows.right(rem, p_txt, 6, if (healthy) liv_st else bad_st, buf);
        }
        rem = rows.rightFmt(
            rem,
            6,
            " {d}/{d}pod",
            .{ env.ready_pods, env.desired_pods },
            if (env.ready_pods >= env.desired_pods) liv_st else bad_st,
            buf,
        );

        rem = rows.left(
            rem,
            if (is_live) "[●LIVE]   " else "[•STAGED] ",
            if (is_live) liv_st else stg_st,
            buf,
        );
        rem = rows.left(
            rem,
            switch (slot) {
                .blue => "BLUE  ",
                .green => "GREEN ",
            },
            stg_st,
            buf,
        );
        rows.cut(
            rem,
            env.version,
            if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
            buf,
        );
    }

    pub fn render(self: BlueGreenSwitch, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);

        const liv_st = self.live_success_style.over(self.style);
        const wrn_st = self.warn_warning_style.over(self.style);
        const meta = self.meta_style.over(self.style);
        const safe = self.canSafeSwap();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.right(
                hdr,
                if (safe) " [s:SWAP READY]" else " [!STAGED UNREADY]",
                6,
                if (safe) liv_st else wrn_st,
                buf,
            );
            rows.cut(hdr, self.service_name, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        self.renderSlotRow(rows.rowRect(body, 0), .blue, self.blue, buf);
        if (body.height >= 2) {
            self.renderSlotRow(rows.rowRect(body, 1), .green, self.green, buf);
        }
        if (body.height >= 3) {
            const hint = rows.rowRect(body, 2);
            const active_name = if (self.active_slot == .blue) "BLUE" else "GREEN";
            const staged_name = if (self.active_slot == .blue) "GREEN" else "BLUE";
            var hbuf: [56]u8 = undefined;
            const htxt = std.fmt.bufPrint(&hbuf, "traffic ──▸ {s} · standby: {s} (Enter/s to swap)", .{ active_name, staged_name }) catch "";
            rows.cut(hint, htxt, meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "blue green switch checks staged readiness and swaps traffic slot" {
    var bg: BlueGreenSwitch = .{
        .active_slot = .blue,
        .blue = .{ .version = "v2.8.4", .ready_pods = 6, .desired_pods = 6 },
        .green = .{ .version = "v2.9.0", .ready_pods = 6, .desired_pods = 6, .probe_ok = true, .smoke_passed = true },
    };
    try testing.expect(bg.canSafeSwap());
    try testing.expect(bg.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(bg.takeSwap());
    try testing.expectEqual(DeployColorSlot.green, bg.active_slot);
    try testing.expect(bg.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!bg.show_probes);
    try testing.expect(bg.handleKey(.{ .code = .{ .char = 'l' } }));
    try testing.expect(!bg.show_latency);
    try testing.expect(bg.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 4)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 4));
    defer buf.deinit();
    bg.render(.init(0, 0, 56, 4), &buf);
    try expectRender(testing.allocator, 0, 0, bg, "");
    try expectRender(testing.allocator, 1, 1, BlueGreenSwitch{}, " ");
}
