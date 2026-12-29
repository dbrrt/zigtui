//! Writes the website: a catalog of the widgets, a page for each, and the
//! guide, all from the Markdown in `docs/`. The compiler's own reference of
//! the library goes in `api/`. Run it with `zig build site`.

const std = @import("std");
const samples = @import("samples");

const Allocator = std.mem.Allocator;
const Writer = std.Io.Writer;

pub const repository = "https://github.com/dbrrt/zigtui";

/// A file of the site.
pub const File = struct { path: []const u8, data: []const u8 };

pub const Category = struct { name: []const u8, widgets: []const []const u8 };

/// Every sample is in one of these. The tests say so when one is not.
pub const categories = [_]Category{
    .{ .name = "Layout", .widgets = &.{ "Block", "Card", "Grid", "Stack", "SplitPane", "DockLayout", "MasterDetail", "ScrollView", "Collapsible", "Accordion", "Drawer", "Divider", "Clear" } },
    .{ .name = "Text and media", .widgets = &.{ "Paragraph", "Markdown", "CodeView", "DiffView", "JsonView", "HexView", "LogView", "Pager", "AnsiText", "BigText", "Link", "ChatView", "Image", "QrCode" } },
    .{ .name = "Lists and tables", .widgets = &.{ "List", "Table", "Tree", "DataGrid", "TreeTable", "GroupedTable", "PivotTable", "PropertyGrid", "KeyValues", "Kanban", "Timeline", "FilterBar", "Paginator", "Scrollbar" } },
    .{ .name = "Inputs", .widgets = &.{ "TextInput", "TextArea", "NumberInput", "MaskedInput", "PinInput", "TagInput", "PathInput", "Prompt", "Select", "ComboBox", "MultiSelect", "TransferList", "Checkbox", "RadioGroup", "Switch", "SegmentedControl", "Slider", "Rating", "ColorPicker", "FileBrowser", "KeyRecorder", "Button", "Field", "Form" } },
    .{ .name = "Dates and time", .widgets = &.{ "Calendar", "DatePicker", "DateRangePicker", "TimePicker", "Agenda", "Clock" } },
    .{ .name = "Charts", .widgets = &.{ "Chart", "AreaChart", "BarChart", "Sparkline", "ScatterPlot", "Histogram", "Heatmap", "BoxPlot", "CandlestickChart", "PieChart", "RadarChart", "Treemap", "DialGauge", "Canvas" } },
    .{ .name = "Status and feedback", .widgets = &.{ "Gauge", "LineGauge", "ProgressGroup", "Spinner", "Skeleton", "Stepper", "Badge", "Alert", "Toast", "NotificationCenter", "EmptyState", "StatTile", "StatusGrid", "CoreMeters" } },
    .{ .name = "Navigation and popups", .widgets = &.{ "Tabs", "Breadcrumbs", "MenuBar", "ContextMenu", "CommandPalette", "Dialog", "Popover", "Tooltip", "StatusBar", "KeyHints", "KeyMenu", "HelpOverlay", "ViewStackOf", "Wizard", "SettingsView" } },
    .{ .name = "Developer tools", .widgets = &.{ "TerminalPane", "GitGraph", "MergeView", "GraphView", "GanttChart", "TraceWaterfall", "Flamegraph" } },
};

/// A page of text, from `docs/` or from a part of the README.
const Article = struct { source: []const u8, path: []const u8, title: []const u8 };

const articles = [_]Article{
    .{ .source = "README.md", .path = "start.html", .title = "Get started" },
    .{ .source = "docs/GUIDE.md", .path = "guide.html", .title = "Guide" },
    .{ .source = "docs/MIGRATION.md", .path = "migration.html", .title = "Moving to 1.0" },
    .{ .source = "docs/GAPS.md", .path = "gaps.html", .title = "Known gaps" },
};

/// What a page needs to know to link to the others.
const Context = struct {
    /// Leads from the page to the root of the site.
    root: []const u8 = "",
    /// The widget the page is about, which does not link to itself.
    widget: []const u8 = "",
    /// Off for text that is inside a link already.
    links: bool = true,
};

pub fn readFile(arena: Allocator, io: std.Io, path: []const u8) ![]const u8 {
    return std.Io.Dir.cwd().readFileAlloc(io, path, arena, .unlimited);
}

