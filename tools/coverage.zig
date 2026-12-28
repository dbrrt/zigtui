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

/// Methods that answer with more than whether they consumed the event.
const answering = [_][]const u8{ "Breadcrumbs", "MasterDetail" };

test "widgets have the same shape" {
    @setEvalBranchQuota(1_000_000);
    var wrong: usize = 0;
    inline for (comptime std.meta.declarations(zui.widget)) |decl| {
        if (comptime !isWidget(@field(zui.widget, decl.name))) continue;
        const T = @field(zui.widget, decl.name);
        const answers = comptime for (answering) |name| {
            if (std.mem.eql(u8, name, decl.name)) break true;
        } else false;
        inline for (.{ "handleKey", "handleMouse" }) |method| {
            if (!@hasDecl(T, method) or answers) continue;
            const Result = @typeInfo(@TypeOf(@field(T, method))).@"fn".return_type orelse continue;
            const Payload = switch (@typeInfo(Result)) {
                .error_union => |info| info.payload,
                else => Result,
            };
            if (Payload != bool) {
                std.debug.print("{s}.{s} does not return whether it consumed the event\n", .{ decl.name, method });
                wrong += 1;
            }
        }
        inline for (@typeInfo(T).@"struct".fields) |field| {
            const expected = expectedType(field.name) orelse continue;
            if (field.type == expected) continue;
            std.debug.print("{s}.{s} is a {s}, not a {s}\n", .{ decl.name, field.name, @typeName(field.type), @typeName(expected) });
            wrong += 1;
        }
    }
    try std.testing.expectEqual(0, wrong);
}

fn expectedType(comptime name: []const u8) ?type {
    if (std.mem.eql(u8, name, "focused") or std.mem.eql(u8, name, "is_open") or std.mem.startsWith(u8, name, "show_")) return bool;
    if (std.mem.eql(u8, name, "borders")) return zui.BorderSet;
    if (std.mem.eql(u8, name, "gap")) return u16;
    if (std.mem.endsWith(u8, name, "_style")) return zui.Style;
    return null;
}
