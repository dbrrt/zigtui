//! `ModelSelector`: pick a language model with its provider, context size,
//! capabilities and cost tier in view.

const Block = @import("block.zig").Block;
const BorderSet = @import("block.zig").BorderSet;
const Viewport = @import("../viewport.zig").Viewport;
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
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

pub const ModelOption = struct {
    name: []const u8,
    provider: []const u8 = "",
    context_tokens: u64 = 0,
    thinking: bool = false,
    tools: bool = false,
    vision: bool = false,
    /// Short cost label such as `"$"` or `"$$$"`.
    cost: []const u8 = "",
};

pub const ModelSelector = struct {
    title: []const u8 = "Model",
    models: []const ModelOption = &.{},
    /// Model currently in use (`●`).
    current: usize = 0,
    /// Highlighted row.
    selected: usize = 0,
    offset: usize = 0,
    chosen: ?usize = null,
    focused: bool = false,
    borders: BorderSet = .rounded,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    badge_style: Style = Style.default.withFg(.cyan),
    border_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Returns the newly chosen model index, once.
    pub fn takeChosen(self: *ModelSelector) ?usize {
        defer self.chosen = null;
        return self.chosen;
    }

    fn box(self: *const ModelSelector) Block {
        return .{
            .title = self.title,
            .borders = self.borders,
            .style = self.border_style.over(self.style),
            .title_style = self.title_style.over(self.style),
        };
    }

    fn selIndex(self: *const ModelSelector) usize {
        return @min(self.selected, self.models.len -| 1);
    }

    fn view(self: *const ModelSelector, height: u16) Viewport {
        return .{ .total = self.models.len, .height = height, .offset = @min(self.offset, self.models.len -| height) };
    }

    /// Arrow/page keys move the cursor; Enter and Space activate the model.
    pub fn handleKey(self: *ModelSelector, key: Key, area: Rect) bool {
        if (!self.focused or self.models.len == 0) return false;
        if (key.is(.enter) or key.matches(' ', .{})) {
            const idx = self.selIndex();
            self.current = idx;
            self.chosen = idx;
            return true;
        }
        const inner = self.box().innerArea(area);
        const move = Viewport.Move.fromKey(key) orelse return false;
        const v = self.view(inner.height);
        self.selected = v.moved(self.selIndex(), move);
        self.offset = v.reveal(self.selected);
        return true;
    }

    /// A left press chooses a model; the wheel scrolls.
    pub fn handleMouse(self: *ModelSelector, event: MouseEvent, area: Rect) bool {
        const inner = self.box().innerArea(area);
        if (!inner.contains(event.position()) or self.models.len == 0) return false;
        const v = self.view(inner.height);
        if (event.scrolled(v.offset, v.maxOffset())) |to| {
            self.offset = to;
            return true;
        }
        if (!event.isLeft(.press)) return false;
        const row = v.rowAt(inner, event.position()) orelse return false;
        self.selected = row;
        self.current = row;
        self.chosen = row;
        return true;
    }

    pub fn render(self: ModelSelector, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const frame = self.box();
        frame.render(area, buf);
        const inner = frame.innerArea(area);
        if (inner.isEmpty()) return;
        buf.fill(inner, " ", self.style);
        if (self.models.len == 0) return;

        const sel = self.selIndex();
        const cur = @min(self.current, self.models.len - 1);
        const v = self.view(inner.height);
        const offset = v.offset;

        for (0..inner.height) |k| {
            const idx = offset + k;
            if (idx >= self.models.len) break;
            const row: Rect = .init(inner.x, inner.y + @as(u16, @intCast(k)), inner.width, 1);
            self.renderModel(self.models[idx], idx == cur, idx == sel, row, buf);
        }
    }

    fn renderModel(self: *const ModelSelector, m: ModelOption, is_current: bool, is_selected: bool, row: Rect, buf: *Buffer) void {
        const base = if (is_selected and self.focused) self.selected_style.over(self.style) else self.style;
        buf.fill(row, " ", base);

        const mark = if (is_current) "● " else "○ ";
        var x = buf.setString(row.x, row.y, mark, row.width, if (is_current) self.badge_style.over(base) else self.meta_style.over(base));

        var right = row.right();
        const min_left = x +| @min(text.width(m.name), 5);

        if (m.cost.len > 0) {
            const cw = text.width(m.cost);
            if (cw > 0 and min_left +| cw +| 1 <= right) {
                right -= cw;
                _ = buf.setString(right, row.y, m.cost, cw, self.meta_style.over(base));
                right -= 1;
            }
        }

        var caps_buf: [24]u8 = undefined;
        var caps_len: usize = 0;
        for ([_]struct { on: bool, ch: u8 }{
            .{ .on = m.thinking, .ch = 'T' },
            .{ .on = m.tools, .ch = 'F' },
            .{ .on = m.vision, .ch = 'V' },
        }) |cap| {
            if (!cap.on) continue;
            if (caps_len == 0) {
                caps_buf[0] = '[';
                caps_len = 1;
            }
            caps_buf[caps_len] = cap.ch;
            caps_len += 1;
        }
        if (caps_len > 0) {
            caps_buf[caps_len] = ']';
            caps_len += 1;
            const caps = caps_buf[0..caps_len];
            const cw = text.width(caps);
            if (min_left +| cw +| 1 <= right) {
                right -= cw;
                _ = buf.setString(right, row.y, caps, cw, self.badge_style.over(base));
                right -= 1;
            }
        }

        if (m.context_tokens > 0) {
            var ctx_buf: [32]u8 = undefined;
            const ctx = format.compact(@floatFromInt(m.context_tokens), &ctx_buf);
            const cw = text.width(ctx);
            if (cw > 0 and min_left +| cw +| 1 <= right) {
                right -= cw;
                _ = buf.setString(right, row.y, ctx, cw, self.meta_style.over(base));
                right -= 1;
            }
        }

        if (right > x) {
            (Content{ .text = m.name }).draw(.init(x, row.y, right - x, 1), buf, self.title_style.over(base), .left, "…");
            x = @min(x +| text.width(m.name) +| 1, right);
        }
        if (m.provider.len > 0 and right - x >= @min(text.width(m.provider), 3)) {
            (Content{ .text = m.provider }).draw(.init(x, row.y, right - x, 1), buf, self.meta_style.over(base), .left, "…");
        }
    }
};

const testing = std.testing;

test "model selector switches current model" {
    var selector: ModelSelector = .{
        .models = &.{
            .{ .name = "frontier-4", .provider = "acme", .context_tokens = 200_000, .thinking = true, .tools = true, .vision = true, .cost = "$$$" },
            .{ .name = "fast-mini", .provider = "acme", .context_tokens = 128_000, .tools = true, .cost = "$" },
        },
        .focused = true,
    };
    const area: Rect = .init(0, 0, 42, 4);
    try testing.expect(selector.handleKey(.{ .code = .down }, area));
    try testing.expect(selector.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(1, selector.current);
    try testing.expectEqual(1, selector.takeChosen());
}

test "every size" {
    const selector: ModelSelector = .{
        .models = &.{
            .{ .name = "large", .provider = "lab", .context_tokens = 200_000, .thinking = true },
            .{ .name = "small", .cost = "$" },
        },
        .focused = true,
    };
    for (0..18) |w| for (0..6) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        selector.render(buf.area, &buf);
    };
}
