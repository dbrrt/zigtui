//! `MockRoutesList`: local HTTP stub & fault-injection rules table mapping path
//! patterns to status codes, artificial latency `ms`, hit count, and fixture file.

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

pub const MockStubRuleRow = struct {
    method_and_pattern: []const u8,
    status_code: u16 = 200,
    fixed_delay_ms: u32 = 0,
    fixture_name: []const u8 = "ok.json",
    hit_count: u32 = 0,
    enabled: bool = true,
};

pub const MockRoutesList = struct {
    server_title: []const u8 = "Stub Server: 127.0.0.1:4010",
    rules: []const MockStubRuleRow = &.{},
    selected: usize = 0,
    toggle_requested: ?usize = null,
    show_delays: bool = true,
    show_fixtures: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No HTTP stub routes configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ok_success_style: Style = Style.default.withFg(.green).withBold(),
    client_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    fault_danger_style: Style = Style.default.withFg(.red).withBold(),
    fixture_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn faultRuleCount(self: MockRoutesList) usize {
        var count: usize = 0;
        for (self.rules) |rl| {
            if (rl.enabled and (rl.status_code >= 500 or rl.fixed_delay_ms >= 500)) count += 1;
        }
        return count;
    }

    pub fn takeToggle(self: *MockRoutesList) ?usize {
        const req = self.toggle_requested;
        self.toggle_requested = null;
        return req;
    }

    pub fn handleKey(self: *MockRoutesList, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('d', .{})) {
            self.show_delays = !self.show_delays;
            return true;
        }
        if (key.matches('f', .{})) {
            self.show_fixtures = !self.show_fixtures;
            return true;
        }
        const n = self.rules.len;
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
        if (key.is(.enter) or key.matches(' ', .{})) {
            self.toggle_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *MockRoutesList, event: MouseEvent, area: Rect) bool {
        const n = self.rules.len;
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
            if (next == cur) self.toggle_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: MockRoutesList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.rules.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.ok_success_style.over(self.style);
        const wrn_st = self.client_warning_style.over(self.style);
        const flt_st = self.fault_danger_style.over(self.style);
        const fix_st = self.fixture_info_style.over(self.style);
        const faults = self.faultRuleCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} stubs | {d} fault",
                .{ n, faults },
                if (faults > 0) flt_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.server_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const rl = self.rules[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const code_st = if (!rl.enabled)
                meta
            else if (rl.status_code >= 500)
                flt_st
            else if (rl.status_code >= 400)
                wrn_st
            else
                ok_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " #{d}", .{rl.hit_count}, meta, buf);
            if (self.show_delays and rl.fixed_delay_ms > 0) {
                rem = rows.rightFmt(
                    rem,
                    6,
                    " +{d}ms",
                    .{rl.fixed_delay_ms},
                    if (rl.fixed_delay_ms >= 500) wrn_st else meta,
                    buf,
                );
            }
            if (self.show_fixtures and rl.fixture_name.len > 0) {
                rem = rows.rightFmt(rem, 6, " {s}", .{rl.fixture_name}, fix_st, buf);
            }

            var cbuf: [16]u8 = undefined;
            const ctxt = std.fmt.bufPrint(&cbuf, "{s}{d} ", .{ if (rl.enabled) "✓" else ".", rl.status_code }) catch "";
            rem = rows.left(rem, ctxt, code_st, buf);

            rows.cut(
                rem,
                rl.method_and_pattern,
                if (is_sel)
                    self.selected_style.over(self.style)
                else if (!rl.enabled)
                    meta
                else
                    self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "mock routes list counts active fault stubs and toggles delays and fixtures" {
    var mrl: MockRoutesList = .{
        .rules = &.{
            .{ .method_and_pattern = "GET /v2/menus/*", .status_code = 200, .fixed_delay_ms = 20, .fixture_name = "menu.json", .hit_count = 42 },
            .{ .method_and_pattern = "POST /v2/payments", .status_code = 503, .fixed_delay_ms = 1200, .fixture_name = " outage.json", .hit_count = 7 },
        },
    };
    try testing.expectEqual(@as(usize, 1), mrl.faultRuleCount());
    try testing.expect(mrl.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), mrl.selected);
    try testing.expect(mrl.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), mrl.takeToggle());
    try testing.expect(mrl.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!mrl.show_delays);
    try testing.expect(mrl.handleKey(.{ .code = .{ .char = 'f' } }));
    try testing.expect(!mrl.show_fixtures);
    try testing.expect(mrl.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), mrl.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    mrl.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, mrl, "");
    try expectRender(testing.allocator, 1, 1, MockRoutesList{}, "N");
}
