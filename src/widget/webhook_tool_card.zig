//! `WebhookToolCard`: outbound HTTP tool-call card displaying method badge,
//! endpoint URL, HTTP status code, latency, redacted headers, and body preview.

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

pub const HttpMethod = enum {
    get,
    post,
    put,
    patch,
    delete,
};

pub const WebhookHeader = struct {
    name: []const u8,
    value: []const u8,
    redacted: bool = false,
};

pub const WebhookToolCard = struct {
    title: []const u8 = "Webhook Tool",
    method: HttpMethod = .post,
    url: []const u8 = "https://api.example.com/v1/hook",
    status_code: u16 = 200,
    latency_ms: u32 = 0,
    headers: []const WebhookHeader = &.{},
    body_preview: []const u8 = "",
    reveal_redacted: bool = false,
    selected: usize = 0,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    method_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    ok_success_style: Style = Style.default.withFg(.green).withBold(),
    redirect_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    err_danger_style: Style = Style.default.withFg(.red).withBold(),
    redact_info_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn methodName(m: HttpMethod) []const u8 {
        return switch (m) {
            .get => "GET",
            .post => "POST",
            .put => "PUT",
            .patch => "PATCH",
            .delete => "DELETE",
        };
    }

    fn statusStyle(self: WebhookToolCard) Style {
        if (self.status_code >= 500 or self.status_code >= 400) return self.err_danger_style.over(self.style);
        if (self.status_code >= 300) return self.redirect_warning_style.over(self.style);
        return self.ok_success_style.over(self.style);
    }

    fn statusGlyph(code: u16) []const u8 {
        if (code >= 400) return "✕";
        if (code >= 300) return "▲";
        return "✓";
    }

    pub fn handleKey(self: *WebhookToolCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('r', .{}) or key.matches(' ', .{})) {
            self.reveal_redacted = !self.reveal_redacted;
            return true;
        }
        const n = self.headers.len;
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

    pub fn handleMouse(self: *WebhookToolCard, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        const n = self.headers.len;
        if (event.action == .scroll_up and n > 0) {
            const cur: usize = @min(self.selected, n - 1);
            self.selected = cur -| 1;
            return true;
        }
        if (event.action == .scroll_down and n > 0) {
            const cur: usize = @min(self.selected, n - 1);
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            if (has_hdr and event.row == area.y) {
                self.reveal_redacted = !self.reveal_redacted;
                return true;
            }
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const list_area = rows.below(body, 1);
            if (n > 0 and list_area.contains(event.position())) {
                self.selected = @min(@as(usize, event.row - list_area.y), n - 1);
                return true;
            }
            self.reveal_redacted = !self.reveal_redacted;
            return true;
        }
        return false;
    }

    pub fn render(self: WebhookToolCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const st_style = self.statusStyle();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s} {d} {d}ms [{s}]",
                .{
                    statusGlyph(self.status_code),
                    self.status_code,
                    self.latency_ms,
                    if (self.reveal_redacted) "UNMASK" else "MASK",
                },
                st_style,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        // Row 0 of body: method pill + URL.
        var r0 = rows.rowRect(body, 0);
        var mbuf: [20]u8 = undefined;
        const mpill = std.fmt.bufPrint(
            &mbuf,
            "{s}[{s}] ",
            .{ if (self.focused and self.headers.len == 0) "◆" else "", methodName(self.method) },
        ) catch methodName(self.method);
        r0 = rows.left(r0, mpill, self.method_accent_style.over(self.style), buf);
        rows.cut(r0, self.url, self.label_style.over(self.style), buf);

        const below_url = rows.below(body, 1);
        if (below_url.isEmpty()) return;

        const has_body = self.body_preview.len > 0 and below_url.height >= 2;
        const hdr_rows: u16 = if (has_body) below_url.height - 1 else below_url.height;
        const n = self.headers.len;
        const sel: usize = if (n > 0) @min(self.selected, n - 1) else 0;
        const vis: usize = hdr_rows;
        const top: usize = if (sel >= vis and vis > 0) sel - vis + 1 else 0;
        const red_st = self.redact_info_style.over(self.style);

        var r: u16 = 0;
        while (r < hdr_rows and top + r < n) : (r += 1) {
            const idx = top + r;
            const h = self.headers[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = below_url.y + r;

            _ = buf.setCell(
                below_url.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (below_url.width <= 2) continue;

            var rem: Rect = .init(below_url.x + 2, y, below_url.width - 2, 1);
            var nbuf: [36]u8 = undefined;
            const ntxt = std.fmt.bufPrint(&nbuf, "{s}: ", .{h.name}) catch h.name;
            rem = rows.left(
                rem,
                ntxt,
                if (is_sel) self.selected_style.over(self.style) else meta,
                buf,
            );

            const vtxt: []const u8 = if (h.redacted and !self.reveal_redacted) "******** [REDACTED]" else h.value;
            rows.cut(rem, vtxt, if (h.redacted) red_st else self.label_style.over(self.style), buf);
        }

        if (has_body) {
            var bbuf: [96]u8 = undefined;
            const btxt = std.fmt.bufPrint(&bbuf, "  ▸ {s}", .{self.body_preview}) catch self.body_preview;
            rows.cut(.init(below_url.x, below_url.y + hdr_rows, below_url.width, 1), btxt, meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "webhook tool card masks redacted headers and toggles reveal" {
    var wtc: WebhookToolCard = .{
        .title = "Supplier Webhook",
        .method = .post,
        .url = "https://orders.dairy-coop.example/v2/reserve",
        .status_code = 201,
        .latency_ms = 184,
        .headers = &.{
            .{ .name = "Authorization", .value = "Bearer sk-live-8842", .redacted = true },
            .{ .name = "Content-Type", .value = "application/json" },
        },
        .body_preview = "{\"lot\":\"butter-25kg\",\"status\":\"reserved\"}",
    };
    try testing.expect(wtc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), wtc.selected);
    try testing.expect(wtc.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expect(wtc.reveal_redacted);
    try testing.expect(wtc.handleMouse(.{ .col = 6, .row = 0, .button = .left, .action = .press }, .init(0, 0, 54, 6)));
    try testing.expect(!wtc.reveal_redacted);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 54, 6));
    defer buf.deinit();
    wtc.render(.init(0, 0, 54, 6), &buf);
    try expectRender(testing.allocator, 0, 0, wtc, "");
    try expectRender(testing.allocator, 1, 1, WebhookToolCard{}, "◆");
}
