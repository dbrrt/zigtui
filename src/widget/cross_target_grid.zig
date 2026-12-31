//! `CrossTargetGrid`: OS-by-CPU compilation matrix (`linux`/`macos`/`windows`
//! × `x86_64`/`aarch64`/`riscv64`/`wasm32`) with build status cells.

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

pub const TargetBuildState = enum {
    passed,
    failed,
    building,
    unsupported,
};

pub const TargetOsRow = struct {
    os_name: []const u8,
    cells: [4]TargetBuildState = .{ .passed, .passed, .unsupported, .unsupported },
};

pub const CrossTargetCell = struct {
    row: usize,
    col: usize,
};

pub const CrossTargetGrid = struct {
    title: []const u8 = "Cross-Target Matrix",
    arches: [4][]const u8 = .{ "x86_64", "aarch64", "riscv64", "wasm32" },
    targets: []const TargetOsRow = &.{},
    selected_row: usize = 0,
    selected_col: usize = 0,
    build_requested: ?CrossTargetCell = null,
    show_summary: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No cross targets configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pass_success_style: Style = Style.default.withFg(.green).withBold(),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    build_info_style: Style = Style.default.withFg(.cyan).withBold(),
    unsup_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn passedCount(self: CrossTargetGrid) usize {
        var count: usize = 0;
        for (self.targets) |tr| {
            for (tr.cells) |c| {
                if (c == .passed) count += 1;
            }
        }
        return count;
    }

    pub fn failedCount(self: CrossTargetGrid) usize {
        var count: usize = 0;
        for (self.targets) |tr| {
            for (tr.cells) |c| {
                if (c == .failed) count += 1;
            }
        }
        return count;
    }

    pub fn takeBuild(self: *CrossTargetGrid) ?CrossTargetCell {
        const b = self.build_requested;
        self.build_requested = null;
        return b;
    }

    pub fn cellGlyph(state: TargetBuildState) []const u8 {
        return switch (state) {
            .passed => "✓ OK  ",
            .failed => "✕ FAIL",
            .building => "~ BLD ",
            .unsupported => "· n/a ",
        };
    }

    pub fn handleKey(self: *CrossTargetGrid, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('s', .{})) {
            self.show_summary = !self.show_summary;
            return true;
        }
        const n = self.targets.len;
        if (n == 0) return false;
        const cur_r: usize = @min(self.selected_row, n - 1);
        const cur_c: usize = @min(self.selected_col, 3);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected_row = cur_r -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected_row = @min(cur_r + 1, n - 1);
            return true;
        }
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected_col = cur_c -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.selected_col = @min(cur_c + 1, 3);
            return true;
        }
        if (key.is(.enter) or key.matches('b', .{})) {
            self.build_requested = .{ .row = cur_r, .col = cur_c };
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *CrossTargetGrid, event: MouseEvent, area: Rect) bool {
        const n = self.targets.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur_r: usize = @min(self.selected_row, n - 1);
        if (event.action == .scroll_up) {
            self.selected_row = cur_r -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected_row = @min(cur_r + 1, n - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur_r >= vis) cur_r - vis + 1 else 0;
            const next_r = @min(top + (event.row - body.y), n - 1);
            const rel_x = event.col -| body.x;
            const next_c: usize = if (rel_x >= 12) @min((rel_x - 12) / 9, 3) else @min(self.selected_col, 3);
            if (next_r == cur_r and next_c == @min(self.selected_col, 3)) {
                self.build_requested = .{ .row = next_r, .col = next_c };
            }
            self.selected_row = next_r;
            self.selected_col = next_c;
            return true;
        }
        return false;
    }

    pub fn render(self: CrossTargetGrid, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.targets.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel_r: usize = @min(self.selected_row, n - 1);
        const sel_c: usize = @min(self.selected_col, 3);
        const ok_st = self.pass_success_style.over(self.style);
        const fl_st = self.fail_danger_style.over(self.style);
        const bl_st = self.build_info_style.over(self.style);
        const un_st = self.unsup_muted_style.over(self.style);

        const fails = self.failedCount();
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            if (self.show_summary) {
                hdr = rows.rightFmt(
                    hdr,
                    6,
                    "{d} ok / {d} fail",
                    .{ self.passedCount(), fails },
                    if (fails > 0) fl_st else ok_st,
                    buf,
                );
            }
            var hbuf: [64]u8 = undefined;
            const htxt = std.fmt.bufPrint(
                &hbuf,
                "{s:<11} {s:<8} {s:<8} {s:<8} {s:<8}",
                .{ self.title, self.arches[0], self.arches[1], self.arches[2], self.arches[3] },
            ) catch self.title;
            rows.cut(hdr, htxt, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel_r >= vis) sel_r - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const tr = self.targets[idx];
            const row_sel = (idx == sel_r) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (row_sel) "◆" else " ",
                if (row_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            var obuf: [16]u8 = undefined;
            const otxt = std.fmt.bufPrint(&obuf, "{s:<9} ", .{tr.os_name}) catch tr.os_name;
            rem = rows.left(rem, otxt, self.label_style.over(self.style), buf);

            var c_idx: usize = 0;
            while (c_idx < 4 and !rem.isEmpty()) : (c_idx += 1) {
                const st = tr.cells[c_idx];
                const cell_sel = row_sel and (c_idx == sel_c);
                const c_st = if (cell_sel)
                    self.selected_style.over(self.style)
                else switch (st) {
                    .passed => ok_st,
                    .failed => fl_st,
                    .building => bl_st,
                    .unsupported => un_st,
                };
                var cbuf: [16]u8 = undefined;
                const ctxt = std.fmt.bufPrint(
                    &cbuf,
                    "{s}{s}{s} ",
                    .{
                        if (cell_sel) "[" else " ",
                        cellGlyph(st),
                        if (cell_sel) "]" else " ",
                    },
                ) catch "";
                rem = rows.left(rem, ctxt, c_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "cross target grid navigates OS by arch cells and requests target build" {
    var cg: CrossTargetGrid = .{
        .targets = &.{
            .{ .os_name = "linux", .cells = .{ .passed, .passed, .passed, .unsupported } },
            .{ .os_name = "macos", .cells = .{ .passed, .passed, .unsupported, .unsupported } },
            .{ .os_name = "windows", .cells = .{ .passed, .failed, .unsupported, .building } },
        },
    };
    try testing.expectEqual(@as(usize, 6), cg.passedCount());
    try testing.expectEqual(@as(usize, 1), cg.failedCount());
    try testing.expect(cg.handleKey(.{ .code = .down }));
    try testing.expect(cg.handleKey(.{ .code = .right }));
    try testing.expect(cg.handleKey(.{ .code = .{ .char = 'b' } }));
    const req = cg.takeBuild().?;
    try testing.expectEqual(@as(usize, 1), req.row);
    try testing.expectEqual(@as(usize, 1), req.col);
    try testing.expect(cg.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!cg.show_summary);
    try testing.expect(cg.handleMouse(.{ .col = 22, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), cg.selected_row);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    cg.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, cg, "");
    try expectRender(testing.allocator, 1, 1, CrossTargetGrid{}, "N");
}
