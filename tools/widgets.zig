//! Every widget that the library exports, for the checks to go through.

const std = @import("std");
const zui = @import("zui");

pub const Widget = struct {
    name: []const u8,
    type: type,
    /// Whether it can be reached from root.zig.
    exported: bool,
};

/// Those of `zui.widget` and of the namespaces in it, such as `zui.ai`.
pub const all = widgets: {
    @setEvalBranchQuota(1_000_000);
    var out: []const Widget = &.{};
    for (std.meta.declarations(zui.widget)) |decl| {
        const T = @field(zui.widget, decl.name);
        if (isWidget(T)) {
            out = out ++ &[_]Widget{.{ .name = decl.name, .type = T, .exported = @hasDecl(zui, decl.name) }};
        } else if (isNamespace(T)) {
            const exported = @hasDecl(zui, decl.name) and @TypeOf(@field(zui, decl.name)) == type and @field(zui, decl.name) == T;
            for (std.meta.declarations(T)) |inner| {
                const W = @field(T, inner.name);
                if (isWidget(W)) out = out ++ &[_]Widget{.{ .name = inner.name, .type = W, .exported = exported }};
            }
        }
    }
    break :widgets out;
};

fn isWidget(comptime T: anytype) bool {
    return @TypeOf(T) == type and @typeInfo(T) == .@"struct" and @hasDecl(T, "render");
}

fn isNamespace(comptime T: anytype) bool {
    return @TypeOf(T) == type and @typeInfo(T) == .@"struct" and @typeInfo(T).@"struct".fields.len == 0;
}
