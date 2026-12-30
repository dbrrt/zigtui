//! `KernelLog`: kernel ring buffer (`dmesg`) viewer with boot-offset
//! timestamps, subsystem tags, and severity filtering.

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

pub const KernelSeverity = enum {
    err,
    warn,
    notice,
    info,

    pub fn rank(self: KernelSeverity) u8 {
        return switch (self) {
            .err => 3,
            .warn => 2,
            .notice => 1,
            .info => 0,
        };
    }

    pub fn next(self: KernelSeverity) KernelSeverity {
        return switch (self) {
            .info => .notice,
            .notice => .warn,
            .warn => .err,
            .err => .info,
        };
    }
};

pub const KernelEntry = struct {
    boot_ms: u64 = 0,
    severity: KernelSeverity = .info,
    subsystem: []const u8 = "",
    message: []const u8,
};

pub const KernelLog = struct {
    entries: []const KernelEntry = &.{},
    min_severity: KernelSeverity = .info,
    show_timestamps: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "Kernel log is empty",
    focused: bool = true,
    style: Style = .{},
    danger_style: Style = Style.default.withFg(.red).withBold(),
    warning_style: Style = Style.default.withFg(.yellow),
    accent_style: Style = Style.default.withFg(.cyan),
    info_style: Style = Style.default.withFg(.green),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Underlying `entries` index chosen with Enter or double-click, once.
    pub fn takePicked(self: *KernelLog) ?usize {
        return rows.take(&self.picked);
    }

    fn matches(self: KernelLog, e: KernelEntry) bool {
        return e.severity.rank() >= self.min_severity.rank();
    }

    fn matchCount(self: KernelLog) usize {
        var n: usize = 0;
        for (self.entries) |e| {
            if (self.matches(e)) n += 1;
        }
        return n;
    }

    fn nthIndex(self: KernelLog, rank_idx: usize) ?usize {
        var seen: usize = 0;
        for (self.entries, 0..) |e, idx| {
            if (!self.matches(e)) continue;
            if (seen == rank_idx) return idx;
            seen += 1;
        }
        return null;
    }

    /// `f` cycles `min_severity`, `t` toggles timestamps, and Enter picks an entry.
    pub fn handleKey(self: *KernelLog, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.matches('f', .{})) {
            self.min_severity = self.min_severity.next();
            self.selected = 0;
            self.offset = 0;
            return true;
        }
        if (key.matches('t', .{})) {
            self.show_timestamps = !self.show_timestamps;
            return true;
        }
        const total = self.matchCount();
        if (total == 0) return false;
        if (key.is(.enter)) {
            self.picked = self.nthIndex(@min(self.selected, total - 1));
            return true;
        }
        return rows.handleKey(self, key, total, area.height);
    }

    pub fn handleMouse(self: *KernelLog, event: MouseEvent, area: Rect) bool {
        const total = self.matchCount();
        const hit = rows.handleMouse(self, event, area, total);
        if (hit == .row and event.clicks == 2) self.picked = self.nthIndex(hit.row);
        return hit != .none;
    }

    pub fn render(self: KernelLog, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const total = self.matchCount();
        if (total == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }

        var it = rows.visible(self, total, area);
        while (it.next()) |row| {
            const idx = self.nthIndex(row.index) orelse continue;
            const entry = self.entries[idx];
            const current = row.index == @min(self.selected, total - 1);
            const base = rows.start(self, row.rect, current, buf);
            const meta = self.meta_style.over(base);

            const tag, const sev_st = switch (entry.severity) {
                .err => .{ "ERR", self.danger_style.over(base) },
                .warn => .{ "WRN", self.warning_style.over(base) },
                .notice => .{ "NTC", self.info_style.over(base) },
                .info => .{ "INF", meta },
            };

            var rest = row.rect;
            if (self.show_timestamps and rest.width >= 16) {
                const secs = @min(entry.boot_ms / 1000, 99_999);
                const millis = entry.boot_ms % 1000;
                var ts_buf: [20]u8 = undefined;
                const ts = std.fmt.bufPrint(&ts_buf, "[{d: >5}.{d:0>3}]", .{ secs, millis }) catch "[    0.000]";
                rest = rows.column(rest, ts, 11, meta, buf);
            }
            rest = rows.column(rest, tag, 3, sev_st, buf);
            if (entry.subsystem.len > 0) {
                rest = rows.left(rest, entry.subsystem, self.accent_style.over(base), buf);
                rest = rows.left(rest, ": ", meta, buf);
            }
            rows.cut(rest, entry.message, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "kernel log renders boot timestamps, subsystem tags and severity filter" {
    var klog: KernelLog = .{
        .entries = &.{
            .{ .boot_ms = 4_120, .severity = .info, .subsystem = "nvme0", .message = "64 queues ready" },
            .{ .boot_ms = 18_050, .severity = .err, .subsystem = "ext4", .message = "journal checksum mismatch" },
        },
    };
    try expectRender(
        testing.allocator,
        52,
        2,
        klog,
        \\[    4.120] INF nvme0: 64 queues ready
        \\[   18.050] ERR ext4: journal checksum mismatch
        ,
    );
    const area: Rect = .init(0, 0, 52, 2);
    try testing.expect(klog.handleKey(.{ .code = .{ .char = 'f' } }, area));
    try testing.expectEqual(KernelSeverity.notice, klog.min_severity);
    try expectRender(testing.allocator, 0, 0, klog, "");
    try expectRender(testing.allocator, 1, 1, KernelLog{}, "K");
}