pub fn snake(arena: Allocator, name: []const u8) ![]const u8 {
    return samples.snakeCase(name, try arena.alloc(u8, name.len * 2));
}

/// Everything but `api/`.
fn makeFiles(arena: Allocator, io: std.Io) ![]const File {
    var files: std.ArrayList(File) = .empty;
    try files.append(arena, .{ .path = "style.css", .data = @embedFile("site/style.css") });
    try files.append(arena, .{ .path = "site.js", .data = @embedFile("site/site.js") });

    var catalog: Writer.Allocating = .init(arena);
    var previous: ?[]const u8 = null;
    for (categories, 0..) |category, c| {
        const id = try slug(arena, category.name);
        try catalog.writer.print("<section class=\"group\" id=\"{s}\">\n<h2>{s}</h2>\n<div class=\"cards\">\n", .{ id, category.name });
        for (category.widgets, 0..) |name, i| {
            const file = try snake(arena, name);
            const markdown = try readFile(arena, io, try std.fmt.allocPrint(arena, "docs/reference/{s}.md", .{file}));
            const picture = try readFile(arena, io, try std.fmt.allocPrint(arena, "docs/screenshots/{s}.png", .{file}));
            try files.append(arena, .{ .path = try std.fmt.allocPrint(arena, "screenshots/{s}.png", .{file}), .data = picture });

            const about = try summary(arena, markdown);
            const size = try pngSize(picture);
            try catalog.writer.print(
                \\<a class="card" href="widgets/{s}.html">
                \\<span class="shot"><img src="screenshots/{s}.png" alt="" width="{d}" height="{d}" loading="lazy"></span>
                \\<strong>{s}</strong>
                \\<span class="about">
            , .{ file, file, size.width, size.height, name });
            try writeInline(&catalog.writer, about, .{ .links = false });
            try catalog.writer.writeAll("</span>\n</a>\n");

            const next: ?[]const u8 = if (i + 1 < category.widgets.len)
                category.widgets[i + 1]
            else if (c + 1 < categories.len) categories[c + 1].widgets[0] else null;
            const context: Context = .{ .root = "../", .widget = name };
            var page: Writer.Allocating = .init(arena);
            try writeHead(&page.writer, context, name, about, "index.html");
            try page.writer.writeAll("<div class=\"columns\">\n<main>\n");
            try writeMarkdown(arena, &page.writer, markdown, context);
            try page.writer.writeAll("<nav class=\"turn\" aria-label=\"Next and previous widget\">\n");
            if (previous) |other| try page.writer.print("<a rel=\"prev\" href=\"{s}.html\">← {s}</a>\n", .{ try snake(arena, other), other });
            if (next) |other| try page.writer.print("<a rel=\"next\" href=\"{s}.html\">{s} →</a>\n", .{ try snake(arena, other), other });
            try page.writer.writeAll("</nav>\n</main>\n");
            try writeWidgetList(arena, &page.writer, name);
            try page.writer.writeAll("</div>\n");
            try writeFoot(&page.writer, context);
            try files.append(arena, .{ .path = try std.fmt.allocPrint(arena, "widgets/{s}.html", .{file}), .data = page.written() });
            previous = name;
        }
        try catalog.writer.writeAll("</div>\n</section>\n");
    }

    var index: Writer.Allocating = .init(arena);
    try writeHead(&index.writer, .{}, "", "Beautiful terminal apps in Zig. A catalog of every widget, with examples and the API.", "index.html");
    try index.writer.print(
        \\<main>
        \\<header class="hero">
        \\<h1>Beautiful terminal apps in Zig</h1>
        \\<p>{d} widgets. Mouse and keyboard. No dependencies.</p>
        \\<p class="actions"><a class="button" href="start.html">Get started</a> <a href="api/index.html">Browse the API</a></p>
        \\</header>
        \\<div class="search">
        \\<input id="search" type="search" placeholder="Search widgets" aria-label="Search widgets" autocomplete="off">
        \\<nav aria-label="Categories">
        \\
    , .{samples.all.len});
    for (categories) |category| try index.writer.print("<a href=\"#{s}\">{s}</a>\n", .{ try slug(arena, category.name), category.name });
    try index.writer.writeAll("</nav>\n</div>\n<p id=\"nothing\" role=\"status\" hidden>No widget matches.</p>\n");
    try index.writer.writeAll(catalog.written());
    try index.writer.writeAll("</main>\n");
    try writeFoot(&index.writer, .{});
    try files.append(arena, .{ .path = "index.html", .data = index.written() });

    for (articles) |article| {
        var markdown = try readFile(arena, io, article.source);
        if (std.mem.eql(u8, article.source, "README.md")) markdown = try startSection(arena, markdown);
        var page: Writer.Allocating = .init(arena);
        try writeHead(&page.writer, .{}, article.title, article.title, article.path);
        try page.writer.writeAll("<div class=\"columns\">\n<main>\n");
        try writeMarkdown(arena, &page.writer, markdown, .{});
        try page.writer.writeAll("</main>\n");
        try writeContents(arena, &page.writer, markdown);
        try page.writer.writeAll("</div>\n");
        try writeFoot(&page.writer, .{});
        try files.append(arena, .{ .path = article.path, .data = page.written() });
    }
    return files.items;
}

