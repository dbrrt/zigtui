//! `CherryPickQueue`: ordered commits queued to cherry-pick with conflict
//! indicators and continue, skip, or abort requests.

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

pub const CherryState = enum { applied, conflict, current, queued };

pub const CherryAction = enum { inspect, continue_pick, skip, abort };

pub const CherryCommit = struct {
    hash: []const u8,
    subject: []const u8,
    state: CherryState = .queued,
    conflicts: u16 = 0,
};

pub const CherryPickQueue = struct {
    commits: []const CherryCommit = &.{},
    show_header: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No cherry-pick in progress",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    applied_success_style: Style = Style.default.withFg(.green),
    conflict_danger_style: Style = Style.default.withFg(.red).withBold(),
    current_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = struct { action: CherryAction, index: usize };

    /// Pending cherry-pick action, once.
    pub fn takeRequest(self: *CherryPickQueue) ?Request {
        return rows.take(&self.request);
    }

    fn bodyArea(self: CherryPickQueue, area: Rect) Rect {
        return rows.below(area, @intFromBool(self.show_header and area.height > 1));
    }

    /// `c` continues, `s` skips, `a` aborts, and Enter inspects a commit.
    pub fn handleKey(self: *CherryPickQueue, key: Key, area: Rect) bool {
        if (!self.focused or self.commits.len == 0) return false;
        const cur = @min(self.selected, self.commits.len - 1);
        const act: ?CherryAction = if (key.matches('c', .{}))
            .continue_pick
        else if (key.matches('s', .{}))
            .skip
        else if (key.matches('a', .{}))
            .abort
        else if (key.is(.enter))
            .inspect
        else
            null;
        if (act) |a| {
            self.request = .{ .action = a, .index = cur };
            return true;
        }
        return rows.handleKey(self, key, self.commits.len, self.bodyArea(area).height);
    }

    pub fn handleMouse(self: *CherryPickQueue, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, self.bodyArea(area), self.commits.len);
        if (hit == .row and event.clicks == 2) {
            self.request = .{ .action = .inspect, .index = hit.row };
        }
        return hit != .none;
    }

    pub fn render(self: CherryPickQueue, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.show_header and area.height > 1) {
            var applied: usize = 0;
            var conflicted: usize = 0;
            for (self.commits) |c| switch (c.state) {
                .applied => applied += 1,
                .conflict => conflicted += 1,
                else => {},
            };
            var hdr = rows.rowRect(area, 0);
            if (conflicted > 0) {
                hdr = rows.rightFmt(hdr, 10, "!{d} conflict", .{conflicted}, self.conflict_danger_style.over(self.style), buf);
            } else {
                hdr = rows.rightFmt(hdr, 10, "{d}/{d} applied", .{ applied, self.commits.len }, meta, buf);
            }
            rows.cut(hdr, "cherry-pick", self.header_style.over(self.style), buf);
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;
        if (self.commits.len == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        var it = rows.visible(self, self.commits.len, body);
        while (it.next()) |row| {
            const item = self.commits[row.index];
            const current = row.index == @min(self.selected, self.commits.len - 1);
            const base = rows.start(self, row.rect, current, buf);
            const row_meta = self.meta_style.over(base);

            const badge, const st = switch (item.state) {
                .applied => .{ "✓ done", self.applied_success_style.over(base) },
                .conflict => .{ "✗ conf", self.conflict_danger_style.over(base) },
                .current => .{ "▸ pick", self.current_accent_style.over(base) },
                .queued => .{ "· wait", row_meta },
            };

            var rest = rows.column(row.rect, badge, 6, st, buf);
            rest = rows.column(rest, item.hash, 7, row_meta, buf);
            if (item.conflicts > 0) {
                rest = rows.rightFmt(rest, 8, "!{d} files", .{item.conflicts}, self.conflict_danger_style.over(base), buf);
            }
            rows.cut(rest, item.subject, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "cherry pick queue shows applied, conflict and queued commits" {
    var q: CherryPickQueue = .{
        .commits = &.{
            .{ .hash = "7f3a91c", .subject = "fix tax rounding", .state = .applied },
            .{ .hash = "2b8d40e", .subject = "backport menu sync", .state = .conflict, .conflicts = 2 },
            .{ .hash = "9c1e55a", .subject = "bump receipt schema", .state = .queued },
        },
    };
    try expectRender(
        testing.allocator,
        48,
        4,
        q,
        \\cherry-pick                          !1 conflict
        \\✓ done 7f3a91c fix tax rounding
        \\✗ conf 2b8d40e backport menu sync       !2 files
        \\· wait 9c1e55a bump receipt schema
        ,
    );
    const area: Rect = .init(0, 0, 48, 4);
    try testing.expect(q.handleKey(.{ .code = .{ .char = 'c' } }, area));
    const req = q.takeRequest().?;
    try testing.expectEqual(CherryAction.continue_pick, req.action);
    try expectRender(testing.allocator, 0, 0, q, "");
    try expectRender(testing.allocator, 1, 1, CherryPickQueue{}, "N");
}
