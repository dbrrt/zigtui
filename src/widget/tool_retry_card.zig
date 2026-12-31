//! `ToolRetryCard`: failed-tool recovery card displaying the error message,
//! exponential backoff timer, mutated arguments diff, and manual retry toggle.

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

pub const RetryStrategy = enum {
    backoff,
    mutated_args,
    fallback_tool,
    aborted,
};

pub const ToolRetryCard = struct {
    title: []const u8 = "Tool Recovery",
    tool_name: []const u8 = "tool_call",
    error_text: []const u8 = "timeout",
    original_args: []const u8 = "{}",
    mutated_args: []const u8 = "{}",
    attempt: u8 = 1,
    max_attempts: u8 = 3,
    backoff_ms: u32 = 1000,
    strategy: RetryStrategy = .backoff,
    retry_requested: bool = false,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    error_danger_style: Style = Style.default.withFg(.red).withBold(),
    backoff_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    mutate_accent_style: Style = Style.default.withFg(.cyan),
    retry_success_style: Style = Style.default.withFg(.green).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn strategyLabel(st: RetryStrategy) []const u8 {
        return switch (st) {
            .backoff => "~ BACKOFF",
            .mutated_args => "▸ MUTATE_ARGS",
            .fallback_tool => "+ FALLBACK",
            .aborted => "✕ ABORTED",
        };
    }

    fn strategyStyle(self: ToolRetryCard) Style {
        return switch (self.strategy) {
            .backoff => self.backoff_warning_style.over(self.style),
            .mutated_args => self.mutate_accent_style.over(self.style),
            .fallback_tool => self.retry_success_style.over(self.style),
            .aborted => self.error_danger_style.over(self.style),
        };
    }

    pub fn handleKey(self: *ToolRetryCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.is(.enter) or key.matches('r', .{}) or key.matches(' ', .{})) {
            self.retry_requested = !self.retry_requested;
            return true;
        }
        const idx: usize = @intFromEnum(self.strategy);
        if (key.is(.left) or key.is(.up) or key.matches('h', .{}) or key.matches('k', .{})) {
            self.strategy = @enumFromInt(if (idx == 0) 3 else idx - 1);
            return true;
        }
        if (key.is(.right) or key.is(.down) or key.matches('l', .{}) or key.matches('j', .{})) {
            self.strategy = @enumFromInt((idx + 1) % 4);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ToolRetryCard, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        const idx: usize = @intFromEnum(self.strategy);
        if (event.action == .scroll_up) {
            self.strategy = @enumFromInt(if (idx == 0) 3 else idx - 1);
            return true;
        }
        if (event.action == .scroll_down) {
            self.strategy = @enumFromInt((idx + 1) % 4);
            return true;
        }
        if (event.isLeft(.press)) {
            self.retry_requested = !self.retry_requested;
            return true;
        }
        return false;
    }

    pub fn render(self: ToolRetryCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const st_style = self.strategyStyle();
        const err_st = self.error_danger_style.over(self.style);

        const max_a: u8 = @max(@as(u8, 1), @max(self.max_attempts, self.attempt));
        const action_badge: []const u8 = if (self.retry_requested) "[RETRY QUEUED]" else "[r:RETRY]";
        const action_st = if (self.retry_requested)
            self.retry_success_style.over(self.style)
        else
            meta;

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.right(hdr, action_badge, 4, action_st, buf);
            hdr = rows.rightFmt(hdr, 6, "try {d}/{d} +{d}ms ", .{ self.attempt, max_a, self.backoff_ms }, st_style, buf);
            var tbuf: [56]u8 = undefined;
            const full_t = std.fmt.bufPrint(
                &tbuf,
                "{s}{s}: {s}",
                .{ if (self.focused) "◆ " else "  ", self.title, self.tool_name },
            ) catch self.tool_name;
            rows.cut(hdr, full_t, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        // Row 0 of body: strategy pill + error summary.
        var r0 = rows.rowRect(body, 0);
        if (!has_hdr) {
            r0 = rows.right(r0, action_badge, 2, action_st, buf);
        }
        var sbuf: [32]u8 = undefined;
        const spill = std.fmt.bufPrint(
            &sbuf,
            "{s}[{s}] ",
            .{ if (!has_hdr and self.focused) "◆" else "", strategyLabel(self.strategy) },
        ) catch strategyLabel(self.strategy);
        r0 = rows.left(
            r0,
            spill,
            if (self.focused) self.selected_style.over(st_style) else st_style,
            buf,
        );
        rows.cut(r0, self.error_text, err_st, buf);

        if (body.height <= 1) return;

        // Row 1: previous failed args (`-`).
        var r1 = rows.rowRect(body, 1);
        r1 = rows.left(r1, "  - args: ", err_st, buf);
        rows.cut(r1, self.original_args, meta, buf);

        if (body.height <= 2) return;

        // Row 2: mutated recovery args (`+`).
        var r2 = rows.rowRect(body, 2);
        r2 = rows.left(r2, "  + next: ", self.mutate_accent_style.over(self.style), buf);
        rows.cut(r2, self.mutated_args, self.label_style.over(self.style), buf);
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "tool retry card cycles recovery strategies and toggles manual retry" {
    var trc: ToolRetryCard = .{
        .title = "Tool Retry",
        .tool_name = "fetch_supplier_quote",
        .error_text = "HTTP 429 rate_limit_exceeded",
        .original_args = "{\"sku\":\"truffle-kg\",\"timeout\":500}",
        .mutated_args = "{\"sku\":\"truffle-kg\",\"timeout\":2500}",
        .attempt = 2,
        .max_attempts = 3,
        .backoff_ms = 2000,
        .strategy = .mutated_args,
    };
    try testing.expect(trc.handleKey(.{ .code = .right }));
    try testing.expectEqual(RetryStrategy.fallback_tool, trc.strategy);
    try testing.expect(trc.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expect(trc.retry_requested);
    try testing.expect(trc.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 52, 5)));
    try testing.expect(!trc.retry_requested);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 52, 5));
    defer buf.deinit();
    trc.render(.init(0, 0, 52, 5), &buf);
    try expectRender(testing.allocator, 0, 0, trc, "");
    try expectRender(testing.allocator, 1, 1, ToolRetryCard{}, "◆");
}