/// The README from how to install to the first app.
pub fn startSection(arena: Allocator, readme: []const u8) ![]const u8 {
    const start = std.mem.indexOf(u8, readme, "\n## Install\n") orelse return error.NoInstallSection;
    const end = std.mem.indexOfPos(u8, readme, start, "\n## Learn more\n") orelse readme.len;
    return std.fmt.allocPrint(arena, "# Get started\n{s}\n", .{readme[start..end]});
}

fn writeHead(w: *Writer, context: Context, title: []const u8, about: []const u8, current: []const u8) !void {
    try w.writeAll("<!doctype html>\n<html lang=\"en\">\n<head>\n<meta charset=\"utf-8\">\n" ++
        "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n<title>");
    if (title.len > 0) {
        try escape(w, title);
        try w.writeAll(" · ");
    }
    try w.writeAll("zigtui</title>\n<meta name=\"description\" content=\"");
    for (about) |c| if (c != '`') try escape(w, &.{c});
    try w.print(
        \\">
        \\<link rel="icon" href="data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 16 16'%3E%3Crect width='16' height='16' rx='3' fill='%231c1c1c'/%3E%3Cpath d='M4 4l4 4-4 4M9 12h4' fill='none' stroke='%23f7a41d' stroke-width='2'/%3E%3C/svg%3E">
        \\<link rel="stylesheet" href="{0s}style.css">
        \\<script src="{0s}site.js" defer></script>
        \\</head>
        \\<body>
        \\<header class="top">
        \\<a class="logo" href="{0s}index.html">zigtui</a>
        \\<nav aria-label="Site">
        \\
    , .{context.root});
    const pages = [_][2][]const u8{ .{ "index.html", "Widgets" }, .{ "start.html", "Get started" }, .{ "guide.html", "Guide" }, .{ "api/index.html", "API" } };
    for (pages) |page| {
        try w.print("<a href=\"{s}{s}\"{s}>{s}</a>\n", .{ context.root, page[0], if (std.mem.eql(u8, page[0], current)) " class=\"current\"" else "", page[1] });
    }
    try w.writeAll("<a href=\"" ++ repository ++ "\">GitHub</a>\n</nav>\n</header>\n");
}

fn writeFoot(w: *Writer, context: Context) !void {
    try w.print(
        \\<footer>
        \\<a href="{0s}migration.html">Moving to 1.0</a>
        \\<a href="{0s}gaps.html">Known gaps</a>
        \\<a href="{1s}">Source</a>
        \\</footer>
        \\</body>
        \\</html>
        \\
    , .{ context.root, repository });
}

fn writeWidgetList(arena: Allocator, w: *Writer, current: []const u8) !void {
    try w.writeAll("<nav class=\"side\" aria-label=\"Widgets\">\n");
    for (categories) |category| {
        try w.print("<h2>{s}</h2>\n<ul>\n", .{category.name});
        for (category.widgets) |name| {
            const mark = if (std.mem.eql(u8, name, current)) " aria-current=\"page\"" else "";
            try w.print("<li><a href=\"{s}.html\"{s}>{s}</a></li>\n", .{ try snake(arena, name), mark, name });
        }
        try w.writeAll("</ul>\n");
    }
    try w.writeAll("</nav>\n");
}

