//! `PipelineRunGrid`: scheduled ETL/dbt DAG runs-by-date matrix coloring
//! success (`[✓]`), retry (`[~]`), SLA miss (`[▲]`), and failed (`[✕]`) cells.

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

pub const DagRunCellState = enum {
    succeeded,
    retried_ok,
    sla_missed,
    failed,
    running,
};

pub const PipelineDagRow = struct {
    dag_name: []const u8,
    schedule_tag: []const u8 = "@hourly",
    last_duration: []const u8 = "4m12s",
    runs: []const DagRunCellState = &.{},
};

pub const PipelineRunGrid = struct {
    orchestrator_title: []const u8 = "ETL Run Grid: dbt-bistro",
    dags: []const PipelineDagRow = &.{},
    selected: usize = 0,
    rerun_requested: ?usize = null,
    show_schedules: bool = true,
    show_durations: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No scheduled ETL pipelines found",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ok_success_style: Style = Style.default.withFg(.green),
    run_info_style: Style = Style.default.withFg(.cyan).withBold(),
    sla_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn failingDagCount(self: PipelineRunGrid) usize {
        var count: usize = 0;
        for (self.dags) |dg| {
            if (dg.runs.len > 0 and dg.runs[dg.runs.len - 1] == .failed) count += 1;
        }
        return count;
    }

    pub fn takeRerun(self: *PipelineRunGrid) ?usize {
        const r = self.rerun_requested;
        self.rerun_requested = null;
        return r;
    }

    pub fn handleKey(self: *PipelineRunGrid, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('s', .{})) {
            self.show_schedules = !self.show_schedules;
            return true;
        }
        if (key.matches('d', .{})) {
            self.show_durations = !self.show_durations;
            return true;
        }
        const n = self.dags.len;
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
            self.rerun_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *PipelineRunGrid, event: MouseEvent, area: Rect) bool {
        const n = self.dags.len;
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
            if (next == cur) self.rerun_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: PipelineRunGrid, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.dags.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.ok_success_style.over(self.style);
        const run_st = self.run_info_style.over(self.style);
        const sla_st = self.sla_warning_style.over(self.style);
        const err_st = self.fail_danger_style.over(self.style);
        const fails = self.failingDagCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} DAGs · {d} broken",
                .{ n, fails },
                if (fails > 0) err_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.orchestrator_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const dg = self.dags[idx];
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
            if (self.show_durations) {
                rem = rows.rightFmt(rem, 6, " {s}", .{dg.last_duration}, meta, buf);
            }
            if (self.show_schedules) {
                rem = rows.rightFmt(rem, 6, " {s}", .{dg.schedule_tag}, meta, buf);
            }

            var ci: usize = 0;
            while (ci < dg.runs.len and rem.width > 14) : (ci += 1) {
                const st_val = dg.runs[ci];
                const tok = switch (st_val) {
                    .succeeded => "[✓]",
                    .retried_ok => "[~]",
                    .sla_missed => "[▲]",
                    .failed => "[✕]",
                    .running => "[●]",
                };
                const cst = switch (st_val) {
                    .succeeded => ok_st,
                    .retried_ok, .sla_missed => sla_st,
                    .failed => err_st,
                    .running => run_st,
                };
                rem = rows.left(rem, tok, cst, buf);
            }
            rem = rows.left(rem, " ", self.style, buf);
            rows.cut(
                rem,
                dg.dag_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "pipeline run grid counts latest failing dags and requests rerun" {
    var pg: PipelineRunGrid = .{
        .dags = &.{
            .{ .dag_name = "mart_daily_covers", .schedule_tag = "@daily", .last_duration = "3m40s", .runs = &.{ .succeeded, .succeeded, .sla_missed, .succeeded } },
            .{ .dag_name = "stg_pos_receipts", .schedule_tag = "@15m", .last_duration = "0m52s", .runs = &.{ .succeeded, .retried_ok, .succeeded, .failed } },
        },
    };
    try testing.expectEqual(@as(usize, 1), pg.failingDagCount());
    try testing.expect(pg.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), pg.selected);
    try testing.expect(pg.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), pg.takeRerun());
    try testing.expect(pg.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!pg.show_schedules);
    try testing.expect(pg.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!pg.show_durations);
    try testing.expect(pg.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), pg.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    pg.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, pg, "");
    try expectRender(testing.allocator, 1, 1, PipelineRunGrid{}, "N");
}
