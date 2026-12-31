//! `FixtureInspector`: test fixture setup/teardown dependency tree with
//! per-fixture wall duration and ephemeral temp-dir path preview.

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

pub const FixtureLifecycle = enum {
    ready,
    setup_running,
    teardown_failed,
    cleaned,
};

pub const FixtureNodeRow = struct {
    name: []const u8,
    depth: u8 = 0,
    duration_ms: u32 = 0,
    temp_path: []const u8 = "",
    state: FixtureLifecycle = .ready,
};

pub const FixtureInspector = struct {
    suite_title: []const u8 = "Fixture Dependency Tree",
    fixtures: []const FixtureNodeRow = &.{},
    selected: usize = 0,
    open_dir_requested: ?usize = null,
    show_temp_paths: bool = true,
    show_durations: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No test fixtures registered",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ready_success_style: Style = Style.default.withFg(.green).withBold(),
    running_info_style: Style = Style.default.withFg(.cyan),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    clean_muted_style: Style = Style.default.withDim(),
    gutter_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stateBadge(s: FixtureLifecycle) []const u8 {
        return switch (s) {
            .ready => "[✓RDY] ",
            .setup_running => "[▸SET] ",
            .teardown_failed => "[✕ERR] ",
            .cleaned => "[·CLN] ",
        };
    }

    pub fn totalSetupMs(self: FixtureInspector) u64 {
        var sum: u64 = 0;
        for (self.fixtures) |fx| sum +|= fx.duration_ms;
        return sum;
    }

    pub fn takeOpenDir(self: *FixtureInspector) ?usize {
        const o = self.open_dir_requested;
        self.open_dir_requested = null;
        return o;
    }

    pub fn handleKey(self: *FixtureInspector, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('p', .{})) {
            self.show_temp_paths = !self.show_temp_paths;
            return true;
        }
        if (key.matches('d', .{})) {
            self.show_durations = !self.show_durations;
            return true;
        }
        const n = self.fixtures.len;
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
        if (key.is(.enter) or key.matches('o', .{})) {
            self.open_dir_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *FixtureInspector, event: MouseEvent, area: Rect) bool {
        const n = self.fixtures.len;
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
            if (next == cur) self.open_dir_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: FixtureInspector, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.fixtures.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const rdy_st = self.ready_success_style.over(self.style);
        const run_st = self.running_info_style.over(self.style);
        const fal_st = self.fail_danger_style.over(self.style);
        const cln_st = self.clean_muted_style.over(self.style);
        const gut_st = self.gutter_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}ms setup · {d} nodes",
                .{ self.totalSetupMs(), n },
                run_st,
                buf,
            );
            rows.cut(hdr, self.suite_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const fx = self.fixtures[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const s_st = switch (fx.state) {
                .ready => rdy_st,
                .setup_running => run_st,
                .teardown_failed => fal_st,
                .cleaned => cln_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_durations) {
                rem = rows.rightFmt(rem, 6, " {d:>3}ms", .{fx.duration_ms}, meta, buf);
            }
            if (self.show_temp_paths and fx.temp_path.len > 0) {
                rem = rows.rightFmt(rem, 6, " {s}", .{fx.temp_path}, meta, buf);
            }

            rem = rows.left(rem, stateBadge(fx.state), s_st, buf);
            const indent: u8 = @min(fx.depth, 3);
            var di: u8 = 0;
            while (di < indent) : (di += 1) {
                rem = rows.left(rem, if (di + 1 == indent) "└─" else "  ", gut_st, buf);
            }
            if (indent > 0) rem = rows.left(rem, " ", gut_st, buf);

            rows.cut(
                rem,
                fx.name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "fixture inspector sums setup duration and opens fixture temp directory" {
    var fi: FixtureInspector = .{
        .suite_title = "Fixtures: bistro_e2e",
        .fixtures = &.{
            .{ .name = "pg_sandbox", .depth = 0, .duration_ms = 120, .temp_path = "/tmp/zui-pg1", .state = .ready },
            .{ .name = "seed_menu", .depth = 1, .duration_ms = 34, .temp_path = "/tmp/zui-mn2", .state = .ready },
        },
    };
    try testing.expectEqual(@as(u64, 154), fi.totalSetupMs());
    try testing.expect(fi.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), fi.selected);
    try testing.expect(fi.handleKey(.{ .code = .{ .char = 'o' } }));
    try testing.expectEqual(@as(?usize, 1), fi.takeOpenDir());
    try testing.expect(fi.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!fi.show_temp_paths);
    try testing.expect(fi.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!fi.show_durations);
    try testing.expect(fi.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), fi.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    fi.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, fi, "");
    try expectRender(testing.allocator, 1, 1, FixtureInspector{}, "N");
}
