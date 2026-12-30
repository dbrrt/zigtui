//! `ArtifactPane`: a versioned viewer for code or text artifacts produced by
//! an agent, with syntax highlighting, `v1`/`v2` switching and Copy/Apply
//! actions.

const Block = @import("block.zig").Block;
const BorderSet = @import("block.zig").BorderSet;
const Viewport = @import("../viewport.zig").Viewport;
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const style_mod = @import("../style.zig");
const syntax = @import("../syntax.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Content = rich.Content;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const ArtifactVersion = struct {
    label: []const u8,
    summary: []const u8 = "",
    content: []const u8,
};

pub const ArtifactPane = struct {
    pub const Action = enum { copy, apply };

    title: []const u8 = "Artifact",
    /// Language name for `syntax.Language.named` (`"zig"`, `"json"`, `"sh"`).
    language: []const u8 = "",
    versions: []const ArtifactVersion = &.{},
    version: usize = 0,
    scroll: usize = 0,
    triggered: ?Action = null,
    show_line_numbers: bool = true,
    focused: bool = false,
    borders: BorderSet = .rounded,
    colors: syntax.Colors = .{},
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    gutter_style: Style = Style.default.withDim(),
    action_style: Style = Style.default.withFg(.cyan),
    border_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Returns the `copy` or `apply` action requested by the user, once.
    pub fn takeAction(self: *ArtifactPane) ?Action {
        defer self.triggered = null;
        return self.triggered;
    }

    fn activeIndex(self: *const ArtifactPane) usize {
        return @min(self.version, self.versions.len -| 1);
    }

    fn activeContent(self: *const ArtifactPane) []const u8 {
        if (self.versions.len == 0) return "";
        return self.versions[self.activeIndex()].content;
    }

    fn lineCount(source: []const u8) usize {
        const trimmed = std.mem.trimEnd(u8, source, "\r\n");
        if (trimmed.len == 0) return 1;
        return std.mem.count(u8, trimmed, "\n") + 1;
    }

    fn box(self: *const ArtifactPane) Block {
        return .{
            .borders = self.borders,
            .style = self.border_style.over(self.style),
            .title_style = self.title_style.over(self.style),
        };
    }

    fn bodyArea(inner: Rect) Rect {
        if (inner.height <= 1) return inner;
        return .init(inner.x, inner.y + 1, inner.width, inner.height - 1);
    }

    /// Left/Right (or `[`/`]`) switch versions, Up/Down/Page scroll, `c`
    /// copies, and `a` or Enter applies.
    pub fn handleKey(self: *ArtifactPane, key: Key, area: Rect) bool {
        if (!self.focused or self.versions.len == 0) return false;
        const idx = self.activeIndex();
        if (key.is(.left) or key.matches('[', .{})) {
            if (idx == 0) return false;
            self.version = idx - 1;
            self.scroll = 0;
            return true;
        }
        if (key.is(.right) or key.matches(']', .{})) {
            if (idx + 1 >= self.versions.len) return false;
            self.version = idx + 1;
            self.scroll = 0;
            return true;
        }
        if (key.matches('c', .{})) {
            self.triggered = .copy;
            return true;
        }
        if (key.matches('a', .{}) or key.is(.enter)) {
            self.triggered = .apply;
            return true;
        }
        const inner = self.box().innerArea(area);
        const body = bodyArea(inner);
        const move = Viewport.Move.fromKey(key) orelse return false;
        const v: Viewport = .{ .total = lineCount(self.activeContent()), .height = body.height, .offset = self.scroll };
        if (v.maxOffset() == 0) return false;
        self.scroll = v.scrolled(move);
        return true;
    }

    const HeaderZones = struct {
        versions_end: u16 = 0,
        copy_rect: Rect = .{},
        apply_rect: Rect = .{},
    };

    fn headerZones(self: *const ArtifactPane, toolbar: Rect) HeaderZones {
        if (toolbar.isEmpty()) return .{};
        var z: HeaderZones = .{};
        var right = toolbar.right();
        const apply_lbl = "[a Apply]";
        const copy_lbl = "[c Copy]";
        const aw = text.width(apply_lbl);
        if (aw + 2 <= toolbar.width) {
            right -= aw;
            z.apply_rect = .init(right, toolbar.y, aw, 1);
            right -= 1;
        }
        const cw = text.width(copy_lbl);
        if (toolbar.x + cw + 4 <= right) {
            right -= cw;
            z.copy_rect = .init(right, toolbar.y, cw, 1);
            right -= 1;
        }
        z.versions_end = right;
        _ = self;
        return z;
    }

    /// Clicking a version pill switches to it, clicking `[c Copy]` or
    /// `[a Apply]` triggers that action, and the wheel scrolls.
    pub fn handleMouse(self: *ArtifactPane, event: MouseEvent, area: Rect) bool {
        const inner = self.box().innerArea(area);
        if (!inner.contains(event.position()) or self.versions.len == 0) return false;
        const body = bodyArea(inner);
        const v: Viewport = .{ .total = lineCount(self.activeContent()), .height = body.height, .offset = self.scroll };
        if (event.scrolled(@min(self.scroll, v.maxOffset()), v.maxOffset())) |to| {
            self.scroll = to;
            return true;
        }
        if (!event.isLeft(.press) or inner.height <= 1) return false;
        const toolbar: Rect = .init(inner.x, inner.y, inner.width, 1);
        if (!toolbar.contains(event.position())) return false;

        const zones = self.headerZones(toolbar);
        if (zones.apply_rect.contains(event.position())) {
            self.triggered = .apply;
            return true;
        }
        if (zones.copy_rect.contains(event.position())) {
            self.triggered = .copy;
            return true;
        }

        var x = toolbar.x;
        for (self.versions, 0..) |ver, i| {
            const w = text.width(ver.label) +| 2;
            if (x +| w > zones.versions_end) break;
            const pill: Rect = .init(x, toolbar.y, w, 1);
            if (pill.contains(event.position())) {
                self.version = i;
                self.scroll = 0;
                return true;
            }
            x +|= w +| 1;
        }
        return false;
    }

    pub fn render(self: ArtifactPane, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        var head_buf: [96]u8 = undefined;
        var frame = self.box();
        if (self.title.len > 0 and self.language.len > 0) {
            frame.title = std.fmt.bufPrint(&head_buf, "{s} · {s}", .{ self.title, self.language }) catch self.title;
        } else if (self.title.len > 0) {
            frame.title = self.title;
        }
        frame.render(area, buf);

        const inner = frame.innerArea(area);
        if (inner.isEmpty()) return;
        buf.fill(inner, " ", self.style);

        if (inner.height > 1) {
            self.renderToolbar(.init(inner.x, inner.y, inner.width, 1), buf);
        }
        self.renderBody(bodyArea(inner), buf);
    }

    fn renderToolbar(self: *const ArtifactPane, toolbar: Rect, buf: *Buffer) void {
        const zones = self.headerZones(toolbar);
        const btn_st = if (self.focused) self.action_style.over(self.style).withBold() else self.meta_style.over(self.style);
        if (!zones.copy_rect.isEmpty()) {
            _ = buf.setString(zones.copy_rect.x, zones.copy_rect.y, "[c Copy]", zones.copy_rect.width, btn_st);
        }
        if (!zones.apply_rect.isEmpty()) {
            _ = buf.setString(zones.apply_rect.x, zones.apply_rect.y, "[a Apply]", zones.apply_rect.width, btn_st);
        }

        const active = self.activeIndex();
        var x = toolbar.x;
        for (self.versions, 0..) |ver, i| {
            var pill_buf: [32]u8 = undefined;
            const pill = std.fmt.bufPrint(&pill_buf, " {s} ", .{ver.label}) catch ver.label;
            const w = text.width(pill);
            if (x +| w > zones.versions_end) break;
            const st = if (i == active and self.focused)
                self.selected_style.over(self.style)
            else if (i == active)
                self.title_style.over(self.style)
            else
                self.meta_style.over(self.style);
            x = buf.setString(x, toolbar.y, pill, zones.versions_end - x, st);
            x = @min(x + 1, zones.versions_end);
        }

        if (self.versions.len > 0 and x + 2 < zones.versions_end) {
            const summary = self.versions[active].summary;
            if (summary.len > 0) {
                (Content{ .text = summary }).draw(.init(x, toolbar.y, zones.versions_end - x, 1), buf, self.meta_style.over(self.style), .left, "…");
            }
        }
    }

    fn renderBody(self: *const ArtifactPane, body: Rect, buf: *Buffer) void {
        if (body.isEmpty()) return;
        const source = self.activeContent();
        const total = lineCount(source);
        const v: Viewport = .{ .total = total, .height = body.height, .offset = self.scroll };
        const offset = @min(self.scroll, v.maxOffset());

        const lang = if (self.language.len > 0) syntax.Language.named(self.language) else null;
        var state: u32 = 0;
        var it = std.mem.splitScalar(u8, std.mem.trimEnd(u8, source, "\r\n"), '\n');
        var skipped: usize = 0;
        while (skipped < offset) : (skipped += 1) {
            const prev = it.next() orelse break;
            if (lang) |l| if (l.multiline) {
                var lex: syntax.Lexer = .{ .language = l, .line = prev, .state = &state };
                while (lex.next()) |_| {}
            };
        }

        var digits: u16 = 2;
        var n = total;
        while (n >= 100) : (n /= 10) digits +|= 1;
        const gutter_w: u16 = if (self.show_line_numbers and body.width > digits + 3) digits + 1 else 0;

        for (0..body.height) |k| {
            const raw = it.next() orelse break;
            const y = body.y + @as(u16, @intCast(k));
            if (gutter_w > 0) {
                var num_buf: [24]u8 = undefined;
                const num = std.fmt.bufPrint(&num_buf, "{d}", .{offset + k + 1}) catch "";
                const nw = @min(text.width(num), digits);
                _ = buf.setString(body.x + digits - nw, y, num, nw, self.gutter_style.over(self.style));
            }
            const code_rect: Rect = .init(body.x + gutter_w, y, body.width - gutter_w, 1);
            syntax.draw(buf, code_rect, std.mem.trimEnd(u8, raw, "\r"), &state, .{
                .language = lang,
                .colors = self.colors,
                .style = self.style,
            });
        }
    }
};

