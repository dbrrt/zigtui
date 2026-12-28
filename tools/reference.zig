//! Writes `docs/reference/`: a page per widget with its picture, the code of
//! its sample, and its fields and functions with their comments. Run it with
//! `zig build reference` after a change to a widget. The tests fail while a
//! page is out of date.

const std = @import("std");
const samples = @import("samples");

const Ast = std.zig.Ast;
const Writer = std.Io.Writer;
const folder = "docs/reference/";

/// A file of `src/widget/`.
const Source = struct { name: []const u8, tree: Ast };

fn readSources(arena: std.mem.Allocator, io: std.Io) ![]Source {
    var dir = try std.Io.Dir.cwd().openDir(io, "src/widget", .{ .iterate = true });
    defer dir.close(io);
    var out: std.ArrayList(Source) = .empty;
    var files = dir.iterate();
    while (try files.next(io)) |entry| {
        // That one only names what the others declare.
        if (!std.mem.endsWith(u8, entry.name, ".zig") or std.mem.eql(u8, entry.name, "mod.zig")) continue;
        const code = try dir.readFileAllocOptions(io, entry.name, arena, .unlimited, .of(u8), 0);
        try out.append(arena, .{ .name = try arena.dupe(u8, entry.name), .tree = try .parse(arena, code, .zig) });
    }
    return out.items;
}

fn writePage(w: *Writer, sources: []const Source, sample: samples.Sample) !void {
    const source = for (sources) |*s| {
        if (findType(&s.tree, sample.name) != null) break s;
    } else {
        std.debug.print("no file in src/widget declares {s}\n", .{sample.name});
        return error.WidgetNotFound;
    };
    const tree = &source.tree;
    var scratch: [64]u8 = undefined;
    try w.print("# {s}\n\n", .{sample.name});

    // What the file says about itself.
    var token: Ast.TokenIndex = 0;
    while (tree.tokenTag(token) == .container_doc_comment) : (token += 1) {
        const line = std.mem.trimEnd(u8, tree.tokenSlice(token)["//!".len..], "\r");
        try w.print("{s}\n", .{if (std.mem.startsWith(u8, line, " ")) line[1..] else line});
    }
    try w.print("\n![{s}](../screenshots/{s}.png)\n\n", .{ sample.name, samples.snakeCase(sample.name, &scratch) });
    try w.print("## Example\n\n`s` is the [stage](../../samples/stage.zig) that the gallery draws on.\n\n```zig\n{s}```\n", .{samples.source(sample)});

    try w.print("\n## Reference\n\nFrom [`src/widget/{s}`](../../src/widget/{s}).\n\n```zig\n", .{ source.name, source.name });
    const widget = findType(tree, sample.name).?;
    try writeDeclaration(w, tree, widget, 0);
    for (tree.rootDecls()) |node| {
        const name = publicName(tree, node) orelse continue;
        if (node == widget or isWidget(name)) continue;
        try w.writeByte('\n');
        try writeDeclaration(w, tree, node, 0);
    }
    try w.writeAll("```\n");
}

fn isWidget(name: []const u8) bool {
    for (samples.all) |sample| if (std.mem.eql(u8, sample.name, name)) return true;
    return false;
}

/// The declaration of a type, or of the function that makes it, as `FormOf`
/// makes a `Form`.
fn findType(tree: *const Ast, name: []const u8) ?Ast.Node.Index {
    for (tree.rootDecls()) |node| {
        const found = publicName(tree, node) orelse continue;
        if (std.mem.eql(u8, found, name)) return node;
        if (std.mem.endsWith(u8, found, "Of") and std.mem.eql(u8, found[0 .. found.len - 2], name)) return node;
    }
    return null;
}

fn publicName(tree: *const Ast, node: Ast.Node.Index) ?[]const u8 {
    if (tree.fullVarDecl(node)) |decl| {
        if (decl.visib_token == null) return null;
        return tree.tokenSlice(decl.ast.mut_token + 1);
    }
    var buffer: [1]Ast.Node.Index = undefined;
    const proto = tree.fullFnProto(&buffer, node) orelse return null;
    if (proto.visib_token == null) return null;
    return tree.tokenSlice(proto.name_token orelse return null);
}

