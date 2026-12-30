//! `CircuitBreakers`: upstream breakers with whether traffic flows, probes or
//! is cut off, their error rate against the trip threshold, and retry wait.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const CircuitBreaker = struct {
    name: []const u8,
    state: enum { closed, half_open, open } = .closed,
    /// Current error share from `0` to `1`.
    error_rate: f64 = 0,
    /// Error share at which the breaker trips.
    threshold: f64 = 0.5,
    retry_ms: u64 = 0,
    failures: u32 = 0,
};

pub const CircuitBreakers = struct {
    breakers: []const CircuitBreaker = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    bar_width: u16 = 8,
    focused: bool = true,
    style: Style = .{},
    success_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { inspect: usize, reset: usize, trip: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *CircuitBreakers) ?Request {
        return rows.take(&self.request);
    }

    /// Enter inspects a breaker, `r` asks to close it, and `o` asks to trip it
    /// open.
    pub fn handleKey(self: *CircuitBreakers, key: Key, area: Rect) bool {
        const n = self.breakers.len;
        if (!self.focused or n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.is(.enter)) {
            self.request = .{ .inspect = at };
        } else if (key.matches('r', .{})) {
            self.request = .{ .reset = at };
        } else if (key.matches('o', .{})) {
            self.request = .{ .trip = at };
        } else return rows.handleKey(self, key, n, area.height);
        return true;
    }

    /// A click selects, a double click inspects, and the wheel scrolls.
    pub fn handleMouse(self: *CircuitBreakers, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.breakers.len);
        if (hit == .row and event.clicks == 2) self.request = .{ .inspect = hit.row };
        return hit != .none;
    }

    pub fn render(self: CircuitBreakers, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.breakers.len == 0) return;
        buf.fill(area, " ", self.style);
        const names = rows.widest(self.breakers, "name", area.width / 3);
        const bw = @min(self.bar_width, area.width / 4);
        var it = rows.visible(self, self.breakers.len, area);
        while (it.next()) |row| {
            const cb = self.breakers[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.breakers.len - 1), buf);
            const meta = self.meta_style.over(base);
            const badge, const st = switch (cb.state) {
                .closed => .{ "● closed", self.success_style.over(base) },
                .half_open => .{ "◐ half", self.warning_style.over(base) },
                .open => .{ "✗ open", self.danger_style.over(base) },
            };
            const rate = if (std.math.isFinite(cb.error_rate)) std.math.clamp(cb.error_rate, 0, 1) else 0;
            const limit = if (std.math.isFinite(cb.threshold) and cb.threshold > 0) std.math.clamp(cb.threshold, 0.01, 1) else 0.5;

            var rest = rows.column(row.rect, badge, 8, st, buf);
            rest = rows.column(rest, cb.name, names, base, buf);
            if (bw > 0 and rest.width > bw + 10) {
                rows.bar(rows.first(rest, bw), std.math.clamp(rate / limit, 0, 1), st, meta, buf);
                rest = rows.skip(rest, bw + 1);
            }
            var rate_buf: [24]u8 = undefined;
            const rate_txt = std.fmt.bufPrint(&rate_buf, "{d:.0}%/{d:.0}%", .{ rate * 100, limit * 100 }) catch "";
            rest = rows.column(rest, rate_txt, 8, if (cb.state == .closed) meta else st, buf);
            if (cb.retry_ms > 0 and cb.state != .closed) {
                var dur_buf: [32]u8 = undefined;
                var msg_buf: [44]u8 = undefined;
                const msg = std.fmt.bufPrint(&msg_buf, "retry {s}", .{format.duration(cb.retry_ms, &dur_buf)}) catch "";
                rows.cut(rest, msg, meta, buf);
            } else if (cb.failures > 0) {
                var fail_buf: [32]u8 = undefined;
                const msg = std.fmt.bufPrint(&fail_buf, "{d} err", .{cb.failures}) catch "";
                rows.cut(rest, msg, meta, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "closed, half-open and tripped breakers" {
    var list: CircuitBreakers = .{
        .bar_width = 6,
        .breakers = &.{
            .{ .name = "payments", .state = .closed, .error_rate = 0.02, .threshold = 0.2 },
            .{ .name = "printer", .state = .open, .error_rate = 0.65, .threshold = 0.5, .retry_ms = 18_000 },
            .{ .name = "sms", .state = .half_open, .error_rate = 0.1, .threshold = 0.2, .failures = 4 },
        },
    };
    try expectRender(testing.allocator, 48, 3, list,
        \\● closed payments ━───── 2%/20%
        \\✗ open   printer  ━━━━━━ 65%/50%  retry 18s
        \\◐ half   sms      ━━━─── 10%/20%  4 err
    );
    const area: Rect = .init(0, 0, 48, 3);
    try testing.expect(list.handleKey(.{ .code = .{ .char = 'o' } }, area));
    try testing.expectEqual(CircuitBreakers.Request{ .trip = 0 }, list.takeRequest().?);
    try testing.expect(list.handleKey(.{ .code = .down }, area));
    try testing.expect(list.handleKey(.{ .code = .{ .char = 'r' } }, area));
    try testing.expectEqual(CircuitBreakers.Request{ .reset = 1 }, list.takeRequest().?);
    try expectRender(testing.allocator, 0, 0, list, "");
    try expectRender(testing.allocator, 1, 1, list, "●");
}
