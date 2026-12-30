//! `RequestList`: HTTP requests with their answers, and when each one ran
//! compared to the others.

const std = @import("std");
const bars = @import("../bars.zig");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Color = style_mod.Color;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const HttpRequest = struct {
    method: []const u8 = "GET",
    url: []const u8,
    /// Null while it waits, 0 when there was no answer.
    status: ?u16 = null,
    bytes: ?u64 = null,
    /// Milliseconds from the start of the recording.
    start_ms: u64 = 0,
    ms: u64 = 0,
};

/// The color that a method has in lists.
pub fn methodColor(method: []const u8) Color {
    const colors = .{ .{ "GET", Color.green }, .{ "POST", Color.blue }, .{ "PUT", Color.yellow }, .{ "PATCH", Color.yellow }, .{ "DELETE", Color.red } };
    inline for (colors) |entry| if (std.ascii.eqlIgnoreCase(method, entry[0])) return entry[1];
    return .cyan;
}

pub const RequestList = struct {
    requests: []const HttpRequest = &.{},
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    focused: bool = true,
    style: Style = .{},
    ok_style: Style = Style.default.withFg(.green),
    moved_style: Style = Style.default.withFg(.cyan),
    warning_style: Style = Style.default.withFg(.yellow),
    error_style: Style = Style.default.withFg(.red),
    bar_style: Style = Style.default.withFg(.blue),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takePicked(self: *RequestList) ?usize {
        return rows.take(&self.picked);
    }

    /// Enter opens a request.
    pub fn handleKey(self: *RequestList, key: Key, area: Rect) bool {
        return rows.pickKey(self, key, "picked", self.requests.len, area.height);
    }

    /// A double click opens a request, and the wheel scrolls.
    pub fn handleMouse(self: *RequestList, event: MouseEvent, area: Rect) bool {
        return rows.pickMouse(self, event, "picked", area, self.requests.len);
    }

    fn statusStyle(self: RequestList, status: ?u16) Style {
        return switch (status orelse return self.meta_style) {
            200...299 => self.ok_style,
            100...199, 300...399 => self.moved_style,
            400...499 => self.warning_style,
            else => self.error_style,
        };
    }

    pub fn render(self: RequestList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.requests.len == 0) return;
        buf.fill(area, " ", self.style);
        var from: u64 = std.math.maxInt(u64);
        var to: u64 = 0;
        for (self.requests) |request| {
            from = @min(from, request.start_ms);
            to = @max(to, request.start_ms +| request.ms);
        }
        const lane: u16 = if (area.width >= 50) @min(area.width / 4, 24) else 0;
        const methods = rows.widest(self.requests, "method", 7);
        var it = rows.visible(self, self.requests.len, area);
        while (it.next()) |row| {
            const request = self.requests[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.requests.len - 1), buf);
            const st = self.statusStyle(request.status).over(base);
            var a: [32]u8 = undefined;
            var rest = rows.column(row.rect, request.method, methods, Style.default.withFg(methodColor(request.method)).over(base), buf);
            if (request.status) |status| {
                rest = if (status == 0) rows.column(rest, "✗", 3, st, buf) else rows.column(rest, std.fmt.bufPrint(&a, "{d}", .{status}) catch "", 3, st, buf);
            } else rest = rows.column(rest, "◐", 3, st, buf);
            if (lane > 0) {
                const spot = rows.skip(rest, rest.width - lane);
                rest = rows.first(rest, rest.width - lane - 1);
                const eighths = @as(u32, lane) * 8;
                const x = bars.scale(request.start_ms - from, to - from, eighths);
                const end = bars.scale(request.start_ms +| request.ms - from, to - from, eighths);
                const open = @min(x, eighths - 1);
                bars.draw(buf, spot, .right, open, @max(end, open + 1), if (request.status == null) self.meta_style.over(base) else self.bar_style.over(base));
            }
            rest = rows.right(rest, format.duration(request.ms, &a), 16, base, buf);
            if (request.bytes) |bytes| rest = rows.right(rest, format.size(bytes, &a), 16, self.meta_style.over(base), buf);
            rows.cut(rest, request.url, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "answers, a failure and one that waits" {
    var list: RequestList = .{ .requests = &.{
        .{ .url = "/menu", .status = 200, .bytes = 512, .ms = 20 },
        .{ .method = "POST", .url = "/orders", .status = 0, .ms = 40 },
        .{ .url = "/tables" },
    } };
    try expectRender(testing.allocator, 34, 3, list,
        \\GET  200 /menu                20ms
        \\POST ✗   /orders              40ms
        \\GET  ◐   /tables               0ms
    );
    try testing.expect(list.handleKey(.{ .code = .enter }, .init(0, 0, 34, 3)));
    try testing.expectEqual(0, list.takePicked());
}
