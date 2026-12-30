//! `PromptTemplateEditor`: inspect a prompt template with `{{variable}}`
//! placeholders highlighted and bound or missing values listed underneath.

const Block = @import("block.zig").Block;
const BorderSet = @import("block.zig").BorderSet;
const Viewport = @import("../viewport.zig").Viewport;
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

pub const TemplateVar = struct {
    name: []const u8,
    value: []const u8 = "",
    required: bool = true,
};

pub const PromptTemplateEditor = struct {
    title: []const u8 = "Prompt template",
    template: []const u8 = "",
    vars: []const TemplateVar = &.{},
    selected: usize = 0,
    var_offset: usize = 0,
    /// First visible line of `template`.
    scroll: usize = 0,
    show_vars: bool = true,
    focused: bool = false,
    borders: BorderSet = .rounded,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    slot_style: Style = Style.default.withFg(.cyan).withBold(),
    missing_style: Style = Style.default.withFg(.yellow).withUnderline(),
    meta_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Number of required variables whose `value` is empty.
    pub fn missingCount(self: PromptTemplateEditor) usize {
        var n: usize = 0;
        for (self.vars) |v| if (v.required and v.value.len == 0) {
            n += 1;
        };
        return n;
    }

    fn lookupVar(self: *const PromptTemplateEditor, name: []const u8) ?TemplateVar {
        for (self.vars) |v| if (std.mem.eql(u8, v.name, name)) return v;
        return null;
    }

    fn currentVar(self: *const PromptTemplateEditor) usize {
        return @min(self.selected, self.vars.len -| 1);
    }

    fn lineCount(source: []const u8) usize {
        const trimmed = std.mem.trimEnd(u8, source, "\r\n");
        if (trimmed.len == 0) return 1;
        return std.mem.count(u8, trimmed, "\n") + 1;
    }

    fn box(self: *const PromptTemplateEditor) Block {
        return .{
            .borders = self.borders,
            .style = self.border_style.over(self.style),
            .title_style = self.title_style.over(self.style),
        };
    }

    const Layout = struct {
        template_area: Rect,
        divider_y: ?u16,
        vars_area: Rect,
    };

    fn splitAreas(self: *const PromptTemplateEditor, inner: Rect) Layout {
        if (!self.show_vars or self.vars.len == 0 or inner.height < 3) {
            return .{ .template_area = inner, .divider_y = null, .vars_area = .{} };
        }
        const max_vars = inner.height / 2;
        const var_rows: u16 = @intCast(@max(@min(self.vars.len, max_vars), 1));
        const tmpl_rows = inner.height -| (var_rows + 1);
        return .{
            .template_area = .init(inner.x, inner.y, inner.width, tmpl_rows),
            .divider_y = inner.y + tmpl_rows,
            .vars_area = .init(inner.x, inner.y + tmpl_rows + 1, inner.width, var_rows),
        };
    }

    /// Up/Down move through `vars` (or scroll the template when `vars` is
    /// hidden/empty); PageUp/PageDown scroll the template.
    pub fn handleKey(self: *PromptTemplateEditor, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        const inner = self.box().innerArea(area);
        const parts = self.splitAreas(inner);

        if (parts.vars_area.height > 0 and self.vars.len > 0 and (key.is(.up) or key.is(.down) or key.matches('k', .{}) or key.matches('j', .{}))) {
            const v: Viewport = .{ .total = self.vars.len, .height = parts.vars_area.height, .offset = @min(self.var_offset, self.vars.len -| parts.vars_area.height) };
            const cur = self.currentVar();
            self.selected = if (key.is(.up) or key.matches('k', .{})) cur -| 1 else @min(cur + 1, self.vars.len - 1);
            self.var_offset = v.reveal(self.selected);
            return true;
        }

        const move = Viewport.Move.fromKey(key) orelse return false;
        const tv: Viewport = .{ .total = lineCount(self.template), .height = parts.template_area.height, .offset = self.scroll };
        if (tv.maxOffset() == 0) return false;
        self.scroll = tv.scrolled(move);
        return true;
    }

    /// Clicking a variable selects it; the wheel scrolls whichever pane the
    /// pointer is over.
    pub fn handleMouse(self: *PromptTemplateEditor, event: MouseEvent, area: Rect) bool {
        const inner = self.box().innerArea(area);
        if (!inner.contains(event.position())) return false;
        const parts = self.splitAreas(inner);

        if (parts.vars_area.contains(event.position()) and self.vars.len > 0) {
            const v: Viewport = .{ .total = self.vars.len, .height = parts.vars_area.height, .offset = @min(self.var_offset, self.vars.len -| parts.vars_area.height) };
            if (event.scrolled(v.offset, v.maxOffset())) |to| {
                self.var_offset = to;
                return true;
            }
            if (!event.isLeft(.press)) return false;
            self.selected = v.rowAt(parts.vars_area, event.position()) orelse return false;
            return true;
        }

        if (parts.template_area.contains(event.position())) {
            const tv: Viewport = .{ .total = lineCount(self.template), .height = parts.template_area.height, .offset = self.scroll };
            if (event.scrolled(@min(self.scroll, tv.maxOffset()), tv.maxOffset())) |to| {
                self.scroll = to;
                return true;
            }
        }
        return false;
    }

    pub fn render(self: PromptTemplateEditor, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        var head_buf: [96]u8 = undefined;
        var frame = self.box();
        const missing = self.missingCount();
        if (missing > 0 and self.title.len > 0) {
            frame.title = std.fmt.bufPrint(&head_buf, "{s} ({d} unset)", .{ self.title, missing }) catch self.title;
        } else if (self.title.len > 0) {
            frame.title = self.title;
        }
        frame.render(area, buf);

        const inner = frame.innerArea(area);
        if (inner.isEmpty()) return;
        buf.fill(inner, " ", self.style);
        const parts = self.splitAreas(inner);

        self.renderTemplate(parts.template_area, buf);
        if (parts.divider_y) |dy| {
            var x = inner.x;
            while (x < inner.right()) : (x += 1) {
                _ = buf.setString(x, dy, "─", 1, self.border_style.over(self.style));
            }
        }
        if (!parts.vars_area.isEmpty()) {
            self.renderVars(parts.vars_area, buf);
        }
    }

    fn renderTemplate(self: *const PromptTemplateEditor, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const total = lineCount(self.template);
        const tv: Viewport = .{ .total = total, .height = area.height, .offset = self.scroll };
        const offset = @min(self.scroll, tv.maxOffset());

        var it = std.mem.splitScalar(u8, std.mem.trimEnd(u8, self.template, "\r\n"), '\n');
        for (0..offset) |_| _ = it.next();

        const selected_name = if (self.vars.len > 0) self.vars[self.currentVar()].name else "";
        for (0..area.height) |k| {
            const raw = it.next() orelse break;
            const line = std.mem.trimEnd(u8, raw, "\r");
            const row: Rect = .init(area.x, area.y + @as(u16, @intCast(k)), area.width, 1);
            self.renderTemplateLine(line, selected_name, row, buf);
        }
    }

    fn renderTemplateLine(self: *const PromptTemplateEditor, line: []const u8, selected_name: []const u8, row: Rect, buf: *Buffer) void {
        var x = row.x;
        var pos: usize = 0;
        while (pos < line.len and x < row.right()) {
            const open = std.mem.indexOfPos(u8, line, pos, "{{") orelse {
                _ = buf.setString(x, row.y, line[pos..], row.right() - x, self.style);
                break;
            };
            if (open > pos) {
                x = buf.setString(x, row.y, line[pos..open], row.right() - x, self.style);
                if (x >= row.right()) break;
            }
            if (std.mem.indexOfPos(u8, line, open + 2, "}}")) |close| {
                const var_name = std.mem.trim(u8, line[open + 2 .. close], " \t");
                const token = line[open .. close + 2];
                const info = self.lookupVar(var_name);
                const is_missing = if (info) |v| v.required and v.value.len == 0 else true;
                const is_focused_var = self.focused and selected_name.len > 0 and std.mem.eql(u8, var_name, selected_name);
                const st = if (is_focused_var)
                    self.selected_style.over(self.style)
                else if (is_missing)
                    self.missing_style.over(self.style)
                else
                    self.slot_style.over(self.style);
                x = buf.setString(x, row.y, token, row.right() - x, st);
                pos = close + 2;
            } else {
                _ = buf.setString(x, row.y, line[open..], row.right() - x, self.style);
                break;
            }
        }
    }

    fn renderVars(self: *const PromptTemplateEditor, area: Rect, buf: *Buffer) void {
        const cur = self.currentVar();
        const v: Viewport = .{ .total = self.vars.len, .height = area.height, .offset = @min(self.var_offset, self.vars.len -| area.height) };
        const offset = v.offset;

        for (0..area.height) |k| {
            const idx = offset + k;
            if (idx >= self.vars.len) break;
            const item = self.vars[idx];
            const row: Rect = .init(area.x, area.y + @as(u16, @intCast(k)), area.width, 1);
            const is_sel = idx == cur and self.focused;
            const base = if (is_sel) self.selected_style.over(self.style) else self.style;
            buf.fill(row, " ", base);

            const unset = item.value.len == 0;
            var tag_buf: [64]u8 = undefined;
            const tag = std.fmt.bufPrint(&tag_buf, "{{{{{s}}}}}", .{item.name}) catch item.name;
            const tag_st = if (unset and item.required) self.missing_style.over(base) else self.slot_style.over(base);
            var x = buf.setString(row.x, row.y, tag, row.width, tag_st);
            x = buf.setString(x, row.y, " = ", row.right() - x, self.meta_style.over(base));
            if (x < row.right()) {
                const val = if (!unset) item.value else if (item.required) "(missing)" else "(optional)";
                const val_st = if (unset) self.meta_style.over(base) else base;
                (Content{ .text = val }).draw(.init(x, row.y, row.right() - x, 1), buf, val_st, .left, "…");
            }
        }
    }
};