/// The headings of an article.
fn writeContents(arena: Allocator, w: *Writer, markdown: []const u8) !void {
    try w.writeAll("<nav class=\"side\" aria-label=\"On this page\">\n<h2>On this page</h2>\n<ul>\n");
    var lines = std.mem.splitScalar(u8, markdown, '\n');
    var in_code = false;
    while (lines.next()) |line| {
        if (std.mem.startsWith(u8, line, "```")) in_code = !in_code;
        if (in_code or !std.mem.startsWith(u8, line, "## ")) continue;
        try w.print("<li><a href=\"#{s}\">", .{try slug(arena, line[3..])});
        try writeInline(w, line[3..], .{ .links = false });
        try w.writeAll("</a></li>\n");
    }
    try w.writeAll("</ul>\n</nav>\n");
}

/// The first sentence of a reference page, without the name before it.
fn summary(arena: Allocator, markdown: []const u8) ![]const u8 {
    var paragraphs = std.mem.splitSequence(u8, markdown, "\n\n");
    _ = paragraphs.next();
    const text = try arena.dupe(u8, paragraphs.next() orelse return error.NoSummary);
    std.mem.replaceScalar(u8, text, '\n', ' ');
    const start = if (std.mem.indexOf(u8, text, "`: ")) |at| at + 3 else 0;
    const end = if (std.mem.indexOfPos(u8, text, start, ". ")) |at| at + 1 else text.len;
    if (start < end) text[start] = std.ascii.toUpper(text[start]);
    return text[start..end];
}

fn pngSize(data: []const u8) !struct { width: u32, height: u32 } {
    if (data.len < 24 or !std.mem.startsWith(u8, data, "\x89PNG")) return error.NotAPng;
    return .{ .width = std.mem.readInt(u32, data[16..20], .big), .height = std.mem.readInt(u32, data[20..24], .big) };
}

/// As GitHub makes them, so that links to headings work in both.
fn slug(arena: Allocator, heading: []const u8) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    for (heading) |c| switch (c) {
        ' ' => try out.append(arena, '-'),
        else => if (std.ascii.isAlphanumeric(c) or c == '-' or c == '_') try out.append(arena, std.ascii.toLower(c)),
    };
    return out.items;
}

fn escape(w: *Writer, text: []const u8) !void {
    for (text) |c| switch (c) {
        '&' => try w.writeAll("&amp;"),
        '<' => try w.writeAll("&lt;"),
        '>' => try w.writeAll("&gt;"),
        '"' => try w.writeAll("&quot;"),
        else => try w.writeByte(c),
    };
}

/// The Markdown that `docs/` uses: headings, paragraphs, flat lists, tables,
/// code, and pictures on a line of their own.
fn writeMarkdown(arena: Allocator, w: *Writer, markdown: []const u8, context: Context) !void {
    var lines = std.mem.splitScalar(u8, markdown, '\n');
    while (lines.next()) |line| {
        if (line.len == 0) continue;
        if (std.mem.startsWith(u8, line, "```")) {
            const start = lines.index orelse return error.UnclosedCode;
            const end = std.mem.indexOfPos(u8, markdown, start -| 1, "\n```") orelse return error.UnclosedCode;
            const code = markdown[start..@max(start, end)];
            try w.writeAll("<pre><code>");
            if (std.mem.eql(u8, line, "```zig")) try writeZig(arena, w, code, context) else try escape(w, code);
            try w.writeAll("</code></pre>\n");
            lines.index = end + 1;
            _ = lines.next();
        } else if (std.mem.startsWith(u8, line, "#")) {
            const level = std.mem.indexOfNone(u8, line, "#") orelse return error.EmptyHeading;
            const text = std.mem.trim(u8, line[level..], " ");
            try w.print("<h{d} id=\"{s}\">", .{ level, try slug(arena, text) });
            try writeInline(w, text, context);
            try w.print("</h{d}>\n", .{level});
        } else if (std.mem.startsWith(u8, line, "![")) {
            const close = std.mem.indexOf(u8, line, "](") orelse return error.BadPicture;
            try w.writeAll("<p class=\"shot\"><img src=\"");
            try writeAddress(w, line[close + 2 .. line.len - 1], context);
            try w.writeAll("\" alt=\"");
            try escape(w, line[2..close]);
            try w.writeAll(" in a terminal\"></p>\n");
        } else if (std.mem.startsWith(u8, line, "- ")) {
            try w.writeAll("<ul>\n<li>");
            try writeInline(w, line[2..], context);
            while (lines.peek()) |more| {
                if (!std.mem.startsWith(u8, more, "- ")) break;
                try w.writeAll("</li>\n<li>");
                try writeInline(w, lines.next().?[2..], context);
            }
            try w.writeAll("</li>\n</ul>\n");
        } else if (line[0] == '|') {
            try w.writeAll("<div class=\"table\"><table>\n<thead>");
            try writeRow(w, line, "th", context);
            // The line of dashes.
            _ = lines.next();
            try w.writeAll("</thead>\n<tbody>\n");
            while (lines.peek()) |more| {
                if (!std.mem.startsWith(u8, more, "|")) break;
                try writeRow(w, lines.next().?, "td", context);
            }
            try w.writeAll("</tbody>\n</table></div>\n");
        } else {
            // Code or a link can go on in the next line.
            var text: std.ArrayList(u8) = .empty;
            try text.appendSlice(arena, line);
            while (lines.peek()) |more| {
                if (more.len == 0) break;
                try text.append(arena, '\n');
                try text.appendSlice(arena, lines.next().?);
            }
            try w.writeAll("<p>");
            try writeInline(w, text.items, context);
            try w.writeAll("</p>\n");
        }
    }
}

