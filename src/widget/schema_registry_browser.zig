//! `SchemaRegistryBrowser`: versioned topic schemas (`Avro` / `Protobuf` /
//! `JSON`) showing compatibility mode, revision number, and field delta count.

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

pub const SchemaWireFormat = enum {
    avro,
    protobuf,
    json_schema,
};

pub const SchemaSubjectRow = struct {
    subject_name: []const u8,
    format: SchemaWireFormat = .avro,
    version: u16 = 1,
    compatibility: []const u8 = "BACKWARD",
    delta_summary: []const u8 = "+1f",
    breaking_draft: bool = false,
};

pub const SchemaRegistryBrowser = struct {
    registry_title: []const u8 = "Schema Registry: kafka-bistro",
    subjects: []const SchemaSubjectRow = &.{},
    selected: usize = 0,
    diff_requested: ?usize = null,
    show_compatibility: bool = true,
    show_deltas: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No schema subjects registered",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    compat_success_style: Style = Style.default.withFg(.green),
    breaking_danger_style: Style = Style.default.withFg(.red).withBold(),
    format_info_style: Style = Style.default.withFg(.cyan).withBold(),
    version_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn formatTag(f: SchemaWireFormat) []const u8 {
        return switch (f) {
            .avro => "[AVRO]  ",
            .protobuf => "[PROTO] ",
            .json_schema => "[JSON]  ",
        };
    }

    pub fn breakingCount(self: SchemaRegistryBrowser) usize {
        var count: usize = 0;
        for (self.subjects) |sb| {
            if (sb.breaking_draft) count += 1;
        }
        return count;
    }

    pub fn takeDiff(self: *SchemaRegistryBrowser) ?usize {
        const d = self.diff_requested;
        self.diff_requested = null;
        return d;
    }

    pub fn handleKey(self: *SchemaRegistryBrowser, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('c', .{})) {
            self.show_compatibility = !self.show_compatibility;
            return true;
        }
        if (key.matches('d', .{})) {
            self.show_deltas = !self.show_deltas;
            return true;
        }
        const n = self.subjects.len;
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
            self.diff_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *SchemaRegistryBrowser, event: MouseEvent, area: Rect) bool {
        const n = self.subjects.len;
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
            if (next == cur) self.diff_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: SchemaRegistryBrowser, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.subjects.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.compat_success_style.over(self.style);
        const brk_st = self.breaking_danger_style.over(self.style);
        const fmt_st = self.format_info_style.over(self.style);
        const ver_st = self.version_accent_style.over(self.style);
        const brks = self.breakingCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} subj · {d} break",
                .{ n, brks },
                if (brks > 0) brk_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.registry_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const sb = self.subjects[idx];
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
            if (self.show_deltas) {
                rem = rows.rightFmt(
                    rem,
                    6,
                    " ({s})",
                    .{sb.delta_summary},
                    if (sb.breaking_draft) brk_st else meta,
                    buf,
                );
            }
            if (self.show_compatibility) {
                rem = rows.rightFmt(
                    rem,
                    6,
                    " [{s}]",
                    .{sb.compatibility},
                    if (sb.breaking_draft) brk_st else ok_st,
                    buf,
                );
            }
            rem = rows.rightFmt(rem, 6, " v{d}", .{sb.version}, ver_st, buf);

            rem = rows.left(rem, formatTag(sb.format), fmt_st, buf);
            if (sb.breaking_draft) {
                rem = rows.left(rem, "!BRK ", brk_st, buf);
            }
            rows.cut(
                rem,
                sb.subject_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "schema registry browser flags breaking drafts and requests revision diff" {
    var sr: SchemaRegistryBrowser = .{
        .subjects = &.{
            .{ .subject_name = "orders.placed-value", .format = .avro, .version = 12, .compatibility = "FULL", .delta_summary = "+1f" },
            .{ .subject_name = "kds.ticket-value", .format = .protobuf, .version = 5, .compatibility = "BACKWARD", .delta_summary = "-1f", .breaking_draft = true },
        },
    };
    try testing.expectEqual(@as(usize, 1), sr.breakingCount());
    try testing.expect(sr.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), sr.selected);
    try testing.expect(sr.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), sr.takeDiff());
    try testing.expect(sr.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!sr.show_compatibility);
    try testing.expect(sr.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!sr.show_deltas);
    try testing.expect(sr.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), sr.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    sr.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, sr, "");
    try expectRender(testing.allocator, 1, 1, SchemaRegistryBrowser{}, "N");
}