/// A field or a public declaration, without the bodies of functions.
fn writeDeclaration(w: *Writer, tree: *const Ast, node: Ast.Node.Index, depth: usize) Writer.Error!void {
    const first = tree.firstToken(node);
    var comment = first;
    while (comment > 0 and tree.tokenTag(comment - 1) == .doc_comment) comment -= 1;
    while (comment < first) : (comment += 1) {
        try indent(w, depth);
        try w.print("{s}\n", .{std.mem.trimEnd(u8, tree.tokenSlice(comment), "\r")});
    }
    try indent(w, depth);

    var fn_buffer: [1]Ast.Node.Index = undefined;
    var container_buffer: [2]Ast.Node.Index = undefined;
    if (tree.fullContainerField(node) != null) {
        try w.print("{s},\n", .{between(tree, first, tree.lastToken(node))});
    } else if (tree.fullFnProto(&fn_buffer, node)) |proto| {
        const container = returnedType(tree, node, &container_buffer) orelse
            return w.print("{s};\n", .{between(tree, first, tree.lastToken(proto.ast.proto_node))});
        try w.print("{s} {{\n", .{between(tree, first, tree.lastToken(proto.ast.proto_node))});
        try indent(w, depth + 1);
        try w.writeAll("return struct {\n");
        try writeMembers(w, tree, container, depth + 2);
        try indent(w, depth + 1);
        try w.writeAll("};\n");
        try indent(w, depth);
        try w.writeAll("}\n");
    } else if (tree.fullVarDecl(node)) |decl| {
        const value = decl.ast.init_node.unwrap().?;
        const container = tree.fullContainerDecl(&container_buffer, value) orelse
            return w.print("{s};\n", .{between(tree, first, tree.lastToken(node))});
        // A list of names on one line stays as it is.
        const whole = between(tree, first, tree.lastToken(node));
        if (std.mem.indexOfScalar(u8, whole, '\n') == null) return w.print("{s};\n", .{whole});
        const open = open: {
            var token = container.ast.main_token;
            while (tree.tokenTag(token) != .l_brace) token += 1;
            break :open token;
        };
        try w.print("{s}\n", .{between(tree, first, open)});
        try writeMembers(w, tree, container, depth + 1);
        try indent(w, depth);
        try w.writeAll("};\n");
    }
}

fn writeMembers(w: *Writer, tree: *const Ast, container: Ast.full.ContainerDecl, depth: usize) !void {
    var first = true;
    for (container.ast.members) |member| {
        const is_field = tree.fullContainerField(member) != null;
        if (!is_field and publicName(tree, member) == null) continue;
        if (!is_field and !first) try w.writeByte('\n');
        first = false;
        try writeDeclaration(w, tree, member, depth);
    }
}

/// What a function makes when it ends in `return struct { ... }`.
fn returnedType(tree: *const Ast, node: Ast.Node.Index, buffer: *[2]Ast.Node.Index) ?Ast.full.ContainerDecl {
    if (tree.nodeTag(node) != .fn_decl) return null;
    var statements_buffer: [2]Ast.Node.Index = undefined;
    const statements = tree.blockStatements(&statements_buffer, tree.nodeData(node).node_and_node[1]) orelse return null;
    if (statements.len == 0) return null;
    const last = statements[statements.len - 1];
    if (tree.nodeTag(last) != .@"return") return null;
    return tree.fullContainerDecl(buffer, tree.nodeData(last).opt_node.unwrap() orelse return null);
}

fn indent(w: *Writer, depth: usize) !void {
    try w.splatByteAll(' ', depth * 4);
}

fn between(tree: *const Ast, first: Ast.TokenIndex, last: Ast.TokenIndex) []const u8 {
    return tree.source[tree.tokenStart(first) .. tree.tokenStart(last) + tree.tokenSlice(last).len];
}

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    const sources = try readSources(arena, init.io);
    try std.Io.Dir.cwd().createDirPath(init.io, folder);
    for (samples.all) |sample| {
        var page: Writer.Allocating = .init(arena);
        try writePage(&page.writer, sources, sample);
        try std.Io.Dir.cwd().writeFile(init.io, .{ .sub_path = try pagePath(arena, sample), .data = page.written() });
    }
}

fn pagePath(arena: std.mem.Allocator, sample: samples.Sample) ![]const u8 {
    var scratch: [64]u8 = undefined;
    return std.fmt.allocPrint(arena, folder ++ "{s}.md", .{samples.snakeCase(sample.name, &scratch)});
}

test "the reference is up to date" {
    var arena_state: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const io = std.testing.io;
    const sources = try readSources(arena, io);
    var stale: usize = 0;
    for (samples.all) |sample| {
        var page: Writer.Allocating = .init(arena);
        try writePage(&page.writer, sources, sample);
        const path = try pagePath(arena, sample);
        const written = std.Io.Dir.cwd().readFileAlloc(io, path, arena, .unlimited) catch "";
        if (std.mem.eql(u8, written, page.written())) continue;
        std.debug.print("{s} is out of date\n", .{path});
        stale += 1;
    }
    if (stale > 0) {
        std.debug.print("Run `zig build reference`.\n", .{});
        return error.OutOfDate;
    }
}
