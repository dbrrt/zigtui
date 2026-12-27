//! Fails when a built-in widget is missing from docs/WIDGETS.md or has no
//! screenshot.

const std = @import("std");
const zui = @import("zui");

const gallery = @embedFile("gallery");

/// Exported types with a `render` that are not widgets of their own.
const exempt = [_][]const u8{};

fn isWidget(comptime T: anytype) bool {
    return @TypeOf(T) == type and @typeInfo(T) == .@"struct" and @hasDecl(T, "render");
}

test "every widget is in the gallery, with a screenshot that exists" {
    @setEvalBranchQuota(100_000);
    const io = std.testing.io;
    var missing: usize = 0;
    inline for (comptime std.meta.declarations(zui.widget)) |decl| {
        if (comptime !isWidget(@field(zui.widget, decl.name))) continue;
        for (exempt) |name| {
            if (std.mem.eql(u8, name, decl.name)) break;
        } else check: {
            const image = "![" ++ decl.name ++ "](";
            const at = std.mem.indexOf(u8, gallery, image) orelse {
                std.debug.print("{s} is not in docs/WIDGETS.md\n", .{decl.name});
                missing += 1;
                break :check;
            };
            const rest = gallery[at + image.len ..];
            const path = rest[0 .. std.mem.indexOfScalar(u8, rest, ')') orelse 0];
            var full: [256]u8 = undefined;
            const file = try std.fmt.bufPrint(&full, "docs/{s}", .{path});
            std.Io.Dir.cwd().access(io, file, .{}) catch {
                std.debug.print("{s} has no screenshot at '{s}'\n", .{ decl.name, path });
                missing += 1;
            };
        }
        if (!@hasDecl(zui, decl.name)) {
            std.debug.print("{s} is not exported from root.zig\n", .{decl.name});
            missing += 1;
        }
    }
    try std.testing.expectEqual(0, missing);
}
