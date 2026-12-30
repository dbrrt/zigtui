//! `TraceTimeline`: language-model turn waterfall splitting queue wait, time
//! to first token, reasoning, tool execution, and streaming output.

const bars = @import("../bars.zig");
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const AiSpanKind = enum { queue, ttft, thinking, tool, stream };

pub const AiTraceSpan = struct {
    name: []const u8,
    kind: AiSpanKind = .tool,
    depth: u8 = 0,
    start_ms: u64 = 0,
    duration_ms: u64 = 0,
    tokens: u32 = 0,
    failed: bool = false,
};

pub const TraceTimeline = struct {
    spans: []const AiTraceSpan = &.{},
    /// Total turn duration in milliseconds; inferred from spans when `0`.
    total_ms: u64 = 0,
    show_tokens: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No trace spans",
    focused: bool = true,
    style: Style = .{},
    ttft_info_style: Style = Style.default.withFg(.cyan),
    thinking_accent_style: Style = Style.default.withFg(.magenta),
    tool_warning_style: Style = Style.default.withFg(.yellow),
    stream_success_style: Style = Style.default.withFg(.green),
    danger_style: Style = Style.default.withFg(.red).withBold(),
    unfilled_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Span index chosen with Enter or double-click, once.
    pub fn takePicked(self: *TraceTimeline) ?usize {
        return rows.take(&self.picked);
    }

    /// End timestamp of the turn across all spans.
    pub fn turnDurationMs(self: TraceTimeline) u64 {
        var end: u64 = self.total_ms;
        for (self.spans) |s| end = @max(end, s.start_ms +| s.duration_ms);
        return @max(end, 1);
    }

    pub fn handleKey(self: *TraceTimeline, key: Key, area: Rect) bool {
        return rows.pickKey(self, key, "picked", self.spans.len, area.height);
    }

    pub fn handleMouse(self: *TraceTimeline, event: MouseEvent, area: Rect) bool {
        return rows.pickMouse(self, event, "picked", area, self.spans.len);
    }

    pub fn render(self: TraceTimeline, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.spans.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }

        const total = self.turnDurationMs();
        const label_w: u16 = @min(@as(u16, 20), area.width / 2);

        var dur_w: u16 = 0;
        var tok_w: u16 = 0;
        for (self.spans) |s| {
            var d_scratch: [32]u8 = undefined;
            dur_w = @max(dur_w, @as(u16, @intCast(format.duration(s.duration_ms, &d_scratch).len)));
            if (self.show_tokens and s.tokens > 0) {
                var t_scratch: [32]u8 = undefined;
                const c = format.compact(@floatFromInt(s.tokens), &t_scratch);
                tok_w = @max(tok_w, @as(u16, @intCast(c.len + 1)));
            }
        }

        var it = rows.visible(self, self.spans.len, area);
        while (it.next()) |row| {
            const span = self.spans[row.index];
            const current = row.index == @min(self.selected, self.spans.len - 1);
            const base = rows.start(self, row.rect, current, buf);
            const meta = self.meta_style.over(base);
            const track = self.unfilled_style.over(base);

            const icon, const span_st = if (span.failed)
                .{ "✗", self.danger_style.over(base) }
            else switch (span.kind) {
                .queue => .{ "·", meta },
                .ttft => .{ "▸", self.ttft_info_style.over(base) },
                .thinking => .{ "◆", self.thinking_accent_style.over(base) },
                .tool => .{ "+", self.tool_warning_style.over(base) },
                .stream => .{ "●", self.stream_success_style.over(base) },
            };

            const name_col = rows.first(row.rect, label_w);
            const indent = @min(@as(usize, span.depth), 4);
            var left_part = rows.skip(name_col, indent);
            left_part = rows.left(left_part, icon, span_st, buf);
            left_part = rows.skip(left_part, 1);
            rows.cut(left_part, span.name, base, buf);

            var rest = rows.skip(row.rect, label_w +| 1);
            if (dur_w > 0 and rest.width > dur_w +| 6) {
                var d_buf: [32]u8 = undefined;
                const d_str = format.duration(span.duration_ms, &d_buf);
                const dw: u16 = @intCast(@min(d_str.len, dur_w));
                _ = buf.setString(rest.right() - dw, rest.y, d_str, dw, meta);
                rest = rows.first(rest, rest.width - dur_w - 1);
            }
            if (tok_w > 0 and rest.width > tok_w +| 6) {
                if (span.tokens > 0) {
                    var t_buf: [32]u8 = undefined;
                    var tok_str_buf: [36]u8 = undefined;
                    const tok_str = std.fmt.bufPrint(&tok_str_buf, "{s}t", .{format.compact(@floatFromInt(span.tokens), &t_buf)}) catch "";
                    const tw: u16 = @intCast(@min(tok_str.len, tok_w));
                    _ = buf.setString(rest.right() - tw, rest.y, tok_str, tw, span_st);
                }
                rest = rows.first(rest, rest.width - tok_w - 1);
            }
            if (rest.isEmpty()) continue;

            buf.fill(rest, "·", track);
            const eighths: u32 = @as(u32, rest.width) * 8;
            const from = bars.scale(span.start_ms, total, eighths);
            var to = bars.scale(span.start_ms +| span.duration_ms, total, eighths);
            if (span.duration_ms > 0 and from < eighths) {
                to = @min(eighths, @max(to, from + 2));
            }
            if (to > from) bars.draw(buf, rest, .right, from, to, span_st);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "ai trace timeline draws span icons, waterfall bars and tokens" {
    var trace: TraceTimeline = .{
        .total_ms = 1000,
        .spans = &.{
            .{ .name = "ttft", .kind = .ttft, .start_ms = 0, .duration_ms = 250 },
            .{ .name = "think", .kind = .thinking, .depth = 1, .start_ms = 250, .duration_ms = 500, .tokens = 320 },
            .{ .name = "stream", .kind = .stream, .depth = 1, .start_ms = 750, .duration_ms = 250, .tokens = 180 },
        },
    };
    try expectRender(testing.allocator, 48, 3, trace,
        \\▸ ttft               ████············      250ms
        \\ ◆ think             ····████████···· 320t 500ms
        \\ ● stream            ············████ 180t 250ms
    );
    const area: Rect = .init(0, 0, 48, 3);
    try testing.expect(trace.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(usize, 0), trace.takePicked().?);
    try expectRender(testing.allocator, 0, 0, trace, "");
    try expectRender(testing.allocator, 1, 1, TraceTimeline{}, "N");
}
