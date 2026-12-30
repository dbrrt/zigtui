//! `JwtInspector`: decoded JSON Web Token card with signature verification
//! badge, algorithm, expiry countdown, and scrollable claim rows.

const Block = @import("block.zig").Block;
const BorderSet = @import("block.zig").BorderSet;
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

pub const JwtSignature = enum { verified, invalid, unsigned };

pub const JwtClaim = struct {
    key: []const u8,
    value: []const u8,
};

pub const JwtInspector = struct {
    title: []const u8 = "JWT",
    algorithm: []const u8 = "RS256",
    signature: JwtSignature = .verified,
    /// Seconds until `exp`; negative once expired.
    ttl_seconds: i64 = 3600,
    claims: []const JwtClaim = &.{},
    show_ttl: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    focused: bool = false,
    borders: BorderSet = .rounded,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    key_style: Style = Style.default.withFg(.cyan),
    success_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Claim index chosen with Enter or double-click, once.
    pub fn takePicked(self: *JwtInspector) ?usize {
        return rows.take(&self.picked);
    }

    fn box(self: JwtInspector) Block {
        return .{
            .title = self.title,
            .borders = self.borders,
            .style = self.border_style.over(self.style),
            .title_style = self.title_style.over(self.style),
        };
    }

    fn claimsArea(self: JwtInspector, area: Rect) Rect {
        const inner = self.box().innerArea(area);
        return rows.below(inner, 1);
    }

    pub fn handleKey(self: *JwtInspector, key: Key, area: Rect) bool {
        return rows.pickKey(self, key, "picked", self.claims.len, self.claimsArea(area).height);
    }

    pub fn handleMouse(self: *JwtInspector, event: MouseEvent, area: Rect) bool {
        return rows.pickMouse(self, event, "picked", self.claimsArea(area), self.claims.len);
    }

    pub fn render(self: JwtInspector, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const frame = self.box();
        frame.render(area, buf);
        const inner = frame.innerArea(area);
        if (inner.isEmpty()) return;
        buf.fill(inner, " ", self.style);

        const meta = self.meta_style.over(self.style);
        var top = rows.rowRect(inner, 0);

        if (self.show_ttl) {
            var d_buf: [32]u8 = undefined;
            const ms = @abs(self.ttl_seconds) *| 1000;
            const dur = format.duration(ms, &d_buf);
            if (self.ttl_seconds < 0) {
                top = rows.rightFmt(top, 8, "! exp -{s}", .{dur}, self.danger_style.over(self.style), buf);
            } else if (self.ttl_seconds < 300) {
                top = rows.rightFmt(top, 8, "~ exp {s}", .{dur}, self.warning_style.over(self.style), buf);
            } else {
                top = rows.rightFmt(top, 8, "exp {s}", .{dur}, meta, buf);
            }
        }

        const badge, const badge_st = switch (self.signature) {
            .verified => .{ "✓ verified", self.success_style.over(self.style) },
            .invalid => .{ "✗ invalid", self.danger_style.over(self.style) },
            .unsigned => .{ "? unsigned", self.warning_style.over(self.style) },
        };
        top = rows.left(top, badge, badge_st, buf);
        if (self.algorithm.len > 0) {
            top = rows.left(top, " · ", meta, buf);
            rows.cut(top, self.algorithm, self.title_style.over(self.style), buf);
        }

        const body = rows.below(inner, 1);
        if (body.isEmpty() or self.claims.len == 0) return;

        const key_w = @max(@as(u16, 4), rows.widest(self.claims, "key", body.width / 3));
        var it = rows.visible(self, self.claims.len, body);
        while (it.next()) |row| {
            const claim = self.claims[row.index];
            const current = row.index == @min(self.selected, self.claims.len - 1);
            const base = rows.start(self, row.rect, current, buf);
            const rest = rows.column(row.rect, claim.key, key_w, self.key_style.over(base), buf);
            rows.cut(rest, claim.value, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "jwt inspector shows signature badge, algorithm, expiry and claims" {
    var jwt: JwtInspector = .{
        .title = " bearer ",
        .algorithm = "ES256",
        .signature = .verified,
        .ttl_seconds = 900,
        .focused = true,
        .claims = &.{
            .{ .key = "sub", .value = "chef-42" },
            .{ .key = "role", .value = "kitchen_lead" },
        },
    };
    try expectRender(testing.allocator, 40, 5, jwt,
        \\╭ bearer ──────────────────────────────╮
        \\│✓ verified · ES256         exp 15m 00s│
        \\│sub  chef-42                          │
        \\│role kitchen_lead                     │
        \\╰──────────────────────────────────────╯
    );
    const area: Rect = .init(0, 0, 40, 5);
    try testing.expect(jwt.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(usize, 0), jwt.takePicked().?);
    try expectRender(testing.allocator, 0, 0, jwt, "");
    try expectRender(testing.allocator, 1, 1, jwt, "╭");
}
