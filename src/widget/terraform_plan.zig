//! `TerraformPlan`: infrastructure change plan grouping resources into create,
//! update, replace, and destroy actions with summary counts.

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

pub const PlanAction = enum { create, update, replace, destroy };

pub const PlannedResource = struct {
    action: PlanAction = .update,
    resource_type: []const u8 = "",
    name: []const u8,
    detail: []const u8 = "",
};

pub const TerraformPlan = struct {
    resources: []const PlannedResource = &.{},
    show_summary: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No infrastructure changes",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    added_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    accent_style: Style = Style.default.withFg(.magenta).withBold(),
    removed_style: Style = Style.default.withFg(.red).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Resource index chosen with Enter or double-click, once.
    pub fn takePicked(self: *TerraformPlan) ?usize {
        return rows.take(&self.picked);
    }

    fn bodyArea(self: TerraformPlan, area: Rect) Rect {
        return rows.below(area, @intFromBool(self.show_summary and area.height > 1));
    }

    pub fn handleKey(self: *TerraformPlan, key: Key, area: Rect) bool {
        return rows.pickKey(self, key, "picked", self.resources.len, self.bodyArea(area).height);
    }

    pub fn handleMouse(self: *TerraformPlan, event: MouseEvent, area: Rect) bool {
        return rows.pickMouse(self, event, "picked", self.bodyArea(area), self.resources.len);
    }

    pub fn render(self: TerraformPlan, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.show_summary and area.height > 1) {
            var adds: usize = 0;
            var chgs: usize = 0;
            var reps: usize = 0;
            var dels: usize = 0;
            for (self.resources) |r| switch (r.action) {
                .create => adds += 1,
                .update => chgs += 1,
                .replace => reps += 1,
                .destroy => dels += 1,
            };
            var head = rows.rowRect(area, 0);
            head = rows.left(head, "Plan ", self.header_style.over(self.style), buf);
            head = rows.leftFmt(head, "+{d} add  ", .{adds}, self.added_style.over(self.style), buf);
            head = rows.leftFmt(head, "~{d} change  ", .{chgs}, self.warning_style.over(self.style), buf);
            head = rows.leftFmt(head, "±{d} replace  ", .{reps}, self.accent_style.over(self.style), buf);
            _ = rows.leftFmt(head, "-{d} destroy", .{dels}, self.removed_style.over(self.style), buf);
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;
        if (self.resources.len == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        var it = rows.visible(self, self.resources.len, body);
        while (it.next()) |row| {
            const res = self.resources[row.index];
            const current = row.index == @min(self.selected, self.resources.len - 1);
            const base = rows.start(self, row.rect, current, buf);
            const row_meta = self.meta_style.over(base);

            const tag, const tag_st = switch (res.action) {
                .create => .{ "+ create ", self.added_style.over(base) },
                .update => .{ "~ update ", self.warning_style.over(base) },
                .replace => .{ "± replace", self.accent_style.over(base) },
                .destroy => .{ "- destroy", self.removed_style.over(base) },
            };

            var rest = rows.column(row.rect, tag, 9, tag_st, buf);
            if (res.detail.len > 0) rest = rows.right(rest, res.detail, 10, row_meta, buf);
            if (res.resource_type.len > 0) {
                var full_buf: [128]u8 = undefined;
                const full = std.fmt.bufPrint(&full_buf, "{s}.{s}", .{ res.resource_type, res.name }) catch res.name;
                rows.cut(rest, full, base, buf);
            } else {
                rows.cut(rest, res.name, base, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "terraform plan summary header and resource actions" {
    var plan: TerraformPlan = .{
        .resources = &.{
            .{ .action = .create, .resource_type = "aws_db", .name = "orders", .detail = "pg 16" },
            .{ .action = .update, .resource_type = "k8s_deploy", .name = "menu", .detail = "2 → 4" },
            .{ .action = .destroy, .resource_type = "aws_sqs", .name = "legacy", .detail = "unused" },
        },
    };
    try expectRender(testing.allocator, 52, 4, plan,
        \\Plan +1 add  ~1 change  ±0 replace  -1 destroy
        \\+ create  aws_db.orders                        pg 16
        \\~ update  k8s_deploy.menu                      2 → 4
        \\- destroy aws_sqs.legacy                      unused
    );
    const area: Rect = .init(0, 0, 52, 4);
    try testing.expect(plan.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(usize, 0), plan.takePicked().?);
    try expectRender(testing.allocator, 0, 0, plan, "");
    try expectRender(testing.allocator, 1, 1, TerraformPlan{}, "N");
}
