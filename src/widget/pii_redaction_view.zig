//! `PiiRedactionView`: sensitive-entity text inspector highlighting detected
//! emails, API keys, SSNs, phone numbers, and names with mask/unmask toggling.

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

pub const PiiKind = enum {
    email,
    api_key,
    ssn,
    phone,
    person,
};

pub const PiiSpan = struct {
    kind: PiiKind,
    raw: []const u8,
    context: []const u8 = "",
};

pub const PiiRedactionView = struct {
    title: []const u8 = "PII Redaction Inspector",
    spans: []const PiiSpan = &.{},
    selected: usize = 0,
    show_unmasked: bool = false,
    show_header: bool = true,
    empty_text: []const u8 = "No PII entities detected",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    masked_success_style: Style = Style.default.withFg(.green).withBold(),
    unmasked_danger_style: Style = Style.default.withFg(.red).withBold(),
    kind_accent_style: Style = Style.default.withFg(.magenta),
    context_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindTag(k: PiiKind) []const u8 {
        return switch (k) {
            .email => "EMAIL  ",
            .api_key => "API_KEY",
            .ssn => "SSN    ",
            .phone => "PHONE  ",
            .person => "PERSON ",
        };
    }

    pub fn placeholder(k: PiiKind) []const u8 {
        return switch (k) {
            .email => "████████@████.██",
            .api_key => "sk-████████████",
            .ssn => "███-██-████",
            .phone => "+1-███-███-████",
            .person => "[REDACTED_NAME]",
        };
    }

    pub fn handleKey(self: *PiiRedactionView, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('m', .{}) or key.matches(' ', .{})) {
            self.show_unmasked = !self.show_unmasked;
            return true;
        }
        const n = self.spans.len;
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
        return false;
    }

    pub fn handleMouse(self: *PiiRedactionView, event: MouseEvent, area: Rect) bool {
        const n = self.spans.len;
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

    pub fn render(self: PiiRedactionView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.spans.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const mask_st = self.masked_success_style.over(self.style);
        const raw_st = self.unmasked_danger_style.over(self.style);
        const kind_st = self.kind_accent_style.over(self.style);
        const ctx_st = self.context_info_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} PII [{s}]",
                .{ n, if (self.show_unmasked) "!UNMASKED" else "MASKED" },
                if (self.show_unmasked) raw_st else mask_st,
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
            const sp = self.spans[idx];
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
            var kbuf: [16]u8 = undefined;
            const ktxt = std.fmt.bufPrint(&kbuf, "[{s}] ", .{kindTag(sp.kind)}) catch "[PII] ";
            rem = rows.left(rem, ktxt, kind_st, buf);

            const val = if (self.show_unmasked) sp.raw else placeholder(sp.kind);
            var vbuf: [48]u8 = undefined;
            const vtxt = std.fmt.bufPrint(&vbuf, "{s} ", .{val}) catch val;
            rem = rows.left(
                rem,
                vtxt,
                if (is_sel) self.selected_style.over(self.style) else if (self.show_unmasked) raw_st else mask_st,
                buf,
            );

            if (sp.context.len > 0) {
                rows.cut(rem, sp.context, ctx_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "pii redaction view toggles between redacted placeholders and raw spans" {
    var prv: PiiRedactionView = .{
        .title = "PII Redaction",
        .spans = &.{
            .{ .kind = .email, .raw = "antoine@bistro-lumiere.fr", .context = "reservation contact" },
            .{ .kind = .api_key, .raw = "sk-live-88f19c42e0ab", .context = "POS webhook header" },
            .{ .kind = .phone, .raw = "+1-415-555-0194", .context = "sommelier SMS alert" },
        },
    };
    try testing.expect(!prv.show_unmasked);
    try testing.expect(prv.handleKey(.{ .code = .{ .char = 'm' } }));
    try testing.expect(prv.show_unmasked);
    try testing.expect(prv.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), prv.selected);
    try testing.expect(prv.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), prv.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    prv.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, prv, "");
    try expectRender(testing.allocator, 1, 1, PiiRedactionView{}, "N");
}
