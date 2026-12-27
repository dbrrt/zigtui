//! Renders each built-in widget into a cell buffer and writes one JSON
//! object per widget to stdout. `tools/render_shots.py` turns those
//! frames into the screenshots in the docs.

const std = @import("std");
const zui = @import("zui");

const Buffer = zui.Buffer;
const Rect = zui.Rect;
const Style = zui.Style;

pub fn main(init: std.process.Init) !void {
    const allocator = init.arena.allocator();
    var out_buf: [64 * 1024]u8 = undefined;
    var stdout: std.Io.File.Writer = .init(.stdout(), init.io, &out_buf);
    const w = &stdout.interface;
    try shotBlock(allocator, w);
    try shotParagraph(allocator, w);
    try shotClear(allocator, w);
    try shotKeyHints(allocator, w);
    try shotList(allocator, w);
    try shotTable(allocator, w);
    try shotTree(allocator, w);
    try shotTabs(allocator, w);
    try shotScrollbar(allocator, w);
    try shotTextInput(allocator, w);
    try shotTextArea(allocator, w);
    try shotSelect(allocator, w);
    try shotNumberInput(allocator, w);
    try shotSlider(allocator, w);
    try shotCheckbox(allocator, w);
    try shotRadioGroup(allocator, w);
    try shotMultiSelect(allocator, w);
    try shotSwitch(allocator, w);
    try shotButton(allocator, w);
    try shotField(allocator, w);
    try shotDialog(allocator, w);
    try shotGauge(allocator, w);
    try shotLineGauge(allocator, w);
    try shotSparkline(allocator, w);
    try shotBarChart(allocator, w);
    try shotChart(allocator, w);
    try shotCanvas(allocator, w);
    try shotSpinner(allocator, w);
    try shotKeyMenu(allocator, w);
    try shotKeyValues(allocator, w);
    try shotBreadcrumbs(allocator, w);
    try shotPrompt(allocator, w);
    try shotAnsiText(allocator, w);
    try shotGrid(allocator, w);
    try shotStack(allocator, w);
    try shotScrollView(allocator, w);
    try shotSplitPane(allocator, w);
    try shotCollapsible(allocator, w);
    try shotAccordion(allocator, w);
    try shotCard(allocator, w);
    try shotDivider(allocator, w);
    try shotDrawer(allocator, w);
    try shotStatusBar(allocator, w);
    try shotLink(allocator, w);
    try shotBigText(allocator, w);
    try shotMarkdown(allocator, w);
    try shotCodeView(allocator, w);
    try shotDiffView(allocator, w);
    try shotJsonView(allocator, w);
    try shotHexView(allocator, w);
    try shotLogView(allocator, w);
    try shotPager(allocator, w);
    try shotBadge(allocator, w);
    try shotAlert(allocator, w);
    try shotToast(allocator, w);
    try shotPopover(allocator, w);
    try shotTooltip(allocator, w);
    try shotProgressGroup(allocator, w);
    try shotStepper(allocator, w);
    try shotSkeleton(allocator, w);
    try shotEmptyState(allocator, w);
    try shotStatTile(allocator, w);
    try shotComboBox(allocator, w);
    try shotTagInput(allocator, w);
    try shotMaskedInput(allocator, w);
    try shotPinInput(allocator, w);
    try shotSegmentedControl(allocator, w);
    try shotRating(allocator, w);
    try shotColorPicker(allocator, w);
    try shotTransferList(allocator, w);
    try shotKeyRecorder(allocator, w);
    try shotForm(allocator, w);
    try shotPaginator(allocator, w);
    try shotFilterBar(allocator, w);
    try shotDataGrid(allocator, w);
    try shotTreeTable(allocator, w);
    try shotGroupedTable(allocator, w);
    try shotPivotTable(allocator, w);
    try shotPropertyGrid(allocator, w);
    try shotMasterDetail(allocator, w);
    try shotKanban(allocator, w);
    try shotTimeline(allocator, w);
    try shotAreaChart(allocator, w);
    try shotScatterPlot(allocator, w);
    try shotHistogram(allocator, w);
    try shotHeatmap(allocator, w);
    try shotBoxPlot(allocator, w);
    try shotCandlestickChart(allocator, w);
    try shotPieChart(allocator, w);
    try shotRadarChart(allocator, w);
    try shotTreemap(allocator, w);
    try shotDialGauge(allocator, w);
    try shotCalendar(allocator, w);
    try shotDatePicker(allocator, w);
    try shotTimePicker(allocator, w);
    try shotDateRangePicker(allocator, w);
    try shotAgenda(allocator, w);
    try shotClock(allocator, w);
    try shotPathInput(allocator, w);
    try shotFileBrowser(allocator, w);
    try shotImage(allocator, w);
    try shotQrCode(allocator, w);
    try shotStatusGrid(allocator, w);
    try shotCoreMeters(allocator, w);
    try shotGanttChart(allocator, w);
    try shotTraceWaterfall(allocator, w);
    try shotFlamegraph(allocator, w);
    try shotGraphView(allocator, w);
    try shotGitGraph(allocator, w);
    try shotMergeView(allocator, w);
    try shotTerminalPane(allocator, w);
    try shotMenuBar(allocator, w);
    try shotContextMenu(allocator, w);
    try shotCommandPalette(allocator, w);
    try shotHelpOverlay(allocator, w);
    try shotViewStackOf(allocator, w);
    try shotWizard(allocator, w);
    try shotNotificationCenter(allocator, w);
    try shotSettingsView(allocator, w);
    try shotChatView(allocator, w);
    try shotDockLayout(allocator, w);

    try w.flush();
}

fn shotBlock(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 22, 5));
    defer buf.deinit();
    const block = zui.Block{
        .title = " menu ",
        .titles = &.{.{ .content = .{ .text = " 3 of 13 " }, .edge = .bottom, .alignment = .right }},
        .borders = .rounded,
        .padding = .symmetric(1, 0),
    };
    block.render(buf.area, &buf);
    (zui.Paragraph{ .content = "Ramen\nPasta\nTacos", .alignment = .left })
        .render(block.innerArea(buf.area), &buf);
    try dump(w, "block", &buf);
}

fn shotParagraph(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 28, 4));
    defer buf.deinit();
    (zui.Paragraph{
        .lines = &.{.{ .spans = &.{
            .{ .text = "A terminal UI library for " },
            .{ .text = "Zig", .style = Style.default.withFg(.yellow).withBold() },
            .{ .text = ". Widgets draw into a " },
            .{ .text = "cell buffer", .style = Style.default.withUnderline() },
            .{ .text = "." },
        } }},
        .wrap = true,
    }).render(buf.area, &buf);
    try dump(w, "paragraph", &buf);
}

fn shotClear(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 28, 6));
    defer buf.deinit();
    (zui.Paragraph{
        .content = "Ramen 12\nPasta 31\nTacos 0\nSushi 7\nPho 19\nWine 2",
    }).render(buf.area, &buf);
    (zui.Clear{}).render(Rect.init(8, 1, 14, 4), &buf);
    (zui.Block{ .title = " popup ", .borders = .plain })
        .render(Rect.init(8, 1, 14, 4), &buf);
    try dump(w, "clear", &buf);
}

fn shotKeyHints(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 36, 1));
    defer buf.deinit();
    (zui.KeyHints{
        .hints = &.{
            .{ .key = "↑↓", .description = "move" },
            .{ .key = "tab", .description = "switch" },
            .{ .key = "q", .description = "quit" },
        },
        .alignment = .center,
    }).render(buf.area, &buf);
    try dump(w, "key_hints", &buf);
}

fn shotKeyMenu(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 32, 3));
    defer buf.deinit();
    (zui.KeyMenu{
        .hints = &.{
            .{ .key = "enter", .description = "View" },
            .{ .key = "n", .description = "New" },
            .{ .key = "e", .description = "Edit" },
            .{ .key = "/", .description = "Filter" },
            .{ .key = "ctrl-d", .description = "Delete" },
        },
        .key_style = Style.default.withFg(.bright_blue).withBold(),
    }).render(buf.area, &buf);
    try dump(w, "key_menu", &buf);
}

fn shotKeyValues(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 20, 3));
    defer buf.deinit();
    (zui.KeyValues{
        .entries = &.{
            .{ .label = "Context", .value = "staging" },
            .{ .label = "User", .value = "admin" },
            .{ .label = "Orders", .value = "31" },
        },
        .label_style = Style.default.withFg(.yellow),
    }).render(buf.area, &buf);
    try dump(w, "key_values", &buf);
}

fn shotBreadcrumbs(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 28, 1));
    defer buf.deinit();
    (zui.Breadcrumbs{
        .items = &.{ "menu", "orders", "42" },
        .style = Style.default.withFg(.black).withBg(.cyan),
        .active_style = Style.default.withFg(.black).withBg(.yellow),
    }).render(buf.area, &buf);
    try dump(w, "breadcrumbs", &buf);
}

fn shotPrompt(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var input: zui.TextInput = .init(allocator);
    defer input.deinit();
    try input.setText("ord");
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 24, 7));
    defer buf.deinit();
    const area = Rect.init(0, 0, 24, 3);
    const prompt: zui.Prompt = .{ .input = &input, .suggestion = "orders", .suggestions = &.{ "orders", "ordinals" }, .selected = 0 };
    prompt.render(area, &buf);
    prompt.renderPopup(prompt.popupArea(area, buf.area), &buf);
    try dump(w, "prompt", &buf);
}

fn shotAnsiText(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 28, 3));
    defer buf.deinit();
    (zui.AnsiText{
        .content = "\x1b[32mINFO\x1b[0m  listening on :8080\n" ++
            "\x1b[33mWARN\x1b[0m  slow query\n" ++
            "\x1b[1;31mERROR\x1b[0m connection reset",
    }).render(buf.area, &buf);
    try dump(w, "ansi_text", &buf);
}

