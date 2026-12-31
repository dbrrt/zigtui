//! `LakehouseSnapshots`: Iceberg/Delta table time-travel log listing snapshot
//! ID, operation (`append` / `overwrite` / `compact`), added files, and rows.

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

pub const SnapshotOpKind = enum {
    append,
    overwrite,
    compact_replace,
    delete_rows,
};

pub const LakehouseSnapshotRow = struct {
    snapshot_id: []const u8,
    op: SnapshotOpKind = .append,
    added_files: u16 = 12,
    delta_rows_label: []const u8 = "+84k",
    age_label: []const u8 = "14m",
    is_current_head: bool = false,
};

pub const LakehouseSnapshots = struct {
    table_title: []const u8 = "Iceberg Snapshots: lake.orders",
    snapshots: []const LakehouseSnapshotRow = &.{},
    selected: usize = 0,
    timetravel_requested: ?usize = null,
    show_file_deltas: bool = true,
    show_row_deltas: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No lakehouse snapshots committed",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    append_success_style: Style = Style.default.withFg(.green),
    compact_info_style: Style = Style.default.withFg(.cyan),
    overwrite_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    delete_danger_style: Style = Style.default.withFg(.red),
    head_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalAddedFiles(self: LakehouseSnapshots) u32 {
        var sum: u32 = 0;
        for (self.snapshots) |sn| sum +|= sn.added_files;
        return sum;
    }

    pub fn takeTimeTravel(self: *LakehouseSnapshots) ?usize {
        const t = self.timetravel_requested;
        self.timetravel_requested = null;
        return t;
    }

    pub fn handleKey(self: *LakehouseSnapshots, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('f', .{})) {
            self.show_file_deltas = !self.show_file_deltas;
            return true;
        }
        if (key.matches('r', .{})) {
            self.show_row_deltas = !self.show_row_deltas;
            return true;
        }
        const n = self.snapshots.len;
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
        if (key.is(.enter)) {
            self.timetravel_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *LakehouseSnapshots, event: MouseEvent, area: Rect) bool {
        const n = self.snapshots.len;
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
            if (next == cur) self.timetravel_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: LakehouseSnapshots, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.snapshots.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const app_st = self.append_success_style.over(self.style);
        const cmp_st = self.compact_info_style.over(self.style);
        const ovw_st = self.overwrite_warning_style.over(self.style);
        const del_st = self.delete_danger_style.over(self.style);
        const hed_st = self.head_accent_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} snaps · +{d}f",
                .{ n, self.totalAddedFiles() },
                cmp_st,
                buf,
            );
            rows.cut(hdr, self.table_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const sn = self.snapshots[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const op_st = switch (sn.op) {
                .append => app_st,
                .overwrite => ovw_st,
                .compact_replace => cmp_st,
                .delete_rows => del_st,
            };
            const op_tag = switch (sn.op) {
                .append => "[+APP] ",
                .overwrite => "[▲OVW] ",
                .compact_replace => "[~CMP] ",
                .delete_rows => "[-DEL] ",
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {s}", .{sn.age_label}, meta, buf);
            if (self.show_row_deltas) {
                rem = rows.rightFmt(rem, 6, " {s}r", .{sn.delta_rows_label}, op_st, buf);
            }
            if (self.show_file_deltas) {
                rem = rows.rightFmt(rem, 6, " +{d}f", .{sn.added_files}, meta, buf);
            }

            rem = rows.left(rem, op_tag, op_st, buf);
            if (sn.is_current_head) {
                rem = rows.left(rem, "HEAD ", hed_st, buf);
            }
            rows.cut(
                rem,
                sn.snapshot_id,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "lakehouse snapshots sums added parquet files and requests time travel" {
    var ls: LakehouseSnapshots = .{
        .snapshots = &.{
            .{ .snapshot_id = "89140229104", .op = .append, .added_files = 18, .delta_rows_label = "+142k", .age_label = "4m", .is_current_head = true },
            .{ .snapshot_id = "89139804512", .op = .compact_replace, .added_files = 4, .delta_rows_label = "+0", .age_label = "1h" },
        },
    };
    try testing.expectEqual(@as(u32, 22), ls.totalAddedFiles());
    try testing.expect(ls.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ls.selected);
    try testing.expect(ls.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), ls.takeTimeTravel());
    try testing.expect(ls.handleKey(.{ .code = .{ .char = 'f' } }));
    try testing.expect(!ls.show_file_deltas);
    try testing.expect(ls.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expect(!ls.show_row_deltas);
    try testing.expect(ls.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ls.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ls.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ls, "");
    try expectRender(testing.allocator, 1, 1, LakehouseSnapshots{}, "N");
}