fn writeRow(w: *Writer, line: []const u8, tag: []const u8, context: Context) !void {
    try w.writeAll("<tr>");
    var cells = std.mem.splitScalar(u8, std.mem.trim(u8, line, "| "), '|');
    while (cells.next()) |cell| {
        try w.print("<{s}>", .{tag});
        try writeInline(w, std.mem.trim(u8, cell, " "), context);
        try w.print("</{s}>", .{tag});
    }
    try w.writeAll("</tr>\n");
}

/// Code, links and bold. A name of a widget in code links to its page.
fn writeInline(w: *Writer, text: []const u8, context: Context) !void {
    var i: usize = 0;
    while (i < text.len) {
        const rest = text[i..];
        if (rest[0] == '`') {
            if (std.mem.indexOfScalarPos(u8, rest, 1, '`')) |end| {
                const code = rest[1..end];
                const target = if (context.links) widgetNamed(code, context) else null;
                if (target) |name| try openWidgetLink(w, name, context);
                try w.writeAll("<code>");
                try escape(w, code);
                try w.writeAll("</code>");
                if (target != null) try w.writeAll("</a>");
                i += end + 1;
                continue;
            }
        } else if (rest[0] == '[') link: {
            const close = std.mem.indexOf(u8, rest, "](") orelse break :link;
            const end = std.mem.indexOfScalarPos(u8, rest, close, ')') orelse break :link;
            try w.writeAll("<a href=\"");
            try writeAddress(w, rest[close + 2 .. end], context);
            try w.writeAll("\">");
            var inside = context;
            inside.links = false;
            try writeInline(w, rest[1..close], inside);
            try w.writeAll("</a>");
            i += end + 1;
            continue;
        } else if (std.mem.startsWith(u8, rest, "**")) {
            if (std.mem.indexOfPos(u8, rest, 2, "**")) |end| {
                try w.writeAll("<strong>");
                try writeInline(w, rest[2..end], context);
                try w.writeAll("</strong>");
                i += end + 2;
                continue;
            }
        }
        try escape(w, rest[0..1]);
        i += 1;
    }
}

/// The sample that shows `name`, where `FormOf` is shown by `Form`.
fn widgetNamed(name: []const u8, context: Context) ?[]const u8 {
    for (samples.all) |sample| {
        const same = std.mem.eql(u8, name, sample.name) or
            (std.mem.endsWith(u8, name, "Of") and std.mem.eql(u8, name[0 .. name.len - 2], sample.name));
        if (same) return if (std.mem.eql(u8, sample.name, context.widget)) null else sample.name;
    }
    return null;
}

fn openWidgetLink(w: *Writer, name: []const u8, context: Context) !void {
    var scratch: [64]u8 = undefined;
    try w.print("<a href=\"{s}widgets/{s}.html\">", .{ context.root, samples.snakeCase(name, &scratch) });
}

