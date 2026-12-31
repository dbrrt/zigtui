//! `NotebookOutline`: literate notebook section and cell navigator displaying
//! execution order, dirty-output flags, kernel status, and run-below action.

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

pub const KernelState = enum {
    idle,
    busy,
    disconnected,
};

pub const OutlineCellEntry = struct {
    heading: []const u8,
    is_markdown: bool = false,
    exec_order: u16 = 0,
    dirty: bool = false,
};

pub const NotebookOutline = struct {
    title: []const u8 = "Notebook Outline",
    kernel: KernelState = .idle,
    cells: []const OutlineCellEntry = &.{},
    selected: usize = 0,
    run_below_requested: ?usize = null,
    show_order: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "Notebook has no cells",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    idle_success_style: Style = Style.default.withFg(.green).withBold(),
    busy_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    dead_danger_style: Style = Style.default.withFg(.red).withBold(),
    md_accent_style: Style = Style.default.withFg(.magenta),
    code_info_style: Style = Style.default.withFg(.cyan).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn dirtyCount(self: NotebookOutline) usize {
        var count: usize = 0;
        for (self.cells) |c| {
            if (c.dirty) count += 1;
        }
        return count;
    }

    pub fn takeRunBelow(self: *NotebookOutline) ?usize {
        const r = self.run_below_requested;
        self.run_below_requested = null;
        return r;
    }

    pub fn kernelBadge(k: KernelState) []const u8 {
        return switch (k) {
            .idle => "● kernel:idle",
            .busy => "* kernel:busy",
            .disconnected => "✕ kernel:dead",
        };
    }

    pub fn handleKey(self: *NotebookOutline, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('o', .{})) {
            self.show_order = !self.show_order;
            return true;
        }
        const n = self.cells.len;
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
        if (key.is(.enter) or key.matches('b', .{})) {
            self.run_below_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *NotebookOutline, event: MouseEvent, area: Rect) bool {
        const n = self.cells.len;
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
            if (next == cur) self.run_below_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: NotebookOutline, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.cells.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const idl_st = self.idle_success_style.over(self.style);
        const bsy_st = self.busy_warning_style.over(self.style);
        const ded_st = self.dead_danger_style.over(self.style);
        const md_st = self.md_accent_style.over(self.style);
        const cod_st = self.code_info_style.over(self.style);

        const k_st = switch (self.kernel) {
            .idle => idl_st,
            .busy => bsy_st,
            .disconnected => ded_st,
        };

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "{s}", .{kernelBadge(self.kernel)}, k_st, buf);
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const cl = self.cells[idx];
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
            if (cl.dirty) {
                rem = rows.rightFmt(rem, 4, " *dirty", .{}, bsy_st, buf);
            }

            if (cl.is_markdown) {
                rem = rows.left(rem, "[MD   ] ", md_st, buf);
            } else if (self.show_order) {
                var obuf: [16]u8 = undefined;
                const otxt = if (cl.exec_order > 0)
                    std.fmt.bufPrint(&obuf, "[In {d:>2}] ", .{cl.exec_order}) catch "[In  1] "
                else
                    "[In  -] ";
                rem = rows.left(rem, otxt, cod_st, buf);
            } else {
                rem = rows.left(rem, "[CODE ] ", cod_st, buf);
            }

            rows.cut(
                rem,
                cl.heading,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "notebook outline tracks dirty cells and requests run-below" {
    var no: NotebookOutline = .{
        .kernel = .busy,
        .cells = &.{
            .{ .heading = "# Sauce Reduction Study", .is_markdown = true },
            .{ .heading = "loadBrixSamples()", .exec_order = 1 },
            .{ .heading = "fitReductionCurve()", .exec_order = 2, .dirty = true },
        },
    };
    try testing.expectEqual(@as(usize, 1), no.dirtyCount());
    try testing.expect(no.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), no.selected);
    try testing.expect(no.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expectEqual(@as(?usize, 1), no.takeRunBelow());
    try testing.expect(no.handleKey(.{ .code = .{ .char = 'o' } }));
    try testing.expect(!no.show_order);
    try testing.expect(no.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), no.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    no.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, no, "");
    try expectRender(testing.allocator, 1, 1, NotebookOutline{}, "N");
}
