//! `LaunchConfigPicker`: VS Code-style Run & Debug configuration selector
//! (`launch.json`) with single and compound profiles, launch/attach badges,
//! F5/Enter run trigger, edit `launch.json`, and add-config actions.

const std = @import("std");
const Buffer = @import("../buffer.zig").Buffer;
const Rect = @import("../geometry.zig").Rect;
const Style = @import("../style.zig").Style;
const Key = @import("../event.zig").Key;
const MouseEvent = @import("../event.zig").MouseEvent;
const rows = @import("../rows.zig");

/// Debug launch request type.
pub const LaunchKind = enum {
    launch,
    attach,
    compound,
    test_suite,
};

/// One debug / run configuration from `launch.json`.
pub const LaunchConfig = struct {
    /// Display name, e.g. `"Debug zig-out/bin/app"`.
    name: []const u8,
    kind: LaunchKind = .launch,
    /// Debugger or runtime adapter, e.g. `"lldb"`, `"gdb"`, `"zig test"`.
    adapter: []const u8 = "",
    /// Target executable, PID, or compound member summary.
    target: []const u8 = "",
    /// True if this configuration is currently running.
    running: bool = false,
};

/// User intent emitted by `LaunchConfigPicker`.
pub const LaunchAction = enum {
    start_debug,
    start_no_debug,
    stop,
    edit_json,
    add_config,
};

/// Action paired with the target index in `configs` (0 for `edit_json`/`add_config`).
pub const LaunchRequest = struct {
    action: LaunchAction,
    index: usize,
};