fn shotList(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 20, 6));
    defer buf.deinit();
    (zui.List{
        .entries = &.{
            .{ .content = .{ .text = "Mains" }, .kind = .heading },
            .{ .content = .{ .text = "Ramen" }, .more = &.{.{ .spans = &.{.{ .text = "pork, egg, nori", .style = Style.default.withDim() }} }} },
            .{ .content = .{ .text = "Pasta" }, .disabled = true },
            .{ .kind = .separator },
            .{ .content = .{ .text = "Tea" } },
        },
        .selected = 1,
        .selected_style = Style.default.withBold().withFg(.black).withBg(.cyan),
    }).render(buf.area, &buf);
    try dump(w, "list", &buf);
}

fn shotTable(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 28, 6));
    defer buf.deinit();
    const rows = [_][]const []const u8{
        &.{ "Ramen", "12", "¥800" },
        &.{ "Pasta", "31", "€9.50" },
        &.{ "Tacos", "0", "$3.00" },
        &.{ "Sushi", "7", "¥1200" },
    };
    (zui.Table{
        .columns = &.{
            .{ .title = "item" },
            .{ .title = "qty", .width = .{ .length = 6 }, .alignment = .right },
            .{ .title = "price", .width = .{ .length = 7 }, .alignment = .right },
        },
        .rows = &rows,
        .order = &.{ 2, 3, 0, 1 },
        .sort = .{ .column = 1 },
        .footer = &.{ "total", "50" },
        .selected = 1,
        .selected_style = Style.default.withFg(.black).withBg(.cyan),
    }).render(buf.area, &buf);
    try dump(w, "table", &buf);
}

fn shotTree(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 22, 6));
    defer buf.deinit();
    var mains = [_]zui.TreeNode{ .{ .label = "Ramen" }, .{ .label = "Pasta" }, .{ .label = "Tacos" } };
    var drinks = [_]zui.TreeNode{ .{ .label = "Tea" }, .{ .label = "Wine" } };
    var roots = [_]zui.TreeNode{
        .{ .label = "Mains", .expanded = true, .children = &mains },
        .{ .label = "Drinks", .children = &drinks },
    };
    (zui.Tree{
        .roots = &roots,
        .guides = true,
        .selected = 1,
        .selected_style = Style.default.withBold().withFg(.black).withBg(.cyan),
    }).render(buf.area, &buf);
    try dump(w, "tree", &buf);
}

fn shotTabs(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 40, 1));
    defer buf.deinit();
    (zui.Tabs{
        .titles = &.{ "Menu", "Stock", "Order", "Stats" },
        .badges = &.{ "", "", "3" },
        .selected = 1,
    }).render(buf.area, &buf);
    try dump(w, "tabs", &buf);
}

fn shotScrollbar(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 20, 6));
    defer buf.deinit();
    (zui.List{
        .items = &.{ "Ramen", "Tomato Soup", "Hamburgers", "Currywurst", "Pasta", "Sushi", "Pho", "Tacos" },
        .selected = 3,
        .offset = 2,
        .selected_style = Style.default.withBold().withFg(.black).withBg(.cyan),
    }).render(Rect.init(0, 0, 19, 6), &buf);
    (zui.Scrollbar{ .total = 8, .offset = 2, .arrows = true, .visible = 6 }).render(Rect.init(19, 0, 1, 6), &buf);
    try dump(w, "scrollbar", &buf);
}

fn shotTextInput(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 24, 1));
    defer buf.deinit();
    var input = zui.TextInput.init(allocator);
    defer input.deinit();
    try input.setText("ramen, extra egg");
    input.anchor = 7;
    input.placeholder = "what would you like?";
    input.render(buf.area, &buf);
    try dump(w, "text_input", &buf);
}

fn shotTextArea(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 24, 4));
    defer buf.deinit();
    var area = zui.TextArea.init(allocator);
    defer area.deinit();
    try area.setText("no coriander, extra broth please\nfor two");
    area.line_numbers = true;
    area.wrap = true;
    area.fit(buf.area);
    area.render(buf.area, &buf);
    try dump(w, "text_area", &buf);
}

fn shotSelect(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 22, 10));
    defer buf.deinit();
    var select = zui.Select{
        .options = &.{ "Window", "Terrace", "Bar", "Booth" },
        .selected = 1,
        .focused = true,
        .placeholder = "choose...",
        .searchable = true,
        .groups = &.{ "Quiet", "Quiet", "Lively", "Lively" },
    };
    select.openPopup();
    const field = Rect.init(0, 0, 22, 1);
    select.render(field, &buf);
    select.renderPopup(select.popupArea(field, buf.area), &buf);
    try dump(w, "select", &buf);
}

fn shotNumberInput(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 12, 1));
    defer buf.deinit();
    (zui.NumberInput{ .value = 1250, .max = 9999, .decimals = 2, .prefix = "$", .focused = true })
        .render(buf.area, &buf);
    try dump(w, "number_input", &buf);
}

fn shotSlider(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 28, 3));
    defer buf.deinit();
    (zui.Slider{ .value = 10, .min = 0, .max = 30, .suffix = "%", .focused = true })
        .render(Rect.init(0, 0, 28, 1), &buf);
    (zui.Slider{ .value = 12, .high = 20, .max = 24, .suffix = "h", .ticks = &.{
        .{ .value = 0, .label = "0" }, .{ .value = 12, .label = "noon" }, .{ .value = 24, .label = "24" },
    } }).render(Rect.init(0, 1, 28, 2), &buf);
    try dump(w, "slider", &buf);
}

fn shotCheckbox(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 20, 3));
    defer buf.deinit();
    (zui.Checkbox{ .label = "Show prices", .checked = true })
        .render(Rect.init(0, 0, 20, 1), &buf);
    (zui.Checkbox{ .label = "Vegetarian only", .focused = true })
        .render(Rect.init(0, 1, 20, 1), &buf);
    (zui.Checkbox{ .label = "Allergens", .mixed = true })
        .render(Rect.init(0, 2, 20, 1), &buf);
    try dump(w, "checkbox", &buf);
}

fn shotRadioGroup(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 16, 3));
    defer buf.deinit();
    (zui.RadioGroup{
        .options = &.{ "small", "regular", "large" },
        .selected = 1,
        .focused = true,
    }).render(buf.area, &buf);
    try dump(w, "radio_group", &buf);
}

fn shotMultiSelect(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 20, 4));
    defer buf.deinit();
    var checked = [_]bool{ true, false, true, false };
    (zui.MultiSelect{
        .options = &.{ "Ramen", "Pasta", "Tacos", "Pho" },
        .checked = &checked,
        .cursor = 1,
        .focused = true,
    }).render(buf.area, &buf);
    try dump(w, "multi_select", &buf);
}

fn shotSwitch(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 22, 2));
    defer buf.deinit();
    (zui.Switch{ .on = true, .label = "Newsletter", .focused = true })
        .render(Rect.init(0, 0, 22, 1), &buf);
    (zui.Switch{ .on = false, .label = "SMS alerts" })
        .render(Rect.init(0, 1, 22, 1), &buf);
    try dump(w, "switch", &buf);
}

fn shotButton(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 32, 1));
    defer buf.deinit();
    const book = zui.Button{ .label = "Book", .focused = true };
    book.render(Rect.init(0, 0, book.width(), 1), &buf);
    const send = zui.Button{ .label = "Send", .busy = true };
    send.render(Rect.init(book.width() + 1, 0, send.width(), 1), &buf);
    const cancel = zui.Button{ .label = "Cancel", .variant = .danger };
    cancel.render(Rect.init(book.width() + send.width() + 2, 0, cancel.width(), 1), &buf);
    try dump(w, "button", &buf);
}

fn shotField(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 28, 2));
    defer buf.deinit();
    const field = zui.Field{
        .label = "Name",
        .required = true,
        .label_width = 9,
        .error_message = "Required",
        .count = 0,
        .max_count = 40,
    };
    field.render(buf.area, &buf);
    var input = zui.TextInput.init(allocator);
    defer input.deinit();
    input.placeholder = "your name";
    input.focused = true;
    input.render(field.inputArea(buf.area), &buf);
    try dump(w, "field", &buf);
}

fn shotDialog(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 36, 9));
    defer buf.deinit();
    (zui.Paragraph{ .content = "Menu\nRamen\nPasta\nTacos\nSushi\nPho\nWine\nTea\nCoffee" })
        .render(buf.area, &buf);
    (zui.Clear{ .dim = true }).render(buf.area, &buf);
    (zui.Dialog{
        .title = " Quit ",
        .message = "Leave without ordering?",
        .buttons = &.{ "Yes", "No" },
        .selected = 1,
    }).render(zui.centered(buf.area, 32, 7), &buf);
    try dump(w, "dialog", &buf);
}

fn shotGauge(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 24, 3));
    defer buf.deinit();
    (zui.Gauge{ .ratio = 0.68, .label = "68%" }).render(Rect.init(0, 0, 24, 1), &buf);
    (zui.Gauge{
        .ratio = 0.9,
        .segments = 8,
        .thresholds = &.{.{ .from = 0.8, .style = Style.default.withBg(.red) }},
    }).render(Rect.init(0, 2, 24, 1), &buf);
    try dump(w, "gauge", &buf);
}

fn shotLineGauge(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 28, 1));
    defer buf.deinit();
    (zui.LineGauge{
        .ratio = 0.68,
        .show_percentage = true,
        .filled_style = Style.default.withFg(.green),
    }).render(buf.area, &buf);
    try dump(w, "line_gauge", &buf);
}

