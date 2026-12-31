//! `ExportFormatBar`: SQL result export configurator (`CSV`, `JSONL`,
//! `SQL INSERT`, `Markdown`, `Parquet`) with delimiter, null-token, and row-limit controls.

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

pub const ResultExportFormat = enum {
    csv,
    jsonl,
    sql_insert,
    markdown,
    parquet,
};

pub const ExportPresetOption = struct {
    preset_label: []const u8,
    format: ResultExportFormat = .csv,
    delimiter: []const u8 = ",",
    null_token: []const u8 = "\\N",
    row_limit: u32 = 10_000,
    gzip: bool = false,
};

pub const ExportFormatBar = struct {
    title: []const u8 = "Export Result Set",
    presets: []const ExportPresetOption = &.{},
    selected: usize = 0,
    export_requested: ?usize = null,
    show_tokens: bool = true,
    show_limits: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No export presets configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green).withBold(),
    compressed_info_style: Style = Style.default.withFg(.cyan),
    format_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    limit_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn formatTag(fmt: ResultExportFormat) []const u8 {
        return switch (fmt) {
            .csv => "CSV   ",
            .jsonl => "JSONL ",
            .sql_insert => "INSERT",
            .markdown => "MD    ",
            .parquet => "PARQ  ",
        };
    }

    pub fn compressedPresetCount(self: ExportFormatBar) usize {
        var count: usize = 0;
        for (self.presets) |pr| {
            if (pr.gzip or pr.format == .parquet) count += 1;
        }
        return count;
    }

    pub fn takeExport(self: *ExportFormatBar) ?usize {
        const req = self.export_requested;
        self.export_requested = null;
        return req;
    }

    pub fn handleKey(self: *ExportFormatBar, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('t', .{})) {
            self.show_tokens = !self.show_tokens;
            return true;
        }
        if (key.matches('l', .{})) {
            self.show_limits = !self.show_limits;
            return true;
        }
        const n = self.presets.len;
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
            self.export_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ExportFormatBar, event: MouseEvent, area: Rect) bool {
        const n = self.presets.len;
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
            if (next == cur) self.export_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ExportFormatBar, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.presets.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const act_st = self.active_success_style.over(self.style);
        const cmp_st = self.compressed_info_style.over(self.style);
        const fmt_st = self.format_accent_style.over(self.style);
        const lim_st = self.limit_warning_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            const active_fmt = formatTag(self.presets[sel].format);
            hdr = rows.rightFmt(
                hdr,
                6,
                "active: {s} ({d})",
                .{ std.mem.trimEnd(u8, active_fmt, " "), n },
                act_st,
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
            const pr = self.presets[idx];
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
            if (pr.gzip) {
                rem = rows.right(rem, " .gz", 6, cmp_st, buf);
            }
            if (self.show_limits) {
                if (pr.row_limit == 0) {
                    rem = rows.right(rem, " max:ALL", 6, act_st, buf);
                } else {
                    rem = rows.rightFmt(rem, 6, " max:{d}", .{pr.row_limit}, lim_st, buf);
                }
            }
            if (self.show_tokens) {
                rem = rows.rightFmt(rem, 6, " sep:'{s}' null:{s}", .{ pr.delimiter, pr.null_token }, meta, buf);
            }

            rem = rows.left(rem, formatTag(pr.format), fmt_st, buf);
            rem = rows.left(rem, " ", self.style, buf);

            rows.cut(
                rem,
                pr.preset_label,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "export format bar tracks compressed presets and toggles tokens and limits" {
    var ef: ExportFormatBar = .{
        .presets = &.{
            .{ .preset_label = "Finance CSV", .format = .csv, .delimiter = ";", .null_token = "NA", .row_limit = 50_000, .gzip = true },
            .{ .preset_label = "Seed SQL", .format = .sql_insert, .delimiter = ",", .null_token = "NULL", .row_limit = 500 },
        },
    };
    try testing.expectEqual(@as(usize, 1), ef.compressedPresetCount());
    try testing.expect(ef.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ef.selected);
    try testing.expect(ef.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), ef.takeExport());
    try testing.expect(ef.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!ef.show_tokens);
    try testing.expect(ef.handleKey(.{ .code = .{ .char = 'l' } }));
    try testing.expect(!ef.show_limits);
    try testing.expect(ef.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ef.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ef.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ef, "");
    try expectRender(testing.allocator, 1, 1, ExportFormatBar{}, "N");
}
