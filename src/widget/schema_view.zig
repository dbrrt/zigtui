//! `SchemaView`: nested JSON Schema or API payload field tree with types,
//! required markers, defaults, and descriptions.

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

pub const SchemaField = struct {
    name: []const u8,
    type_name: []const u8,
    depth: u8 = 0,
    required: bool = false,
    default_value: []const u8 = "",
    description: []const u8 = "",
};

pub const SchemaView = struct {
    title: []const u8 = "",
    fields: []const SchemaField = &.{},
    show_header: bool = true,
    show_defaults: bool = true,
    show_descriptions: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No schema fields",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    key_style: Style = Style.default.withBold(),
    type_accent_style: Style = Style.default.withFg(.cyan),
    required_style: Style = Style.default.withFg(.red).withBold(),
    default_info_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Field index chosen with Enter or double-click, once.
    pub fn takePicked(self: *SchemaView) ?usize {
        return rows.take(&self.picked);
    }

    fn bodyArea(self: SchemaView, area: Rect) Rect {
        return rows.below(area, @intFromBool(self.show_header and area.height > 1));
    }

    pub fn handleKey(self: *SchemaView, key: Key, area: Rect) bool {
        return rows.pickKey(self, key, "picked", self.fields.len, self.bodyArea(area).height);
    }

    pub fn handleMouse(self: *SchemaView, event: MouseEvent, area: Rect) bool {
        return rows.pickMouse(self, event, "picked", self.bodyArea(area), self.fields.len);
    }

    pub fn render(self: SchemaView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.show_header and area.height > 1) {
            var req_count: usize = 0;
            for (self.fields) |f| if (f.required) {
                req_count += 1;
            };
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 10, "{d} fields · {d} req", .{ self.fields.len, req_count }, meta, buf);
            const heading = if (self.title.len > 0) self.title else "schema";
            rows.cut(hdr, heading, self.header_style.over(self.style), buf);
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;
        if (self.fields.len == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        var it = rows.visible(self, self.fields.len, body);
        while (it.next()) |row| {
            const field = self.fields[row.index];
            const current = row.index == @min(self.selected, self.fields.len - 1);
            const base = rows.start(self, row.rect, current, buf);
            const row_meta = self.meta_style.over(base);

            const indent: usize = @as(usize, @min(field.depth, 4)) * 2;
            var rest = rows.skip(row.rect, indent);
            if (field.depth > 0) rest = rows.left(rest, "└ ", row_meta, buf);
            rest = rows.left(rest, field.name, self.key_style.over(base), buf);
            if (field.required) rest = rows.left(rest, "*", self.required_style.over(base), buf);
            rest = rows.left(rest, ": ", row_meta, buf);
            rest = rows.left(rest, field.type_name, self.type_accent_style.over(base), buf);
            if (self.show_defaults and field.default_value.len > 0) {
                rest = rows.left(rest, " = ", row_meta, buf);
                rest = rows.left(rest, field.default_value, self.default_info_style.over(base), buf);
            }
            if (self.show_descriptions and field.description.len > 0 and rest.width > 4) {
                rest = rows.left(rest, "  ", row_meta, buf);
                rows.cut(rest, field.description, row_meta, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "schema view renders nested fields, required markers, defaults and descriptions" {
    var sv: SchemaView = .{
        .title = "OrderPayload",
        .fields = &.{
            .{ .name = "table", .type_name = "u16", .required = true, .description = "Table number" },
            .{ .name = "items", .type_name = "[]Item", .required = true },
            .{ .name = "qty", .type_name = "u8", .depth = 1, .default_value = "1", .description = "Portions" },
        },
    };
    try expectRender(
        testing.allocator,
        48,
        4,
        sv,
        \\OrderPayload                    3 fields · 2 req
        \\table*: u16  Table number
        \\items*: []Item
        \\  └ qty: u8 = 1  Portions
        ,
    );
    const area: Rect = .init(0, 0, 48, 4);
    try testing.expect(sv.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(usize, 0), sv.takePicked().?);
    try expectRender(testing.allocator, 0, 0, sv, "");
    try expectRender(testing.allocator, 1, 1, SchemaView{}, "N");
}