fn shotSparkline(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 16, 3));
    defer buf.deinit();
    const covers = [_]u64{ 2, 5, 9, 14, 22, 30, 27, 19, 12, 25, 34, 41, 38, 26, 15, 8 };
    (zui.Sparkline{
        .data = &covers,
        .style = Style.default.withFg(.green),
        .thresholds = &.{.{ .from = 30, .style = Style.default.withFg(.yellow) }},
    }).render(buf.area, &buf);
    try dump(w, "sparkline", &buf);
}

fn shotBarChart(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 28, 4));
    defer buf.deinit();
    (zui.BarChart{
        .bars = &.{
            .{ .label = "Ramen", .value = 42 },
            .{ .label = "Pasta", .value = 31 },
            .{ .label = "Tacos", .value = -17, .style = Style.default.withFg(.red) },
        },
        .show_axis = true,
        .bar_style = Style.default.withFg(.yellow),
        .bar_gap = 0,
    }).render(buf.area, &buf);
    try dump(w, "bar_chart", &buf);
}

fn shotChart(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 32, 9));
    defer buf.deinit();
    var lunch: [48]f64 = undefined;
    var dinner: [48]f64 = undefined;
    for (&lunch, &dinner, 0..) |*a, *b, i| {
        const t = @as(f64, @floatFromInt(i)) * 0.14;
        a.* = 30 + 22 * @sin(t) + 6 * @sin(t * 2.7);
        b.* = 34 - 20 * @cos(t * 0.8);
    }
    (zui.Chart{
        .datasets = &.{
            .{ .name = "lunch", .values = &lunch, .style = Style.default.withFg(.cyan) },
            .{ .name = "dinner", .values = &dinner, .style = Style.default.withFg(.yellow) },
        },
        .x_axis = .{ .labels = &.{ "Mon", "Wed", "Fri", "Sun" } },
        .y_axis = .{ .bounds = .{ 0, 80 } },
        .legend = true,
    }).render(buf.area, &buf);
    try dump(w, "chart", &buf);
}

fn shotCanvas(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 28, 8));
    defer buf.deinit();
    var canvas = zui.Canvas.init(&buf, buf.area);
    canvas.style = Style.default.withFg(.cyan);
    // A dot is about square, so equal units keep circles round.
    canvas.x_bounds = .{ 0, 56 };
    canvas.y_bounds = .{ 0, 32 };
    canvas.circle(14, 16, 12);
    canvas.fillCircle(14, 16, 5);
    canvas.style = Style.default.withFg(.yellow);
    canvas.rect(32, 6, 52, 26);
    canvas.line(32, 6, 52, 26);
    canvas.text(34, 29, "canvas", .{});
    try dump(w, "canvas", &buf);
}

fn shotSpinner(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 18, 3));
    defer buf.deinit();
    (zui.Spinner{ .label = "test", .elapsed_ms = 65_000 }).render(Rect.init(0, 0, 18, 1), &buf);
    (zui.Spinner{ .label = "build", .elapsed_ms = 4_000, .state = .success }).render(Rect.init(0, 1, 18, 1), &buf);
    (zui.Spinner{ .label = "deploy", .state = .failure }).render(Rect.init(0, 2, 18, 1), &buf);
    try dump(w, "spinner", &buf);
}

fn shotGrid(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 28, 7));
    defer buf.deinit();
    const grid: zui.Grid = .{
        .columns = &.{ .{ .length = 9 }, .fill, .fill },
        .rows = &.{ .{ .length = 3 }, .fill },
        .overlap = 1,
    };
    const at = grid.named(enum { side, head, a, b }, buf.area, &.{ &.{ .side, .head, .head }, &.{ .side, .a, .b } });
    for ([_]Rect{ at.get(.side), at.get(.head), at.get(.a), at.get(.b) }, [_][]const u8{ "side", "head", "a", "b" }) |area, name| {
        const block: zui.Block = .{ .borders = .rounded, .join = true };
        block.render(area, &buf);
        (zui.Paragraph{ .content = name, .alignment = .center }).render(block.innerArea(area), &buf);
    }
    try dump(w, "grid", &buf);
}

fn shotStack(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 28, 3));
    defer buf.deinit();
    const labels = [_][]const u8{ "Ramen", "Pasta", "Tacos", "Pho", "Sushi", "Curry" };
    var sizes: [labels.len]zui.Size = undefined;
    for (labels, &sizes) |label, *size| size.* = .{ .width = @intCast(label.len + 2), .height = 1 };
    var areas: [labels.len]Rect = undefined;
    const stack: zui.Stack = .{ .wrap = true, .gap = 1, .line_gap = 1 };
    for (stack.place(&areas, buf.area, &sizes), labels) |area, label| {
        buf.fill(area, " ", Style.default.withBg(.blue));
        _ = buf.setString(area.x + 1, area.y, label, area.width, Style.default.withFg(.bright_white).withBg(.blue));
    }
    try dump(w, "stack", &buf);
}

fn shotScrollView(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 28, 6));
    defer buf.deinit();
    var page = try Buffer.init(allocator, Rect.init(0, 0, 48, 14));
    defer page.deinit();
    (zui.BarChart{ .bars = &.{
        .{ .label = "Ramen", .value = 42 }, .{ .label = "Pasta", .value = 31 }, .{ .label = "Tacos", .value = 17 },
        .{ .label = "Pho", .value = 24 },   .{ .label = "Sushi", .value = 38 }, .{ .label = "Curry", .value = 12 },
    }, .bar_style = Style.default.withFg(.yellow) }).render(page.area, &page);
    (zui.ScrollView{ .content = &page, .y = 2 }).render(buf.area, &buf);
    try dump(w, "scroll_view", &buf);
}

fn shotSplitPane(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 28, 5));
    defer buf.deinit();
    const split: zui.SplitPane = .{ .ratio = 0.35, .focused = true };
    const panes = split.panes(buf.area);
    split.render(buf.area, &buf);
    (zui.List{ .items = &.{ "Mains", "Drinks", "Sweets" }, .selected = 0 }).render(panes.first, &buf);
    (zui.Paragraph{ .content = "Ramen\nPasta\nTacos\nPho" }).render(panes.second, &buf);
    try dump(w, "split_pane", &buf);
}

fn shotCollapsible(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 24, 4));
    defer buf.deinit();
    const open: zui.Collapsible = .{ .title = .{ .text = "Allergens" }, .expanded = true, .focused = true };
    open.render(buf.area, &buf);
    (zui.Paragraph{ .content = "egg\nwheat" }).render(open.bodyArea(buf.area), &buf);
    (zui.Collapsible{ .title = .{ .text = "Nutrition" } }).render(Rect.init(0, 3, 24, 1), &buf);
    try dump(w, "collapsible", &buf);
}

fn shotAccordion(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 24, 6));
    defer buf.deinit();
    var flags = [_]bool{ false, true, false };
    const accordion: zui.Accordion = .{
        .sections = &.{ .{ .title = .{ .text = "Mains" } }, .{ .title = .{ .text = "Drinks" } }, .{ .title = .{ .text = "Sweets" } } },
        .open = &flags,
        .cursor = 1,
        .focused = true,
    };
    accordion.render(buf.area, &buf);
    (zui.Paragraph{ .content = "Tea\nWine\nLemonade" }).render(accordion.bodyArea(1, buf.area), &buf);
    try dump(w, "accordion", &buf);
}

fn shotCard(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 24, 8));
    defer buf.deinit();
    const card: zui.Card = .{
        .header = .{ .text = "Order 42" },
        .extra = .{ .text = "19:04" },
        .footer = .{ .text = "table 7" },
    };
    card.render(buf.area, &buf);
    (zui.Paragraph{ .content = "2 Ramen\n1 Tea" }).render(card.bodyArea(buf.area), &buf);
    try dump(w, "card", &buf);
}

fn shotDivider(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 24, 3));
    defer buf.deinit();
    (zui.Divider{}).render(Rect.init(0, 0, 24, 1), &buf);
    (zui.Divider{ .label = .{ .text = "or" } }).render(Rect.init(0, 1, 24, 1), &buf);
    (zui.Divider{ .label = .{ .text = "today" }, .alignment = .left, .symbol = "┄" }).render(Rect.init(0, 2, 24, 1), &buf);
    try dump(w, "divider", &buf);
}

fn shotDrawer(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 28, 6));
    defer buf.deinit();
    (zui.Paragraph{ .content = "Menu\nRamen\nPasta\nTacos\nSushi\nPho" }).render(buf.area, &buf);
    (zui.Clear{ .dim = true }).render(buf.area, &buf);
    const drawer: zui.Drawer = .{ .open = true, .edge = .right, .size = .{ .length = 14 }, .title = " Cart" };
    const panel = drawer.place(buf.area);
    drawer.render(panel, &buf);
    (zui.Paragraph{ .content = " 2 Ramen\n 1 Tea" }).render(drawer.bodyArea(panel), &buf);
    try dump(w, "drawer", &buf);
}

fn shotStatusBar(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 40, 1));
    defer buf.deinit();
    (zui.StatusBar{
        .left = &.{ .{ .content = .{ .text = "OPEN" }, .style = Style.default.withBold() }, .{ .content = .{ .text = "table 7" } } },
        .center = &.{.{ .content = .{ .text = "3 orders" } }},
        .right = &.{.{ .content = .{ .text = "19:04" } }},
    }).render(buf.area, &buf);
    try dump(w, "status_bar", &buf);
}

fn shotLink(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 24, 2));
    defer buf.deinit();
    _ = buf.setString(0, 0, "Read the ", 24, .{});
    (zui.Link{ .url = "https://ziglang.org", .label = .{ .text = "Zig docs" } }).render(Rect.init(9, 0, 15, 1), &buf);
    (zui.Link{ .url = "https://ziglang.org" }).render(Rect.init(0, 1, 24, 1), &buf);
    try dump(w, "link", &buf);
}

