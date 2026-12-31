//! `SignalTable`: POSIX signals configuration table (`SIGINT`, `SIGSEGV`,
//! `SIGPIPE`) with `stop`, `print`, and `pass` toggles.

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

pub const SignalToggleField = enum(u8) {
    stop = 0,
    print = 1,
    pass = 2,
};

pub const SignalToggleRequest = struct {
    row: usize,
    field: SignalToggleField,
};

pub const SignalConfigRow = struct {
    signum: u8,
    name: []const u8,
    stop: bool = true,
    print: bool = true,
    pass: bool = false,
    description: []const u8 = "",
};

pub const SignalTable = struct {
    title: []const u8 = "POSIX Signals",
    signals: []const SignalConfigRow = &.{},
    selected_row: usize = 0,
    selected_col: usize = 0,
    toggle_requested: ?SignalToggleRequest = null,
    show_descriptions: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No signals configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    on_success_style: Style = Style.default.withFg(.green).withBold(),
    off_muted_style: Style = Style.default.withDim(),
    sig_danger_style: Style = Style.default.withFg(.red).withBold(),
    num_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn flagCell(on: bool, active: bool) []const u8 {
        return if (active)
            (if (on) " [✓] " else " [·] ")
        else
            (if (on) "  ✓  " else "  ·  ");
    }

    pub fn takeToggle(self: *SignalTable) ?SignalToggleRequest {
        const t = self.toggle_requested;
        self.toggle_requested = null;
        return t;
    }

    pub fn handleKey(self: *SignalTable, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('d', .{})) {
            self.show_descriptions = !self.show_descriptions;
            return true;
        }
        const n = self.signals.len;
        if (n == 0) return false;
        const cur_r: usize = @min(self.selected_row, n - 1);
        const cur_c: usize = @min(self.selected_col, 2);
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
            self.selected_col = @min(cur_c + 1, 2);
            return true;
        }
        if (key.is(.enter) or key.matches(' ', .{})) {
            self.toggle_requested = .{
                .row = cur_r,
                .field = @enumFromInt(@as(u8, @intCast(cur_c))),
            };
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *SignalTable, event: MouseEvent, area: Rect) bool {
        const n = self.signals.len;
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
            if (area.width > 15 and event.col >= area.x + area.width - 15) {
                const rel: usize = event.col - (area.x + area.width - 15);
                self.selected_col = @min(rel / 5, 2);
            }
            const cur_c: usize = @min(self.selected_col, 2);
            if (next_r == cur_r) {
                self.toggle_requested = .{
                    .row = next_r,
                    .field = @enumFromInt(@as(u8, @intCast(cur_c))),
                };
            }
            self.selected_row = next_r;
            return true;
        }
        return false;
    }

    pub fn render(self: SignalTable, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.signals.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel_r: usize = @min(self.selected_row, n - 1);
        const sel_c: usize = @min(self.selected_col, 2);
        const on_st = self.on_success_style.over(self.style);
        const off_st = self.off_muted_style.over(self.style);
        const sig_st = self.sig_danger_style.over(self.style);
        const num_st = self.num_info_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.right(hdr, " STOP PRNT PASS", 6, self.header_style.over(self.style), buf);
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel_r >= vis) sel_r - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const sg = self.signals[idx];
            const is_sel_r = (idx == sel_r) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel_r) "◆" else " ",
                if (is_sel_r) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            const flags = [3]bool{ sg.stop, sg.print, sg.pass };
            var ci: usize = 3;
            while (ci > 0) {
                ci -= 1;
                const on = flags[ci];
                const is_cell = is_sel_r and (ci == sel_c);
                const cst = if (is_cell) self.selected_style.over(self.style) else if (on) on_st else off_st;
                rem = rows.right(rem, flagCell(on, is_cell), 4, cst, buf);
            }

            var nbuf: [12]u8 = undefined;
            const ntxt = std.fmt.bufPrint(&nbuf, "#{d:<2} ", .{sg.signum}) catch "";
            rem = rows.left(rem, ntxt, num_st, buf);

            var sbuf: [16]u8 = undefined;
            const stxt = std.fmt.bufPrint(&sbuf, "{s:<8} ", .{sg.name}) catch sg.name;
            rem = rows.left(
                rem,
                stxt,
                if (is_sel_r) self.selected_style.over(self.style) else if (sg.stop) sig_st else self.label_style.over(self.style),
                buf,
            );

            if (self.show_descriptions and sg.description.len > 0) {
                rows.cut(rem, sg.description, meta, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "signal table navigates stop/print/pass columns and emits toggle request" {
    var st: SignalTable = .{
        .signals = &.{
            .{ .signum = 2, .name = "SIGINT", .stop = true, .print = true, .pass = false, .description = "Interrupt" },
            .{ .signum = 13, .name = "SIGPIPE", .stop = false, .print = true, .pass = true, .description = "Broken pipe" },
        },
    };
    try testing.expect(st.handleKey(.{ .code = .down }));
    try testing.expect(st.handleKey(.{ .code = .right }));
    try testing.expect(st.handleKey(.{ .code = .{ .char = ' ' } }));
    const req = st.takeToggle().?;
    try testing.expectEqual(@as(usize, 1), req.row);
    try testing.expectEqual(SignalToggleField.print, req.field);
    try testing.expect(st.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!st.show_descriptions);
    try testing.expect(st.handleMouse(.{ .col = 52, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), st.selected_row);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    st.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, st, "");
    try expectRender(testing.allocator, 1, 1, SignalTable{}, "N");
}
