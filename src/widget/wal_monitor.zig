//! `WalMonitor`: write-ahead log LSN rate, archived/unarchived segment count,
//! checkpoint distance, and pg_wal disk reserve bar.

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

pub const WalMonitor = struct {
    cluster_name: []const u8 = "WAL: pg-recipes-0",
    current_lsn: []const u8 = "0/9F4C18A0",
    write_mb_per_s: u16 = 48,
    archived_segments: u32 = 1420,
    pending_archive: u16 = 4,
    checkpoint_pct: u8 = 64,
    disk_used_pct: u8 = 38,
    checkpoint_requested: bool = false,
    show_archive_stats: bool = true,
    show_checkpoint_bar: bool = true,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    healthy_success_style: Style = Style.default.withFg(.green).withBold(),
    busy_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    pressure_danger_style: Style = Style.default.withFg(.red).withBold(),
    lsn_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn isUnderDiskPressure(self: WalMonitor) bool {
        return self.disk_used_pct >= 80 or self.pending_archive >= 32;
    }

    pub fn takeCheckpoint(self: *WalMonitor) bool {
        const c = self.checkpoint_requested;
        self.checkpoint_requested = false;
        return c;
    }

    pub fn handleKey(self: *WalMonitor, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('a', .{})) {
            self.show_archive_stats = !self.show_archive_stats;
            return true;
        }
        if (key.matches('k', .{})) {
            self.show_checkpoint_bar = !self.show_checkpoint_bar;
            return true;
        }
        if (key.matches('c', .{}) or key.is(.enter)) {
            self.checkpoint_requested = true;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *WalMonitor, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        if (event.isLeft(.press)) {
            self.checkpoint_requested = true;
            return true;
        }
        return false;
    }

    fn renderGaugeRow(
        row: Rect,
        label: []const u8,
        pct_raw: u8,
        suffix: []const u8,
        fill_st: Style,
        trk_st: Style,
        lbl_st: Style,
        meta_st: Style,
        buf: *Buffer,
    ) void {
        if (row.isEmpty()) return;
        const pct: u8 = @min(pct_raw, 100);
        var rem = row;
        rem = rows.right(rem, suffix, 6, meta_st, buf);
        rem = rows.rightFmt(rem, 6, " {d:>3}%", .{pct}, fill_st, buf);
        rem = rows.left(rem, label, lbl_st, buf);
        if (rem.width < 4) return;
        const bw: u16 = rem.width;
        const filled: u16 = @intCast((@as(u32, bw) * pct) / 100);
        var c: u16 = 0;
        while (c < bw) : (c += 1) {
            _ = buf.setCell(rem.x + c, rem.y, if (c < filled) "█" else "░", if (c < filled) fill_st else trk_st);
        }
    }

    pub fn render(self: WalMonitor, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);

        const ok_st = self.healthy_success_style.over(self.style);
        const wrn_st = self.busy_warning_style.over(self.style);
        const dng_st = self.pressure_danger_style.over(self.style);
        const lsn_st = self.lsn_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);
        const lbl_st = self.label_style.over(self.style);
        const meta = self.meta_style.over(self.style);

        var r: u16 = 0;
        if (self.show_header and area.height > 1) {
            var hdr = rows.rowRect(area, r);
            r += 1;
            hdr = rows.rightFmt(hdr, 6, " {d} MB/s", .{self.write_mb_per_s}, wrn_st, buf);
            hdr = rows.rightFmt(hdr, 6, " LSN:{s}", .{self.current_lsn}, lsn_st, buf);
            hdr = rows.left(
                hdr,
                if (self.focused) "◆ " else "  ",
                if (self.focused) self.selected_style.over(self.style) else meta,
                buf,
            );
            rows.cut(hdr, self.cluster_name, self.header_style.over(self.style), buf);
        }

        if (r < area.height) {
            const dsk = @min(self.disk_used_pct, 100);
            const d_st = if (dsk >= 80) dng_st else if (dsk >= 60) wrn_st else ok_st;
            renderGaugeRow(rows.rowRect(area, r), "  pg_wal disk ", dsk, " [c:CKPT]", d_st, trk_st, lbl_st, meta, buf);
            r += 1;
        }

        if (r < area.height and self.show_checkpoint_bar) {
            const ckp = @min(self.checkpoint_pct, 100);
            const c_st = if (ckp >= 85) wrn_st else lsn_st;
            renderGaugeRow(rows.rowRect(area, r), "  ckptbudget  ", ckp, " max_wal ", c_st, trk_st, lbl_st, meta, buf);
            r += 1;
        }

        if (r < area.height and self.show_archive_stats) {
            var arow = rows.rowRect(area, r);
            const p_st = if (self.pending_archive >= 32) dng_st else if (self.pending_archive > 0) wrn_st else ok_st;
            arow = rows.rightFmt(arow, 6, " pending:{d} seg", .{self.pending_archive}, p_st, buf);
            var abuf: [48]u8 = undefined;
            const atxt = std.fmt.bufPrint(&abuf, "  archive: {d} shipped to S3", .{self.archived_segments}) catch "";
            rows.cut(arow, atxt, meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "wal monitor detects disk pressure and triggers manual checkpoint" {
    var wm: WalMonitor = .{ .disk_used_pct = 84, .pending_archive = 6 };
    try testing.expect(wm.isUnderDiskPressure());
    try testing.expect(wm.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(wm.takeCheckpoint());
    try testing.expect(wm.handleKey(.{ .code = .{ .char = 'a' } }));
    try testing.expect(!wm.show_archive_stats);
    try testing.expect(wm.handleKey(.{ .code = .{ .char = 'k' } }));
    try testing.expect(!wm.show_checkpoint_bar);
    try testing.expect(wm.handleMouse(.{ .col = 4, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 4)));
    try testing.expect(wm.takeCheckpoint());
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 4));
    defer buf.deinit();
    wm.render(.init(0, 0, 56, 4), &buf);
    try expectRender(testing.allocator, 0, 0, wm, "");
    try expectRender(testing.allocator, 1, 1, WalMonitor{}, " ");
}
