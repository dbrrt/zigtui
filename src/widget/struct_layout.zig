//! `StructLayout`: memory layout of a struct's fields with byte offsets, sizes,
//! alignment padding holes, and share bars.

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

pub const StructField = struct {
    name: []const u8,
    type_name: []const u8 = "",
    offset_bytes: u32 = 0,
    size_bytes: u32 = 0,
    is_padding: bool = false,
};

pub const StructLayout = struct {
    type_name: []const u8 = "",
    align_bytes: u16 = 8,
    fields: []const StructField = &.{},
    show_header: bool = true,
    show_bars: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "Empty struct",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    accent_style: Style = Style.default.withFg(.cyan),
    pad_warning_style: Style = Style.default.withFg(.yellow),
    offset_style: Style = Style.default.withDim(),
    unfilled_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Field index chosen with Enter or double-click, once.
    pub fn takePicked(self: *StructLayout) ?usize {
        return rows.take(&self.picked);
    }

    /// Total byte span covered by `fields`.
    pub fn totalBytes(self: StructLayout) u64 {
        var end: u64 = 0;
        for (self.fields) |f| {
            end = @max(end, @as(u64, f.offset_bytes) + @as(u64, f.size_bytes));
        }
        return end;
    }

    /// Total alignment padding bytes across `fields`.
    pub fn paddingBytes(self: StructLayout) u64 {
        var pad: u64 = 0;
        for (self.fields) |f| {
            if (f.is_padding) pad +|= f.size_bytes;
        }
        return pad;
    }

    fn bodyArea(self: StructLayout, area: Rect) Rect {
        return rows.below(area, @intFromBool(self.show_header and area.height > 1));
    }

    pub fn handleKey(self: *StructLayout, key: Key, area: Rect) bool {
        return rows.pickKey(self, key, "picked", self.fields.len, self.bodyArea(area).height);
    }

    pub fn handleMouse(self: *StructLayout, event: MouseEvent, area: Rect) bool {
        return rows.pickMouse(self, event, "picked", self.bodyArea(area), self.fields.len);
    }

    pub fn render(self: StructLayout, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const total = self.totalBytes();
        const pad = self.paddingBytes();

        if (self.show_header and area.height > 1) {
            var head = rows.rowRect(area, 0);
            if (pad > 0) {
                head = rows.rightFmt(head, 8, "pad {d}B", .{pad}, self.pad_warning_style.over(self.style), buf);
            } else {
                head = rows.right(head, "0B pad", 8, meta, buf);
            }
            const title = if (self.type_name.len > 0) self.type_name else "struct";
            head = rows.left(head, title, self.header_style.over(self.style), buf);
            _ = rows.leftFmt(head, " · {d}B align {d}", .{ total, self.align_bytes }, meta, buf);
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;
        if (self.fields.len == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        const denom: f64 = @floatFromInt(@max(total, 1));
        var it = rows.visible(self, self.fields.len, body);
        while (it.next()) |row| {
            const field = self.fields[row.index];
            const current = row.index == @min(self.selected, self.fields.len - 1);
            const base = rows.start(self, row.rect, current, buf);
            const row_meta = self.meta_style.over(base);
            const pad_st = self.pad_warning_style.over(base);
            const fill_st = if (field.is_padding) pad_st else self.accent_style.over(base);

            var off_buf: [20]u8 = undefined;
            const off_str = std.fmt.bufPrint(&off_buf, "+{d:0>2}", .{field.offset_bytes}) catch "+?";
            var rest = rows.column(row.rect, off_str, 4, self.offset_style.over(base), buf);

            if (self.show_bars and rest.width >= 20) {
                const bar_w: u16 = 8;
                const bar_rect: Rect = .init(rest.right() - bar_w, rest.y, bar_w, 1);
                const share = std.math.clamp(@as(f64, @floatFromInt(field.size_bytes)) / denom, 0, 1);
                rows.bar(bar_rect, share, fill_st, self.unfilled_style.over(base), buf);
                rest = rows.first(rest, rest.width - bar_w - 1);
            }

            var sz_buf: [20]u8 = undefined;
            const sz_str = std.fmt.bufPrint(&sz_buf, "{d}B", .{field.size_bytes}) catch "";
            rest = rows.right(rest, sz_str, 6, if (field.is_padding) pad_st else row_meta, buf);

            if (field.is_padding) {
                rows.cut(rest, "░ [pad]", pad_st, buf);
            } else {
                if (field.type_name.len > 0) rest = rows.right(rest, field.type_name, 6, row_meta, buf);
                rows.cut(rest, field.name, base, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "struct layout offsets, padding holes and byte bars" {
    var layout: StructLayout = .{
        .type_name = "Ticket",
        .align_bytes = 8,
        .fields = &.{
            .{ .name = "id", .type_name = "u64", .offset_bytes = 0, .size_bytes = 8 },
            .{ .name = "table", .type_name = "u8", .offset_bytes = 8, .size_bytes = 1 },
            .{ .name = "pad", .offset_bytes = 9, .size_bytes = 7, .is_padding = true },
        },
    };
    try testing.expectEqual(@as(u64, 16), layout.totalBytes());
    try testing.expectEqual(@as(u64, 7), layout.paddingBytes());
    try expectRender(testing.allocator, 44, 4, layout,
        \\Ticket · 16B align 8                  pad 7B
        \\+00  id                      u64 8B ━━━━────
        \\+08  table                    u8 1B ━───────
        \\+09  ░ [pad]                     7B ━━━━────
    );
    const area: Rect = .init(0, 0, 44, 4);
    try testing.expect(layout.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(usize, 0), layout.takePicked().?);
    try expectRender(testing.allocator, 0, 0, layout, "");
    try expectRender(testing.allocator, 1, 1, StructLayout{}, "E");
}