/// Turns a link between the files of the repository into one of the site.
fn writeAddress(w: *Writer, address: []const u8, context: Context) !void {
    if (std.mem.startsWith(u8, address, "https://") or address[0] == '#') return escape(w, address);
    if (std.mem.startsWith(u8, address, "../screenshots/")) return w.print("{s}{s}", .{ context.root, address[3..] });
    if (std.mem.startsWith(u8, address, "../../")) return w.print(repository ++ "/blob/main/{s}", .{address[6..]});
    const hash = std.mem.indexOfScalar(u8, address, '#') orelse address.len;
    const file = if (std.mem.startsWith(u8, address, "docs/")) address[5..hash] else address[0..hash];
    if (std.mem.eql(u8, file, "WIDGETS.md")) return w.print("{s}index.html", .{context.root});
    for (articles) |article| {
        if (!std.mem.eql(u8, std.fs.path.basenamePosix(article.source), file)) continue;
        return w.print("{s}{s}{s}", .{ context.root, article.path, address[hash..] });
    }
    return w.print(repository ++ "/blob/main/docs/{s}", .{address[if (std.mem.startsWith(u8, address, "docs/")) 5 else 0..]});
}

/// Zig in color, with links to the other widgets it names.
fn writeZig(arena: Allocator, w: *Writer, code: []const u8, context: Context) !void {
    const source = try arena.dupeZ(u8, code);
    var tokens: std.zig.Tokenizer = .init(source);
    var at: usize = 0;
    while (true) {
        const token = tokens.next();
        // The tokenizer passes over comments.
        const gap = source[at..token.loc.start];
        const comment = std.mem.indexOf(u8, gap, "//") orelse gap.len;
        try w.writeAll(gap[0..comment]);
        if (comment < gap.len) try writeSpan(w, "comment", gap[comment..]);
        if (token.tag == .eof) return;
        at = token.loc.end;

        const text = source[token.loc.start..token.loc.end];
        switch (token.tag) {
            .doc_comment, .container_doc_comment => try writeSpan(w, "comment", text),
            .string_literal, .multiline_string_literal_line, .char_literal => try writeSpan(w, "string", text),
            .number_literal => try writeSpan(w, "number", text),
            .builtin => try writeSpan(w, "keyword", text),
            .identifier => if (widgetNamed(text, context)) |name| {
                try openWidgetLink(w, name, context);
                try escape(w, text);
                try w.writeAll("</a>");
            } else if (std.zig.primitives.isPrimitive(text))
                try writeSpan(w, "type", text)
            else
                try escape(w, text),
            else => if (std.zig.Token.getKeyword(text) != null) try writeSpan(w, "keyword", text) else try escape(w, text),
        }
    }
}

fn writeSpan(w: *Writer, class: []const u8, text: []const u8) !void {
    try w.print("<span class=\"{s}\">", .{class});
    try escape(w, text);
    try w.writeAll("</span>");
}

/// The sources that the compiler's reference shows, without the 17 megabytes
/// of the standard library, which every visitor would load.
fn onlyLibrary(arena: Allocator, sources: []const u8) ![]const u8 {
    var out: Writer.Allocating = .init(arena);
    var tar: std.tar.Writer = .{ .underlying_writer = &out.writer };
    var reader: std.Io.Reader = .fixed(sources);
    var name_buffer: [std.fs.max_path_bytes]u8 = undefined;
    var link_buffer: [std.fs.max_path_bytes]u8 = undefined;
    var files: std.tar.Iterator = .init(&reader, .{ .file_name_buffer = &name_buffer, .link_name_buffer = &link_buffer });
    while (try files.next()) |file| {
        if (file.kind != .file or !std.mem.startsWith(u8, file.name, "zui/")) continue;
        var data: Writer.Allocating = .init(arena);
        try files.streamRemaining(file, &data.writer);
        try tar.writeFileBytes(file.name, data.written(), .{});
    }
    if (out.written().len == 0) return error.NoSources;
    try tar.finishPedantically();
    return out.written();
}

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    const io = init.io;
    const args = try init.minimal.args.toSlice(arena);
    if (args.len != 3) return error.ExpectedOutputAndApiFolders;

    var out = try std.Io.Dir.cwd().createDirPathOpen(io, args[1], .{});
    defer out.close(io);
    for ([_][]const u8{ "widgets", "screenshots", "api" }) |folder| try out.createDirPath(io, folder);
    for (try makeFiles(arena, io)) |file| try out.writeFile(io, .{ .sub_path = file.path, .data = file.data });

    var api = try std.Io.Dir.cwd().openDir(io, args[2], .{});
    defer api.close(io);
    for ([_][]const u8{ "index.html", "main.js", "main.wasm" }) |name| {
        try out.writeFile(io, .{
            .sub_path = try std.fmt.allocPrint(arena, "api/{s}", .{name}),
            .data = try api.readFileAlloc(io, name, arena, .unlimited),
        });
    }
    const sources = try api.readFileAlloc(io, "sources.tar", arena, .unlimited);
    try out.writeFile(io, .{ .sub_path = "api/sources.tar", .data = try onlyLibrary(arena, sources) });
}