/// VS Code-style Run & Debug configuration picker.
pub const LaunchConfigPicker = struct {
    configs: []const LaunchConfig = &.{},
    selected: usize = 0,
    offset: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No launch configurations",
    focused: bool = true,
    pending: ?LaunchRequest = null,

    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    selected_style: Style = Style.default.withReverse(),
    on_style: Style = Style.default.withFg(.green).withBold(),
    accent_style: Style = Style.default.withFg(.cyan),
    warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),

    /// Returns the last launch request, once.
    pub fn takeRequest(self: *LaunchConfigPicker) ?LaunchRequest {
        return rows.take(&self.pending);
    }

    /// Number of configurations currently marked running.
    pub fn runningCount(self: LaunchConfigPicker) usize {
        var n: usize = 0;
        for (self.configs) |cfg| {
            if (cfg.running) n += 1;
        }
        return n;
    }

    fn kindTag(k: LaunchKind) []const u8 {
        return switch (k) {
            .launch => "LAUNCH",
            .attach => "ATTACH",
            .compound => "MULTI ",
            .test_suite => "TEST  ",
        };
    }

    pub fn handleKey(self: *LaunchConfigPicker, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.matches('e', .{})) {
            self.pending = .{ .action = .edit_json, .index = 0 };
            return true;
        }
        if (key.matches('a', .{})) {
            self.pending = .{ .action = .add_config, .index = 0 };
            return true;
        }

        const n = self.configs.len;
        if (n == 0) return false;
        const cur = @min(self.selected, n - 1);
        const body = rows.below(area, if (self.show_header and area.height > 1) 1 else 0);

        if (key.is(.enter) or (key.code == .f and key.code.f == 5)) {
            if (key.mods.ctrl) {
                self.pending = .{ .action = .start_no_debug, .index = cur };
            } else {
                self.pending = .{
                    .action = if (self.configs[cur].running) .stop else .start_debug,
                    .index = cur,
                };
            }
            return true;
        }
        if (key.matches('r', .{})) {
            self.pending = .{ .action = .start_no_debug, .index = cur };
            return true;
        }
        if (key.matches('x', .{})) {
            self.pending = .{ .action = .stop, .index = cur };
            return true;
        }
        if (key.matches('k', .{})) {
            self.selected = cur -| 1;
            self.offset = rows.viewport(self, n, body.height).reveal(self.selected);
            return true;
        }
        if (key.matches('j', .{})) {
            self.selected = @min(cur +| 1, n - 1);
            self.offset = rows.viewport(self, n, body.height).reveal(self.selected);
            return true;
        }
        return rows.handleKey(self, key, n, body.height);
    }

    pub fn handleMouse(self: *LaunchConfigPicker, event: MouseEvent, area: Rect) bool {
        const n = self.configs.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const body = rows.below(area, if (self.show_header and area.height > 1) 1 else 0);
        const hit = rows.handleMouse(self, event, body, n);
        if (hit == .row and event.clicks >= 2) {
            self.pending = .{
                .action = if (self.configs[hit.row].running) .stop else .start_debug,
                .index = hit.row,
            };
        }
        return hit != .none;
    }

    pub fn render(self: LaunchConfigPicker, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);

        const meta = self.meta_style.over(self.style);
        var y_off: u16 = 0;

        if (self.show_header and area.height > 1) {
            var hdr = rows.rowRect(area, 0);
            const active = self.runningCount();
            if (active > 0) {
                hdr = rows.rightFmt(hdr, 12, "● {d} active", .{active}, self.on_style.over(self.style), buf);
            } else {
                hdr = rows.right(hdr, "launch.json", 11, meta, buf);
            }
            rows.cut(hdr, "RUN AND DEBUG", self.header_style.over(self.style), buf);
            y_off = 1;
        }

        const body = rows.below(area, y_off);
        if (body.isEmpty()) return;

        if (self.configs.len == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        const sel = @min(self.selected, self.configs.len - 1);
        const vp = rows.viewport(&self, self.configs.len, body.height);

        var r: u16 = 0;
        while (r < body.height and vp.offset + r < self.configs.len) : (r += 1) {
            const idx = vp.offset + r;
            const cfg = self.configs[idx];
            const is_sel = (idx == sel);
            const row_st = if (is_sel) self.selected_style.over(self.style) else self.style;
            var rem = rows.rowRect(body, r);
            buf.fill(rem, " ", row_st);

            // Play / active icon.
            const glyph = if (cfg.running) "■ " else "▶ ";
            const gst = if (is_sel) row_st else if (cfg.running) self.warning_style.over(row_st) else self.on_style.over(row_st);
            rem = rows.left(rem, glyph, gst, buf);

            // Right-side adapter and kind badge.
            if (rem.width >= 26) {
                const kst = if (is_sel) row_st else self.accent_style.over(row_st);
                rem = rows.right(rem, kindTag(cfg.kind), 6, kst, buf);
            }
            if (cfg.adapter.len > 0 and rem.width >= 30) {
                rem = rows.right(rem, cfg.adapter, @min(@as(u16, 10), rem.width / 3), if (is_sel) row_st else meta, buf);
            }

            rem = rows.left(rem, cfg.name, row_st, buf);
            if (cfg.target.len > 0 and !rem.isEmpty()) {
                rem = rows.left(rem, "  ", row_st, buf);
                rows.cut(rem, cfg.target, if (is_sel) row_st else meta, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "launch config picker starts, stops, edits json, and adds configs" {
    var lp: LaunchConfigPicker = .{
        .configs = &.{
            .{ .name = "Debug app", .kind = .launch, .adapter = "lldb", .target = "zig-out/bin/app" },
            .{ .name = "Run tests", .kind = .test_suite, .adapter = "zig test", .running = true },
            .{ .name = "Server + Client", .kind = .compound, .target = "2 configs" },
        },
    };
    const area = Rect.init(0, 0, 56, 6);

    try testing.expectEqual(@as(usize, 1), lp.runningCount());

    // F5 starts selected (stopped) config.
    try testing.expect(lp.handleKey(.{ .code = .{ .f = 5 } }, area));
    const r1 = lp.takeRequest().?;
    try testing.expectEqual(LaunchAction.start_debug, r1.action);
    try testing.expectEqual(@as(usize, 0), r1.index);

    // Move to running config -> Enter requests stop.
    try testing.expect(lp.handleKey(.{ .code = .down }, area));
    try testing.expect(lp.handleKey(.{ .code = .enter }, area));
    const r2 = lp.takeRequest().?;
    try testing.expectEqual(LaunchAction.stop, r2.action);
    try testing.expectEqual(@as(usize, 1), r2.index);

    // `e` edits launch.json, `a` adds config.
    try testing.expect(lp.handleKey(.{ .code = .{ .char = 'e' } }, area));
    try testing.expectEqual(LaunchAction.edit_json, lp.takeRequest().?.action);
    try testing.expect(lp.handleKey(.{ .code = .{ .char = 'a' } }, area));
    try testing.expectEqual(LaunchAction.add_config, lp.takeRequest().?.action);

    // Wide UTF-8 name renders safely.
    const wide: LaunchConfigPicker = .{
        .configs = &.{.{ .name = "デバッグ構成", .adapter = "lldb" }},
    };
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 26, 3));
    defer buf.deinit();
    wide.render(buf.area, &buf);

    try expectRender(testing.allocator, 0, 0, lp, "");
    try expectRender(testing.allocator, 1, 1, LaunchConfigPicker{}, "N");
}
