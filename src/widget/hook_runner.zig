//! `HookRunner`: pre-commit and pre-push Git hook execution list showing
//! per-hook runtime, modified-files warning, and skip key.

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

pub const HookStage = enum {
    pre_commit,
    commit_msg,
    pre_push,
};

pub const HookRunState = enum {
    passed,
    failed,
    running,
    skipped,
};

pub const HookEntry = struct {
    name: []const u8,
    state: HookRunState = .passed,
    runtime_ms: u32 = 0,
    modified_files: u16 = 0,
};

pub const HookRunner = struct {
    stage: HookStage = .pre_commit,
    hooks: []const HookEntry = &.{},
    selected: usize = 0,
    rerun_requested: ?usize = null,
    skip_requested: ?usize = null,
    show_timings: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No Git hooks configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pass_success_style: Style = Style.default.withFg(.green).withBold(),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    dirty_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    run_info_style: Style = Style.default.withFg(.cyan),
    skip_muted_style: Style = Style.default.withDim(),
    hint_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stageLabel(s: HookStage) []const u8 {
        return switch (s) {
            .pre_commit => "pre-commit",
            .commit_msg => "commit-msg",
            .pre_push => "pre-push",
        };
    }

    pub fn statePrefix(st: HookRunState) []const u8 {
        return switch (st) {
            .passed => "[✓] ",
            .failed => "[✕] ",
            .running => "[▸] ",
            .skipped => "[·] ",
        };
    }

    pub fn failedCount(self: HookRunner) usize {
        var count: usize = 0;
        for (self.hooks) |h| {
            if (h.state == .failed) count += 1;
        }
        return count;
    }

    pub fn totalRuntimeMs(self: HookRunner) u64 {
        var sum: u64 = 0;
        for (self.hooks) |h| {
            sum +|= h.runtime_ms;
        }
        return sum;
    }

    pub fn takeRerun(self: *HookRunner) ?usize {
        const r = self.rerun_requested;
        self.rerun_requested = null;
        return r;
    }

    pub fn takeSkip(self: *HookRunner) ?usize {
        const s = self.skip_requested;
        self.skip_requested = null;
        return s;
    }

    pub fn handleKey(self: *HookRunner, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('t', .{})) {
            self.show_timings = !self.show_timings;
            return true;
        }
        const n = self.hooks.len;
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
        if (key.is(.enter) or key.matches('r', .{})) {
            self.rerun_requested = cur;
            return true;
        }
        if (key.matches('s', .{})) {
            self.skip_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *HookRunner, event: MouseEvent, area: Rect) bool {
        const n = self.hooks.len;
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

    pub fn render(self: HookRunner, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.hooks.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const pas_st = self.pass_success_style.over(self.style);
        const fai_st = self.fail_danger_style.over(self.style);
        const drt_st = self.dirty_warning_style.over(self.style);
        const run_st = self.run_info_style.over(self.style);
        const skp_st = self.skip_muted_style.over(self.style);
        const failed = self.failedCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.right(hdr, " [s:skip]", 6, self.hint_style.over(self.style), buf);
            hdr = rows.rightFmt(
                hdr,
                6,
                " {d} fail · {d}ms",
                .{ failed, self.totalRuntimeMs() },
                if (failed > 0) fai_st else pas_st,
                buf,
            );
            var hbuf: [40]u8 = undefined;
            const htxt = std.fmt.bufPrint(&hbuf, "Hooks: {s}", .{stageLabel(self.stage)}) catch "Hooks";
            rows.cut(hdr, htxt, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const hk = self.hooks[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const st_style = switch (hk.state) {
                .passed => pas_st,
                .failed => fai_st,
                .running => run_st,
                .skipped => skp_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_timings) {
                rem = rows.rightFmt(rem, 4, " {d:>4}ms", .{hk.runtime_ms}, meta, buf);
            }
            if (hk.modified_files > 0) {
                rem = rows.rightFmt(rem, 4, " !{d} mod", .{hk.modified_files}, drt_st, buf);
            }

            rem = rows.left(rem, statePrefix(hk.state), st_style, buf);
            rows.cut(
                rem,
                hk.name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "hook runner tracks failed hooks, runtime sum, and skip requests" {
    var hr: HookRunner = .{
        .stage = .pre_commit,
        .hooks = &.{
            .{ .name = "zig-fmt-check", .state = .passed, .runtime_ms = 85, .modified_files = 2 },
            .{ .name = "recipe-lint", .state = .failed, .runtime_ms = 140 },
        },
    };
    try testing.expectEqual(@as(usize, 1), hr.failedCount());
    try testing.expectEqual(@as(u64, 225), hr.totalRuntimeMs());
    try testing.expect(hr.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), hr.selected);
    try testing.expect(hr.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expectEqual(@as(?usize, 1), hr.takeSkip());
    try testing.expect(hr.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!hr.show_timings);
    try testing.expect(hr.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), hr.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    hr.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, hr, "");
    try expectRender(testing.allocator, 1, 1, HookRunner{}, "N");
}
