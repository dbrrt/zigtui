//! Writes the docs as a folder for OpenMint: `docs.json`, the Markdown in
//! `docs/` and the screenshots. OpenMint leaves relative links as they are,
//! so the links that work on GitHub are turned into ones from the root. Run
//! it with `zig build openmint`.

const std = @import("std");
const site = @import("site.zig");

const Allocator = std.mem.Allocator;
const Writer = std.Io.Writer;
const File = site.File;

const Page = struct { source: []const u8, name: []const u8 };

const pages = [_]Page{
    .{ .source = "README.md", .name = "index" },
    .{ .source = "docs/GUIDE.md", .name = "guide" },
    .{ .source = "docs/MIGRATION.md", .name = "migration" },
    .{ .source = "docs/GAPS.md", .name = "gaps" },
    .{ .source = "docs/WIDGETS.md", .name = "widgets" },
};

fn makeFiles(arena: Allocator, io: std.Io) ![]const File {
    var files: std.ArrayList(File) = .empty;
    for (pages) |page| {
        var markdown = try site.readFile(arena, io, page.source);
        if (std.mem.eql(u8, page.source, "README.md")) markdown = try site.startSection(arena, markdown);
        try files.append(arena, try makePage(arena, page.source, page.name, markdown));
    }

    var config: Writer.Allocating = .init(arena);
    const w = &config.writer;
    try w.writeAll(
        \\{
        \\  "$schema": "https://dbrrt.github.io/openmint/docs.json",
        \\  "name": "zigtui",
        \\  "description": "Beautiful terminal apps in Zig.",
        \\  "theme": "mint",
        \\  "colors": { "primary": "#9A5B00", "light": "#F7A41D" },
        \\  "seo": { "metatags": { "canonical": "https://dbrrt.github.io/zigtui/docs" } },
        \\  "navbar": {
        \\    "links": [{ "label": "API", "href": "https://dbrrt.github.io/zigtui/api/index.html" }, { "type": "github", "href": "
    ++ site.repository ++
        \\" }]
        \\  },
        \\  "navigation": {
        \\    "tabs": [
        \\      {
        \\        "tab": "Guide",
        \\        "groups": [
        \\          { "group": "Getting started", "pages": ["index", "guide"] },
        \\          { "group": "Versions", "pages": ["migration", "gaps"] }
        \\        ]
        \\      },
        \\      {
        \\        "tab": "Widgets",
        \\        "groups": [
        \\          { "group": "Overview", "pages": ["widgets"] }
    );
    for (site.categories) |category| {
        try w.print(",\n          {{ \"group\": \"{s}\", \"pages\": [", .{category.name});
        for (category.widgets, 0..) |widget, i| {
            const file = try site.snake(arena, widget);
            const source = try std.fmt.allocPrint(arena, "docs/reference/{s}.md", .{file});
            const name = try std.fmt.allocPrint(arena, "reference/{s}", .{file});
            try files.append(arena, try makePage(arena, source, name, try site.readFile(arena, io, source)));
            const picture = try std.fmt.allocPrint(arena, "screenshots/{s}.png", .{file});
            try files.append(arena, .{ .path = picture, .data = try site.readFile(arena, io, try std.fmt.allocPrint(arena, "docs/{s}", .{picture})) });
            try w.print("{s}\"{s}\"", .{ if (i > 0) ", " else "", name });
        }
        try w.writeAll("] }");
    }
    try w.writeAll("\n        ]\n      }\n    ]\n  }\n}\n");
    try files.append(arena, .{ .path = "docs.json", .data = config.written() });
    return files.items;
}

fn makePage(arena: Allocator, source: []const u8, name: []const u8, markdown: []const u8) !File {
    var out: Writer.Allocating = .init(arena);
    // OpenMint shows the title above the page, so the heading would be a second.
    if (!std.mem.startsWith(u8, markdown, "# ")) return error.NoTitle;
    const end = std.mem.indexOfScalar(u8, markdown, '\n') orelse markdown.len;
    try out.writer.print("---\ntitle: \"{s}\"\n---", .{markdown[2..end]});
    try writeLinks(arena, &out.writer, source, markdown[end..]);
    return .{ .path = try std.fmt.allocPrint(arena, "{s}.md", .{name}), .data = out.written() };
}

/// Copies the Markdown of `source`, with new addresses outside of code blocks.
fn writeLinks(arena: Allocator, w: *Writer, source: []const u8, markdown: []const u8) !void {
    var in_code = false;
    var lines = std.mem.splitScalar(u8, markdown, '\n');
    while (lines.next()) |line| {
        if (std.mem.startsWith(u8, line, "```")) in_code = !in_code;
        var rest = line;
        while (!in_code) {
            const start = (std.mem.indexOf(u8, rest, "](") orelse break) + 2;
            const end = std.mem.indexOfScalarPos(u8, rest, start, ')') orelse break;
            try w.writeAll(rest[0..start]);
            try writeAddress(arena, w, source, rest[start..end]);
            rest = rest[end..];
        }
        try w.writeAll(rest);
        if (lines.peek() != null) try w.writeByte('\n');
    }
}

fn writeAddress(arena: Allocator, w: *Writer, source: []const u8, address: []const u8) !void {
    if (std.mem.startsWith(u8, address, "https://") or std.mem.startsWith(u8, address, "#")) return w.writeAll(address);
    const hash = std.mem.indexOfScalar(u8, address, '#') orelse address.len;
    const folder = std.fs.path.dirnamePosix(source) orelse "";
    const path = try std.fs.path.resolvePosix(arena, &.{ folder, address[0..hash] });
    for (pages) |page| {
        if (std.mem.eql(u8, page.source, path)) return w.print("/{s}{s}", .{ page.name, address[hash..] });
    }
    if (std.mem.startsWith(u8, path, "docs/screenshots/")) return w.print("/{s}", .{path["docs/".len..]});
    if (std.mem.startsWith(u8, path, "docs/reference/") and std.mem.endsWith(u8, path, ".md")) {
        return w.print("/{s}{s}", .{ path["docs/".len .. path.len - ".md".len], address[hash..] });
    }
    return w.print(site.repository ++ "/blob/main/{s}{s}", .{ path, address[hash..] });
}

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    const io = init.io;
    const args = try init.minimal.args.toSlice(arena);
    if (args.len != 2) return error.ExpectedOutputFolder;

    var out = try std.Io.Dir.cwd().createDirPathOpen(io, args[1], .{});
    defer out.close(io);
    for ([_][]const u8{ "reference", "screenshots" }) |folder| try out.createDirPath(io, folder);
    for (try makeFiles(arena, io)) |file| try out.writeFile(io, .{ .sub_path = file.path, .data = file.data });
}

test "docs.json is valid and every page is written" {
    var arena_state: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const files = try makeFiles(arena, std.testing.io);
    _ = try std.json.parseFromSliceLeaky(std.json.Value, arena, files[files.len - 1].data, .{});

    var widgets: usize = 0;
    for (site.categories) |category| widgets += category.widgets.len;
    try std.testing.expectEqual(pages.len + widgets * 2 + 1, files.len);
}

fn expectLinks(expected: []const u8, source: []const u8, markdown: []const u8) !void {
    var arena_state: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_state.deinit();
    var out: Writer.Allocating = .init(arena_state.allocator());
    try writeLinks(arena_state.allocator(), &out.writer, source, markdown);
    try std.testing.expectEqualStrings(expected, out.written());
}

test "the heading becomes the title" {
    var arena_state: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_state.deinit();
    const page = try makePage(arena_state.allocator(), "docs/GAPS.md", "gaps", "# Known gaps\n\ntext\n");
    try std.testing.expectEqualStrings("gaps.md", page.path);
    try std.testing.expectEqualStrings("---\ntitle: \"Known gaps\"\n---\n\ntext\n", page.data);
}

test "links" {
    try expectLinks("[a](/guide#input) [b](#c)\n", "docs/MIGRATION.md", "[a](GUIDE.md#input) [b](#c)\n");
    try expectLinks("![a](/screenshots/a.png) [b](/reference/b)", "docs/WIDGETS.md", "![a](screenshots/a.png) [b](reference/b.md)");
    try expectLinks("![a](/screenshots/a.png)", "docs/reference/a.md", "![a](../screenshots/a.png)");
    try expectLinks("[a](https://github.com/dbrrt/zigtui/blob/main/src/a.zig)", "docs/reference/a.md", "[a](../../src/a.zig)");
    try expectLinks("```\n[a](GUIDE.md)\n```\n", "docs/GAPS.md", "```\n[a](GUIDE.md)\n```\n");
}
