//! `DataDictionary`: searchable business catalog pairing technical column names,
//! PII sensitivity classification, data-steward owner, and business glossary note.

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

pub const PiiSensitivityLevel = enum {
    public_data,
    internal,
    confidential,
    restricted_pii,
};

pub const CatalogEntryRow = struct {
    fq_column: []const u8,
    pii_level: PiiSensitivityLevel = .internal,
    steward_owner: []const u8 = "@data-ops",
    glossary_note: []const u8 = "",
};

pub const DataDictionary = struct {
    catalog_name: []const u8 = "Data Dictionary: bistro_dw",
    entries: []const CatalogEntryRow = &.{},
    selected: usize = 0,
    open_requested: ?usize = null,
    show_stewards: bool = true,
    show_glossary: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No catalog entries indexed",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    public_success_style: Style = Style.default.withFg(.green),
    confidential_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    pii_danger_style: Style = Style.default.withFg(.red).withBold(),
    steward_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn piiTag(lvl: PiiSensitivityLevel) []const u8 {
        return switch (lvl) {
            .public_data => "[PUB]",
            .internal => "[INT]",
            .confidential => "[CNF]",
            .restricted_pii => "[PII]",
        };
    }

    pub fn piiColumnCount(self: DataDictionary) usize {
        var count: usize = 0;
        for (self.entries) |en| {
            if (en.pii_level == .restricted_pii or en.pii_level == .confidential) count += 1;
        }
        return count;
    }

    pub fn takeOpen(self: *DataDictionary) ?usize {
        const req = self.open_requested;
        self.open_requested = null;
        return req;
    }

    pub fn handleKey(self: *DataDictionary, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('o', .{})) {
            self.show_stewards = !self.show_stewards;
            return true;
        }
        if (key.matches('g', .{})) {
            self.show_glossary = !self.show_glossary;
            return true;
        }
        const n = self.entries.len;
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
            self.open_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *DataDictionary, event: MouseEvent, area: Rect) bool {
        const n = self.entries.len;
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
            if (next == cur) self.open_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: DataDictionary, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.entries.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const pub_st = self.public_success_style.over(self.style);
        const cnf_st = self.confidential_warning_style.over(self.style);
        const pii_st = self.pii_danger_style.over(self.style);
        const stw_st = self.steward_info_style.over(self.style);
        const sens_count = self.piiColumnCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} cols | {d} PII/CNF",
                .{ n, sens_count },
                if (sens_count > 0) pii_st else pub_st,
                buf,
            );
            rows.cut(hdr, self.catalog_name, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const en = self.entries[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const badge_st = switch (en.pii_level) {
                .public_data => pub_st,
                .internal => meta,
                .confidential => cnf_st,
                .restricted_pii => pii_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_stewards and en.steward_owner.len > 0) {
                rem = rows.rightFmt(rem, 6, " {s}", .{en.steward_owner}, stw_st, buf);
            }
            if (self.show_glossary and en.glossary_note.len > 0) {
                rem = rows.rightFmt(rem, 6, " ({s})", .{en.glossary_note}, meta, buf);
            }

            rem = rows.left(rem, piiTag(en.pii_level), badge_st, buf);
            rem = rows.left(rem, " ", self.style, buf);

            rows.cut(
                rem,
                en.fq_column,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "data dictionary counts PII columns and toggles stewards and glossary" {
    var dd: DataDictionary = .{
        .entries = &.{
            .{ .fq_column = "guests.phone_e164", .pii_level = .restricted_pii, .steward_owner = "@privacy", .glossary_note = "SMS confirm" },
            .{ .fq_column = "menus.course_slug", .pii_level = .public_data, .steward_owner = "@culinary", .glossary_note = "Web slug" },
        },
    };
    try testing.expectEqual(@as(usize, 1), dd.piiColumnCount());
    try testing.expect(dd.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), dd.selected);
    try testing.expect(dd.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), dd.takeOpen());
    try testing.expect(dd.handleKey(.{ .code = .{ .char = 'o' } }));
    try testing.expect(!dd.show_stewards);
    try testing.expect(dd.handleKey(.{ .code = .{ .char = 'g' } }));
    try testing.expect(!dd.show_glossary);
    try testing.expect(dd.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), dd.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    dd.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, dd, "");
    try expectRender(testing.allocator, 1, 1, DataDictionary{}, "N");
}
