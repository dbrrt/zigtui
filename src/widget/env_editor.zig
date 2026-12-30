//! `EnvEditor`: environment variables with where each came from, secret
//! masking, and a row to add another.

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

pub const EnvVar = struct {
    name: []const u8,
    value: []const u8 = "",
    source: enum { shell, file, override } = .shell,
    /// Drawn as dots unless revealed.
    secret: bool = false,
};

pub const EnvEditor = struct {
    vars: []const EnvVar = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    /// Shows the secret on the selected row.
    revealed: bool = false,
    focused: bool = true,
    style: Style = .{},
    key_style: Style = Style.default.withFg(.cyan),
    accent_style: Style = Style.default.withFg(.blue),
    warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { edit: usize, add, unset: usize };

    /// What the user asked to change, once.
    pub fn takeRequest(self: *EnvEditor) ?Request {
        return rows.take(&self.request);
    }

    fn total(self: EnvEditor) usize {
        return self.vars.len + 1;
    }

    /// Enter edits a variable or adds one on the last row, `x` or Delete
    /// unsets it, and `v` reveals a secret.
    pub fn handleKey(self: *EnvEditor, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        const at = @min(self.selected, self.vars.len);
        const on_var = at < self.vars.len;
        if (key.is(.enter)) {
            self.request = if (on_var) .{ .edit = at } else .add;
        } else if (on_var and (key.matches('x', .{}) or key.is(.delete))) {
            self.request = .{ .unset = at };
        } else if (on_var and self.vars[at].secret and key.matches('v', .{})) {
            self.revealed = !self.revealed;
        } else {
            if (!rows.handleKey(self, key, self.total(), area.height)) return false;
            self.revealed = false;
        }
        return true;
    }

    /// A click selects (or adds on the last row), a double click edits, and
    /// the wheel scrolls.
    pub fn handleMouse(self: *EnvEditor, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.total());
        if (hit == .row) {
            self.revealed = false;
            if (hit.row == self.vars.len) {
                self.request = .add;
            } else if (event.clicks == 2) {
                self.request = .{ .edit = hit.row };
            }
        }
        return hit != .none;
    }

    pub fn render(self: EnvEditor, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const names = rows.widest(self.vars, "name", area.width / 3);
        const at = @min(self.selected, self.vars.len);
        var it = rows.visible(self, self.total(), area);
        while (it.next()) |row| {
            const base = rows.start(self, row.rect, row.index == at, buf);
            const meta = self.meta_style.over(base);
            if (row.index == self.vars.len) {
                rows.cut(row.rect, "+ add", meta, buf);
                continue;
            }
            const item = self.vars[row.index];
            const src_tag, const src_st = switch (item.source) {
                .shell => .{ "env", meta },
                .file => .{ "file", self.accent_style.over(base) },
                .override => .{ "over", self.warning_style.over(base) },
            };
            var rest = rows.column(row.rect, src_tag, 4, src_st, buf);
            rest = rows.column(rest, item.name, names, self.key_style.over(base), buf);
            rest = rows.left(rest, "= ", meta, buf);
            const shown = !item.secret or (self.revealed and row.index == at);
            const value = if (!shown) "••••••••" else if (item.value.len > 0) item.value else "(empty)";
            rows.cut(rest, value, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "sources, secrets and adding" {
    var editor: EnvEditor = .{
        .selected = 1,
        .vars = &.{
            .{ .name = "PORT", .value = "8080", .source = .file },
            .{ .name = "API_KEY", .value = "miso-soup", .source = .override, .secret = true },
        },
    };
    try expectRender(testing.allocator, 30, 3, editor,
        \\file PORT    = 8080
        \\over API_KEY = ••••••••
        \\+ add
    );
    const area: Rect = .init(0, 0, 30, 3);
    try testing.expect(editor.handleKey(.{ .code = .{ .char = 'v' } }, area));
    try expectRender(testing.allocator, 30, 3, editor,
        \\file PORT    = 8080
        \\over API_KEY = miso-soup
        \\+ add
    );
    try testing.expect(editor.handleKey(.{ .code = .down }, area));
    try testing.expect(!editor.revealed);
    try testing.expect(editor.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(EnvEditor.Request.add, editor.takeRequest().?);
    try expectRender(testing.allocator, 0, 0, editor, "");
    try expectRender(testing.allocator, 1, 1, editor, "f");
}
