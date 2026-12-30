//! `SignatureHelp`: the parameters of the function that is being called,
//! with the one at the cursor marked.

const text = @import("../text.zig");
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
pub const Signature = struct {
    /// With what comes before the parenthesis, such as `fn add`.
    name: []const u8,
    parameters: []const Parameter = &.{},
    /// What follows the parenthesis.
    result: []const u8 = "",

    pub const Parameter = struct {
        label: []const u8,
        documentation: []const u8 = "",
    };
};

pub const SignatureHelp = struct {
    /// More than one for an overloaded function.
    signatures: []const Signature = &.{},
    selected: usize = 0,
    /// The parameter at the cursor, or null for none.
    parameter: ?usize = null,
    focused: bool = true,
    style: Style = .{},
    name_style: Style = Style.default.withFg(.blue),
    parameter_style: Style = Style.default.withBold().withUnderline(),
    meta_style: Style = Style.default.withDim(),

    fn current(self: SignatureHelp) ?Signature {
        if (self.signatures.len == 0) return null;
        return self.signatures[@min(self.selected, self.signatures.len - 1)];
    }

    /// Up and Down go through the signatures when there are several.
    pub fn handleKey(self: *SignatureHelp, key: Key) bool {
        const n = self.signatures.len;
        if (!self.focused or n < 2 or key.mods.ctrl or key.mods.alt) return false;
        const at = @min(self.selected, n - 1);
        if (key.is(.up)) {
            self.selected = (at + n - 1) % n;
        } else if (key.is(.down)) {
            self.selected = (at + 1) % n;
        } else return false;
        return true;
    }

    pub fn render(self: SignatureHelp, area: Rect, buf: *Buffer) void {
        const signature = self.current() orelse return;
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        var rest = rows.rowRect(area, 0);
        if (self.signatures.len > 1) {
            var scratch: [48]u8 = undefined;
            const count = std.fmt.bufPrint(&scratch, "{d}/{d} ", .{ @min(self.selected, self.signatures.len - 1) + 1, self.signatures.len }) catch unreachable;
            rest = rows.left(rest, count, self.meta_style.over(self.style), buf);
        }
        rest = rows.left(rest, signature.name, self.name_style.over(self.style), buf);
        rest = rows.left(rest, "(", self.style, buf);

        const parameters = signature.parameters;
        const first = firstShown(parameters, self.parameter, rest.width);
        if (first > 0) rest = rows.left(rest, "…, ", self.meta_style.over(self.style), buf);
        for (parameters[first..], first..) |parameter, i| {
            const active = self.parameter == i;
            rest = rows.left(rest, parameter.label, if (active) self.parameter_style.over(self.style) else self.style, buf);
            if (i + 1 < parameters.len) rest = rows.left(rest, ", ", self.style, buf);
        }
        rest = rows.left(rest, ") ", self.style, buf);
        rows.cut(rest, signature.result, self.meta_style.over(self.style), buf);

        const active = self.parameter orelse return;
        if (area.height < 2 or active >= parameters.len) return;
        const below: Rect = .init(area.x, area.y + 1, area.width, area.height - 1);
        (@import("../rich.zig").Content{ .text = parameters[active].documentation }).drawWrapped(below, buf, self.meta_style.over(self.style), .left);
    }

    /// The parameter to start with so that the active one is not cut off.
    fn firstShown(parameters: []const Signature.Parameter, active: ?usize, width: u16) usize {
        const at = active orelse return 0;
        if (at >= parameters.len) return 0;
        var used: usize = 0;
        for (parameters[0 .. at + 1]) |parameter| used += text.width(parameter.label) + 2;
        var first: usize = 0;
        while (first < at and used > width) : (first += 1) {
            if (first == 0) used += 3;
            used -= text.width(parameters[first].label) + 2;
        }
        return first;
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

const add: Signature = .{
    .name = "add",
    .parameters = &.{ .{ .label = "a: u8" }, .{ .label = "b: u8", .documentation = "Second term" } },
    .result = "u8",
};

test "the active parameter stays in sight" {
    var help: SignatureHelp = .{ .signatures = &.{add}, .parameter = 1 };
    try expectRender(testing.allocator, 24, 2, help, "add(a: u8, b: u8) u8\nSecond term");
    try expectRender(testing.allocator, 14, 1, help, "add(…, b: u8)");
    try testing.expect(!help.handleKey(.{ .code = .down }));
    help.parameter = 9;
    try expectRender(testing.allocator, 24, 2, help, "add(a: u8, b: u8) u8");
}

test "several signatures" {
    var help: SignatureHelp = .{ .signatures = &.{ add, .{ .name = "add", .result = "void" } } };
    try testing.expect(help.handleKey(.{ .code = .up }));
    try expectRender(testing.allocator, 24, 1, help, "2/2 add() void");
}

test "every size" {
    for (0..24) |w| for (0..4) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        (SignatureHelp{ .signatures = &.{add}, .parameter = 1 }).render(buf.area, &buf);
    };
}
