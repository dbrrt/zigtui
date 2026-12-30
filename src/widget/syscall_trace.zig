//! `SyscallTrace`: system-call trace log with formatted arguments, error return
//! highlighting, proportional duration bars, and an errors-only filter (`e`).

const bars = @import("../bars.zig");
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

pub const SyscallEntry = struct {
    name: []const u8,
    args: []const u8 = "",
    result: []const u8 = "0",
    is_error: bool = false,
    duration_us: u32 = 0,
};

pub const SyscallTrace = struct {
    entries: []const SyscallEntry = &.{},
    errors_only: bool = false,
    show_header: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No syscalls",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    name_accent_style: Style = Style.default.withFg(.cyan),
    ok_success_style: Style = Style.default.withFg(.green),
    slow_warning_style: Style = Style.default.withFg(.yellow),
    err_danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Source entry index picked with Enter or double-click, once.
    pub fn takePicked(self: *SyscallTrace) ?usize {
        return rows.take(&self.picked);
    }

    fn isErr(e: SyscallEntry) bool {
        return e.is_error or (e.result.len > 1 and e.result[0] == '-');
    }

    fn matches(self: SyscallTrace, e: SyscallEntry) bool {
        return !self.errors_only or isErr(e);
    }

    fn visibleCount(self: SyscallTrace) usize {
        if (!self.errors_only) return self.entries.len;
        var n: usize = 0;
        for (self.entries) |e| if (isErr(e)) {
            n += 1;
        };
        return n;
    }

    fn sourceIndex(self: SyscallTrace, vis_idx: usize) ?usize {
        if (!self.errors_only) return if (vis_idx < self.entries.len) vis_idx else null;
        var k: usize = 0;
        for (self.entries, 0..) |e, i| {
            if (!isErr(e)) continue;
            if (k == vis_idx) return i;
            k += 1;
        }
        return null;
    }

    fn bodyArea(self: SyscallTrace, area: Rect) Rect {
        return rows.below(area, @intFromBool(self.show_header and area.height > 1));
    }

    pub fn handleKey(self: *SyscallTrace, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.matches('e', .{})) {
            self.errors_only = !self.errors_only;
            self.selected = 0;
            self.offset = 0;
            return true;
        }
        const total = self.visibleCount();
        if (total == 0) return false;
        if (key.is(.enter)) {
            self.picked = self.sourceIndex(@min(self.selected, total - 1));
            return true;
        }
        return rows.handleKey(self, key, total, self.bodyArea(area).height);
    }

    pub fn handleMouse(self: *SyscallTrace, event: MouseEvent, area: Rect) bool {
        const total = self.visibleCount();
        const hit = rows.handleMouse(self, event, self.bodyArea(area), total);
        if (hit == .row and event.clicks == 2) {
            self.picked = self.sourceIndex(hit.row);
        }
        return hit != .none;
    }

    fn fmtMicros(us: u32, out: []u8) []const u8 {
        const c = @min(us, 99_999_999);
        if (c < 1000) return std.fmt.bufPrint(out, "{d}us", .{c}) catch out[0..0];
        if (c < 10_000) return std.fmt.bufPrint(out, "{d:.1}ms", .{@as(f64, @floatFromInt(c)) / 1000.0}) catch out[0..0];
        return std.fmt.bufPrint(out, "{d}ms", .{c / 1000}) catch out[0..0];
    }

    pub fn render(self: SyscallTrace, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        var err_count: usize = 0;
        var max_us: u32 = 1;
        for (self.entries) |e| {
            if (isErr(e)) err_count += 1;
            if (self.matches(e)) max_us = @max(max_us, @min(e.duration_us, 99_999_999));
        }

        if (self.show_header and area.height > 1) {
            var hdr = rows.rowRect(area, 0);
            const filter_tag: []const u8 = if (self.errors_only) " [err]" else "";
            hdr = rows.rightFmt(hdr, 10, "{d} calls · {d} err{s}", .{ self.entries.len, err_count, filter_tag }, meta, buf);
            rows.cut(hdr, "syscall trace", self.header_style.over(self.style), buf);
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;
        const total = self.visibleCount();
        if (total == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        const sel = @min(self.selected, total - 1);
        var it = rows.visible(self, total, body);
        while (it.next()) |row| {
            const src_i = self.sourceIndex(row.index) orelse continue;
            const e = self.entries[src_i];
            const current = row.index == sel;
            const base = rows.start(self, row.rect, current, buf);
            const row_meta = self.meta_style.over(base);
            const failed = isErr(e);
            const dur: u32 = @min(e.duration_us, 99_999_999);

            var rest = row.rect;
            if (rest.width >= 20) {
                const bar_w: u16 = 4;
                const bar_lane: Rect = .init(rest.right() - bar_w, rest.y, bar_w, 1);
                const eighths = bars.scale(dur, max_us, @as(u32, bar_w) * 8);
                const bar_st = if (failed)
                    self.err_danger_style.over(base)
                else if (dur >= (max_us + 1) / 2 and dur >= 500)
                    self.slow_warning_style.over(base)
                else
                    self.name_accent_style.over(base);
                bars.draw(buf, bar_lane, .right, 0, @max(eighths, @as(u32, @intFromBool(dur > 0))), bar_st);
                rest = rows.first(rest, rest.width - bar_w - 1);
            }

            var ubuf: [32]u8 = undefined;
            rest = rows.right(rest, fmtMicros(dur, &ubuf), 10, row_meta, buf);
            const res_st = if (failed) self.err_danger_style.over(base) else self.ok_success_style.over(base);
            rest = rows.rightFmt(rest, 8, "= {s}", .{e.result}, res_st, buf);

            rest = rows.left(rest, e.name, self.name_accent_style.over(base), buf);
            var abuf: [128]u8 = undefined;
            const arg_txt = std.fmt.bufPrint(&abuf, "({s})", .{e.args}) catch e.args;
            rows.cut(rest, arg_txt, row_meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "syscall trace renders calls, errors, duration bars and filters errors" {
    var st: SyscallTrace = .{
        .entries = &.{
            .{ .name = "openat", .args = "\"pos.toml\"", .result = "3", .duration_us = 120 },
            .{ .name = "connect", .args = "fd=4", .result = "-ECONNREFUSED", .is_error = true, .duration_us = 480 },
        },
    };
    try expectRender(
        testing.allocator,
        52,
        3,
        st,
        \\syscall trace                        2 calls · 1 err
        \\openat("pos.toml")                    = 3 120us █
        \\connect(fd=4)             = -ECONNREFUSED 480us ████
        ,
    );
    const area: Rect = .init(0, 0, 52, 3);
    try testing.expect(st.handleKey(.{ .code = .{ .char = 'e' } }, area));
    try testing.expect(st.errors_only);
    try testing.expect(st.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(usize, 1), st.takePicked().?);
    try expectRender(testing.allocator, 0, 0, st, "");
    try expectRender(testing.allocator, 1, 1, SyscallTrace{}, "N");
}