fn shotBigText(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 28, 3));
    defer buf.deinit();
    (zui.BigText{ .content = "19:04", .style = Style.default.withFg(.cyan), .alignment = .center }).render(buf.area, &buf);
    try dump(w, "big_text", &buf);
}

fn shotMarkdown(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 32, 14));
    defer buf.deinit();
    (zui.Markdown{ .content =
        \\# Ramen
        \\A **rich** broth with *fresh* noodles. See the [menu](https://example.com).
        \\
        \\- [x] pork
        \\- [ ] egg
        \\
        \\```zig
        \\const n: u8 = 2;
        \\```
        \\
        \\| Size | Price |
        \\| --- | ---: |
        \\| small | 9 |
        \\| large | 12 |
    }).render(buf.area, &buf);
    try dump(w, "markdown", &buf);
}

fn shotCodeView(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 36, 6));
    defer buf.deinit();
    (zui.CodeView{
        .content = "pub fn total(items: []const Item) u32 {\n    var sum: u32 = 0;\n    for (items) |item| sum += item.price;\n    // Tip not included.\n    return sum;\n}\n",
        .language = &zui.syntax.zig,
        .markers = &.{.{ .line = 3, .style = Style.default.withFg(.red) }},
        .highlighted = .{ 3, 3 },
        .highlighted_line_style = Style.default.withBg(.{ .indexed = 236 }),
    }).render(buf.area, &buf);
    try dump(w, "code_view", &buf);
}

fn shotDiffView(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 40, 6));
    defer buf.deinit();
    (zui.DiffView{ .content =
        \\@@ -4,4 +4,5 @@ fn menu
        \\ .{ "Tea", 3 },
        \\-.{ "Ramen", 12 },
        \\+.{ "Ramen", 14 },
        \\+.{ "Pho", 11 },
        \\ .{ "Tacos", 9 },
        \\ .{ "Wine", 6 },
        \\
    }).render(buf.area, &buf);
    try dump(w, "diff_view", &buf);
}

fn shotJsonView(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 28, 7));
    defer buf.deinit();
    (zui.JsonView{
        .content = "{\"id\": 42, \"paid\": true, \"items\": [{\"dish\": \"Ramen\", \"count\": 2}, {}], \"table\": {\"number\": 7}}",
        .open_depth = 3,
        .selected = 5,
    }).render(buf.area, &buf);
    try dump(w, "json_view", &buf);
}

fn shotHexView(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 45, 4));
    defer buf.deinit();
    (zui.HexView{ .content = "\x7fELF\x02\x01\x01\x00Ramen, Pasta\x00Tacos\x00\xff\xfe", .cursor = 8 }).render(buf.area, &buf);
    try dump(w, "hex_view", &buf);
}

fn shotLogView(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 34, 5));
    defer buf.deinit();
    var bytes: [512]u8 = undefined;
    var entries: [16]zui.LogEntry = undefined;
    var ring: zui.LogRing = .{ .bytes = &bytes, .entries = &entries };
    ring.push(.info, "order 41 paid");
    ring.push(.debug, "kitchen queue: 3");
    ring.push(.warn, "order 42 is late");
    ring.push(.err, "order 43: no more noodles");
    var log: zui.LogView = .{ .ring = &ring };
    for ("order") |c| _ = log.filter.handleKey(.{ .code = .{ .char = c } });
    log.render(buf.area, &buf);
    try dump(w, "log_view", &buf);
}

fn shotPager(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 34, 6));
    defer buf.deinit();
    var pager: zui.Pager = .{
        .content = "Ramen is a noodle soup.\nIt has broth, noodles, a sauce\nand toppings.\n\nThe noodles are made of wheat.\nTsukemen has cold noodles.\nAbura soba has no soup.\n",
        .title = "ramen.txt",
    };
    for ("noodles") |c| _ = pager.search.handleKey(.{ .code = .{ .char = c } });
    pager.render(buf.area, &buf);
    try dump(w, "pager", &buf);
}

fn shotBadge(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 34, 1));
    defer buf.deinit();
    var x: u16 = 0;
    for ([_]zui.Badge{
        .{ .label = "open", .level = .success },
        .{ .label = "late", .count = 3, .level = .danger },
        .{ .label = "draft" },
        .{ .label = "v0.1", .variant = .outline, .level = .info },
    }) |badge| {
        badge.render(Rect.init(x, 0, badge.width(), 1), &buf);
        x += badge.width() + 1;
    }
    try dump(w, "badge", &buf);
}

fn shotAlert(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 34, 4));
    defer buf.deinit();
    (zui.Alert{
        .title = "The kitchen closes soon",
        .message = .{ .text = "Last orders are at 21:30." },
        .level = .warning,
        .dismissible = true,
    }).render(Rect.init(0, 0, 34, 4), &buf);
    try dump(w, "alert", &buf);
}

fn shotToast(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 32, 7));
    defer buf.deinit();
    (zui.Paragraph{ .content = "Menu\nRamen\nPasta\nTacos\nSushi\nPho\nWine" }).render(buf.area, &buf);
    var toast: zui.Toast = .{};
    toast.push(.success, "Order sent");
    toast.push(.danger, "No more noodles");
    toast.render(buf.area, &buf);
    try dump(w, "toast", &buf);
}

fn shotPopover(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 28, 6));
    defer buf.deinit();
    const button = Rect.init(1, 0, 11, 1);
    (zui.Button{ .label = "Sort by" }).render(button, &buf);
    const popover: zui.Popover = .{ .anchor = button, .size = .{ .width = 14, .height = 3 } };
    const place = popover.place(buf.area);
    popover.render(place, &buf);
    (zui.List{ .items = &.{ "Name", "Price", "Rating" }, .selected = 1 }).render(popover.bodyArea(place), &buf);
    try dump(w, "popover", &buf);
}

fn shotTooltip(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 30, 3));
    defer buf.deinit();
    _ = buf.setString(2, 2, "Extras: egg, nori", 28, .{});
    (zui.Tooltip{ .anchor = Rect.init(10, 2, 9, 1), .content = .{ .text = "Up to four" } }).render(buf.area, &buf);
    try dump(w, "tooltip", &buf);
}

fn shotProgressGroup(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 44, 4));
    defer buf.deinit();
    (zui.ProgressGroup{
        .tasks = &.{
            .{ .label = "base.tar", .done = 48 << 20, .total = 48 << 20, .state = .success },
            .{ .label = "fonts.tar", .done = 9 << 20, .total = 20 << 20 },
            .{ .label = "docs.tar", .total = 12 << 20, .state = .waiting },
        },
        .unit = .bytes,
        .elapsed_ms = 12_000,
    }).render(buf.area, &buf);
    try dump(w, "progress_group", &buf);
}

fn shotStepper(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 34, 6));
    defer buf.deinit();
    const steps = [_]zui.Step{ .{ .label = "Cart" }, .{ .label = "Pay", .detail = "waiting for the card" }, .{ .label = "Eat" } };
    (zui.Stepper{ .steps = &steps, .current = 1, .direction = .vertical }).render(buf.area, &buf);
    try dump(w, "stepper", &buf);
}

fn shotSkeleton(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 28, 4));
    defer buf.deinit();
    (zui.Skeleton{ .shape = .list, .step = 14 }).render(buf.area, &buf);
    try dump(w, "skeleton", &buf);
}

fn shotEmptyState(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 28, 6));
    defer buf.deinit();
    (zui.EmptyState{
        .icon = "∅",
        .title = "No orders yet",
        .message = .{ .text = "New ones show up here." },
        .action = "Add one",
        .focused = true,
    }).render(buf.area, &buf);
    try dump(w, "empty_state", &buf);
}

fn shotStatTile(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 40, 6));
    defer buf.deinit();
    const history = [_]f64{ 3, 5, 4, 6, 8, 7, 9, 12, 11, 14, 13, 16, 15, 18 };
    (zui.StatTile{ .label = "Orders today", .value = "142", .change = 12.5, .history = &history, .big = true }).render(Rect.init(0, 0, 19, 6), &buf);
    (zui.StatTile{ .label = "Waiting time", .value = "9:30", .change = 4.2, .rising_is = .bad, .history = &history, .big = true }).render(Rect.init(21, 0, 19, 6), &buf);
    try dump(w, "stat_tile", &buf);
}

fn shotComboBox(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 24, 5));
    defer buf.deinit();
    var input: zui.TextInput = .init(allocator);
    defer input.deinit();
    try input.setText("pa");
    const field = Rect.init(0, 0, 24, 1);
    var combo: zui.ComboBox = .{ .input = &input, .options = &.{ "Ramen", "Pasta", "Tacos", "Pad thai" }, .open = true, .highlight = 1, .focused = true };
    combo.render(field, &buf);
    combo.renderPopup(combo.popupArea(field, buf.area), &buf);
    try dump(w, "combo_box", &buf);
}

fn shotTagInput(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 30, 2));
    defer buf.deinit();
    var input: zui.TextInput = .init(allocator);
    defer input.deinit();
    try input.setText("mis");
    var tags: zui.TagInput = .{ .input = &input, .focused = true };
    tags.paste("egg,nori,corn");
    tags.render(buf.area, &buf);
    try dump(w, "tag_input", &buf);
}

fn shotMaskedInput(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 24, 2));
    defer buf.deinit();
    var phone: zui.MaskedInput = .{ .pattern = "(###) ###-####" };
    phone.setText("55512");
    phone.render(Rect.init(0, 0, 24, 1), &buf);
    var date: zui.MaskedInput = .{ .pattern = "####-##-##" };
    date.setText("2027");
    date.render(Rect.init(0, 1, 24, 1), &buf);
    try dump(w, "masked_input", &buf);
}

fn shotPinInput(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 25, 3));
    defer buf.deinit();
    var pin: zui.PinInput = .{ .group = 3, .focused = true };
    pin.paste("190");
    pin.render(buf.area, &buf);
    try dump(w, "pin_input", &buf);
}

