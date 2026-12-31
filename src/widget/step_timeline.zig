//! `StepTimeline`: time-travel and reverse-debugging scrubber marking executed
//! calls, branches, syscalls, and bookmark snapshots.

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

pub const TraceEventKind = enum {
    call,
    branch,
    syscall,
    bookmark,
};

pub const TraceStepEvent = struct {
    tick: u64,
    kind: TraceEventKind = .call,
    symbol: []const u8,
    detail: []const u8 = "",
};

pub const StepTimeline = struct {
    title: []const u8 = "Time-Travel Trace",
    events: []const TraceStepEvent = &.{},
    selected: usize = 0,
    seek_requested: ?usize = null,
    show_scrubber: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No recorded execution trace",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    call_info_style: Style = Style.default.withFg(.cyan),
    branch_warning_style: Style = Style.default.withFg(.yellow),
    syscall_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    bookmark_success_style: Style = Style.default.withFg(.green).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindBadge(k: TraceEventKind) []const u8 {
        return switch (k) {
            .call => "[CALL] ",
            .branch => "[BR]   ",
            .syscall => "[SYS]  ",
            .bookmark => "[SNAP] ",
        };
    }

    pub fn kindMarker(k: TraceEventKind) []const u8 {
        return switch (k) {
            .call => "●",
            .branch => "┼",
            .syscall => "▲",
            .bookmark => "■",
        };
    }

    pub fn takeSeek(self: *StepTimeline) ?usize {
        const s = self.seek_requested;
        self.seek_requested = null;
        return s;
    }

    pub fn handleKey(self: *StepTimeline, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('s', .{})) {
            self.show_scrubber = !self.show_scrubber;
            return true;
        }
        const n = self.events.len;
        if (n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.is(.left) or key.matches('k', .{}) or key.matches('h', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.is(.right) or key.matches('j', .{}) or key.matches('l', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (key.is(.enter) or key.matches('g', .{})) {
            self.seek_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *StepTimeline, event: MouseEvent, area: Rect) bool {
        const n = self.events.len;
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
            const hdr_rows: u16 = @intFromBool(has_hdr);
            const has_scrub = self.show_scrubber and area.height > hdr_rows + 1;
            if (has_scrub and event.row == area.y + hdr_rows and area.width > 4) {
                const track_w: usize = area.width - 4;
                const rel: usize = (event.col -| (area.x + 2));
                const idx: usize = if (track_w <= 1) 0 else @min((rel * n) / track_w, n - 1);
                self.selected = idx;
                self.seek_requested = idx;
                return true;
            }
            const top_rows: u16 = hdr_rows + @as(u16, @intFromBool(has_scrub));
            const body = rows.below(area, top_rows);
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.seek_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: StepTimeline, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.events.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const cal_st = self.call_info_style.over(self.style);
        const brn_st = self.branch_warning_style.over(self.style);
        const sys_st = self.syscall_accent_style.over(self.style);
        const bmk_st = self.bookmark_success_style.over(self.style);
        const trk_st = self.track_style.over(self.style);

        var cur_y: u16 = 0;
        if (self.show_header and area.height > 1) {
            var hdr = rows.rowRect(area, cur_y);
            hdr = rows.rightFmt(
                hdr,
                6,
                "t={d} ({d}/{d})",
                .{ self.events[sel].tick, sel + 1, n },
                cal_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
            cur_y += 1;
        }

        if (self.show_scrubber and cur_y + 1 < area.height and area.width >= 6) {
            const sy = area.y + cur_y;
            _ = buf.setCell(area.x, sy, "◂", meta);
            _ = buf.setCell(area.x + area.width - 1, sy, "▸", meta);
            const track_w: u16 = area.width - 4;
            var tx: u16 = 0;
            while (tx < track_w) : (tx += 1) {
                _ = buf.setCell(area.x + 2 + tx, sy, "─", trk_st);
            }
            for (self.events, 0..) |ev, i| {
                const pos: u16 = if (n <= 1) 0 else @intCast((i * (track_w - 1)) / (n - 1));
                const ev_st = switch (ev.kind) {
                    .call => cal_st,
                    .branch => brn_st,
                    .syscall => sys_st,
                    .bookmark => bmk_st,
                };
                _ = buf.setCell(
                    area.x + 2 + pos,
                    sy,
                    if (i == sel) "◆" else kindMarker(ev.kind),
                    if (i == sel) self.selected_style.over(self.style) else ev_st,
                );
            }
            cur_y += 1;
        }

        const body = rows.below(area, cur_y);
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const ev = self.events[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const k_st = switch (ev.kind) {
                .call => cal_st,
                .branch => brn_st,
                .syscall => sys_st,
                .bookmark => bmk_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (ev.detail.len > 0) {
                rem = rows.rightFmt(rem, 4, " {s}", .{ev.detail}, meta, buf);
            }
            var tbuf: [20]u8 = undefined;
            const ttxt = std.fmt.bufPrint(&tbuf, "@{d:<5} ", .{ev.tick}) catch "";
            rem = rows.left(rem, ttxt, meta, buf);
            rem = rows.left(rem, kindBadge(ev.kind), k_st, buf);
            rows.cut(
                rem,
                ev.symbol,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "step timeline scrubs execution events and requests reverse-debug seek" {
    var st: StepTimeline = .{
        .events = &.{
            .{ .tick = 1020, .kind = .bookmark, .symbol = "snap:pre_emulsion", .detail = "62.0C" },
            .{ .tick = 1044, .kind = .syscall, .symbol = "sys_write", .detail = "fd=4" },
            .{ .tick = 1051, .kind = .branch, .symbol = "whiskLoop+0x1c", .detail = "taken" },
        },
        .selected = 2,
    };
    try testing.expect(st.handleKey(.{ .code = .left }));
    try testing.expectEqual(@as(usize, 1), st.selected);
    try testing.expect(st.handleKey(.{ .code = .{ .char = 'g' } }));
    try testing.expectEqual(@as(?usize, 1), st.takeSeek());
    try testing.expect(st.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!st.show_scrubber);
    try testing.expect(st.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 6)));
    try testing.expectEqual(@as(usize, 0), st.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 6));
    defer buf.deinit();
    st.render(.init(0, 0, 56, 6), &buf);
    try expectRender(testing.allocator, 0, 0, st, "");
    try expectRender(testing.allocator, 1, 1, StepTimeline{}, "N");
}
