//! `HandoffCard`: agent delegation summary card showing source and target
//! agents, handoff state, passed context items, and returned answer.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const HandoffState = enum { pending, active, done, failed };

pub const HandoffCard = struct {
    from_agent: []const u8 = "orchestrator",
    to_agent: []const u8 = "worker",
    task: []const u8 = "",
    context: []const []const u8 = &.{},
    answer: []const u8 = "",
    state: HandoffState = .active,
    duration_ms: u64 = 0,
    show_context: bool = true,
    show_answer: bool = true,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    active_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    done_success_style: Style = Style.default.withFg(.green).withBold(),
    failed_danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),

    pub fn render(self: HandoffCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const badge: []const u8, const badge_st = switch (self.state) {
            .pending => .{ "○ pending", meta },
            .active => .{ "● active", self.active_accent_style.over(self.style) },
            .done => .{ "✓ done", self.done_success_style.over(self.style) },
            .failed => .{ "✗ failed", self.failed_danger_style.over(self.style) },
        };

        var hdr = rows.rowRect(area, 0);
        if (self.duration_ms > 0) {
            var d_buf: [32]u8 = undefined;
            hdr = rows.right(hdr, format.duration(@min(self.duration_ms, 1_000_000_000_000), &d_buf), 12, meta, buf);
        }
        hdr = rows.right(hdr, badge, 10, badge_st, buf);
        hdr = rows.left(hdr, self.from_agent, self.title_style.over(self.style), buf);
        hdr = rows.left(hdr, " → ", meta, buf);
        rows.cut(hdr, self.to_agent, self.active_accent_style.over(self.style), buf);

        var y: usize = 1;
        if (y < area.height and self.task.len > 0) {
            var r = rows.rowRect(area, y);
            r = rows.left(r, "task: ", meta, buf);
            rows.cut(r, self.task, self.style, buf);
            y += 1;
        }

        if (self.show_context and self.context.len > 0 and y < area.height) {
            const reserve_ans: usize = @intFromBool(self.show_answer and self.answer.len > 0 and y + 1 < area.height);
            const max_ctx = (area.height - y) -| reserve_ans;
            for (self.context[0..@min(self.context.len, max_ctx)]) |item| {
                var r = rows.rowRect(area, y);
                r = rows.left(r, "  + ", meta, buf);
                rows.cut(r, item, meta, buf);
                y += 1;
            }
        }

        if (self.show_answer and self.answer.len > 0 and y < area.height) {
            var r = rows.rowRect(area, y);
            r = rows.left(r, "⇐ ", badge_st, buf);
            rows.cut(r, self.answer, self.style, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "handoff card renders source to target delegation, context and answer" {
    const card: HandoffCard = .{
        .from_agent = "maitre-d",
        .to_agent = "sommelier",
        .task = "pair wine with porcini risotto",
        .context = &.{ "table 4", "no oak" },
        .answer = "2021 Nebbiolo d'Alba, glass",
        .state = .done,
        .duration_ms = 1_400,
    };
    try expectRender(
        testing.allocator,
        40,
        5,
        card,
        \\maitre-d → sommelier           ✓ done 1s
        \\task: pair wine with porcini risotto
        \\  + table 4
        \\  + no oak
        \\⇐ 2021 Nebbiolo d'Alba, glass
        ,
    );
    try expectRender(testing.allocator, 0, 0, card, "");
    try expectRender(testing.allocator, 1, 1, HandoffCard{}, "o");
}
