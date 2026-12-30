//! `SubagentBoard`: parallel subagent worker lanes with execution state,
//! current task, active tool badge, token usage, and inspect/stop requests.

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

pub const SubagentState = enum { running, thinking, waiting, done, failed };

pub const SubagentAction = enum { inspect, stop };

pub const SubagentLane = struct {
    name: []const u8,
    state: SubagentState = .running,
    task: []const u8 = "",
    active_tool: []const u8 = "",
    tokens: u32 = 0,
};

pub const SubagentBoard = struct {
    lanes: []const SubagentLane = &.{},
    show_header: bool = true,
    show_tools: bool = true,
    show_tokens: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No active subagents",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    running_info_style: Style = Style.default.withFg(.cyan).withBold(),
    thinking_accent_style: Style = Style.default.withFg(.magenta),
    waiting_warning_style: Style = Style.default.withFg(.yellow),
    done_success_style: Style = Style.default.withFg(.green),
    failed_danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = struct { action: SubagentAction, index: usize };

    /// Pending `.inspect` or `.stop` request, once.
    pub fn takeRequest(self: *SubagentBoard) ?Request {
        return rows.take(&self.request);
    }

    fn bodyArea(self: SubagentBoard, area: Rect) Rect {
        return rows.below(area, @intFromBool(self.show_header and area.height > 1));
    }

    /// Enter inspects the selected worker; `x` requests stopping it.
    pub fn handleKey(self: *SubagentBoard, key: Key, area: Rect) bool {
        if (!self.focused or self.lanes.len == 0) return false;
        const cur = @min(self.selected, self.lanes.len - 1);
        if (key.is(.enter)) {
            self.request = .{ .action = .inspect, .index = cur };
            return true;
        }
        if (key.matches('x', .{})) {
            self.request = .{ .action = .stop, .index = cur };
            return true;
        }
        return rows.handleKey(self, key, self.lanes.len, self.bodyArea(area).height);
    }

    pub fn handleMouse(self: *SubagentBoard, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, self.bodyArea(area), self.lanes.len);
        if (hit == .row and event.clicks == 2) {
            self.request = .{ .action = .inspect, .index = hit.row };
        }
        return hit != .none;
    }

    pub fn render(self: SubagentBoard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.show_header and area.height > 1) {
            var active: usize = 0;
            var done: usize = 0;
            var total_tok: u64 = 0;
            for (self.lanes) |l| {
                total_tok +|= l.tokens;
                switch (l.state) {
                    .running, .thinking, .waiting => active += 1,
                    .done => done += 1,
                    .failed => {},
                }
            }
            var hdr = rows.rowRect(area, 0);
            if (self.show_tokens) {
                var t_buf: [32]u8 = undefined;
                hdr = rows.rightFmt(hdr, 10, "{d} active · {d}/{d} done · {s}t", .{
                    active,
                    done,
                    self.lanes.len,
                    format.compact(@floatFromInt(total_tok), &t_buf),
                }, meta, buf);
            } else {
                hdr = rows.rightFmt(hdr, 10, "{d} active · {d}/{d} done", .{ active, done, self.lanes.len }, meta, buf);
            }
            rows.cut(hdr, "subagents", self.header_style.over(self.style), buf);
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;
        if (self.lanes.len == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        const name_w = @max(@as(u16, 6), rows.widest(self.lanes, "name", @min(@as(u16, 14), body.width / 3)));
        var it = rows.visible(self, self.lanes.len, body);
        while (it.next()) |row| {
            const lane = self.lanes[row.index];
            const current = row.index == @min(self.selected, self.lanes.len - 1);
            const base = rows.start(self, row.rect, current, buf);
            const row_meta = self.meta_style.over(base);

            const badge, const st = switch (lane.state) {
                .running => .{ "▸ run  ", self.running_info_style.over(base) },
                .thinking => .{ "◆ think", self.thinking_accent_style.over(base) },
                .waiting => .{ "◌ wait ", self.waiting_warning_style.over(base) },
                .done => .{ "✓ done ", self.done_success_style.over(base) },
                .failed => .{ "✗ fail ", self.failed_danger_style.over(base) },
            };

            var rest = rows.column(row.rect, badge, 7, st, buf);
            rest = rows.column(rest, lane.name, name_w, self.header_style.over(base), buf);
            if (self.show_tokens and lane.tokens > 0) {
                var tok_buf: [32]u8 = undefined;
                rest = rows.rightFmt(rest, 8, "{s}t", .{format.compact(@floatFromInt(lane.tokens), &tok_buf)}, row_meta, buf);
            }
            if (self.show_tools and lane.active_tool.len > 0) {
                rest = rows.rightFmt(rest, 8, "[{s}]", .{lane.active_tool}, st, buf);
            }
            rows.cut(rest, lane.task, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "subagent board renders worker lanes, active tools, tokens and stop key" {
    var board: SubagentBoard = .{
        .lanes = &.{
            .{ .name = "prep", .state = .running, .task = "audit stock", .active_tool = "sql", .tokens = 1400 },
            .{ .name = "menu", .state = .done, .task = "price specials", .tokens = 600 },
        },
    };
    try expectRender(
        testing.allocator,
        54,
        3,
        board,
        \\subagents                    1 active · 1/2 done · 2kt
        \\▸ run   prep   audit stock                 [sql] 1.4kt
        \\✓ done  menu   price specials                     600t
        ,
    );
    const area: Rect = .init(0, 0, 54, 3);
    try testing.expect(board.handleKey(.{ .code = .{ .char = 'x' } }, area));
    const req = board.takeRequest().?;
    try testing.expectEqual(SubagentAction.stop, req.action);
    try testing.expectEqual(@as(usize, 0), req.index);
    try expectRender(testing.allocator, 0, 0, board, "");
    try expectRender(testing.allocator, 1, 1, SubagentBoard{}, "N");
}
