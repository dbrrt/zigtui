//! `FirewallRules`: inbound and outbound packet rules with action, port, CIDR,
//! hit counts, and Space to turn a rule on or off.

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

pub const FirewallRule = struct {
    action: enum { allow, deny, limit } = .allow,
    direction: enum { in, out } = .in,
    proto_port: []const u8,
    source: []const u8 = "0.0.0.0/0",
    note: []const u8 = "",
    hits: u64 = 0,
};

pub const FirewallRules = struct {
    rules: []const FirewallRule = &.{},
    /// Which rules are active; all of them when empty.
    enabled: []bool = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    allow_style: Style = Style.default.withFg(.green),
    deny_style: Style = Style.default.withFg(.red),
    limit_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { edit: usize, add, delete: usize };

    /// What the user asked to change, once.
    pub fn takeRequest(self: *FirewallRules) ?Request {
        return rows.take(&self.request);
    }

    fn isOn(self: FirewallRules, i: usize) bool {
        if (self.enabled.len == 0) return true;
        return i < self.enabled.len and self.enabled[i];
    }

    /// Space enables or disables a rule, `n` adds one, Enter edits it, and `x`
    /// or Delete removes it.
    pub fn handleKey(self: *FirewallRules, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.matches('n', .{})) {
            self.request = .add;
            return true;
        }
        const n = self.rules.len;
        if (n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.matches(' ', .{})) {
            if (at >= self.enabled.len) return false;
            self.enabled[at] = !self.enabled[at];
        } else if (key.is(.enter)) {
            self.request = .{ .edit = at };
        } else if (key.matches('x', .{}) or key.is(.delete)) {
            self.request = .{ .delete = at };
        } else return rows.handleKey(self, key, n, area.height);
        return true;
    }

    /// Clicking the leading mark toggles a rule, a double click edits it, and
    /// the wheel scrolls.
    pub fn handleMouse(self: *FirewallRules, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.rules.len);
        if (hit == .row) {
            if (event.col < area.x +| 2 and hit.row < self.enabled.len) {
                self.enabled[hit.row] = !self.enabled[hit.row];
            } else if (event.clicks == 2) {
                self.request = .{ .edit = hit.row };
            }
        }
        return hit != .none;
    }

    pub fn render(self: FirewallRules, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.rules.len == 0) return;
        buf.fill(area, " ", self.style);
        const ports = rows.widest(self.rules, "proto_port", 12);
        const sources = rows.widest(self.rules, "source", area.width / 3);
        var it = rows.visible(self, self.rules.len, area);
        while (it.next()) |row| {
            const rule = self.rules[row.index];
            const on = self.isOn(row.index);
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.rules.len - 1), buf);
            const meta = self.meta_style.over(base);
            const mark, const act_str, const act_st = switch (rule.action) {
                .allow => .{ "✓ ", "allow", self.allow_style.over(base) },
                .deny => .{ "✗ ", "deny", self.deny_style.over(base) },
                .limit => .{ "≈ ", "limit", self.limit_style.over(base) },
            };
            var rest = rows.left(row.rect, if (on) mark else "○ ", if (on) act_st else meta, buf);
            rest = rows.column(rest, act_str, 5, if (on) act_st else meta, buf);
            rest = rows.left(rest, if (rule.direction == .in) "← " else "→ ", meta, buf);
            rest = rows.column(rest, rule.proto_port, ports, if (on) base else meta, buf);
            if (sources > 0) rest = rows.column(rest, rule.source, sources, meta, buf);
            if (rule.hits > 0) {
                var hit_buf: [32]u8 = undefined;
                rest = rows.right(rest, format.compact(@floatFromInt(rule.hits), &hit_buf), 6, meta, buf);
            }
            rows.cut(rest, if (on) rule.note else "off", meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "firewall actions, toggling and hit counts" {
    var enabled = [_]bool{ true, true, false };
    var fw: FirewallRules = .{
        .enabled = &enabled,
        .rules = &.{
            .{ .action = .allow, .proto_port = "tcp/443", .source = "0.0.0.0/0", .note = "menu https", .hits = 12_400 },
            .{ .action = .limit, .proto_port = "tcp/22", .source = "10.0.0.0/24", .note = "ssh", .hits = 38 },
            .{ .action = .deny, .direction = .out, .proto_port = "tcp/25", .source = "0.0.0.0/0", .note = "smtp" },
        },
    };
    try expectRender(testing.allocator, 52, 3, fw,
        \\✓ allow ← tcp/443 0.0.0.0/0   menu https         12k
        \\≈ limit ← tcp/22  10.0.0.0/24 ssh                 38
        \\○ deny  → tcp/25  0.0.0.0/0   off
    );
    const area: Rect = .init(0, 0, 52, 3);
    try testing.expect(fw.handleKey(.{ .code = .{ .char = ' ' } }, area));
    try testing.expect(!enabled[0]);
    try testing.expect(fw.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(FirewallRules.Request{ .edit = 0 }, fw.takeRequest().?);
    try expectRender(testing.allocator, 0, 0, fw, "");
    try expectRender(testing.allocator, 1, 1, fw, "○");
}
