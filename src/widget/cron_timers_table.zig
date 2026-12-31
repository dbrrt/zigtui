//! `CronTimersTable`: unified `systemd.timer`, `cron`, and `launchd` schedule
//! table displaying next trigger countdown, missed runs, and last exit status.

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

pub const TimerBackendKind = enum {
    systemd_timer,
    cron_job,
    launchd_agent,
};

pub const CronTimerRow = struct {
    backend: TimerBackendKind = .systemd_timer,
    unit_or_spec: []const u8,
    next_due: []const u8,
    last_exit: i16 = 0,
    missed_runs: u16 = 0,
    enabled: bool = true,
};

pub const CronTimersTable = struct {
    title: []const u8 = "Scheduled Timers & Cron",
    timers: []const CronTimerRow = &.{},
    selected: usize = 0,
    trigger_now_requested: ?usize = null,
    show_backend: bool = true,
    show_exit_code: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No scheduled timers registered",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ok_success_style: Style = Style.default.withFg(.green).withBold(),
    missed_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    failed_danger_style: Style = Style.default.withFg(.red).withBold(),
    backend_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn backendTag(b: TimerBackendKind) []const u8 {
        return switch (b) {
            .systemd_timer => "TMR ",
            .cron_job => "CRON",
            .launchd_agent => "LNCH",
        };
    }

    pub fn failingCount(self: CronTimersTable) usize {
        var count: usize = 0;
        for (self.timers) |t| {
            if (t.last_exit != 0 or t.missed_runs > 0) count += 1;
        }
        return count;
    }

    pub fn takeTriggerNow(self: *CronTimersTable) ?usize {
        const req = self.trigger_now_requested;
        self.trigger_now_requested = null;
        return req;
    }

    pub fn handleKey(self: *CronTimersTable, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('b', .{})) {
            self.show_backend = !self.show_backend;
            return true;
        }
        if (key.matches('e', .{})) {
            self.show_exit_code = !self.show_exit_code;
            return true;
        }
        const n = self.timers.len;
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
        if (key.is(.enter) or key.matches('r', .{})) {
            self.trigger_now_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *CronTimersTable, event: MouseEvent, area: Rect) bool {
        const n = self.timers.len;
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
            if (next == cur) self.trigger_now_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: CronTimersTable, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.timers.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.ok_success_style.over(self.style);
        const mis_st = self.missed_warning_style.over(self.style);
        const err_st = self.failed_danger_style.over(self.style);
        const bk_st = self.backend_info_style.over(self.style);
        const fails = self.failingCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} healthy",
                .{ n -| fails, n },
                if (fails > 0) err_st else ok_st,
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
            const t = self.timers[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const t_st = if (t.last_exit != 0)
                err_st
            else if (t.missed_runs > 0 or !t.enabled)
                mis_st
            else
                ok_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);

            if (self.show_exit_code) {
                if (t.missed_runs > 0) {
                    rem = rows.rightFmt(rem, 6, " rc={d}!{d}", .{ t.last_exit, t.missed_runs }, t_st, buf);
                } else {
                    rem = rows.rightFmt(rem, 6, " rc={d}", .{t.last_exit}, t_st, buf);
                }
            }

            rem = rows.rightFmt(rem, 6, " in {s}", .{t.next_due}, if (t.enabled) bk_st else meta, buf);

            if (self.show_backend) {
                rem = rows.left(rem, backendTag(t.backend), bk_st, buf);
                rem = rows.left(rem, " ", meta, buf);
            }

            rows.cut(
                rem,
                t.unit_or_spec,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "cron timers table detects non-zero exit codes and toggles backend and exit" {
    var ct: CronTimersTable = .{
        .timers = &.{
            .{ .backend = .systemd_timer, .unit_or_spec = "zpool-scrub.timer", .next_due = "4h12m", .last_exit = 0 },
            .{ .backend = .cron_job, .unit_or_spec = "eod-pos-close.sh", .next_due = "18m", .last_exit = 2, .missed_runs = 1 },
        },
    };
    try testing.expectEqual(@as(usize, 1), ct.failingCount());
    try testing.expect(ct.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ct.selected);
    try testing.expect(ct.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), ct.takeTriggerNow());
    try testing.expect(ct.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!ct.show_backend);
    try testing.expect(ct.handleKey(.{ .code = .{ .char = 'e' } }));
    try testing.expect(!ct.show_exit_code);
    try testing.expect(ct.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ct.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ct.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ct, "");
    try expectRender(testing.allocator, 1, 1, CronTimersTable{}, "N");
}
