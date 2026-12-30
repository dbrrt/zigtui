//! `PlanChecklist`: an agent's step-by-step plan with completion counts,
//! active step spinner and status badges.

const Block = @import("block.zig").Block;
const BorderSet = @import("block.zig").BorderSet;
const Spinner = @import("spinner.zig").Spinner;
const Viewport = @import("../viewport.zig").Viewport;
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Content = rich.Content;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const PlanStep = struct {
    title: []const u8,
    note: []const u8 = "",
    status: Status = .pending,

    pub const Status = enum {
        pending,
        in_progress,
        done,
        skipped,
        failed,

        pub fn badge(self: Status) []const u8 {
            return switch (self) {
                .pending => "[ ]",
                .in_progress => "[~]",
                .done => "[✓]",
                .skipped => "[–]",
                .failed => "[✗]",
            };
        }

        pub fn next(self: Status) Status {
            return switch (self) {
                .pending => .in_progress,
                .in_progress => .done,
                .done => .skipped,
                .skipped => .pending,
                .failed => .in_progress,
            };
        }
    };
};

pub const PlanChecklist = struct {
    title: []const u8 = "Plan",
    steps: []const PlanStep = &.{},
    /// Optional mutable status overrides, one per step.
    statuses: []PlanStep.Status = &.{},
    selected: usize = 0,
    offset: usize = 0,
    /// Advanced by `tick`.
    counter: usize = 0,
    show_progress: bool = true,
    focused: bool = false,
    borders: BorderSet = .rounded,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    done_style: Style = Style.default.withFg(.green).withDim(),
    active_style: Style = Style.default.withFg(.cyan).withBold(),
    failed_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn tick(self: *PlanChecklist) void {
        self.counter +%= 1;
    }

    pub fn statusAt(self: PlanChecklist, index: usize) PlanStep.Status {
        if (index < self.statuses.len) return self.statuses[index];
        if (index < self.steps.len) return self.steps[index].status;
        return .pending;
    }

    /// Number of completed or skipped steps.
    pub fn doneCount(self: PlanChecklist) usize {
        var count: usize = 0;
        for (0..self.steps.len) |i| {
            const st = self.statusAt(i);
            if (st == .done or st == .skipped) count += 1;
        }
        return count;
    }

    fn current(self: *const PlanChecklist) usize {
        return @min(self.selected, self.steps.len -| 1);
    }

    fn box(self: *const PlanChecklist) Block {
        return .{
            .borders = self.borders,
            .style = self.border_style.over(self.style),
            .title_style = self.title_style.over(self.style),
        };
    }

    fn view(self: *const PlanChecklist, height: u16) Viewport {
        return .{ .total = self.steps.len, .height = height, .offset = @min(self.offset, self.steps.len -| height) };
    }

    /// Arrow/page keys move; Space and Enter cycle a step's status when
    /// `statuses` is provided.
    pub fn handleKey(self: *PlanChecklist, key: Key, area: Rect) bool {
        if (!self.focused or self.steps.len == 0) return false;
        const cur = self.current();
        if (key.is(.enter) or key.matches(' ', .{})) {
            if (cur >= self.statuses.len) return false;
            self.statuses[cur] = self.statuses[cur].next();
            return true;
        }
        const inner = self.box().innerArea(area);
        const move = Viewport.Move.fromKey(key) orelse return false;
        const v = self.view(inner.height);
        self.selected = v.moved(cur, move);
        self.offset = v.reveal(self.selected);
        return true;
    }

    /// Clicking a step selects it (clicking its `[ ]` checkbox cycles it when
    /// `statuses` is provided); the wheel scrolls.
    pub fn handleMouse(self: *PlanChecklist, event: MouseEvent, area: Rect) bool {
        const inner = self.box().innerArea(area);
        if (!inner.contains(event.position()) or self.steps.len == 0) return false;
        const v = self.view(inner.height);
        if (event.scrolled(v.offset, v.maxOffset())) |to| {
            self.offset = to;
            return true;
        }
        if (!event.isLeft(.press)) return false;
        const row = v.rowAt(inner, event.position()) orelse return false;
        self.selected = row;
        if (row < self.statuses.len and event.col < inner.x +| 4) {
            self.statuses[row] = self.statuses[row].next();
        }
        return true;
    }

    pub fn render(self: PlanChecklist, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        var head_buf: [96]u8 = undefined;
        var frame = self.box();
        if (self.show_progress and self.steps.len > 0) {
            frame.title = std.fmt.bufPrint(&head_buf, "{s} ({d}/{d})", .{ self.title, self.doneCount(), self.steps.len }) catch self.title;
        } else if (self.title.len > 0) {
            frame.title = self.title;
        }
        frame.render(area, buf);

        const inner = frame.innerArea(area);
        if (inner.isEmpty()) return;
        buf.fill(inner, " ", self.style);
        if (self.steps.len == 0) return;

        const sel = self.current();
        const v = self.view(inner.height);
        const offset = v.offset;

        for (0..inner.height) |k| {
            const idx = offset + k;
            if (idx >= self.steps.len) break;
            const row: Rect = .init(inner.x, inner.y + @as(u16, @intCast(k)), inner.width, 1);
            self.renderStep(idx, idx == sel, row, buf);
        }
    }

    fn renderStep(self: *const PlanChecklist, index: usize, is_selected: bool, row: Rect, buf: *Buffer) void {
        const step = self.steps[index];
        const st_kind = self.statusAt(index);
        const base = if (is_selected and self.focused) self.selected_style.over(self.style) else self.style;
        buf.fill(row, " ", base);

        const badge_st = switch (st_kind) {
            .done => self.done_style.over(base),
            .in_progress => self.active_style.over(base),
            .failed => self.failed_style.over(base),
            .pending, .skipped => self.meta_style.over(base),
        };

        var x = row.x;
        if (st_kind == .in_progress and row.width >= 3) {
            x = buf.setString(x, row.y, "[", row.right() - x, badge_st);
            const spinner: Spinner = .{ .counter = self.counter, .style = badge_st };
            spinner.render(.init(x, row.y, @min(row.right() - x, 1), 1), buf);
            x = @min(x + 1, row.right());
            x = buf.setString(x, row.y, "]", row.right() - x, badge_st);
        } else {
            x = buf.setString(x, row.y, st_kind.badge(), row.width, badge_st);
        }

        var right = row.right();
        const min_left = x +| 1 +| @min(text.width(step.title), 5);
        if (step.note.len > 0) {
            const nw = text.width(step.note);
            if (nw > 0 and min_left +| nw +| 1 <= right) {
                right -= nw;
                _ = buf.setString(right, row.y, step.note, nw, self.meta_style.over(base));
                right -= 1;
            }
        }

        x = @min(x + 1, right);
        if (right > x) {
            const label_st = switch (st_kind) {
                .done, .skipped => self.done_style.over(base),
                .in_progress => self.active_style.over(base),
                .failed => self.failed_style.over(base),
                .pending => base,
            };
            (Content{ .text = step.title }).draw(.init(x, row.y, right - x, 1), buf, label_st, .left, "…");
        }
    }
};

