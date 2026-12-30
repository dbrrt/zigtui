//! `SystemdUnitCard`: service unit detail card displaying active state, PID,
//! memory, restart count, drop-in paths, dependencies, and journal tail lines.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const UnitActiveState = enum { active, reloading, activating, inactive, failed };

pub const UnitAction = enum { restart, stop, reload };

pub const SystemdUnitCard = struct {
    unit: []const u8 = "service",
    state: UnitActiveState = .active,
    sub_state: []const u8 = "running",
    pid: u32 = 0,
    memory_bytes: u64 = 0,
    restarts: u32 = 0,
    unit_path: []const u8 = "",
    drop_in: []const u8 = "",
    dependencies: []const u8 = "",
    journal: []const []const u8 = &.{},
    action: ?UnitAction = null,
    focused: bool = true,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    path_accent_style: Style = Style.default.withFg(.cyan),
    ok_success_style: Style = Style.default.withFg(.green),
    warn_warning_style: Style = Style.default.withFg(.yellow),
    err_danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Unit control action triggered by `r` (restart), `s` (stop), or `l` (reload), once.
    pub fn takeAction(self: *SystemdUnitCard) ?UnitAction {
        return rows.take(&self.action);
    }

    pub fn handleKey(self: *SystemdUnitCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('r', .{}) or key.is(.enter)) {
            self.action = .restart;
            return true;
        }
        if (key.matches('s', .{})) {
            self.action = .stop;
            return true;
        }
        if (key.matches('l', .{})) {
            self.action = .reload;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *SystemdUnitCard, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        if (event.isLeft(.press) and event.row == area.y) {
            self.action = .restart;
            return true;
        }
        return false;
    }

    fn lineStyle(self: SystemdUnitCard, line: []const u8) Style {
        if (std.mem.indexOf(u8, line, "ERR") != null or
            std.mem.indexOf(u8, line, "error") != null or
            std.mem.indexOf(u8, line, "failed") != null)
        {
            return self.err_danger_style.over(self.style);
        }
        if (std.mem.indexOf(u8, line, "WARN") != null or
            std.mem.indexOf(u8, line, "warn") != null)
        {
            return self.warn_warning_style.over(self.style);
        }
        return self.style;
    }

    pub fn render(self: SystemdUnitCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const ok_st = self.ok_success_style.over(self.style);
        const warn_st = self.warn_warning_style.over(self.style);
        const err_st = self.err_danger_style.over(self.style);
        const accent = self.path_accent_style.over(self.style);

        // Row 0: state glyph, unit name, sub-state, pid, memory, restarts.
        var r0 = rows.rowRect(area, 0);
        const st_txt: []const u8 = switch (self.state) {
            .active => "● active ",
            .reloading => "↻ reload ",
            .activating => "◐ start ",
            .inactive => "○ dead ",
            .failed => "✗ failed ",
        };
        const st_style = switch (self.state) {
            .active => ok_st,
            .reloading => accent,
            .activating => warn_st,
            .inactive => meta,
            .failed => err_st,
        };
        r0 = rows.left(r0, st_txt, st_style, buf);

        if (self.restarts > 0) {
            r0 = rows.rightFmt(r0, 8, "↻{d}", .{@min(self.restarts, 9999)}, warn_st, buf);
        }
        if (self.memory_bytes > 0) {
            var mbuf: [32]u8 = undefined;
            r0 = rows.right(r0, format.size(self.memory_bytes, &mbuf), 8, meta, buf);
        }
        if (self.pid > 0) {
            r0 = rows.rightFmt(r0, 8, "pid:{d}", .{@min(self.pid, 9_999_999)}, meta, buf);
        }
        if (self.sub_state.len > 0) {
            var nbuf: [128]u8 = undefined;
            const full = std.fmt.bufPrint(&nbuf, "{s} ({s})", .{ self.unit, self.sub_state }) catch self.unit;
            rows.cut(r0, full, self.title_style.over(self.style), buf);
        } else {
            rows.cut(r0, self.unit, self.title_style.over(self.style), buf);
        }
        if (area.height == 1) return;

        // Row 1: unit file + drop-in path.
        var r1 = rows.rowRect(area, 1);
        r1 = rows.left(r1, "unit  ", meta, buf);
        if (self.drop_in.len > 0) {
            r1 = rows.rightFmt(r1, 8, "+{s}", .{self.drop_in}, accent, buf);
        }
        rows.cut(r1, if (self.unit_path.len > 0) self.unit_path else "-", meta, buf);
        if (area.height == 2) return;

        // Row 2: dependencies.
        var r2 = rows.rowRect(area, 2);
        r2 = rows.left(r2, "deps  ", meta, buf);
        rows.cut(r2, if (self.dependencies.len > 0) self.dependencies else "-", meta, buf);
        if (area.height == 3) return;

        // Rows 3..end: journal tail.
        const avail: usize = area.height - 3;
        const start_idx = self.journal.len -| avail;
        for (self.journal[start_idx..], 0..) |line, i| {
            var jr = rows.rowRect(area, 3 + i);
            jr = rows.left(jr, "│ ", meta, buf);
            rows.cut(jr, line, self.lineStyle(line), buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "systemd unit card renders active state, paths, dependencies and journal tail" {
    var uc: SystemdUnitCard = .{
        .unit = "pos-sync.service",
        .state = .active,
        .sub_state = "running",
        .pid = 4120,
        .memory_bytes = 64 * 1024 * 1024,
        .restarts = 2,
        .unit_path = "/etc/systemd/system/pos-sync.service",
        .drop_in = "10-env.conf",
        .dependencies = "After=network.target postgres.service",
        .journal = &.{
            "19:10:02 connected to orders replica",
            "19:14:18 WARN retry batch #88",
        },
    };
    try expectRender(
        testing.allocator,
        58,
        5,
        uc,
        \\● active pos-sync.service (running)     pid:4120 64 MiB ↻2
        \\unit  /etc/systemd/system/pos-sync.service    +10-env.conf
        \\deps  After=network.target postgres.service
        \\│ 19:10:02 connected to orders replica
        \\│ 19:14:18 WARN retry batch #88
        ,
    );
    try testing.expect(uc.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expectEqual(UnitAction.restart, uc.takeAction().?);
    try testing.expect(uc.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expectEqual(UnitAction.stop, uc.takeAction().?);
    try expectRender(testing.allocator, 0, 0, uc, "");
    try expectRender(testing.allocator, 1, 1, uc, "●");
}