fn shotSegmentedControl(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 28, 1));
    defer buf.deinit();
    (zui.SegmentedControl{ .options = &.{ "Small", "Medium", "Large" }, .selected = 1, .focused = true }).render(buf.area, &buf);
    try dump(w, "segmented_control", &buf);
}

fn shotRating(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 24, 1));
    defer buf.deinit();
    (zui.Rating{ .value = 4, .label = " 4 of 5" }).render(buf.area, &buf);
    try dump(w, "rating", &buf);
}

fn shotColorPicker(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 28, 6));
    defer buf.deinit();
    (zui.ColorPicker{ .value = .{ .r = 245, .g = 158, .b = 11 }, .cursor = 10, .focused = true }).render(buf.area, &buf);
    try dump(w, "color_picker", &buf);
}

fn shotTransferList(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 38, 6));
    defer buf.deinit();
    var chosen = [_]bool{ false, true, false, true, false };
    (zui.TransferList{ .items = &.{ "Egg", "Nori", "Corn", "Miso", "Chili" }, .chosen = &chosen, .cursors = .{ 1, 0 }, .focused = true }).render(buf.area, &buf);
    try dump(w, "transfer_list", &buf);
}

fn shotKeyRecorder(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 34, 2));
    defer buf.deinit();
    (zui.KeyRecorder{ .recording = true, .focused = true }).render(Rect.init(0, 0, 34, 1), &buf);
    (zui.KeyRecorder{ .value = zui.keymap.parseChord("ctrl+s"), .taken = &.{.{ .key = "ctrl+s", .name = "Save" }} }).render(Rect.init(0, 1, 34, 1), &buf);
    try dump(w, "key_recorder", &buf);
}

fn shotForm(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 30, 8));
    defer buf.deinit();
    const Order = zui.FormOf(enum { name, email, send });
    var form: Order = .{ .fields = .init(.{
        .name = .{ .label = "Name", .required = true },
        .email = .{ .label = "Email", .error_message = "Not an address" },
        .send = .{},
    }) };
    form.gap = 0;
    form.focus.set(.email);
    form.place(buf.area);
    form.render(buf.area, &buf);
    const line = Style.default.withUnderline();
    for ([_]Rect{ form.inputArea(.name, buf.area), form.inputArea(.email, buf.area) }, [_][]const u8{ "Kim", "kim@home" }) |area, value| {
        buf.fill(area, " ", line);
        _ = buf.setString(area.x, area.y, value, area.width, line);
    }
    (zui.Button{ .label = "Send" }).render(form.inputArea(.send, buf.area), &buf);
    try dump(w, "form", &buf);
}

fn shotPaginator(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 42, 1));
    defer buf.deinit();
    (zui.Paginator{ .total = 195, .page_size = 10, .page = 8, .focused = true }).render(buf.area, &buf);
    try dump(w, "paginator", &buf);
}

fn shotFilterBar(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 36, 1));
    defer buf.deinit();
    var input: zui.TextInput = .init(allocator);
    defer input.deinit();
    try input.setText("status:open price>10 -late cost:3");
    (zui.FilterBar{ .input = &input, .fields = &.{ "status", "price" }, .focused = true }).render(buf.area, &buf);
    try dump(w, "filter_bar", &buf);
}

fn shotDataGrid(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 30, 6));
    defer buf.deinit();
    var input: zui.TextInput = .init(allocator);
    defer input.deinit();
    const Orders = struct {
        fn commit(_: *anyopaque, _: usize, _: usize, _: []const u8) ?[]const u8 {
            return "Not a number";
        }
        fn isChanged(_: *anyopaque, row: usize, column: usize) bool {
            return row == 0 and column == 1;
        }
    };
    var grid: zui.DataGrid = .{
        .table = .{
            .columns = &.{ .{ .title = "Dish" }, .{ .title = "Count", .width = .{ .length = 7 } }, .{ .title = "Price", .width = .{ .length = 5 }, .alignment = .right } },
            .rows = &.{ &.{ "Ramen", "3", "12" }, &.{ "Tacos", "2", "9" }, &.{ "Tea", "1", "3" } },
            .selected = 1,
            .selected_column = 1,
        },
        .input = &input,
        .context = &input,
        .commit = Orders.commit,
        .isChanged = Orders.isChanged,
    };
    for ("two") |c| _ = try grid.handleKey(.{ .code = .{ .char = c } }, buf.area);
    _ = try grid.handleKey(.{ .code = .enter }, buf.area);
    grid.render(buf.area, &buf);
    try dump(w, "data_grid", &buf);
}

fn shotTreeTable(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 32, 6));
    defer buf.deinit();
    const Sizes = struct {
        fn cellAt(_: *const anyopaque, node: *const zui.TreeNode, column: usize, scratch: []u8) zui.Content {
            if (column == 2) return .{ .text = if (node.children.len > 0) "folder" else "file" };
            return .{ .text = zui.format.size(node.id, scratch) };
        }
    };
    var widgets = [_]zui.TreeNode{ .{ .label = "list.zig", .id = 18_000 }, .{ .label = "table.zig", .id = 34_000 } };
    var files = [_]zui.TreeNode{ .{ .label = "widget", .children = &widgets, .expanded = true, .id = 52_000 }, .{ .label = "root.zig", .id = 6_100 } };
    var roots = [_]zui.TreeNode{.{ .label = "src", .children = &files, .expanded = true, .id = 58_100 }};
    (zui.TreeTable{
        .tree = .{ .roots = &roots, .selected = 2 },
        .columns = &.{ .{ .title = "Name" }, .{ .title = "Size", .width = .{ .length = 8 }, .alignment = .right }, .{ .title = "Kind", .width = .{ .length = 6 } } },
        .context = &roots,
        .cellAt = Sizes.cellAt,
    }).render(buf.area, &buf);
    try dump(w, "tree_table", &buf);
}

fn shotGroupedTable(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 28, 7));
    defer buf.deinit();
    const Menu = struct {
        const rows = [_][2][]const u8{ .{ "Ramen", "12.00" }, .{ "Tacos", "9.00" }, .{ "Tea", "3.00" }, .{ "Wine", "7.00" } };
        fn cellAt(_: *const anyopaque, row: usize, column: usize, _: []u8) zui.Content {
            return .{ .text = rows[row][column] };
        }
    };
    var folded = [_]bool{ false, false, true };
    (zui.GroupedTable{
        .columns = &.{ .{ .title = "Order" }, .{ .title = "Price", .width = .{ .length = 7 }, .alignment = .right } },
        .source = .{ .context = &folded, .count = 4, .cellAt = Menu.cellAt },
        .groups = &.{
            .{ .title = "Mains", .first = 0, .count = 2, .totals = &.{ "", "21.00" } },
            .{ .title = "Drinks", .first = 2, .count = 1, .totals = &.{ "", "3.00" } },
            .{ .title = "Bar", .first = 3, .count = 1, .totals = &.{ "", "7.00" } },
        },
        .folded = &folded,
        .selected = 1,
    }).render(buf.area, &buf);
    try dump(w, "grouped_table", &buf);
}

fn shotPivotTable(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 38, 5));
    defer buf.deinit();
    (zui.PivotTable{
        .corner = "Dish",
        .rows = &.{ "Ramen", "Pasta", "Tacos" },
        .columns = &.{ "Mon", "Tue", "Wed" },
        .values = &.{ &.{ 14, 12, 19 }, &.{ 8, null, 11 }, &.{ 5, 9, 7 } },
        .label_width = 8,
        .column_width = 6,
        .selected_row = 1,
        .selected_column = 2,
        .focused = true,
    }).render(buf.area, &buf);
    try dump(w, "pivot_table", &buf);
}

fn shotPropertyGrid(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 32, 7));
    defer buf.deinit();
    var name: zui.TextInput = .init(allocator);
    defer name.deinit();
    try name.setText("Kim");
    var window = true;
    var seats: i64 = 4;
    var menu: usize = 1;
    (zui.PropertyGrid{
        .properties = &.{
            .{ .name = "Booking", .value = .heading },
            .{ .name = "Name", .value = .{ .text = &name } },
            .{ .name = "Seats", .value = .{ .number = .{ .value = &seats, .min = 1, .max = 12 } }, .help = "Left and Right change it" },
            .{ .name = "By the window", .value = .{ .flag = &window } },
            .{ .name = "Menu", .value = .{ .choice = .{ .selected = &menu, .options = &.{ "lunch", "dinner" } } } },
            .{ .name = "Number", .value = .{ .fixed = "42" } },
        },
        .selected = 2,
        .focused = true,
    }).render(buf.area, &buf);
    try dump(w, "property_grid", &buf);
}

fn shotMasterDetail(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 34, 5));
    defer buf.deinit();
    const view: zui.MasterDetail = .{ .min_width = 30 };
    const at = view.areas(buf.area);
    view.render(buf.area, &buf);
    (zui.List{ .items = &.{ "Order 41", "Order 42", "Order 43" }, .selected = 1 }).render(at.master, &buf);
    (zui.KeyValues{ .entries = &.{ .{ .label = "Table", .value = "7" }, .{ .label = "Items", .value = "2 Ramen, Tea" }, .{ .label = "State", .value = "cooking" } } }).render(at.detail, &buf);
    try dump(w, "master_detail", &buf);
}

fn shotKanban(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 40, 9));
    defer buf.deinit();
    var cards = [_]zui.KanbanCard{
        .{ .title = "Order 43", .detail = "table 2" },
        .{ .title = "Order 44", .detail = "take away" },
        .{ .title = "Order 42", .detail = "table 7", .column = 1 },
        .{ .title = "Order 40", .detail = "table 1", .column = 2 },
    };
    (zui.Kanban{ .columns = &.{ "New", "Cooking", "Done" }, .cards = &cards, .selected = 2, .column = 1, .focused = true }).render(buf.area, &buf);
    try dump(w, "kanban", &buf);
}