const testing = std.testing;

test "prompt template editor counts missing vars and navigates bindings" {
    var editor: PromptTemplateEditor = .{
        .focused = true,
        .template = "Review {{file}} for {{focus}} bugs in {{tone}} tone.",
        .vars = &.{
            .{ .name = "file", .value = "src/orders.zig" },
            .{ .name = "focus", .value = "concurrency" },
            .{ .name = "tone", .value = "" },
        },
    };
    try testing.expectEqual(1, editor.missingCount());
    const area: Rect = .init(0, 0, 46, 8);
    try testing.expect(editor.handleKey(.{ .code = .down }, area));
    try testing.expectEqual(1, editor.selected);
}

test "prompt template editor renders safely at small sizes" {
    const editor: PromptTemplateEditor = .{
        .focused = true,
        .template = "Review {{file}}\nLine two {{tone}}",
        .vars = &.{
            .{ .name = "file", .value = "src/orders.zig" },
            .{ .name = "tone", .value = "" },
        },
    };
    for ([_]u16{ 0, 1, 3, 12, 46 }) |w| {
        for ([_]u16{ 0, 1, 2, 4, 8 }) |h| {
            var buf = try Buffer.init(testing.allocator, .init(0, 0, w, h));
            defer buf.deinit();
            editor.render(buf.area, &buf);
        }
    }
}
