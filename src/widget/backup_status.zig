//! `BackupStatus`: backup targets with schedule, recovery-point age, snapshot
//! count, size, verification badge, and verify/restore requests.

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

pub const BackupVerify = enum { verified, pending, failed };

pub const BackupAction = enum { inspect, verify, restore };

pub const BackupTarget = struct {
    name: []const u8,
    schedule: []const u8 = "",
    rpo_age_ms: u64 = 0,
    snapshots: u32 = 0,
    size_bytes: u64 = 0,
    status: BackupVerify = .verified,
};

pub const BackupStatus = struct {
    targets: []const BackupTarget = &.{},
    rpo_warn_ms: u64 = 86_400_000,
    show_schedule: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No backup targets",
    focused: bool = true,
    style: Style = .{},
    success_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = struct { action: BackupAction, index: usize };

    /// Pending `.inspect`, `.verify`, or `.restore` request, once.
    pub fn takeRequest(self: *BackupStatus) ?Request {
        return rows.take(&self.request);
    }

    /// `v` verifies, `r` restores, and Enter inspects the selected target.
    pub fn handleKey(self: *BackupStatus, key: Key, area: Rect) bool {
        if (!self.focused or self.targets.len == 0) return false;
        const cur = @min(self.selected, self.targets.len - 1);
        if (key.is(.enter)) {
            self.request = .{ .action = .inspect, .index = cur };
            return true;
        }
        if (key.matches('v', .{})) {
            self.request = .{ .action = .verify, .index = cur };
            return true;
        }
        if (key.matches('r', .{})) {
            self.request = .{ .action = .restore, .index = cur };
            return true;
        }
        return rows.handleKey(self, key, self.targets.len, area.height);
    }

    pub fn handleMouse(self: *BackupStatus, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.targets.len);
        if (hit == .row and event.clicks == 2) {
            self.request = .{ .action = .inspect, .index = hit.row };
        }
        return hit != .none;
    }

    pub fn render(self: BackupStatus, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.targets.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }

        const warn_ms = @max(self.rpo_warn_ms, 1);
        var it = rows.visible(self, self.targets.len, area);
        while (it.next()) |row| {
            const t = self.targets[row.index];
            const current = row.index == @min(self.selected, self.targets.len - 1);
            const base = rows.start(self, row.rect, current, buf);
            const meta = self.meta_style.over(base);

            const badge, const badge_st = switch (t.status) {
                .verified => .{ "✓ ok  ", self.success_style.over(base) },
                .pending => .{ "◌ pend", self.warning_style.over(base) },
                .failed => .{ "✗ fail", self.danger_style.over(base) },
            };

            var rest = rows.column(row.rect, badge, 6, badge_st, buf);

            var sz_buf: [32]u8 = undefined;
            rest = rows.right(rest, format.size(t.size_bytes, &sz_buf), 10, meta, buf);
            rest = rows.rightFmt(rest, 10, "{d}snap", .{t.snapshots}, meta, buf);

            var age_buf: [32]u8 = undefined;
            const age_str = format.duration(t.rpo_age_ms, &age_buf);
            if (t.rpo_age_ms >= warn_ms) {
                rest = rows.rightFmt(rest, 8, "!rpo {s}", .{age_str}, self.warning_style.over(base), buf);
            } else {
                rest = rows.rightFmt(rest, 8, "rpo {s}", .{age_str}, meta, buf);
            }

            if (self.show_schedule and t.schedule.len > 0) {
                rest = rows.right(rest, t.schedule, 8, meta, buf);
            }
            rows.cut(rest, t.name, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "backup status renders verification badges, RPO warnings and snapshots" {
    var bs: BackupStatus = .{
        .rpo_warn_ms = 7_200_000,
        .targets = &.{
            .{ .name = "orders-pg", .schedule = "hourly", .rpo_age_ms = 1_800_000, .snapshots = 24, .size_bytes = 4 * 1024 * 1024 * 1024, .status = .verified },
            .{ .name = "receipts-s3", .schedule = "daily", .rpo_age_ms = 10_800_000, .snapshots = 7, .size_bytes = 512 * 1024 * 1024, .status = .failed },
        },
    };
    try expectRender(
        testing.allocator,
        58,
        2,
        bs,
        \\✓ ok   orders-pg         hourly rpo 30m 00s 24snap 4.0 GiB
        \\✗ fail receipts-s3         daily !rpo 3h 00m 7snap 512 MiB
        ,
    );
    const area: Rect = .init(0, 0, 58, 2);
    try testing.expect(bs.handleKey(.{ .code = .{ .char = 'v' } }, area));
    const req = bs.takeRequest().?;
    try testing.expectEqual(BackupAction.verify, req.action);
    try expectRender(testing.allocator, 0, 0, bs, "");
    try expectRender(testing.allocator, 1, 1, BackupStatus{}, "N");
}
