//! `StructuredOutput`: live structured-response inspector matching incoming
//! JSON/tool fields against an expected schema as tokens stream in.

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

pub const OutputFieldState = enum {
    matched,
    streaming,
    pending,
    invalid,
};

pub const StructuredField = struct {
    name: []const u8,
    expected_type: []const u8,
    value: []const u8 = "",
    required: bool = true,
    state: OutputFieldState = .pending,
};

pub const StructuredOutput = struct {
    title: []const u8 = "Structured Output",
    schema_name: []const u8 = "RecipeSpec",
    fields: []const StructuredField = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No schema fields",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    valid_success_style: Style = Style.default.withFg(.green),
    stream_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    invalid_danger_style: Style = Style.default.withFg(.red).withBold(),
    pending_muted_style: Style = Style.default.withDim(),
    type_info_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn matchedCount(self: StructuredOutput) usize {
        var count: usize = 0;
        for (self.fields) |f| {
            if (f.state == .matched) count += 1;
        }
        return count;
    }

    pub fn hasErrors(self: StructuredOutput) bool {
        for (self.fields) |f| {
            if (f.state == .invalid) return true;
        }
        return false;
    }

    fn stateGlyph(st: OutputFieldState) []const u8 {
        return switch (st) {
            .matched => "✓",
            .streaming => "▸",
            .pending => "·",
            .invalid => "✕",
        };
    }

    fn stateTag(st: OutputFieldState) []const u8 {
        return switch (st) {
            .matched => "OK",
            .streaming => "LIVE",
            .pending => "WAIT",
            .invalid => "ERR!",
        };
    }

    fn stateStyle(self: StructuredOutput, st: OutputFieldState) Style {
        return switch (st) {
            .matched => self.valid_success_style.over(self.style),
            .streaming => self.stream_accent_style.over(self.style),
            .pending => self.pending_muted_style.over(self.style),
            .invalid => self.invalid_danger_style.over(self.style),
        };
    }

    pub fn handleKey(self: *StructuredOutput, key: Key) bool {
        const n = self.fields.len;
        if (!self.focused or n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *StructuredOutput, event: MouseEvent, area: Rect) bool {
        const n = self.fields.len;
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
            self.selected = @min(top + (event.row - body.y), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: StructuredOutput, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.fields.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_n = self.matchedCount();
        const err = self.hasErrors();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            const hdr_st = if (err)
                self.invalid_danger_style.over(self.style)
            else if (ok_n == n)
                self.valid_success_style.over(self.style)
            else
                self.stream_accent_style.over(self.style);
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} {s}",
                .{ ok_n, n, if (err) "INVALID" else if (ok_n == n) "VALID" else "STREAM" },
                hdr_st,
                buf,
            );
            var tbuf: [48]u8 = undefined;
            const full_t = std.fmt.bufPrint(&tbuf, "{s}: {s}", .{ self.title, self.schema_name }) catch self.title;
            rows.cut(hdr, full_t, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const type_st = self.type_info_style.over(self.style);

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const f = self.fields[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 1) continue;

            const st_style = self.stateStyle(f.state);
            _ = buf.setCell(body.x + 1, y, stateGlyph(f.state), st_style);
            if (body.width <= 3) continue;

            var rem: Rect = .init(body.x + 3, y, body.width - 3, 1);
            rem = rows.right(rem, stateTag(f.state), 8, st_style, buf);

            var kbuf: [40]u8 = undefined;
            const req_star: []const u8 = if (f.required) "*" else "";
            const key_txt = std.fmt.bufPrint(&kbuf, "{s}{s} ", .{ f.name, req_star }) catch f.name;
            const k_st = if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style);
            rem = rows.left(rem, key_txt, k_st, buf);

            var tbuf: [28]u8 = undefined;
            const typ_txt = std.fmt.bufPrint(&tbuf, "<{s}> ", .{f.expected_type}) catch "";
            rem = rows.left(rem, typ_txt, type_st, buf);

            const val_txt: []const u8 = if (f.value.len > 0) f.value else "...";
            rows.cut(rem, val_txt, st_style, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "structured output validates live schema fields and flags type errors" {
    var so: StructuredOutput = .{
        .title = "Structured Output",
        .schema_name = "DishExtraction",
        .fields = &.{
            .{ .name = "dish", .expected_type = "string", .value = "\"Saffron Risotto\"", .state = .matched },
            .{ .name = "prep_min", .expected_type = "u16", .value = "35", .state = .matched },
            .{ .name = "steps", .expected_type = "string[]", .value = "[\"Toast rice\", \"Ladle...", .state = .streaming },
            .{ .name = "kcal", .expected_type = "u16", .value = "\"many\"", .state = .invalid },
            .{ .name = "wine", .expected_type = "string", .required = false, .state = .pending },
        },
    };
    try testing.expectEqual(@as(usize, 2), so.matchedCount());
    try testing.expect(so.hasErrors());
    try testing.expect(so.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), so.selected);
    try testing.expect(so.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 48, 7)));
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 48, 7));
    defer buf.deinit();
    so.render(.init(0, 0, 48, 7), &buf);
    try expectRender(testing.allocator, 0, 0, so, "");
    try expectRender(testing.allocator, 1, 1, StructuredOutput{}, "N");
}
