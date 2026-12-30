//! `CodeOwnersView`: path ownership rule table showing matched owner teams,
//! changed-file counts, and required approval progress.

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

pub const OwnerRule = struct {
    pattern: []const u8,
    owners: []const u8,
    approvals: u16 = 0,
    required: u16 = 1,
    files_matched: u16 = 0,
};

pub const CodeOwnersView = struct {
    rules: []const OwnerRule = &.{},
    show_header: bool = true,
    show_files: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No CODEOWNERS rules",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    owner_accent_style: Style = Style.default.withFg(.cyan),
    satisfied_success_style: Style = Style.default.withFg(.green).withBold(),
    pending_warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Rule index selected with Enter or double-click, once.
    pub fn takePicked(self: *CodeOwnersView) ?usize {
        return rows.take(&self.picked);
    }

    fn bodyArea(self: CodeOwnersView, area: Rect) Rect {
        return rows.below(area, @intFromBool(self.show_header and area.height > 1));
    }

    pub fn handleKey(self: *CodeOwnersView, key: Key, area: Rect) bool {
        return rows.pickKey(self, key, "picked", self.rules.len, self.bodyArea(area).height);
    }

    pub fn handleMouse(self: *CodeOwnersView, event: MouseEvent, area: Rect) bool {
        return rows.pickMouse(self, event, "picked", self.bodyArea(area), self.rules.len);
    }

    pub fn render(self: CodeOwnersView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.show_header and area.height > 1) {
            var met: usize = 0;
            for (self.rules) |r| met += @intFromBool(r.approvals >= r.required);
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 8, "{d}/{d} approved", .{ met, self.rules.len }, meta, buf);
            rows.cut(hdr, "codeowners", self.header_style.over(self.style), buf);
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;
        if (self.rules.len == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        const pat_w = @max(@as(u16, 8), rows.widest(self.rules, "pattern", @min(@as(u16, 18), body.width / 2)));
        var it = rows.visible(self, self.rules.len, body);
        while (it.next()) |row| {
            const rule = self.rules[row.index];
            const current = row.index == @min(self.selected, self.rules.len - 1);
            const base = rows.start(self, row.rect, current, buf);
            const row_meta = self.meta_style.over(base);

            const ok = rule.approvals >= rule.required;
            const glyph: []const u8 = if (ok) "✓ " else "○ ";
            const appr_st = if (ok) self.satisfied_success_style.over(base) else self.pending_warning_style.over(base);

            var rest = rows.left(row.rect, glyph, appr_st, buf);
            rest = rows.column(rest, rule.pattern, @min(pat_w, rest.width), base, buf);
            rest = rows.rightFmt(rest, 6, "{d}/{d}", .{ @min(rule.approvals, 999), @min(rule.required, 999) }, appr_st, buf);
            if (self.show_files and rule.files_matched > 0) {
                rest = rows.rightFmt(rest, 8, "{d}f", .{@min(rule.files_matched, 9999)}, row_meta, buf);
            }
            rows.cut(rest, rule.owners, self.owner_accent_style.over(base), buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "code owners view renders patterns, owner handles and approval counts" {
    var co: CodeOwnersView = .{
        .rules = &.{
            .{ .pattern = "src/oven/*", .owners = "@kitchen/heat", .approvals = 2, .required = 2, .files_matched = 3 },
            .{ .pattern = "billing/*", .owners = "@pos/ledger", .approvals = 0, .required = 1, .files_matched = 1 },
        },
    };
    try expectRender(
        testing.allocator,
        42,
        3,
        co,
        \\codeowners                    1/2 approved
        \\✓ src/oven/* @kitchen/heat          3f 2/2
        \\○ billing/*  @pos/ledger            1f 0/1
        ,
    );
    const area: Rect = .init(0, 0, 42, 3);
    try testing.expect(co.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(usize, 0), co.takePicked().?);
    try expectRender(testing.allocator, 0, 0, co, "");
    try expectRender(testing.allocator, 1, 1, CodeOwnersView{}, "N");
}
