//! `ToolCatalog`: list of registered agent tools with enable switches,
//! permission policy badges (`auto`, `ask`, `deny`), and parameter summaries.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const ToolPolicy = enum { auto, ask, deny };

pub const ToolCatalogAction = enum { toggle, cycle_policy };

pub const CatalogTool = struct {
    name: []const u8,
    params: []const u8 = "",
    policy: ToolPolicy = .ask,
    enabled: bool = true,
};

pub const ToolCatalog = struct {
    tools: []const CatalogTool = &.{},
    show_header: bool = true,
    show_params: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No tools registered",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    auto_success_style: Style = Style.default.withFg(.green),
    ask_warning_style: Style = Style.default.withFg(.yellow),
    deny_danger_style: Style = Style.default.withFg(.red).withBold(),
    enabled_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = struct { action: ToolCatalogAction, index: usize };

    /// Pending `toggle` or `cycle_policy` request, once.
    pub fn takeRequest(self: *ToolCatalog) ?Request {
        return rows.take(&self.request);
    }

    fn bodyArea(self: ToolCatalog, area: Rect) Rect {
        return rows.below(area, @intFromBool(self.show_header and area.height > 1));
    }

    /// Space/Enter toggles `enabled`; `p` cycles the tool's permission policy.
    pub fn handleKey(self: *ToolCatalog, key: Key, area: Rect) bool {
        if (!self.focused or self.tools.len == 0) return false;
        const cur = @min(self.selected, self.tools.len - 1);
        if (key.matches(' ', .{}) or key.is(.enter)) {
            self.request = .{ .action = .toggle, .index = cur };
            return true;
        }
        if (key.matches('p', .{})) {
            self.request = .{ .action = .cycle_policy, .index = cur };
            return true;
        }
        return rows.handleKey(self, key, self.tools.len, self.bodyArea(area).height);
    }

    pub fn handleMouse(self: *ToolCatalog, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, self.bodyArea(area), self.tools.len);
        if (hit == .row and event.clicks == 2) {
            self.request = .{ .action = .toggle, .index = hit.row };
        }
        return hit != .none;
    }

    pub fn render(self: ToolCatalog, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.show_header and area.height > 1) {
            var enabled_n: usize = 0;
            for (self.tools) |t| enabled_n += @intFromBool(t.enabled);
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 8, "{d}/{d} active", .{ enabled_n, self.tools.len }, meta, buf);
            rows.cut(hdr, "tools", self.header_style.over(self.style), buf);
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;
        if (self.tools.len == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        const name_w = @max(@as(u16, 8), rows.widest(self.tools, "name", @min(@as(u16, 18), body.width / 2)));
        var it = rows.visible(self, self.tools.len, body);
        while (it.next()) |row| {
            const tool = self.tools[row.index];
            const current = row.index == @min(self.selected, self.tools.len - 1);
            const base = rows.start(self, row.rect, current, buf);
            const row_meta = self.meta_style.over(base);

            const chk: []const u8 = if (tool.enabled) "[✓] " else "[ ] ";
            const chk_st = if (tool.enabled) self.enabled_accent_style.over(base) else row_meta;
            var rest = rows.left(row.rect, chk, chk_st, buf);

            const pol_tag: []const u8, const pol_st = switch (tool.policy) {
                .auto => .{ "[auto]", self.auto_success_style.over(base) },
                .ask => .{ "[ask]", self.ask_warning_style.over(base) },
                .deny => .{ "[deny]", self.deny_danger_style.over(base) },
            };
            rest = rows.right(rest, pol_tag, 8, pol_st, buf);

            const name_st = if (tool.enabled) base else row_meta;
            rest = rows.column(rest, tool.name, @min(name_w, rest.width), name_st, buf);
            if (self.show_params and tool.params.len > 0) {
                rows.cut(rest, tool.params, row_meta, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "tool catalog renders enable switches, params and policy tags" {
    var cat: ToolCatalog = .{
        .tools = &.{
            .{ .name = "menu_lookup", .params = "(dish: str)", .policy = .auto, .enabled = true },
            .{ .name = "fire_ticket", .params = "(table: u8)", .policy = .ask, .enabled = true },
            .{ .name = "void_order", .params = "(id: u64)", .policy = .deny, .enabled = false },
        },
    };
    try expectRender(
        testing.allocator,
        42,
        4,
        cat,
        \\tools                           2/3 active
        \\[✓] menu_lookup (dish: str)         [auto]
        \\[✓] fire_ticket (table: u8)          [ask]
        \\[ ] void_order  (id: u64)           [deny]
        ,
    );
    const area: Rect = .init(0, 0, 42, 4);
    try testing.expect(cat.handleKey(.{ .code = .{ .char = 'p' } }, area));
    const req = cat.takeRequest().?;
    try testing.expectEqual(ToolCatalogAction.cycle_policy, req.action);
    try expectRender(testing.allocator, 0, 0, cat, "");
    try expectRender(testing.allocator, 1, 1, ToolCatalog{}, "N");
}
