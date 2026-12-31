//! `BrowserStepCard`: headless web-agent action card displaying step number,
//! action badge, navigated URL, DOM selector, HTTP status, and extracted text.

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

pub const BrowserActionKind = enum {
    navigate,
    click,
    type_text,
    extract,
    screenshot,
};

pub const BrowserStepCard = struct {
    title: []const u8 = "Browser Agent",
    step_number: u16 = 1,
    action: BrowserActionKind = .navigate,
    url: []const u8 = "https://example.com",
    selector: []const u8 = "",
    input_value: []const u8 = "",
    excerpt: []const u8 = "",
    http_status: u16 = 200,
    duration_ms: u32 = 0,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    action_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    url_info_style: Style = Style.default.withFg(.blue),
    ok_success_style: Style = Style.default.withFg(.green).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    selector_danger_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn actionBadge(a: BrowserActionKind) []const u8 {
        return switch (a) {
            .navigate => "▸ NAVIGATE",
            .click => "● CLICK",
            .type_text => "+ TYPE",
            .extract => "✓ EXTRACT",
            .screenshot => "■ SCREENSHOT",
        };
    }

    pub fn handleKey(self: *BrowserStepCard, key: Key) bool {
        if (!self.focused) return false;
        const idx: usize = @intFromEnum(self.action);
        if (key.is(.left) or key.is(.up) or key.matches('h', .{}) or key.matches('k', .{})) {
            self.action = @enumFromInt(if (idx == 0) 4 else idx - 1);
            return true;
        }
        if (key.is(.right) or key.is(.down) or key.matches('l', .{}) or key.matches('j', .{})) {
            self.action = @enumFromInt((idx + 1) % 5);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *BrowserStepCard, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        const idx: usize = @intFromEnum(self.action);
        if (event.action == .scroll_up) {
            self.action = @enumFromInt(if (idx == 0) 4 else idx - 1);
            return true;
        }
        if (event.action == .scroll_down or event.isLeft(.press)) {
            self.action = @enumFromInt((idx + 1) % 5);
            return true;
        }
        return false;
    }

    pub fn render(self: BrowserStepCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const act_st = self.action_accent_style.over(self.style);
        const st_style = if (self.http_status >= 400)
            self.warn_warning_style.over(self.style)
        else
            self.ok_success_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "HTTP {d} {d}ms", .{ self.http_status, self.duration_ms }, st_style, buf);
            var tbuf: [48]u8 = undefined;
            const full_t = std.fmt.bufPrint(&tbuf, "{s} #{d}", .{ self.title, self.step_number }) catch self.title;
            rows.cut(hdr, full_t, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        // Row 0 of body: action pill + URL.
        var r0 = rows.rowRect(body, 0);
        var abuf: [32]u8 = undefined;
        const apill = std.fmt.bufPrint(
            &abuf,
            "{s}[{s}] ",
            .{ if (self.focused) "◆" else " ", actionBadge(self.action) },
        ) catch actionBadge(self.action);
        r0 = rows.left(
            r0,
            apill,
            if (self.focused) self.selected_style.over(act_st) else act_st,
            buf,
        );
        rows.cut(r0, self.url, self.url_info_style.over(self.style), buf);

        if (body.height <= 1) return;

        // Row 1 of body: DOM selector + optional typed input.
        var r1 = rows.rowRect(body, 1);
        r1 = rows.left(r1, "  dom: ", meta, buf);
        const sel_txt = if (self.selector.len > 0) self.selector else "document.body";
        if (self.input_value.len > 0) {
            r1 = rows.left(r1, sel_txt, self.selector_danger_style.over(self.style), buf);
            r1 = rows.left(r1, " <- ", meta, buf);
            rows.cut(r1, self.input_value, self.label_style.over(self.style), buf);
        } else {
            rows.cut(r1, sel_txt, self.selector_danger_style.over(self.style), buf);
        }

        if (body.height <= 2) return;

        // Row 2 of body: extracted text excerpt.
        var r2 = rows.rowRect(body, 2);
        r2 = rows.left(r2, "  txt: ", meta, buf);
        rows.cut(
            r2,
            if (self.excerpt.len > 0) self.excerpt else "(no text extracted)",
            self.label_style.over(self.style),
            buf,
        );
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "browser step card cycles web actions and renders selector and excerpt" {
    var bsc: BrowserStepCard = .{
        .title = "Market Scraper",
        .step_number = 4,
        .action = .extract,
        .url = "https://rungis-market.example/produce/morels",
        .selector = "table.spot-quotes tr:first-child",
        .excerpt = "Fresh Morels (Jura) - EUR 68.00/kg - In Stock",
        .http_status = 200,
        .duration_ms = 412,
    };
    try testing.expect(bsc.handleKey(.{ .code = .right }));
    try testing.expectEqual(BrowserActionKind.screenshot, bsc.action);
    try testing.expect(bsc.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 52, 5)));
    try testing.expectEqual(BrowserActionKind.navigate, bsc.action);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 52, 5));
    defer buf.deinit();
    bsc.render(.init(0, 0, 52, 5), &buf);
    try expectRender(testing.allocator, 0, 0, bsc, "");
    try expectRender(testing.allocator, 1, 1, BrowserStepCard{}, "◆");
}
