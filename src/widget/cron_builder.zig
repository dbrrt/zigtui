//! `CronBuilder`: five-field cron schedule editor with keyboard/mouse preset
//! stepping, plain-English summary, and the next five run timestamps.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const date_mod = @import("../date.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Date = date_mod.Date;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const CronField = enum(u3) { minute = 0, hour = 1, day = 2, month = 3, weekday = 4 };

pub const CronBuilder = struct {
    minute: []const u8 = "0",
    hour: []const u8 = "9",
    day: []const u8 = "*",
    month: []const u8 = "*",
    weekday: []const u8 = "1-5",
    active_field: CronField = .minute,
    /// UTC epoch seconds from which upcoming runs are calculated (`2025-04-01 00:00` default).
    from_epoch_s: i64 = 1_743_465_600,
    focused: bool = true,
    style: Style = .{},
    field_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    summary_success_style: Style = Style.default.withFg(.green),
    invalid_danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    const min_presets = [_][]const u8{ "*", "0", "15", "30", "45", "*/5", "*/15", "*/30" };
    const hour_presets = [_][]const u8{ "*", "0", "6", "9", "12", "18", "*/2", "*/6", "9-17" };
    const day_presets = [_][]const u8{ "*", "1", "15", "1,15", "*/2" };
    const month_presets = [_][]const u8{ "*", "1", "1,4,7,10", "*/3", "6-8" };
    const dow_presets = [_][]const u8{ "*", "1-5", "0,6", "1", "5" };
    const dow_names = [_][]const u8{ "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" };

    fn presetsFor(f: CronField) []const []const u8 {
        return switch (f) {
            .minute => &min_presets,
            .hour => &hour_presets,
            .day => &day_presets,
            .month => &month_presets,
            .weekday => &dow_presets,
        };
    }

    fn fieldPtr(self: *CronBuilder, f: CronField) *[]const u8 {
        return switch (f) {
            .minute => &self.minute,
            .hour => &self.hour,
            .day => &self.day,
            .month => &self.month,
            .weekday => &self.weekday,
        };
    }

    fn fieldVal(self: CronBuilder, f: CronField) []const u8 {
        return switch (f) {
            .minute => self.minute,
            .hour => self.hour,
            .day => self.day,
            .month => self.month,
            .weekday => self.weekday,
        };
    }

    fn stepPreset(self: *CronBuilder, delta: isize) void {
        const list = presetsFor(self.active_field);
        const slot = self.fieldPtr(self.active_field);
        var idx: usize = 0;
        for (list, 0..) |p, i| {
            if (std.mem.eql(u8, p, slot.*)) {
                idx = i;
                break;
            }
        }
        const n = list.len;
        const next_idx: usize = if (delta >= 0) (idx + 1) % n else (idx + n - 1) % n;
        slot.* = list[next_idx];
    }

    pub fn handleKey(self: *CronBuilder, key: Key) bool {
        if (!self.focused) return false;
        const cur: u3 = @intFromEnum(self.active_field);
        if (key.is(.left) or key.matches('h', .{})) {
            self.active_field = @enumFromInt(if (cur == 0) 4 else cur - 1);
            return true;
        }
        if (key.is(.right) or key.is(.tab) or key.matches('l', .{})) {
            self.active_field = @enumFromInt((cur + 1) % 5);
            return true;
        }
        if (key.is(.up) or key.matches('k', .{})) {
            self.stepPreset(-1);
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.stepPreset(1);
            return true;
        }
        if (key.matches('*', .{})) {
            self.fieldPtr(self.active_field).* = "*";
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *CronBuilder, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        if (event.action == .scroll_up) {
            self.stepPreset(-1);
            return true;
        }
        if (event.action == .scroll_down) {
            self.stepPreset(1);
            return true;
        }
        if (!event.isLeft(.press)) return false;
        if (event.row == area.y) {
            const slot_w = @max(@as(u16, 1), area.width / 5);
            const idx = @min(@as(u16, 4), (event.col - area.x) / slot_w);
            self.active_field = @enumFromInt(@as(u3, @intCast(idx)));
            return true;
        }
        return false;
    }

    fn parseNum(s: []const u8, min_v: u8, max_v: u8, allow_seven: bool) ?u8 {
        if (s.len == 0 or s.len > 2) return null;
        const v = std.fmt.parseUnsigned(u8, s, 10) catch return null;
        if (allow_seven and v == 7) return 0;
        if (v < min_v or v > max_v) return null;
        return v;
    }

    fn matchesSpec(spec: []const u8, val: u8, min_v: u8, max_v: u8, allow_seven: bool) ?bool {
        if (spec.len == 0) return null;
        var matched = false;
        var parts = std.mem.splitScalar(u8, spec, ',');
        while (parts.next()) |part| {
            if (part.len == 0) return null;
            var step: u8 = 1;
            var base = part;
            if (std.mem.indexOfScalar(u8, part, '/')) |slash| {
                base = part[0..slash];
                const step_str = part[slash + 1 ..];
                step = parseNum(step_str, 1, max_v, false) orelse return null;
            }
            var lo: u8 = min_v;
            var hi: u8 = max_v;
            if (std.mem.eql(u8, base, "*")) {
                // full range
            } else if (std.mem.indexOfScalar(u8, base, '-')) |dash| {
                lo = parseNum(base[0..dash], min_v, max_v, allow_seven) orelse return null;
                hi = parseNum(base[dash + 1 ..], min_v, max_v, allow_seven) orelse return null;
                if (hi < lo) return null;
            } else {
                const single = parseNum(base, min_v, max_v, allow_seven) orelse return null;
                if (part.len == base.len) {
                    if (val == single) matched = true;
                    continue;
                }
                lo = single;
            }
            if (val >= lo and val <= hi and (val - lo) % step == 0) matched = true;
        }
        return matched;
    }

    pub fn isValid(self: CronBuilder) bool {
        return matchesSpec(self.minute, 0, 0, 59, false) != null and
            matchesSpec(self.hour, 0, 0, 23, false) != null and
            matchesSpec(self.day, 1, 1, 31, false) != null and
            matchesSpec(self.month, 1, 1, 12, false) != null and
            matchesSpec(self.weekday, 0, 0, 6, true) != null;
    }

    /// Writes a concise plain-English summary of the schedule into `out`.
    pub fn summarize(self: CronBuilder, out: []u8) []const u8 {
        if (!self.isValid()) return std.fmt.bufPrint(out, "Invalid cron expression", .{}) catch out[0..0];

        var tbuf: [48]u8 = undefined;
        const time_part: []const u8 = blk: {
            const m_single = parseNum(self.minute, 0, 59, false);
            const h_single = parseNum(self.hour, 0, 23, false);
            if (m_single != null and h_single != null) {
                break :blk std.fmt.bufPrint(&tbuf, "At {d:0>2}:{d:0>2}", .{ h_single.?, m_single.? }) catch "Scheduled";
            }
            if (std.mem.eql(u8, self.minute, "*") and std.mem.eql(u8, self.hour, "*")) {
                break :blk "Every minute";
            }
            if (std.mem.startsWith(u8, self.minute, "*/") and std.mem.eql(u8, self.hour, "*")) {
                break :blk std.fmt.bufPrint(&tbuf, "Every {s}m", .{self.minute[2..]}) catch "Periodic";
            }
            if (m_single != null and std.mem.startsWith(u8, self.hour, "*/")) {
                break :blk std.fmt.bufPrint(&tbuf, "At :{d:0>2} every {s}h", .{ m_single.?, self.hour[2..] }) catch "Periodic";
            }
            if (m_single != null and std.mem.eql(u8, self.hour, "*")) {
                break :blk std.fmt.bufPrint(&tbuf, "At :{d:0>2} hourly", .{m_single.?}) catch "Hourly";
            }
            break :blk std.fmt.bufPrint(&tbuf, "min {s}, hr {s}", .{ self.minute, self.hour }) catch "Custom";
        };

        var dbuf: [48]u8 = undefined;
        const day_part: []const u8 = blk: {
            if (std.mem.eql(u8, self.day, "*") and std.mem.eql(u8, self.month, "*")) {
                if (std.mem.eql(u8, self.weekday, "*")) break :blk "daily";
                if (std.mem.eql(u8, self.weekday, "1-5")) break :blk "Mon-Fri";
                if (std.mem.eql(u8, self.weekday, "0,6")) break :blk "weekends";
                if (parseNum(self.weekday, 0, 6, true)) |dw| break :blk dow_names[dw];
                break :blk std.fmt.bufPrint(&dbuf, "dow {s}", .{self.weekday}) catch "weekly";
            }
            if (!std.mem.eql(u8, self.day, "*") and std.mem.eql(u8, self.month, "*")) {
                break :blk std.fmt.bufPrint(&dbuf, "day {s} monthly", .{self.day}) catch "monthly";
            }
            break :blk std.fmt.bufPrint(&dbuf, "dom {s} mon {s}", .{ self.day, self.month }) catch "calendar";
        };

        return std.fmt.bufPrint(out, "{s}, {s}", .{ time_part, day_part }) catch out[0..0];
    }

    const RunStamp = struct {
        date: Date,
        hour: u8,
        minute: u8,
        dow: u8,
    };

    fn nextRuns(self: CronBuilder, out: []RunStamp) []RunStamp {
        if (!self.isValid() or out.len == 0) return out[0..0];
        const clamped_s = std.math.clamp(self.from_epoch_s, 0, 4_102_444_800);
        // Start from the next whole minute after `from_epoch_s`.
        const start_min_epoch = @divFloor(clamped_s, 60) + 1;
        const start_day = @divFloor(start_min_epoch, 1440);
        const start_min_of_day: usize = @intCast(@mod(start_min_epoch, 1440));

        const dom_star = std.mem.eql(u8, self.day, "*");
        const dow_star = std.mem.eql(u8, self.weekday, "*");

        var found: usize = 0;
        var d_off: i64 = 0;
        while (d_off < 1461 and found < out.len) : (d_off += 1) {
            const d = Date.fromDays(start_day + d_off);
            if (!(matchesSpec(self.month, d.month, 1, 12, false) orelse false)) continue;
            const cron_dow: u8 = @intCast((@as(usize, @intFromEnum(d.weekday())) + 1) % 7);
            const dom_ok = matchesSpec(self.day, d.day, 1, 31, false) orelse false;
            const dow_ok = matchesSpec(self.weekday, cron_dow, 0, 6, true) orelse false;
            const day_match = if (!dom_star and !dow_star) (dom_ok or dow_ok) else (dom_ok and dow_ok);
            if (!day_match) continue;

            const first_m: usize = if (d_off == 0) start_min_of_day else 0;
            var m_of_day: usize = first_m;
            while (m_of_day < 1440 and found < out.len) : (m_of_day += 1) {
                const hh: u8 = @intCast(m_of_day / 60);
                const mm: u8 = @intCast(m_of_day % 60);
                if (!(matchesSpec(self.hour, hh, 0, 23, false) orelse false)) {
                    m_of_day = (@as(usize, hh) + 1) * 60 - 1;
                    continue;
                }
                if (matchesSpec(self.minute, mm, 0, 59, false) orelse false) {
                    out[found] = .{ .date = d, .hour = hh, .minute = mm, .dow = cron_dow };
                    found += 1;
                }
            }
        }
        return out[0..found];
    }

    pub fn render(self: CronBuilder, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        // Row 0: five cron segments + legend.
        var r0 = rows.rowRect(area, 0);
        r0 = rows.right(r0, "min hr dom mon dow", 14, meta, buf);
        const fields = [_]CronField{ .minute, .hour, .day, .month, .weekday };
        for (fields) |f| {
            if (r0.isEmpty()) break;
            const active = self.active_field == f;
            const val = self.fieldVal(f);
            if (active and self.focused) {
                r0 = rows.leftFmt(r0, "[{s}]", .{val}, self.selected_style.over(self.style), buf);
                r0 = rows.left(r0, " ", self.style, buf);
            } else {
                const st = if (active) self.field_accent_style.over(self.style) else self.style;
                r0 = rows.leftFmt(r0, "{s} ", .{val}, st, buf);
            }
        }
        if (area.height == 1) return;

        // Row 1: plain-English summary.
        var sbuf: [128]u8 = undefined;
        const summary = self.summarize(&sbuf);
        const valid = self.isValid();
        var r1 = rows.rowRect(area, 1);
        const prefix: []const u8 = if (valid) "↳ " else "! ";
        const sum_st = if (valid) self.summary_success_style.over(self.style) else self.invalid_danger_style.over(self.style);
        r1 = rows.left(r1, prefix, sum_st, buf);
        rows.cut(r1, summary, sum_st, buf);

        if (area.height <= 2 or !valid) return;

        // Rows 2..6: next up to 5 run timestamps.
        var stamps: [5]RunStamp = undefined;
        const max_runs = @min(@as(usize, 5), area.height - 2);
        const runs = self.nextRuns(stamps[0..max_runs]);
        for (runs, 0..) |run, i| {
            var rr = rows.rowRect(area, 2 + i);
            const lead: []const u8 = if (i == 0) "next  " else "      ";
            rr = rows.left(rr, lead, meta, buf);
            _ = rows.leftFmt(
                rr,
                "{d:0>4}-{d:0>2}-{d:0>2} {d:0>2}:{d:0>2} {s}",
                .{ @as(u32, @intCast(@max(0, run.date.year))), run.date.month, run.date.day, run.hour, run.minute, dow_names[run.dow] },
                self.style,
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "cron builder renders fields, plain-english summary and next run timestamps" {
    var cb: CronBuilder = .{
        .minute = "0",
        .hour = "9",
        .day = "*",
        .month = "*",
        .weekday = "1-5",
        .from_epoch_s = 1_743_465_600, // 2025-04-01 00:00 UTC (Tue)
    };
    try expectRender(
        testing.allocator,
        40,
        5,
        cb,
        \\[0] 9 * * 1-5         min hr dom mon dow
        \\↳ At 09:00, Mon-Fri
        \\next  2025-04-01 09:00 Tue
        \\      2025-04-02 09:00 Wed
        \\      2025-04-03 09:00 Thu
        ,
    );
    try testing.expect(cb.handleKey(.{ .code = .down }));
    try testing.expectEqualStrings("15", cb.minute);
    try testing.expect(cb.handleKey(.{ .code = .right }));
    try testing.expectEqual(CronField.hour, cb.active_field);
    try testing.expect(cb.handleMouse(.{ .col = 35, .row = 0, .button = .left, .action = .press }, .init(0, 0, 40, 5)));
    try testing.expectEqual(CronField.weekday, cb.active_field);
    try expectRender(testing.allocator, 0, 0, cb, "");
    try expectRender(testing.allocator, 1, 1, cb, "1");
}