fn shotTimeline(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 32, 7));
    defer buf.deinit();
    (zui.Timeline{ .events = &.{
        .{ .time = "19:04", .title = .{ .text = "Order sent" }, .detail = .{ .text = "2 Ramen and a tea" }, .level = .info },
        .{ .time = "19:09", .title = .{ .text = "Out of noodles" }, .detail = .{ .text = "Swapped for udon" }, .level = .warning },
        .{ .time = "19:21", .title = .{ .text = "Served" }, .level = .success },
        .{ .time = "19:58", .title = .{ .text = "Paid" }, .level = .success },
    } }).render(buf.area, &buf);
    try dump(w, "timeline", &buf);
}

fn shotAreaChart(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 40, 9));
    defer buf.deinit();
    (zui.AreaChart{
        .datasets = &.{ .{ .name = "Ramen", .values = &.{ 4, 7, 5, 9, 12, 8, 10 } }, .{ .name = "Tacos", .values = &.{ 3, 4, 6, 5, 4, 7, 6 } }, .{ .name = "Tea", .values = &.{ 1, 2, 2, 4, 3, 3, 1 } } },
        .stacked = true,
        .y_bounds = .{ 0, 25 },
        .x_axis = .{ .labels = &.{ "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" } },
        .y_axis = .{},
        .legend = true,
    }).render(buf.area, &buf);
    try dump(w, "area_chart", &buf);
}

fn shotScatterPlot(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 40, 9));
    defer buf.deinit();
    (zui.ScatterPlot{
        .groups = &.{
            .{ .name = "Lunch", .points = &.{ .{ 8, 12 }, .{ 11, 10 }, .{ 13, 15 }, .{ 15, 14 }, .{ 18, 19 }, .{ 20, 17 } } },
            .{ .name = "Dinner", .points = &.{ .{ 14, 26 }, .{ 19, 31 }, .{ 24, 29 }, .{ 27, 36 }, .{ 32, 41 }, .{ 35, 38 } }, .symbol = "▲" },
        },
        .x_axis = .{ .bounds = .{ 0, 50 }, .title = "min" },
        .y_axis = .{ .bounds = .{ 0, 50 } },
        .legend = true,
    }).render(buf.area, &buf);
    try dump(w, "scatter_plot", &buf);
}

fn shotHistogram(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 40, 8));
    defer buf.deinit();
    var bins = [_]u64{ 1, 2, 4, 9, 14, 17, 15, 11, 8, 5, 3, 1, 1 };
    (zui.Histogram{ .bins = &bins, .bounds = .{ 0, 26 }, .x_axis = .{ .title = "min" }, .y_axis = .{} }).render(buf.area, &buf);
    try dump(w, "histogram", &buf);
}

fn shotHeatmap(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 41, 5));
    defer buf.deinit();
    (zui.Heatmap{
        .values = &.{ &.{ 2, 5, 14, 9, 4, 12 }, &.{ 1, 6, 12, 7, 5, 16 }, &.{ 3, 9, 19, 12, 8, 24 } },
        .row_labels = &.{ "Thu", "Fri", "Sat" },
        .column_labels = &.{ "10h", "11h", "12h", "13h", "18h", "19h" },
        .column_width = 5,
        .gap = 1,
        .show_values = true,
        .show_scale = true,
    }).render(buf.area, &buf);
    try dump(w, "heatmap", &buf);
}

fn shotBoxPlot(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 40, 9));
    defer buf.deinit();
    var ramen = [_]f64{ 8, 9, 10, 11, 12, 12, 13, 14, 16, 24 };
    var tacos = [_]f64{ 4, 5, 6, 7, 7, 8, 9, 12 };
    (zui.BoxPlot{ .groups = &.{ .of("Ramen", &ramen), .of("Tacos", &tacos) }, .axis = .{ .title = "min" } }).render(buf.area, &buf);
    try dump(w, "box_plot", &buf);
}

fn shotCandlestickChart(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 40, 10));
    defer buf.deinit();
    var candles: [17]zui.Candle = undefined;
    var price: f64 = 20;
    for (&candles, 0..) |*candle, i| {
        const t: f64 = @floatFromInt(i);
        const close = price + 3 * @sin(t * 0.9) + 0.4;
        candle.* = .{ .open = price, .close = close, .high = @max(price, close) + 1 + @mod(t, 3) * 0.5, .low = @min(price, close) - 1 - @mod(t, 2), .volume = 4 + @mod(t * 7, 9) };
        price = close;
    }
    candles[0].label = "Mar";
    candles[8].label = "Apr";
    (zui.CandlestickChart{ .candles = &candles }).render(buf.area, &buf);
    try dump(w, "candlestick_chart", &buf);
}

fn shotPieChart(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 32, 7));
    defer buf.deinit();
    (zui.PieChart{ .slices = &.{ .{ .label = "Ramen", .value = 45 }, .{ .label = "Tacos", .value = 30 }, .{ .label = "Pasta", .value = 17 }, .{ .label = "Tea", .value = 8 } }, .hole = 0.5 }).render(buf.area, &buf);
    try dump(w, "pie_chart", &buf);
}

fn shotRadarChart(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 36, 12));
    defer buf.deinit();
    (zui.RadarChart{
        .axes = &.{ .{ .label = "Taste", .max = 5 }, .{ .label = "Price", .max = 5 }, .{ .label = "Speed", .max = 5 }, .{ .label = "Size", .max = 5 }, .{ .label = "Spice", .max = 5 } },
        .datasets = &.{ .{ .name = "Ramen", .values = &.{ 5, 2, 3, 4, 3 } }, .{ .name = "Tacos", .values = &.{ 3.5, 4, 5, 2, 4.5 } } },
        .legend = true,
    }).render(buf.area, &buf);
    try dump(w, "radar_chart", &buf);
}

fn shotTreemap(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 40, 9));
    defer buf.deinit();
    (zui.Treemap{ .items = &.{
        .{ .label = "Ramen", .value = 420 }, .{ .label = "Tacos", .value = 260 }, .{ .label = "Pasta", .value = 180 },
        .{ .label = "Tea", .value = 90 },    .{ .label = "Pho", .value = 70 },    .{ .label = "Wine", .value = 60 },
    } }).render(buf.area, &buf);
    try dump(w, "treemap", &buf);
}

fn shotDialGauge(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 28, 8));
    defer buf.deinit();
    (zui.DialGauge{ .value = 78, .unit = "%", .label = "Tables taken", .thresholds = &.{ .{ .from = 0, .style = Style.default.withFg(.green) }, .{ .from = 50, .style = Style.default.withFg(.yellow) }, .{ .from = 85, .style = Style.default.withFg(.red) } } }).render(buf.area, &buf);
    try dump(w, "dial_gauge", &buf);
}

fn shotCalendar(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 20, 8));
    defer buf.deinit();
    (zui.Calendar{ .cursor = .init(2027, 3, 18), .selected = .init(2027, 3, 11), .today = .init(2027, 3, 9), .marked = &.{ .init(2027, 3, 5), .init(2027, 3, 24) }, .focused = true }).render(buf.area, &buf);
    try dump(w, "calendar", &buf);
}

fn shotDatePicker(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 24, 11));
    defer buf.deinit();
    var picker: zui.DatePicker = .{ .calendar = .{ .cursor = .init(2027, 3, 11) }, .focused = true };
    picker.setValue(.init(2027, 3, 11));
    _ = picker.handleKey(.{ .code = .down });
    const field = Rect.init(0, 0, 24, 1);
    picker.render(field, &buf);
    picker.renderPopup(picker.popupArea(field, buf.area), &buf);
    try dump(w, "date_picker", &buf);
}

fn shotTimePicker(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 16, 1));
    defer buf.deinit();
    (zui.TimePicker{ .hour = 19, .minute = 30, .part = .minute, .twelve_hour = true, .show_seconds = true, .focused = true }).render(buf.area, &buf);
    try dump(w, "time_picker", &buf);
}

fn shotDateRangePicker(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 38, 9));
    defer buf.deinit();
    (zui.DateRangePicker{ .calendar = .{ .cursor = .init(2027, 3, 18), .today = .init(2027, 3, 18) }, .start = .init(2027, 3, 12), .end = .init(2027, 3, 18), .focused = true }).render(buf.area, &buf);
    try dump(w, "date_range_picker", &buf);
}

fn shotAgenda(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 46, 11));
    defer buf.deinit();
    (zui.Agenda{
        .entries = &.{
            .{ .title = "Prep", .start = 10 * 60, .end = 12 * 60 },
            .{ .title = "Delivery", .start = 10 * 60 + 30, .end = 11 * 60 + 30 },
            .{ .title = "Lunch", .start = 12 * 60, .end = 14 * 60 },
            .{ .title = "Tasting", .start = 11 * 60, .end = 12 * 60 + 30, .day = 1 },
            .{ .title = "Staff meal", .start = 13 * 60, .end = 14 * 60, .day = 1 },
        },
        .days = &.{ "Thursday", "Friday" },
        .from = 10 * 60,
        .to = 15 * 60,
        .now = .{ .day = 1, .minute = 12 * 60 + 40 },
        .focused = true,
    }).render(buf.area, &buf);
    try dump(w, "agenda", &buf);
}

fn shotClock(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 34, 3));
    defer buf.deinit();
    (zui.Clock{ .ms = (19 * 3600 + 42 * 60 + 8) * 1000 }).render(buf.area, &buf);
    try dump(w, "clock", &buf);
}