test "every widget is in one category" {
    var wrong: usize = 0;
    var total: usize = 0;
    for (categories) |category| total += category.widgets.len;
    for (samples.all) |sample| {
        var found: usize = 0;
        for (categories) |category| {
            for (category.widgets) |name| found += @intFromBool(std.mem.eql(u8, name, sample.name));
        }
        if (found == 1) continue;
        std.debug.print("{s} is in {d} categories of tools/site.zig\n", .{ sample.name, found });
        wrong += 1;
    }
    try std.testing.expectEqual(0, wrong);
    try std.testing.expectEqual(samples.all.len, total);
}

test "links within the site lead somewhere" {
    var arena_state: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const files = try makeFiles(arena, std.testing.io);
    var broken: usize = 0;
    for (files) |file| {
        if (!std.mem.endsWith(u8, file.path, ".html")) continue;
        for ([_][]const u8{ " href=\"", " src=\"" }) |attribute| {
            var at: usize = 0;
            while (std.mem.indexOfPos(u8, file.data, at, attribute)) |found| {
                const start = found + attribute.len;
                at = std.mem.indexOfScalarPos(u8, file.data, start, '"').?;
                if (try leadsSomewhere(arena, files, file, file.data[start..at])) continue;
                std.debug.print("{s} links to {s}\n", .{ file.path, file.data[start..at] });
                broken += 1;
            }
        }
    }
    try std.testing.expectEqual(0, broken);
}

fn leadsSomewhere(arena: Allocator, files: []const File, from: File, address: []const u8) !bool {
    if (std.mem.startsWith(u8, address, "https://") or std.mem.startsWith(u8, address, "data:")) return true;
    const hash = std.mem.indexOfScalar(u8, address, '#') orelse address.len;
    const folder = std.fs.path.dirnamePosix(from.path) orelse "";
    const path = if (hash == 0) from.path else try std.fs.path.resolvePosix(arena, &.{ folder, address[0..hash] });
    // Made by the compiler.
    if (std.mem.eql(u8, path, "api/index.html")) return true;
    for (files) |file| {
        if (!std.mem.eql(u8, file.path, path)) continue;
        if (hash == address.len) return true;
        const id = try std.fmt.allocPrint(arena, " id=\"{s}\"", .{address[hash + 1 ..]});
        return std.mem.indexOf(u8, file.data, id) != null;
    }
    return false;
}

fn expectMarkdown(expected: []const u8, markdown: []const u8) !void {
    var arena_state: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena_state.deinit();
    var out: Writer.Allocating = .init(arena_state.allocator());
    try writeMarkdown(arena_state.allocator(), &out.writer, markdown, .{});
    try std.testing.expectEqualStrings(expected, out.written());
}

test "markdown" {
    try expectMarkdown("<h2 id=\"a--b\">A &amp; B</h2>\n<p>one\n<strong>two</strong></p>\n", "## A & B\n\none\n**two**\n");
    try expectMarkdown("<ul>\n<li>a</li>\n<li><code>&lt;b&gt;</code></li>\n</ul>\n<p>c</p>\n", "- a\n- `<b>`\n\nc");
    try expectMarkdown("<pre><code>a &lt; b\n\nc</code></pre>\n<p>d</p>\n", "```bash\na < b\n\nc\n```\nd\n");
    try expectMarkdown("<pre><code><span class=\"keyword\">const</span> a = <span class=\"number\">1</span>; <span class=\"comment\">// b</span></code></pre>\n", "```zig\nconst a = 1; // b\n```\n");
    try expectMarkdown("<p><a href=\"guide.html#input\">guide</a> <a href=\"widgets/list.html\"><code>List</code></a></p>\n", "[guide](GUIDE.md#input) `List`\n");
}
