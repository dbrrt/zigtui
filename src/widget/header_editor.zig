//! `HeaderEditor`: names and values to send, such as HTTP headers or form
//! fields, each of which can be left out for a while.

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

pub const HeaderEntry = struct {
    name: []const u8,
    value: []const u8 = "",
    enabled: bool = true,
    /// The value is drawn as dots until it is revealed.
    secret: bool = false,
};

pub const HeaderEditor = struct {
    /// The application changes the names and values. Space changes `enabled`.
    entries: []HeaderEntry = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    /// Shows the secret under the cursor.
    revealed: bool = false,
    focused: bool = true,
    style: Style = .{},
    name_style: Style = Style.default.withFg(.cyan),
    on_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { edit: usize, add, remove: usize };

    pub fn takeRequest(self: *HeaderEditor) ?Request {
        return rows.take(&self.request);
    }

    fn total(self: HeaderEditor) usize {
        return self.entries.len + 1;
    }

    fn isRepeated(self: HeaderEditor, i: usize) bool {
        for (self.entries[0..i]) |entry| {
            if (entry.enabled and std.ascii.eqlIgnoreCase(entry.name, self.entries[i].name)) return self.entries[i].enabled;
        }
        return false;
    }

    /// Enter edits an entry or adds one in the last row, Space turns it on or
    /// off, `x` removes it, and `v` reveals a secret.
    pub fn handleKey(self: *HeaderEditor, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        const at = @min(self.selected, self.entries.len);
        const entry = at < self.entries.len;
        if (key.is(.enter)) {
            self.request = if (entry) .{ .edit = at } else .add;
        } else if (entry and key.matches(' ', .{})) {
            self.entries[at].enabled = !self.entries[at].enabled;
        } else if (entry and key.matches('x', .{})) {
            self.request = .{ .remove = at };
        } else if (entry and self.entries[at].secret and key.matches('v', .{})) {
            self.revealed = !self.revealed;
        } else {
            if (!rows.handleKey(self, key, self.total(), area.height)) return false;
            self.revealed = false;
        }
        return true;
    }

    /// A click selects, one on the box turns an entry on or off, a double
    /// click edits, and the wheel scrolls.
    pub fn handleMouse(self: *HeaderEditor, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.total());
        if (hit == .row) {
            self.revealed = false;
            if (hit.row == self.entries.len) {
                self.request = .add;
            } else if (event.position().x == area.x) {
                self.entries[hit.row].enabled = !self.entries[hit.row].enabled;
            } else if (event.clicks == 2) self.request = .{ .edit = hit.row };
        }
        return hit != .none;
    }

    pub fn render(self: HeaderEditor, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const names = rows.widest(self.entries, "name", area.width / 3);
        const at = @min(self.selected, self.entries.len);
        var it = rows.visible(self, self.total(), area);
        while (it.next()) |row| {
            const base = rows.start(self, row.rect, row.index == at, buf);
            const meta = self.meta_style.over(base);
            if (row.index == self.entries.len) {
                rows.cut(row.rect, "+ add", meta, buf);
                continue;
            }
            const entry = self.entries[row.index];
            var rest = rows.left(row.rect, if (entry.enabled) "■ " else "□ ", if (entry.enabled) self.on_style.over(base) else meta, buf);
            rest = rows.column(rest, entry.name, names, if (entry.enabled) self.name_style.over(base) else meta, buf);
            if (self.isRepeated(row.index)) rest = rows.right(rest, "! repeated", 8, self.warning_style.over(base), buf);
            const shown = !entry.secret or (self.revealed and self.focused and row.index == at);
            // Dots do not tell how long the secret is.
            rows.cut(rest, if (shown) entry.value else "••••••••", if (entry.enabled) base else meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "secrets, repeated names and turning off" {
    var entries = [_]HeaderEntry{
        .{ .name = "Accept", .value = "json" },
        .{ .name = "accept", .value = "xml" },
        .{ .name = "Token", .value = "soup", .secret = true },
    };
    var editor: HeaderEditor = .{ .entries = &entries };
    try expectRender(testing.allocator, 28, 4, editor,
        \\■ Accept json
        \\■ accept xml      ! repeated
        \\■ Token  ••••••••
        \\+ add
    );
    const area: Rect = .init(0, 0, 28, 4);
    _ = editor.handleKey(.{ .code = .{ .char = ' ' } }, area);
    try testing.expect(!entries[0].enabled);
    try testing.expect(!editor.isRepeated(1));
    _ = editor.handleKey(.{ .code = .end }, area);
    _ = editor.handleKey(.{ .code = .enter }, area);
    try testing.expectEqual(HeaderEditor.Request.add, editor.takeRequest().?);
}