fn shotPathInput(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 30, 6));
    defer buf.deinit();
    var input: zui.TextInput = .init(allocator);
    defer input.deinit();
    try input.setText("src/widget/ta");
    var path: zui.PathInput = .{ .input = &input, .dir = std.Io.Dir.cwd(), .open = true, .highlight = 0, .focused = true };
    @memcpy(path.names[0..20], "table.ziptabs.zigtag");
    path.names[8] = 'g';
    path.ranges[0] = .{ .start = 0, .len = 9, .folder = false };
    path.ranges[1] = .{ .start = 9, .len = 8, .folder = false };
    path.ranges[2] = .{ .start = 17, .len = 3, .folder = true };
    path.len = 3;
    const field = Rect.init(0, 0, 30, 1);
    path.render(field, &buf);
    path.renderPopup(path.popupArea(field, buf.area), &buf);
    try dump(w, "path_input", &buf);
}

fn shotFileBrowser(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 42, 7));
    defer buf.deinit();
    var names = "docssrcbuild.zigREADME.md".*;
    var entries = [_]zui.FileEntry{
        .{ .start = 0, .len = 4, .folder = true },
        .{ .start = 4, .len = 3, .folder = true },
        .{ .start = 7, .len = 9, .folder = false },
        .{ .start = 16, .len = 9, .folder = false },
    };
    var browser: zui.FileBrowser = .{ .names = &names, .entries = &entries, .len = 4, .selected = 3, .preview = 55 };
    const path = "/home/kim/zigtui";
    @memcpy(browser.path_bytes[0..path.len], path);
    browser.path_len = path.len;
    browser.render(buf.area, &buf);
    (zui.Markdown{ .content = "# zigtui\n\nTerminal apps in **Zig**." }).render(browser.areas(buf.area).preview, &buf);
    try dump(w, "file_browser", &buf);
}

fn shotImage(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 32, 9));
    defer buf.deinit();
    var picture: [64 * 36]zui.Color.Rgb = undefined;
    for (&picture, 0..) |*p, i| {
        const x: f64 = @floatFromInt(i % 64);
        const y: f64 = @floatFromInt(i / 64);
        const hill = 25 - 5 * @sin(x / 9) - 2 * @sin(x / 3.7);
        const sun = std.math.hypot(x - 45, y - 12);
        p.* = if (y > hill) .{ .r = 20, .g = @intFromFloat(70 + (y - hill) * 5), .b = 60 } else if (sun < 7) .{ .r = 255, .g = 225, .b = 130 } else .{ .r = @intFromFloat(70 + y * 5), .g = @intFromFloat(60 + y * 3), .b = @intFromFloat(140 - y * 2) };
    }
    (zui.Image{ .pixels = &picture, .width = 64, .height = 36 }).render(buf.area, &buf);
    try dump(w, "image", &buf);
}

fn shotQrCode(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 33, 17));
    defer buf.deinit();
    (try zui.QrCode.init("https://github.com/dbrrt/zigtui", .low)).render(buf.area, &buf);
    try dump(w, "qr_code", &buf);
}

fn shotStatusGrid(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 32, 5));
    defer buf.deinit();
    var items: [60]zui.StatusItem = @splat(.{ .name = "table" });
    items[7].level = .warning;
    items[21] = .{ .name = "oven-2", .level = .danger, .detail = "door open for 4 min" };
    items[35].level = .neutral;
    items[44].level = .warning;
    (zui.StatusGrid{ .items = &items, .selected = 21 }).render(buf.area, &buf);
    try dump(w, "status_grid", &buf);
}

fn shotCoreMeters(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 42, 4));
    defer buf.deinit();
    (zui.CoreMeters{ .values = &.{ 0.34, 0.91, 0.12, 0.66, 0.48, 0.05, 0.73, 0.27 } }).render(buf.area, &buf);
    try dump(w, "core_meters", &buf);
}

fn shotGanttChart(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 46, 8));
    defer buf.deinit();
    (zui.GanttChart{
        .tasks = &.{
            .{ .name = "Menu", .start = 0, .end = 5, .progress = 1 },
            .{ .name = "Kitchen", .start = 2, .end = 12, .progress = 0.7 },
            .{ .name = "Staff", .start = 7, .end = 14, .progress = 0.3, .after = &.{0} },
            .{ .name = "Tasting", .start = 15, .end = 18, .after = &.{1} },
            .{ .name = "Opening", .start = 20, .end = 21, .after = &.{ 2, 3 } },
        },
        .label_width = 8,
        .axis = .{ .title = "days" },
        .now = 9,
        .selected = 1,
        .focused = true,
    }).render(buf.area, &buf);
    try dump(w, "gantt_chart", &buf);
}

fn shotTraceWaterfall(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 46, 8));
    defer buf.deinit();
    (zui.TraceWaterfall{
        .spans = &.{
            .{ .name = "POST /order", .start = 0, .duration = 84_000 },
            .{ .name = "auth", .start = 1_000, .duration = 9_000, .depth = 1 },
            .{ .name = "stock", .start = 11_000, .duration = 31_000, .depth = 1 },
            .{ .name = "select", .start = 13_000, .duration = 26_000, .depth = 2 },
            .{ .name = "print", .start = 44_000, .duration = 22_000, .depth = 1, .failed = true, .detail = "kitchen printer: no paper" },
        },
        .name_width = 14,
        .selected = 4,
        .focused = true,
    }).render(buf.area, &buf);
    try dump(w, "trace_waterfall", &buf);
}

fn shotFlamegraph(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 46, 6));
    defer buf.deinit();
    const frames = try zui.FlameFrame.fromFolded(allocator, "main;serve;order;parse 14\nmain;serve;order;save 22\nmain;serve;order 6\nmain;serve;menu;render 18\nmain;serve 4\nmain;idle 9\nmain;cook;stir 12\nmain;cook;chop 15\n");
    defer allocator.free(frames);
    (zui.Flamegraph{ .frames = frames, .selected = 7, .focused = true }).render(buf.area, &buf);
    try dump(w, "flamegraph", &buf);
}

fn shotGraphView(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 34, 15));
    defer buf.deinit();
    (zui.GraphView{
        .nodes = &.{ .{ .label = "order" }, .{ .label = "kitchen" }, .{ .label = "bar" }, .{ .label = "stock" }, .{ .label = "table" } },
        .edges = &.{ .{ .from = 0, .to = 1 }, .{ .from = 0, .to = 2 }, .{ .from = 0, .to = 3 }, .{ .from = 1, .to = 4 }, .{ .from = 2, .to = 4 } },
        .selected = 1,
        .focused = true,
    }).render(buf.area, &buf);
    try dump(w, "graph_view", &buf);
}

fn shotGitGraph(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 40, 7));
    defer buf.deinit();
    (zui.GitGraph{ .commits = &.{
        .{ .id = "7", .parents = &.{ "5", "6" }, .summary = "Merge soups", .refs = &.{"main"}, .author = "Kim" },
        .{ .id = "6", .parents = &.{"4"}, .summary = "Add ramen", .author = "Noor" },
        .{ .id = "5", .parents = &.{ "3", "t" }, .summary = "Merge drinks", .author = "Kim" },
        .{ .id = "t", .parents = &.{"3"}, .summary = "Add tea", .refs = &.{"drinks"}, .author = "Lee" },
        .{ .id = "4", .parents = &.{"3"}, .summary = "Add broth", .author = "Noor" },
        .{ .id = "3", .parents = &.{"2"}, .summary = "Fix prices", .author = "Kim" },
        .{ .id = "2", .summary = "First menu", .author = "Kim" },
    }, .author_width = 6, .selected = 1, .focused = true }).render(buf.area, &buf);
    try dump(w, "git_graph", &buf);
}

fn shotMergeView(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 42, 9));
    defer buf.deinit();
    var merge = try zui.Merge.init(allocator, "# Menu\nramen 12\ntacos 9\n\nOpen daily\n", "# Menu\nramen 13\ntacos 9\n\nOpen daily\ntea 3\n", "# Menu\nramen 14\ntacos 9\n\nClosed on Monday\n");
    defer merge.deinit();
    var choices = [_]zui.MergeChoice{ .theirs, .open };
    (zui.MergeView{ .chunks = merge.chunks, .choices = &choices, .current = 1, .focused = true }).render(buf.area, &buf);
    try dump(w, "merge_view", &buf);
}

fn shotTerminalPane(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 44, 7));
    defer buf.deinit();
    var cells: [44 * 20]zui.Cell = undefined;
    var emulator: zui.Emulator = .init(&cells, 44, .{ .width = 42, .height = 5 });
    emulator.write("\x1b[1;32m~/menu\x1b[m $ zig build test\r\n\x1b[32m✓\x1b[m 512 tests passed\r\n\x1b[1;32m~/menu\x1b[m $ git status -s\r\n\x1b[31m M\x1b[m soups.md\r\n\x1b[1;32m~/menu\x1b[m $ ");
    const box: zui.Block = .{ .title = " zsh ", .style = zui.Style.default.withDim() };
    box.render(buf.area, &buf);
    (zui.TerminalPane{ .emulator = &emulator, .focused = true }).render(box.innerArea(buf.area), &buf);
    try dump(w, "terminal_pane", &buf);
}

fn shotMenuBar(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 44, 10));
    defer buf.deinit();
    const file = [_]zui.MenuItem{
        .{ .label = "New order", .key = "ctrl+n" },
        .{ .label = "Open recent", .items = &.{ .{ .label = "Table 4" }, .{ .label = "Table 7" } } },
        .separator,
        .{ .label = "Sound", .checked = true },
        .{ .label = "Print", .key = "ctrl+p", .disabled = true },
        .{ .label = "Quit", .key = "q" },
    };
    var bar: zui.MenuBar = .{ .menus = &.{ .{ .label = "File", .items = &file }, .{ .label = "Edit", .items = &.{} }, .{ .label = "View", .items = &.{} } } };
    bar.open(0, buf.area);
    bar.popup.path[0] = 1;
    bar.popup.path[1] = 0;
    bar.popup.depth = 1;
    bar.render(buf.area, &buf);
    bar.renderPopup(buf.area, &buf);
    try dump(w, "menu_bar", &buf);
}

