//! `Date`: a day in the Gregorian calendar, without a time or a zone.

const std = @import("std");

pub const Weekday = enum(u3) { monday, tuesday, wednesday, thursday, friday, saturday, sunday };

pub const Date = struct {
    year: i32,
    /// 1 to 12.
    month: u4,
    /// 1 to 31.
    day: u5,

    pub fn init(year: i32, month: u4, day: u5) Date {
        return .{ .year = year, .month = month, .day = day };
    }

    pub fn daysInMonth(year: i32, month: u4) u5 {
        return switch (month) {
            4, 6, 9, 11 => 30,
            2 => if (@mod(year, 4) == 0 and (@mod(year, 100) != 0 or @mod(year, 400) == 0)) 29 else 28,
            else => 31,
        };
    }

    pub fn isValid(self: Date) bool {
        return self.month >= 1 and self.month <= 12 and self.day >= 1 and self.day <= daysInMonth(self.year, self.month);
    }

    /// Days since 1970-01-01.
    pub fn toDays(self: Date) i64 {
        // The year starts in March here, so that a leap day comes last.
        const m: i64 = self.month;
        const y = @as(i64, self.year) - @intFromBool(m <= 2);
        const era = @divFloor(y, 400);
        const year_of_era = y - era * 400;
        const day_of_year = @divFloor(153 * (if (m > 2) m - 3 else m + 9) + 2, 5) + self.day - 1;
        const day_of_era = year_of_era * 365 + @divFloor(year_of_era, 4) - @divFloor(year_of_era, 100) + day_of_year;
        return era * 146_097 + day_of_era - 719_468;
    }

    pub fn fromDays(days: i64) Date {
        const z = days + 719_468;
        const era = @divFloor(z, 146_097);
        const doe = z - era * 146_097;
        const yoe = @divFloor(doe - @divFloor(doe, 1460) + @divFloor(doe, 36_524) - @divFloor(doe, 146_096), 365);
        const doy = doe - (365 * yoe + @divFloor(yoe, 4) - @divFloor(yoe, 100));
        const mp = @divFloor(5 * doy + 2, 153);
        const month = if (mp < 10) mp + 3 else mp - 9;
        return .{
            .year = @intCast(yoe + era * 400 + @intFromBool(month <= 2)),
            .month = @intCast(month),
            .day = @intCast(doy - @divFloor(153 * mp + 2, 5) + 1),
        };
    }

    /// The day in UTC. Add the offset of a zone to `seconds` for another one.
    pub fn fromTimestamp(seconds: i64) Date {
        return fromDays(@divFloor(seconds, 86_400));
    }

    pub fn weekday(self: Date) Weekday {
        // 1970-01-01 was a Thursday.
        return @enumFromInt(@mod(self.toDays() + 3, 7));
    }

    pub fn addDays(self: Date, n: i64) Date {
        return fromDays(self.toDays() + n);
    }

    /// The same day of another month, or its last one.
    pub fn addMonths(self: Date, n: i32) Date {
        const months = self.year * 12 + self.month - 1 + n;
        const year = @divFloor(months, 12);
        const month: u4 = @intCast(@mod(months, 12) + 1);
        return .{ .year = year, .month = month, .day = @min(self.day, daysInMonth(year, month)) };
    }

    pub fn order(a: Date, b: Date) std.math.Order {
        return std.math.order(a.toDays(), b.toDays());
    }

    pub fn eql(a: Date, b: Date) bool {
        return std.meta.eql(a, b);
    }

    /// Reads `2027-03-09`.
    pub fn parse(string: []const u8) ?Date {
        var parts = std.mem.splitScalar(u8, string, '-');
        const y = std.fmt.parseInt(u16, parts.next() orelse return null, 10) catch return null;
        const m = std.fmt.parseInt(u4, parts.next() orelse return null, 10) catch return null;
        const d = std.fmt.parseInt(u5, parts.next() orelse return null, 10) catch return null;
        const date: Date = .init(y, m, d);
        return if (parts.next() == null and date.isValid()) date else null;
    }

    /// Writes `2027-03-09` into `out`, which needs 16 bytes.
    pub fn write(self: Date, out: []u8) []const u8 {
        const year: u32 = @intCast(@max(self.year, 0));
        return std.fmt.bufPrint(out, "{d:0>4}-{d:0>2}-{d:0>2}", .{ year, self.month, self.day }) catch out[0..0];
    }
};

test "days there and back, weekdays and months" {
    const eq = std.testing.expectEqual;
    try eq(0, Date.init(1970, 1, 1).toDays());
    try eq(Weekday.saturday, Date.init(2000, 1, 1).weekday());
    try eq(Weekday.monday, Date.init(2027, 3, 1).weekday());
    var day: i64 = -800_000;
    while (day < 800_000) : (day += 311) {
        const date: Date = .fromDays(day);
        try std.testing.expect(date.isValid());
        try eq(day, date.toDays());
    }
    try eq(Date.init(2028, 2, 29), Date.init(2028, 1, 31).addMonths(1));
    try eq(Date.init(2026, 12, 31), Date.init(2027, 1, 31).addMonths(-1));
    try eq(Date.init(2027, 3, 1), Date.init(2027, 2, 28).addDays(1));
    try eq(Date.init(1969, 12, 31), Date.fromTimestamp(-1));
    var out: [16]u8 = undefined;
    try std.testing.expectEqualStrings("2027-03-09", Date.parse("2027-03-09").?.write(&out));
    for ([_][]const u8{ "2027-02-29", "2027-13-01", "2027-1", "", "a-b-c", "2027-01-01-01", "2027-00-10" }) |bad| try eq(null, Date.parse(bad));
}