const testing = std.testing;

test "plan checklist tracks progress and toggles step status" {
    var statuses = [_]PlanStep.Status{ .done, .in_progress, .pending };
    var plan: PlanChecklist = .{
        .focused = true,
        .selected = 2,
        .statuses = &statuses,
        .steps = &.{
            .{ .title = "Inspect orders.zig" },
            .{ .title = "Write regression test" },
            .{ .title = "Run test suite" },
        },
    };
    try testing.expectEqual(1, plan.doneCount());
    const area: Rect = .init(0, 0, 40, 6);
    try testing.expect(plan.handleKey(.{ .code = .{ .char = ' ' } }, area));
    try testing.expectEqual(PlanStep.Status.in_progress, statuses[2]);
    try testing.expect(plan.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(PlanStep.Status.done, statuses[2]);
    try testing.expectEqual(2, plan.doneCount());
}

test "plan checklist renders safely at small sizes" {
    var plan: PlanChecklist = .{
        .focused = true,
        .steps = &.{
            .{ .title = "Inspect orders.zig", .status = .done },
            .{ .title = "Write test", .status = .in_progress, .note = "2/3" },
        },
    };
    plan.tick();
    for ([_]u16{ 0, 1, 3, 10, 42 }) |w| {
        for ([_]u16{ 0, 1, 2, 5 }) |h| {
            var buf = try Buffer.init(testing.allocator, .init(0, 0, w, h));
            defer buf.deinit();
            plan.render(buf.area, &buf);
        }
    }
}