fn shotContextMenu(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 30, 8));
    defer buf.deinit();
    (zui.Paragraph{ .content = "ramen      12\ntacos       9\npho        11\ndal         8" }).render(buf.area, &buf);
    var menu: zui.ContextMenu = .{ .items = &.{ .{ .label = "Edit", .key = "e" }, .{ .label = "Duplicate", .key = "d" }, .separator, .{ .label = "Delete", .key = "del" } } };
    menu.openAt(.init(6, 1, 1, 1));
    menu.path[0] = 1;
    menu.render(buf.area, &buf);
    try dump(w, "context_menu", &buf);
}

fn shotCommandPalette(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 46, 9));
    defer buf.deinit();
    var palette: zui.CommandPalette = .{ .commands = &.{
        .{ .id = 0, .name = "Open file", .key = "ctrl+o", .group = "File" },
        .{ .id = 1, .name = "Open folder", .group = "File" },
        .{ .id = 2, .name = "Toggle focus mode", .key = "f11", .group = "View" },
        .{ .id = 3, .name = "Close all", .group = "File" },
        .{ .id = 4, .name = "Reopen first tab", .group = "View" },
    }, .max_rows = 5 };
    palette.open();
    for ("opf") |c| _ = palette.handleKey(.{ .code = .{ .char = c } }, buf.area);
    palette.render(buf.area, &buf);
    try dump(w, "command_palette", &buf);
}

fn shotHelpOverlay(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 60, 9));
    defer buf.deinit();
    (zui.HelpOverlay{ .is_open = true, .column_width = 28, .key_width = 13, .items = &.{
        .{ .keys = &.{ "q", "ctrl+c" }, .description = "Quit", .group = "App" },
        .{ .keys = &.{"?"}, .description = "This help", .group = "App" },
        .{ .keys = &.{ "up", "k" }, .description = "Previous", .group = "List" },
        .{ .keys = &.{ "down", "j" }, .description = "Next", .group = "List" },
        .{ .keys = &.{"/"}, .description = "Search", .group = "List" },
        .{ .keys = &.{"enter"}, .description = "Open", .group = "Order" },
        .{ .keys = &.{"ctrl+p"}, .description = "Print", .group = "Order" },
    } }).render(buf.area, &buf);
    try dump(w, "help_overlay", &buf);
}

fn shotViewStackOf(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 40, 5));
    defer buf.deinit();
    const Screen = enum { orders, order, dish };
    var views: zui.ViewStackOf(Screen) = .init(.orders, "Orders");
    views.push(.order, "Order 42", 0);
    views.push(.dish, "Ramen", 0);
    views.render(buf.area, &buf);
    (zui.Paragraph{ .content = "\nNo egg, extra noodles\nTable 7, in 12 minutes" }).render(views.bodyArea(buf.area), &buf);
    try dump(w, "view_stack_of", &buf);
}

fn shotWizard(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 44, 8));
    defer buf.deinit();
    const wizard: zui.Wizard = .{ .steps = &.{ .{ .label = "Table" }, .{ .label = "Guests" }, .{ .label = "Confirm" } }, .current = 1, .focused = true, .error_message = "At least one guest" };
    wizard.render(buf.area, &buf);
    (zui.Paragraph{ .content = "How many guests?\n0" }).render(wizard.bodyArea(buf.area), &buf);
    try dump(w, "wizard", &buf);
}

fn shotNotificationCenter(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 40, 7));
    defer buf.deinit();
    var center: zui.NotificationCenter = .{ .now = 10_000, .focused = true };
    center.push(.info, "New menu from Monday", .{ .at = 1000 });
    center.push(.success, "Backup done", .{ .at = 6000 });
    center.push(.danger, "Kitchen printer has no paper", .{ .at = 9500, .action = "Retry" });
    center.items[1].read = true;
    center.items[2].read = true;
    center.selected = 0;
    center.render(buf.area, &buf);
    try dump(w, "notification_center", &buf);
}

fn shotSettingsView(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 50, 7));
    defer buf.deinit();
    var sound = true;
    var volume: i64 = 60;
    var theme: usize = 1;
    (zui.SettingsView{ .sections = &.{
        .{ .name = "General", .properties = &.{
            .{ .name = "Theme", .value = .{ .choice = .{ .selected = &theme, .options = &.{ "Light", "Dark" } } } },
            .{ .name = "Sound", .value = .{ .flag = &sound }, .help = "Ring when an order is ready" },
            .{ .name = "Volume", .value = .{ .number = .{ .value = &volume, .unit = "%" } } },
        } },
        .{ .name = "Kitchen", .properties = &.{} },
        .{ .name = "Printing", .properties = &.{} },
    }, .part = .settings, .focused = true, .sidebar_width = 11, .grid = .{ .properties = &.{}, .selected = 1, .name_width = 10 } }).render(buf.area, &buf);
    try dump(w, "settings_view", &buf);
}

fn shotChatView(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 46, 12));
    defer buf.deinit();
    var composer: zui.TextArea = .init(allocator);
    defer composer.deinit();
    composer.placeholder = "Write a message";
    (zui.ChatView{ .messages = &.{
        .{ .author = "Kim", .note = "12:04", .text = "Is the ramen for table 7 ready?" },
        .{ .author = "Noor", .note = "12:05", .text = "Two more minutes", .own = true },
        .{ .author = "Kim", .text = "Great, they are", .streaming = true },
    }, .composer = &composer, .focused = true }).render(buf.area, &buf);
    try dump(w, "chat_view", &buf);
}

fn shotDockLayout(allocator: std.mem.Allocator, w: *std.Io.Writer) !void {
    var buf = try Buffer.init(allocator, Rect.init(0, 0, 50, 10));
    defer buf.deinit();
    var dock: zui.DockLayout = .init(&.{ "Files", "menu.md", "soups.md", "Log" }, 0);
    dock.add(1, 0, .right);
    dock.add(2, 1, .tab);
    dock.add(3, 2, .below);
    dock.focus(2);
    dock.nodes[0].split.pane.ratio = 0.3;
    dock.render(buf.area, &buf);
    (zui.Paragraph{ .content = "menu.md\nsoups.md" }).render(dock.paneArea(0, buf.area).?, &buf);
    (zui.Paragraph{ .content = "# Soups\nramen 12" }).render(dock.paneArea(2, buf.area).?, &buf);
    (zui.Paragraph{ .content = "saved soups.md" }).render(dock.paneArea(3, buf.area).?, &buf);
    try dump(w, "dock_layout", &buf);
}

fn dump(w: *std.Io.Writer, name: []const u8, buf: *const Buffer) !void {
    try w.print("{{\"name\":\"{s}\",\"w\":{d},\"h\":{d},\"cells\":[", .{
        name,
        buf.area.width,
        buf.area.height,
    });
    var y: u16 = 0;
    var first = true;
    while (y < buf.area.height) : (y += 1) {
        var x: u16 = 0;
        while (x < buf.area.width) : (x += 1) {
            const cell = buf.getCell(buf.area.x + x, buf.area.y + y);
            if (!first) try w.writeAll(",");
            first = false;
            try w.writeAll("{\"t\":");
            try writeJsonString(w, cell.bytes());
            try w.writeAll(",\"w\":");
            try w.print("{d}", .{cell.width});
            try w.writeAll(",\"fg\":");
            try writeColor(w, cell.style.fg);
            try w.writeAll(",\"bg\":");
            try writeColor(w, cell.style.bg);
            try w.print(",\"m\":{d}}}", .{@as(u8, @bitCast(cell.style.mods))});
        }
    }
    try w.writeAll("]}\n");
    try w.flush();
}

fn writeJsonString(w: *std.Io.Writer, s: []const u8) !void {
    try w.writeAll("\"");
    for (s) |c| {
        switch (c) {
            '"' => try w.writeAll("\\\""),
            '\\' => try w.writeAll("\\\\"),
            '\n' => try w.writeAll("\\n"),
            '\r' => try w.writeAll("\\r"),
            '\t' => try w.writeAll("\\t"),
            else => {
                if (c < 0x20) {
                    try w.print("\\u{x:0>4}", .{c});
                } else {
                    try w.writeByte(c);
                }
            },
        }
    }
    try w.writeAll("\"");
}

fn writeColor(w: *std.Io.Writer, color: zui.Color) !void {
    switch (color) {
        .default => try w.writeAll("\"default\""),
        .black => try w.writeAll("\"black\""),
        .red => try w.writeAll("\"red\""),
        .green => try w.writeAll("\"green\""),
        .yellow => try w.writeAll("\"yellow\""),
        .blue => try w.writeAll("\"blue\""),
        .magenta => try w.writeAll("\"magenta\""),
        .cyan => try w.writeAll("\"cyan\""),
        .white => try w.writeAll("\"white\""),
        .bright_black => try w.writeAll("\"bright_black\""),
        .bright_red => try w.writeAll("\"bright_red\""),
        .bright_green => try w.writeAll("\"bright_green\""),
        .bright_yellow => try w.writeAll("\"bright_yellow\""),
        .bright_blue => try w.writeAll("\"bright_blue\""),
        .bright_magenta => try w.writeAll("\"bright_magenta\""),
        .bright_cyan => try w.writeAll("\"bright_cyan\""),
        .bright_white => try w.writeAll("\"bright_white\""),
        .indexed => |i| try w.print("\"i{d}\"", .{i}),
        .rgb => |c| try w.print("\"#{x:0>2}{x:0>2}{x:0>2}\"", .{ c.r, c.g, c.b }),
    }
}