const testing = std.testing;

test "artifact pane switches versions and triggers copy/apply" {
    var pane: ArtifactPane = .{
        .focused = true,
        .title = "late_orders.zig",
        .language = "zig",
        .versions = &.{
            .{ .label = "v1", .summary = "first draft", .content = "const limit = 10;\n" },
            .{ .label = "v2", .summary = "configurable", .content = "pub var limit: usize = 25;\n" },
        },
    };
    const area: Rect = .init(0, 0, 48, 7);
    try testing.expect(pane.handleKey(.{ .code = .right }, area));
    try testing.expectEqual(1, pane.version);
    try testing.expect(pane.handleKey(.{ .code = .{ .char = 'c' } }, area));
    try testing.expectEqual(@as(?ArtifactPane.Action, .copy), pane.takeAction());
    try testing.expect(pane.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(?ArtifactPane.Action, .apply), pane.takeAction());
}

test "artifact pane renders safely at small sizes" {
    const pane: ArtifactPane = .{
        .focused = true,
        .language = "zig",
        .versions = &.{
            .{ .label = "v1", .summary = "draft", .content = "const x = 1;\nconst y = 2;" },
        },
    };
    for ([_]u16{ 0, 1, 3, 12, 48 }) |w| {
        for ([_]u16{ 0, 1, 2, 4, 7 }) |h| {
            var buf = try Buffer.init(testing.allocator, .init(0, 0, w, h));
            defer buf.deinit();
            pane.render(buf.area, &buf);
        }
    }
}
