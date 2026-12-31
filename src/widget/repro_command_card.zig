//! `ReproCommandCard`: copyable minimal reproduction card packaging PRNG seed,
//! environment variables, target test filter, and exact CLI invocation.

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

pub const ReproEnvPair = struct {
    key: []const u8,
    value: []const u8,
};

pub const ReproCommandCard = struct {
    failure_title: []const u8 = "Minimal Reproduction",
    seed: u64 = 0x5eedcafe,
    target_filter: []const u8 = "test.prop_invariant",
    cli_command: []const u8 = "zig build test -- --seed=0x5eedcafe",
    env_vars: []const ReproEnvPair = &.{},
    selected: usize = 0,
    copy_requested: bool = false,
    run_requested: bool = false,
    show_env_vars: bool = true,
    show_seed_row: bool = true,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    cmd_success_style: Style = Style.default.withFg(.green).withBold(),
    seed_info_style: Style = Style.default.withFg(.cyan),
    env_warning_style: Style = Style.default.withFg(.yellow),
    hint_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn visibleRowCount(self: ReproCommandCard) usize {
        var count: usize = 1;
        if (self.show_seed_row) count += 1;
        if (self.show_env_vars) count +|= self.env_vars.len;
        return count;
    }

    pub fn takeCopy(self: *ReproCommandCard) bool {
        const c = self.copy_requested;
        self.copy_requested = false;
        return c;
    }

    pub fn takeRun(self: *ReproCommandCard) bool {
        const r = self.run_requested;
        self.run_requested = false;
        return r;
    }

    pub fn handleKey(self: *ReproCommandCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('y', .{}) or key.matches('c', .{})) {
            self.copy_requested = true;
            return true;
        }
        if (key.is(.enter) or key.matches('r', .{})) {
            self.run_requested = true;
            return true;
        }
        if (key.matches('e', .{})) {
            self.show_env_vars = !self.show_env_vars;
            return true;
        }
        if (key.matches('s', .{})) {
            self.show_seed_row = !self.show_seed_row;
            return true;
        }
        const n = self.visibleRowCount();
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

    pub fn handleMouse(self: *ReproCommandCard, event: MouseEvent, area: Rect) bool {
        const n = self.visibleRowCount();
        if (area.isEmpty() or !area.contains(event.position())) return false;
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
            if (next == cur) self.copy_requested = true;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ReproCommandCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const cmd_st = self.cmd_success_style.over(self.style);
        const sed_st = self.seed_info_style.over(self.style);
        const env_st = self.env_warning_style.over(self.style);
        const hnt_st = self.hint_style.over(self.style);
        const lbl_st = self.label_style.over(self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.visibleRowCount();
        const sel: usize = @min(self.selected, n - 1);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.right(hdr, " [y:copy r:run]", 6, hnt_st, buf);
            rows.cut(hdr, self.failure_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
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
            if (idx == 0) {
                rem = rows.left(rem, "[CLI] $ ", cmd_st, buf);
                rows.cut(
                    rem,
                    self.cli_command,
                    if (is_sel) self.selected_style.over(self.style) else cmd_st,
                    buf,
                );
            } else if (self.show_seed_row and idx == 1) {
                rem = rows.rightFmt(rem, 6, " seed:0x{x}", .{self.seed}, sed_st, buf);
                rem = rows.left(rem, "[FLT] ", sed_st, buf);
                rows.cut(
                    rem,
                    self.target_filter,
                    if (is_sel) self.selected_style.over(self.style) else lbl_st,
                    buf,
                );
            } else {
                const env_offset: usize = 1 + @as(usize, @intFromBool(self.show_seed_row));
                const ei = idx - env_offset;
                if (ei < self.env_vars.len) {
                    const ev = self.env_vars[ei];
                    rem = rows.left(rem, "[ENV] ", env_st, buf);
                    rem = rows.left(
                        rem,
                        ev.key,
                        if (is_sel) self.selected_style.over(self.style) else env_st,
                        buf,
                    );
                    rem = rows.left(rem, "=", meta, buf);
                    rows.cut(
                        rem,
                        ev.value,
                        if (is_sel) self.selected_style.over(self.style) else lbl_st,
                        buf,
                    );
                }
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "repro command card emits copy and run requests and toggles seed and env rows" {
    var rc: ReproCommandCard = .{
        .failure_title = "Repro: prop_brine_ratio",
        .seed = 0xcafe9e37,
        .target_filter = "sauce.test.prop_brine_ratio",
        .cli_command = "zig build test -- --seed=0xcafe9e37",
        .env_vars = &.{
            .{ .key = "ZUI_OVEN_MODE", .value = "strict" },
            .{ .key = "TZ", .value = "UTC" },
        },
    };
    try testing.expectEqual(@as(usize, 4), rc.visibleRowCount());
    try testing.expect(rc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), rc.selected);
    try testing.expect(rc.handleKey(.{ .code = .{ .char = 'y' } }));
    try testing.expect(rc.takeCopy());
    try testing.expect(rc.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expect(rc.takeRun());
    try testing.expect(rc.handleKey(.{ .code = .{ .char = 'e' } }));
    try testing.expect(!rc.show_env_vars);
    try testing.expect(rc.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!rc.show_seed_row);
    try testing.expect(rc.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), rc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    rc.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, rc, "");
    try expectRender(testing.allocator, 1, 1, ReproCommandCard{}, "◆");
}
