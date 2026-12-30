//! `GuardrailBanner`: intercepts a prompt or tool call that tripped a safety
//! or secret-detection rule, offering Allow, Redact or Block.

const Block = @import("block.zig").Block;
const BorderSet = @import("block.zig").BorderSet;
const Level = @import("badge.zig").Level;
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Content = rich.Content;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const GuardrailAction = enum {
    allow,
    redact,
    block,

    pub fn label(self: GuardrailAction) []const u8 {
        return switch (self) {
            .allow => "y Allow",
            .redact => "r Redact",
            .block => "n Block",
        };
    }

    pub fn key(self: GuardrailAction) u21 {
        return switch (self) {
            .allow => 'y',
            .redact => 'r',
            .block => 'n',
        };
    }
};

const actions = [_]GuardrailAction{ .allow, .redact, .block };

pub const GuardrailBanner = struct {
    rule: []const u8 = "Secret detected",
    summary: []const u8 = "",
    /// Offending text span that triggered the policy.
    flagged: []const u8 = "",
    /// Safe replacement shown when `show_redacted` is true.
    redacted_preview: []const u8 = "",
    level: Level = .warning,
    selected: usize = 1,
    chosen: ?GuardrailAction = null,
    show_redacted: bool = true,
    focused: bool = true,
    borders: BorderSet = .rounded,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    flagged_style: Style = Style.default.withFg(.red),
    redacted_style: Style = Style.default.withFg(.green),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Returns the chosen `GuardrailAction`, once.
    pub fn takeAction(self: *GuardrailBanner) ?GuardrailAction {
        defer self.chosen = null;
        return self.chosen;
    }

    fn current(self: *const GuardrailBanner) usize {
        return @min(self.selected, actions.len - 1);
    }

    fn frameStyle(self: *const GuardrailBanner) Style {
        return Style.default.withFg(self.level.color()).over(self.style);
    }

    fn box(self: *const GuardrailBanner) Block {
        return .{
            .borders = self.borders,
            .style = self.frameStyle(),
        };
    }

    /// Left/Right/Tab move across actions; Enter or `y`/`r`/`n` confirms;
    /// Escape chooses `.block`.
    pub fn handleKey(self: *GuardrailBanner, key: Key) bool {
        if (!self.focused) return false;
        const cur = self.current();
        if (key.is(.left) or key.matches('h', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{}) or key.is(.tab)) {
            self.selected = (cur + 1) % actions.len;
            return true;
        }
        if (key.is(.enter) or key.matches(' ', .{})) {
            self.chosen = actions[cur];
            return true;
        }
        if (key.is(.escape)) {
            self.selected = 2;
            self.chosen = .block;
            return true;
        }
        for (actions, 0..) |act, i| {
            if (key.matches(act.key(), .{})) {
                self.selected = i;
                self.chosen = act;
                return true;
            }
        }
        return false;
    }

    fn buttonRect(inner: Rect, index: usize) Rect {
        var x = inner.x;
        for (actions, 0..) |act, i| {
            const w = @min(text.width(act.label()) +| 2, inner.right() -| x);
            const r: Rect = .init(x, inner.bottom() -| 1, w, @min(inner.height, 1));
            if (i == index) return r;
            x = @min(x +| w +| 2, inner.right());
        }
        return .{};
    }

    /// Clicking an action button triggers it.
    pub fn handleMouse(self: *GuardrailBanner, event: MouseEvent, area: Rect) bool {
        if (!event.isLeft(.press)) return false;
        const inner = self.box().innerArea(area);
        if (inner.isEmpty() or !inner.contains(event.position())) return false;
        for (0..actions.len) |i| {
            if (buttonRect(inner, i).contains(event.position())) {
                self.selected = i;
                self.chosen = actions[i];
                return true;
            }
        }
        return false;
    }

    pub fn render(self: GuardrailBanner, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        var frame = self.box();
        const border_st = self.frameStyle();
        frame.title_spans = &.{
            .{ .text = " ", .style = border_st },
            .{ .text = self.level.symbol(), .style = border_st },
            .{ .text = " ", .style = border_st },
            .{ .text = self.rule, .style = self.title_style.over(self.style) },
            .{ .text = " ", .style = border_st },
        };
        frame.render(area, buf);

        const inner = frame.innerArea(area);
        if (inner.isEmpty()) return;
        buf.fill(inner, " ", self.style);

        var y = inner.y;
        const bottom_for_body = if (inner.height > 1) inner.bottom() - 1 else inner.bottom();

        if (self.summary.len > 0 and y < bottom_for_body) {
            (Content{ .text = self.summary }).draw(.init(inner.x, y, inner.width, 1), buf, self.meta_style.over(self.style), .left, "…");
            y += 1;
        }
        if (self.flagged.len > 0 and y < bottom_for_body) {
            const x = buf.setString(inner.x, y, "- ", inner.width, self.flagged_style.over(self.style));
            if (x < inner.right()) {
                (Content{ .text = self.flagged }).draw(.init(x, y, inner.right() - x, 1), buf, self.flagged_style.over(self.style), .left, "…");
            }
            y += 1;
        }
        if (self.show_redacted and self.redacted_preview.len > 0 and y < bottom_for_body) {
            const x = buf.setString(inner.x, y, "+ ", inner.width, self.redacted_style.over(self.style));
            if (x < inner.right()) {
                (Content{ .text = self.redacted_preview }).draw(.init(x, y, inner.right() - x, 1), buf, self.redacted_style.over(self.style), .left, "…");
            }
        }

        // Action bar on the bottom inner row.
        const cur = self.current();
        for (actions, 0..) |act, i| {
            const r = buttonRect(inner, i);
            if (r.isEmpty()) continue;
            const is_sel = i == cur;
            const st = if (is_sel and self.focused)
                self.selected_style.over(self.style)
            else if (is_sel)
                self.title_style.over(self.style)
            else
                self.meta_style.over(self.style);
            var btn_buf: [32]u8 = undefined;
            const text_btn = std.fmt.bufPrint(&btn_buf, "[{s}]", .{act.label()}) catch act.label();
            _ = buf.setString(r.x, r.y, text_btn, r.width, st);
        }
    }
};

