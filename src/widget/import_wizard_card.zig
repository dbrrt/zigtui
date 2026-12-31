//! `ImportWizardCard`: CSV/JSONL/Parquet table-loader previewing inferred
//! column types, nullable flags, type-coercion error counts, and sample values.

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

pub const ImportSourceFormat = enum {
    csv,
    jsonl,
    parquet,
};

pub const InferredImportColRow = struct {
    source_field: []const u8,
    target_sql_type: []const u8 = "text",
    nullable: bool = true,
    coercion_errors: u32 = 0,
    sample_val: []const u8 = "",
};

pub const ImportWizardCard = struct {
    target_table: []const u8 = "IMPORT -> raw.supplier_invoices",
    source_format: ImportSourceFormat = .csv,
    columns: []const InferredImportColRow = &.{},
    selected: usize = 0,
    override_requested: ?usize = null,
    show_samples: bool = true,
    show_nullable: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No source columns inferred",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    clean_success_style: Style = Style.default.withFg(.green),
    error_danger_style: Style = Style.default.withFg(.red).withBold(),
    type_info_style: Style = Style.default.withFg(.cyan),
    format_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn formatBadge(fmt: ImportSourceFormat) []const u8 {
        return switch (fmt) {
            .csv => "CSV",
            .jsonl => "JSONL",
            .parquet => "PARQUET",
        };
    }

    pub fn totalCoercionErrors(self: ImportWizardCard) u64 {
        var total: u64 = 0;
        for (self.columns) |col| {
            total +|= col.coercion_errors;
        }
        return total;
    }

    pub fn takeOverride(self: *ImportWizardCard) ?usize {
        const req = self.override_requested;
        self.override_requested = null;
        return req;
    }

    pub fn handleKey(self: *ImportWizardCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('s', .{})) {
            self.show_samples = !self.show_samples;
            return true;
        }
        if (key.matches('n', .{})) {
            self.show_nullable = !self.show_nullable;
            return true;
        }
        const n = self.columns.len;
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
            self.override_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ImportWizardCard, event: MouseEvent, area: Rect) bool {
        const n = self.columns.len;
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
            if (next == cur) self.override_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ImportWizardCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.columns.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.clean_success_style.over(self.style);
        const err_st = self.error_danger_style.over(self.style);
        const typ_st = self.type_info_style.over(self.style);
        const fmt_st = self.format_accent_style.over(self.style);
        const errs = self.totalCoercionErrors();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "[{s}] {d} errs",
                .{ formatBadge(self.source_format), errs },
                if (errs > 0) err_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.target_table, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const col = self.columns[idx];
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
            if (col.coercion_errors > 0) {
                rem = rows.rightFmt(rem, 6, " ✕{d}err", .{col.coercion_errors}, err_st, buf);
            } else {
                rem = rows.right(rem, " ✓ok", 6, ok_st, buf);
            }

            if (self.show_samples and col.sample_val.len > 0) {
                rem = rows.rightFmt(rem, 6, " e.g.{s}", .{col.sample_val}, meta, buf);
            }
            if (self.show_nullable) {
                rem = rows.right(
                    rem,
                    if (col.nullable) " NULL" else " NOT-NULL",
                    6,
                    fmt_st,
                    buf,
                );
            }

            var tbuf: [24]u8 = undefined;
            const ttxt = std.fmt.bufPrint(&tbuf, "{s} ", .{col.target_sql_type}) catch "";
            rem = rows.left(rem, ttxt, typ_st, buf);

            rows.cut(
                rem,
                col.source_field,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "import wizard card sums coercion errors and toggles samples and nullable" {
    var iw: ImportWizardCard = .{
        .source_format = .csv,
        .columns = &.{
            .{ .source_field = "invoice_no", .target_sql_type = "varchar", .nullable = false, .sample_val = "INV-882" },
            .{ .source_field = "unit_kg_eur", .target_sql_type = "numeric", .nullable = true, .coercion_errors = 4, .sample_val = "14.20" },
        },
    };
    try testing.expectEqual(@as(u64, 4), iw.totalCoercionErrors());
    try testing.expect(iw.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), iw.selected);
    try testing.expect(iw.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), iw.takeOverride());
    try testing.expect(iw.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!iw.show_samples);
    try testing.expect(iw.handleKey(.{ .code = .{ .char = 'n' } }));
    try testing.expect(!iw.show_nullable);
    try testing.expect(iw.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), iw.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    iw.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, iw, "");
    try expectRender(testing.allocator, 1, 1, ImportWizardCard{}, "N");
}
