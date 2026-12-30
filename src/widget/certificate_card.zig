//! `CertificateCard`: a TLS certificate's validity, trust chain, covered host
//! names, and a button to renew it.

const std = @import("std");
const Block = @import("block.zig").Block;
const BorderSet = @import("block.zig").BorderSet;
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const CertificateCard = struct {
    host: []const u8 = "",
    status: enum { valid, expiring, expired, revoked } = .valid,
    /// Negative once past the end date.
    days_left: i32 = 90,
    /// From root to leaf.
    chain: []const []const u8 = &.{},
    /// Subject alternative names.
    sans: []const []const u8 = &.{},
    protocol: []const u8 = "",
    renewed: bool = false,
    focused: bool = false,
    borders: BorderSet = .rounded,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    success_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red),
    accent_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    const renew_label = "[r Renew]";

    /// Whether the user asked to renew the certificate, once.
    pub fn takeRenewed(self: *CertificateCard) bool {
        defer self.renewed = false;
        return self.renewed;
    }

    fn box(self: CertificateCard) Block {
        return .{
            .title = self.host,
            .borders = self.borders,
            .style = self.border_style.over(self.style),
            .title_style = self.title_style.over(self.style),
        };
    }

    fn renewRect(inner: Rect) Rect {
        const w = text.width(renew_label);
        if (inner.isEmpty() or inner.width < w + 6) return .{};
        return .init(inner.right() - w, inner.y, w, 1);
    }

    /// `r` or Enter asks to renew the certificate.
    pub fn handleKey(self: *CertificateCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('r', .{}) or key.is(.enter)) {
            self.renewed = true;
            return true;
        }
        return false;
    }

    /// Clicking `[r Renew]` asks to renew the certificate.
    pub fn handleMouse(self: *CertificateCard, event: MouseEvent, area: Rect) bool {
        if (!event.isLeft(.press)) return false;
        const btn = renewRect(self.box().innerArea(area));
        if (btn.isEmpty() or !btn.contains(event.position())) return false;
        self.renewed = true;
        return true;
    }

    fn drawJoined(row: Rect, label: []const u8, items: []const []const u8, sep: []const u8, label_st: Style, item_st: Style, sep_st: Style, buf: *Buffer) void {
        var rest = rows.column(row, label, 6, label_st, buf);
        for (items, 0..) |item, i| {
            if (rest.isEmpty()) break;
            if (i > 0) rest = rows.left(rest, sep, sep_st, buf);
            if (i + 1 == items.len) {
                rows.cut(rest, item, item_st, buf);
                break;
            }
            rest = rows.left(rest, item, item_st, buf);
        }
    }

    pub fn render(self: CertificateCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const frame = self.box();
        frame.render(area, buf);
        const inner = frame.innerArea(area);
        if (inner.isEmpty()) return;
        buf.fill(inner, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const top = rows.rowRect(inner, 0);
        const btn = renewRect(inner);
        var rest = top;
        if (!btn.isEmpty()) {
            const btn_st = if (self.focused) self.selected_style.over(self.style) else self.accent_style.over(self.style);
            _ = rows.left(btn, renew_label, btn_st, buf);
            rest = rows.first(top, top.width - btn.width - 1);
        }
        const badge, const badge_st = switch (self.status) {
            .valid => .{ "✓ valid", self.success_style.over(self.style) },
            .expiring => .{ "! expiring", self.warning_style.over(self.style) },
            .expired => .{ "✗ expired", self.danger_style.over(self.style) },
            .revoked => .{ "✗ revoked", self.danger_style.over(self.style) },
        };
        rest = rows.left(rest, badge, badge_st, buf);
        if (self.days_left >= 0) {
            _ = rows.leftFmt(rest, " · {d}d left", .{self.days_left}, meta, buf);
        } else {
            _ = rows.leftFmt(rest, " · {d}d ago", .{@abs(self.days_left)}, meta, buf);
        }

        var line: usize = 1;
        if (line < inner.height and self.chain.len > 0) {
            drawJoined(rows.rowRect(inner, line), "chain", self.chain, " → ", meta, self.style, meta, buf);
            line += 1;
        }
        if (line < inner.height and self.sans.len > 0) {
            drawJoined(rows.rowRect(inner, line), "names", self.sans, ", ", meta, self.style, meta, buf);
            line += 1;
        }
        if (line < inner.height and self.protocol.len > 0) {
            const r = rows.column(rows.rowRect(inner, line), "cipher", 6, meta, buf);
            rows.cut(r, self.protocol, self.style, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "certificate chain, names and renewal" {
    var card: CertificateCard = .{
        .host = " kitchen.test ",
        .status = .expiring,
        .days_left = 9,
        .chain = &.{ "ISRG Root", "R11", "kitchen.test" },
        .sans = &.{ "kitchen.test", "*.kitchen.test" },
        .protocol = "TLS 1.3 · ECDSA P-256",
        .focused = true,
    };
    try expectRender(testing.allocator, 46, 6, card,
        \\╭ kitchen.test ──────────────────────────────╮
        \\│! expiring · 9d left               [r Renew]│
        \\│chain  ISRG Root → R11 → kitchen.test       │
        \\│names  kitchen.test, *.kitchen.test         │
        \\│cipher TLS 1.3 · ECDSA P-256                │
        \\╰────────────────────────────────────────────╯
    );
    try testing.expect(card.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expect(card.takeRenewed());
    try testing.expect(!card.takeRenewed());
    const area: Rect = .init(0, 0, 46, 6);
    try testing.expect(card.handleMouse(.{ .col = 40, .row = 1, .button = .left, .action = .press }, area));
    try testing.expect(card.takeRenewed());
    try expectRender(testing.allocator, 0, 0, card, "");
    try expectRender(testing.allocator, 1, 1, card, "╭");
}