const testing = std.testing;

test "guardrail banner picks action via shortcut, Enter and mouse" {
    var banner: GuardrailBanner = .{
        .rule = "API key in prompt",
        .summary = "Outbound message contains a bearer secret.",
        .flagged = "Authorization: Bearer sk-live-9841a",
        .redacted_preview = "Authorization: Bearer [REDACTED]",
    };
    const area: Rect = .init(0, 0, 46, 7);
    try testing.expect(banner.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?GuardrailAction, .redact), banner.takeAction());
    try testing.expectEqual(@as(?GuardrailAction, null), banner.takeAction());

    try testing.expect(banner.handleKey(.{ .code = .{ .char = 'n' } }));
    try testing.expectEqual(@as(?GuardrailAction, .block), banner.takeAction());

    const inner = banner.box().innerArea(area);
    const allow_btn = GuardrailBanner.buttonRect(inner, 0);
    try testing.expect(banner.handleMouse(.{ .col = allow_btn.x, .row = allow_btn.y, .button = .left, .action = .press }, area));
    try testing.expectEqual(@as(?GuardrailAction, .allow), banner.takeAction());
}

test "guardrail banner renders safely at small sizes" {
    const banner: GuardrailBanner = .{
        .summary = "Secret detected",
        .flagged = "KEY=secret",
        .redacted_preview = "KEY=[REDACTED]",
    };
    for ([_]u16{ 0, 1, 3, 12, 46 }) |w| {
        for ([_]u16{ 0, 1, 2, 4, 7 }) |h| {
            var buf = try Buffer.init(testing.allocator, .init(0, 0, w, h));
            defer buf.deinit();
            banner.render(buf.area, &buf);
        }
    }
}
