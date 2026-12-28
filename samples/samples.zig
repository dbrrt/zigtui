//! One sample per widget. The gallery shows them, the tests run them at every
//! size and with any input, and the pictures and the API reference in `docs/`
//! are made from them.

const std = @import("std");
const zui = @import("zui");
const stage = @import("stage.zig");

const Rect = zui.Rect;
const Style = zui.Style;
pub const Option = stage.Option;
pub const Sample = stage.Sample;
pub const Stage = stage.Stage;

/// The code of a sample.
pub fn source(sample: Sample) []const u8 {
    const code = @embedFile("samples.zig");
    var scratch: [64]u8 = undefined;
    const head = std.fmt.bufPrint(&scratch, "\nfn draw{s}(", .{sample.name}) catch return "";
    const start = (std.mem.indexOf(u8, code, head) orelse return "") + 1;
    const end = std.mem.indexOfPos(u8, code, start, "\n}\n") orelse return "";
    return code[start .. end + 3];
}

/// The name of a widget as its files in `docs/` have it.
pub fn snakeCase(name: []const u8, out: []u8) []const u8 {
    var n: usize = 0;
    for (name, 0..) |c, i| {
        if (i > 0 and std.ascii.isUpper(c)) {
            out[n] = '_';
            n += 1;
        }
        out[n] = std.ascii.toLower(c);
        n += 1;
    }
    return out[0..n];
}

/// Every sample, in the order of the gallery.
pub const all: []const Sample = &.{
    .{ .name = "Block", .size = .{ .width = 22, .height = 5 }, .draw = drawBlock },
    .{ .name = "Paragraph", .size = .{ .width = 28, .height = 4 }, .draw = drawParagraph },
    .{ .name = "Clear", .size = .{ .width = 28, .height = 6 }, .draw = drawClear },
    .{ .name = "KeyHints", .size = .{ .width = 36, .height = 1 }, .draw = drawKeyHints },
    .{ .name = "List", .size = .{ .width = 20, .height = 6 }, .draw = drawList },
    .{ .name = "Table", .size = .{ .width = 28, .height = 6 }, .draw = drawTable },
    .{ .name = "Tree", .size = .{ .width = 22, .height = 6 }, .draw = drawTree },
    .{ .name = "Tabs", .size = .{ .width = 40, .height = 1 }, .draw = drawTabs },
    .{ .name = "Scrollbar", .size = .{ .width = 20, .height = 6 }, .draw = drawScrollbar },
    .{ .name = "TextInput", .size = .{ .width = 24, .height = 1 }, .draw = drawTextInput },
    .{ .name = "TextArea", .size = .{ .width = 24, .height = 4 }, .draw = drawTextArea },
    .{ .name = "Select", .size = .{ .width = 22, .height = 10 }, .draw = drawSelect },
    .{ .name = "NumberInput", .size = .{ .width = 12, .height = 1 }, .draw = drawNumberInput },
    .{ .name = "Slider", .size = .{ .width = 28, .height = 3 }, .draw = drawSlider },
    .{ .name = "Checkbox", .size = .{ .width = 20, .height = 3 }, .draw = drawCheckbox },
    .{ .name = "RadioGroup", .size = .{ .width = 16, .height = 3 }, .draw = drawRadioGroup },
    .{ .name = "MultiSelect", .size = .{ .width = 20, .height = 4 }, .draw = drawMultiSelect },
    .{ .name = "Switch", .size = .{ .width = 22, .height = 2 }, .draw = drawSwitch },
    .{ .name = "Button", .size = .{ .width = 32, .height = 1 }, .draw = drawButton },
    .{ .name = "Field", .size = .{ .width = 28, .height = 2 }, .draw = drawField },
    .{ .name = "Dialog", .size = .{ .width = 36, .height = 9 }, .draw = drawDialog },
    .{ .name = "Gauge", .size = .{ .width = 24, .height = 3 }, .draw = drawGauge },
    .{ .name = "LineGauge", .size = .{ .width = 28, .height = 1 }, .draw = drawLineGauge },
    .{ .name = "Sparkline", .size = .{ .width = 16, .height = 3 }, .draw = drawSparkline },
    .{ .name = "BarChart", .size = .{ .width = 28, .height = 4 }, .draw = drawBarChart },
    .{ .name = "Chart", .size = .{ .width = 32, .height = 9 }, .draw = drawChart },
    .{ .name = "Canvas", .size = .{ .width = 28, .height = 8 }, .draw = drawCanvas },
    .{ .name = "Spinner", .size = .{ .width = 18, .height = 3 }, .draw = drawSpinner },
    .{ .name = "KeyMenu", .size = .{ .width = 32, .height = 3 }, .draw = drawKeyMenu },
    .{ .name = "KeyValues", .size = .{ .width = 20, .height = 3 }, .draw = drawKeyValues },
    .{ .name = "Breadcrumbs", .size = .{ .width = 28, .height = 1 }, .draw = drawBreadcrumbs },
    .{ .name = "Prompt", .size = .{ .width = 24, .height = 7 }, .draw = drawPrompt },
    .{ .name = "AnsiText", .size = .{ .width = 28, .height = 3 }, .draw = drawAnsiText },
    .{ .name = "Grid", .size = .{ .width = 28, .height = 7 }, .draw = drawGrid },
    .{ .name = "Stack", .size = .{ .width = 28, .height = 3 }, .draw = drawStack },
    .{ .name = "ScrollView", .size = .{ .width = 28, .height = 6 }, .draw = drawScrollView },
    .{ .name = "SplitPane", .size = .{ .width = 28, .height = 5 }, .draw = drawSplitPane },
    .{ .name = "Collapsible", .size = .{ .width = 24, .height = 4 }, .draw = drawCollapsible },
    .{ .name = "Accordion", .size = .{ .width = 24, .height = 6 }, .draw = drawAccordion },
    .{ .name = "Card", .size = .{ .width = 24, .height = 8 }, .draw = drawCard },
    .{ .name = "Divider", .size = .{ .width = 24, .height = 3 }, .draw = drawDivider },
    .{ .name = "Drawer", .size = .{ .width = 28, .height = 6 }, .draw = drawDrawer },
    .{ .name = "StatusBar", .size = .{ .width = 40, .height = 1 }, .draw = drawStatusBar },
    .{ .name = "Link", .size = .{ .width = 24, .height = 2 }, .draw = drawLink },
    .{ .name = "BigText", .size = .{ .width = 28, .height = 3 }, .draw = drawBigText },
    .{ .name = "Markdown", .size = .{ .width = 32, .height = 14 }, .draw = drawMarkdown },
    .{ .name = "CodeView", .size = .{ .width = 36, .height = 6 }, .draw = drawCodeView },
    .{ .name = "DiffView", .size = .{ .width = 40, .height = 6 }, .draw = drawDiffView },
    .{ .name = "JsonView", .size = .{ .width = 28, .height = 7 }, .draw = drawJsonView },
    .{ .name = "HexView", .size = .{ .width = 45, .height = 4 }, .draw = drawHexView },
    .{ .name = "LogView", .size = .{ .width = 34, .height = 5 }, .draw = drawLogView },
    .{ .name = "Pager", .size = .{ .width = 34, .height = 6 }, .draw = drawPager },
    .{ .name = "Badge", .size = .{ .width = 34, .height = 1 }, .draw = drawBadge },
    .{ .name = "Alert", .size = .{ .width = 34, .height = 4 }, .draw = drawAlert },
    .{ .name = "Toast", .size = .{ .width = 32, .height = 7 }, .draw = drawToast },
    .{ .name = "Popover", .size = .{ .width = 28, .height = 6 }, .draw = drawPopover },
    .{ .name = "Tooltip", .size = .{ .width = 30, .height = 3 }, .draw = drawTooltip },
    .{ .name = "ProgressGroup", .size = .{ .width = 44, .height = 4 }, .draw = drawProgressGroup },
    .{ .name = "Stepper", .size = .{ .width = 34, .height = 6 }, .draw = drawStepper },
    .{ .name = "Skeleton", .size = .{ .width = 28, .height = 4 }, .draw = drawSkeleton },
    .{ .name = "EmptyState", .size = .{ .width = 28, .height = 6 }, .draw = drawEmptyState },
    .{ .name = "StatTile", .size = .{ .width = 42, .height = 6 }, .draw = drawStatTile },
    .{ .name = "ComboBox", .size = .{ .width = 24, .height = 5 }, .draw = drawComboBox },
    .{ .name = "TagInput", .size = .{ .width = 30, .height = 2 }, .draw = drawTagInput },
    .{ .name = "MaskedInput", .size = .{ .width = 24, .height = 2 }, .draw = drawMaskedInput },
    .{ .name = "PinInput", .size = .{ .width = 25, .height = 3 }, .draw = drawPinInput },
    .{ .name = "SegmentedControl", .size = .{ .width = 28, .height = 1 }, .draw = drawSegmentedControl },
    .{ .name = "Rating", .size = .{ .width = 24, .height = 1 }, .draw = drawRating },
    .{ .name = "ColorPicker", .size = .{ .width = 28, .height = 6 }, .draw = drawColorPicker },
    .{ .name = "TransferList", .size = .{ .width = 38, .height = 6 }, .draw = drawTransferList },
    .{ .name = "KeyRecorder", .size = .{ .width = 34, .height = 2 }, .draw = drawKeyRecorder },
    .{ .name = "Form", .size = .{ .width = 30, .height = 8 }, .draw = drawForm },
    .{ .name = "Paginator", .size = .{ .width = 42, .height = 1 }, .draw = drawPaginator },
    .{ .name = "FilterBar", .size = .{ .width = 36, .height = 1 }, .draw = drawFilterBar },
    .{ .name = "DataGrid", .size = .{ .width = 30, .height = 6 }, .draw = drawDataGrid },
    .{ .name = "TreeTable", .size = .{ .width = 32, .height = 6 }, .draw = drawTreeTable },
    .{ .name = "GroupedTable", .size = .{ .width = 28, .height = 7 }, .draw = drawGroupedTable },
    .{ .name = "PivotTable", .size = .{ .width = 38, .height = 5 }, .draw = drawPivotTable },
    .{ .name = "PropertyGrid", .size = .{ .width = 32, .height = 7 }, .draw = drawPropertyGrid },
    .{ .name = "MasterDetail", .size = .{ .width = 34, .height = 5 }, .draw = drawMasterDetail },
    .{ .name = "Kanban", .size = .{ .width = 40, .height = 9 }, .draw = drawKanban },
    .{ .name = "Timeline", .size = .{ .width = 32, .height = 7 }, .draw = drawTimeline },
    .{ .name = "AreaChart", .size = .{ .width = 40, .height = 9 }, .draw = drawAreaChart },
    .{ .name = "ScatterPlot", .size = .{ .width = 40, .height = 9 }, .draw = drawScatterPlot },
    .{ .name = "Histogram", .size = .{ .width = 40, .height = 8 }, .draw = drawHistogram },
    .{ .name = "Heatmap", .size = .{ .width = 41, .height = 5 }, .draw = drawHeatmap },
    .{ .name = "BoxPlot", .size = .{ .width = 40, .height = 9 }, .draw = drawBoxPlot },
    .{ .name = "CandlestickChart", .size = .{ .width = 40, .height = 10 }, .draw = drawCandlestickChart },
    .{ .name = "PieChart", .size = .{ .width = 32, .height = 7 }, .draw = drawPieChart },
    .{ .name = "RadarChart", .size = .{ .width = 36, .height = 12 }, .draw = drawRadarChart },
    .{ .name = "Treemap", .size = .{ .width = 40, .height = 9 }, .draw = drawTreemap },
    .{ .name = "DialGauge", .size = .{ .width = 28, .height = 8 }, .draw = drawDialGauge },
    .{ .name = "Calendar", .size = .{ .width = 20, .height = 8 }, .draw = drawCalendar },
    .{ .name = "DatePicker", .size = .{ .width = 24, .height = 11 }, .draw = drawDatePicker },
    .{ .name = "TimePicker", .size = .{ .width = 16, .height = 1 }, .draw = drawTimePicker },
    .{ .name = "DateRangePicker", .size = .{ .width = 38, .height = 9 }, .draw = drawDateRangePicker },
    .{ .name = "Agenda", .size = .{ .width = 46, .height = 11 }, .draw = drawAgenda },
    .{ .name = "Clock", .size = .{ .width = 34, .height = 3 }, .draw = drawClock },
    .{ .name = "PathInput", .size = .{ .width = 30, .height = 6 }, .draw = drawPathInput },
    .{ .name = "FileBrowser", .size = .{ .width = 42, .height = 7 }, .draw = drawFileBrowser },
    .{ .name = "Image", .size = .{ .width = 32, .height = 9 }, .draw = drawImage },
    .{ .name = "QrCode", .size = .{ .width = 33, .height = 17 }, .draw = drawQrCode },
    .{ .name = "StatusGrid", .size = .{ .width = 32, .height = 5 }, .draw = drawStatusGrid },
    .{ .name = "CoreMeters", .size = .{ .width = 42, .height = 4 }, .draw = drawCoreMeters },
    .{ .name = "GanttChart", .size = .{ .width = 46, .height = 8 }, .draw = drawGanttChart },
    .{ .name = "TraceWaterfall", .size = .{ .width = 46, .height = 8 }, .draw = drawTraceWaterfall },
    .{ .name = "Flamegraph", .size = .{ .width = 46, .height = 6 }, .draw = drawFlamegraph },
    .{ .name = "GraphView", .size = .{ .width = 34, .height = 15 }, .draw = drawGraphView },
    .{ .name = "GitGraph", .size = .{ .width = 40, .height = 7 }, .draw = drawGitGraph },
    .{ .name = "MergeView", .size = .{ .width = 42, .height = 9 }, .draw = drawMergeView },
    .{ .name = "TerminalPane", .size = .{ .width = 44, .height = 7 }, .draw = drawTerminalPane },
    .{ .name = "MenuBar", .size = .{ .width = 44, .height = 10 }, .draw = drawMenuBar },
    .{ .name = "ContextMenu", .size = .{ .width = 30, .height = 8 }, .draw = drawContextMenu },
    .{ .name = "CommandPalette", .size = .{ .width = 46, .height = 9 }, .draw = drawCommandPalette },
    .{ .name = "HelpOverlay", .size = .{ .width = 60, .height = 9 }, .draw = drawHelpOverlay },
    .{ .name = "ViewStackOf", .size = .{ .width = 40, .height = 5 }, .draw = drawViewStackOf },
    .{ .name = "Wizard", .size = .{ .width = 44, .height = 8 }, .draw = drawWizard },
    .{ .name = "NotificationCenter", .size = .{ .width = 40, .height = 7 }, .draw = drawNotificationCenter },
    .{ .name = "SettingsView", .size = .{ .width = 50, .height = 7 }, .draw = drawSettingsView },
    .{ .name = "ChatView", .size = .{ .width = 46, .height = 12 }, .draw = drawChatView },
    .{ .name = "DockLayout", .size = .{ .width = 50, .height = 10 }, .draw = drawDockLayout },
};

fn drawBlock(s: *Stage) !void {
    const block = try s.keep(zui.Block{
        .title = " menu ",
        .titles = &.{.{ .content = .{ .text = " 3 of 13 " }, .edge = .bottom, .alignment = .right }},
        .borders = .rounded,
        .padding = .symmetric(1, 0),
    });
    try s.show(block, s.area);
    _ = try s.on(block.innerArea(s.area), zui.Paragraph{ .content = "Ramen\nPasta\nTacos", .alignment = .left });
}

fn drawParagraph(s: *Stage) !void {
    try s.widget(zui.Paragraph{
        .lines = &.{.{ .spans = &.{
            .{ .text = "A terminal UI library for " },
            .{ .text = "Zig", .style = Style.default.withFg(.yellow).withBold() },
            .{ .text = ". Widgets draw into a " },
            .{ .text = "cell buffer", .style = Style.default.withUnderline() },
            .{ .text = "." },
        } }},
        .wrap = true,
    });
}

fn drawClear(s: *Stage) !void {
    try s.widget(zui.Paragraph{
        .content = "Ramen 12\nPasta 31\nTacos 0\nSushi 7\nPho 19\nWine 2",
    });
    _ = try s.on(s.at(8, 1, 14, 4), zui.Clear{});
    _ = try s.on(s.at(8, 1, 14, 4), zui.Block{ .title = " popup ", .borders = .plain });
}

fn drawKeyHints(s: *Stage) !void {
    try s.widget(zui.KeyHints{
        .hints = &.{
            .{ .key = "↑↓", .description = "move" },
            .{ .key = "tab", .description = "switch" },
            .{ .key = "q", .description = "quit" },
        },
        .alignment = .center,
    });
}

fn drawList(s: *Stage) !void {
    try s.widget(zui.List{
        .entries = &.{
            .{ .content = .{ .text = "Mains" }, .kind = .heading },
            .{ .content = .{ .text = "Ramen" }, .more = &.{.{ .spans = &.{.{ .text = "pork, egg, nori", .style = Style.default.withDim() }} }} },
            .{ .content = .{ .text = "Pasta" }, .disabled = true },
            .{ .kind = .separator },
            .{ .content = .{ .text = "Tea" } },
        },
        .selected = 1,
        .selected_style = Style.default.withBold().withFg(.black).withBg(.cyan),
    });
}

fn drawTable(s: *Stage) !void {
    const rows = [_][]const []const u8{
        &.{ "Ramen", "12", "¥800" },
        &.{ "Pasta", "31", "€9.50" },
        &.{ "Tacos", "0", "$3.00" },
        &.{ "Sushi", "7", "¥1200" },
    };
    try s.widget(zui.Table{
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
    });
}

fn drawTree(s: *Stage) !void {
    const mains = try s.keep([_]zui.TreeNode{ .{ .label = "Ramen" }, .{ .label = "Pasta" }, .{ .label = "Tacos" } });
    const drinks = try s.keep([_]zui.TreeNode{ .{ .label = "Tea" }, .{ .label = "Wine" } });
    const roots = try s.keep([_]zui.TreeNode{
        .{ .label = "Mains", .expanded = true, .children = mains },
        .{ .label = "Drinks", .children = drinks },
    });
    try s.widget(zui.Tree{
        .roots = roots,
        .guides = true,
        .selected = 1,
        .selected_style = Style.default.withBold().withFg(.black).withBg(.cyan),
    });
}

fn drawTabs(s: *Stage) !void {
    try s.widget(zui.Tabs{
        .titles = &.{ "Menu", "Stock", "Order", "Stats" },
        .badges = &.{ "", "", "3" },
        .selected = 1,
    });
}

fn drawScrollbar(s: *Stage) !void {
    _ = try s.on(s.at(0, 0, 19, 6), zui.List{
        .items = &.{ "Ramen", "Tomato Soup", "Hamburgers", "Currywurst", "Pasta", "Sushi", "Pho", "Tacos" },
        .selected = 3,
        .offset = 2,
        .selected_style = Style.default.withBold().withFg(.black).withBg(.cyan),
    });
    _ = try s.on(s.at(19, 0, 1, 6), zui.Scrollbar{ .total = 8, .offset = 2, .arrows = true, .visible = 6 });
}

fn drawTextInput(s: *Stage) !void {
    const input = try s.once(zui.TextInput.init(s.arena));
    if (s.first) {
        try input.setText("ramen, extra egg");
        input.anchor = 7;
        input.placeholder = "what would you like?";
    }
    try s.show(input, s.area);
}

fn drawTextArea(s: *Stage) !void {
    const area = try s.once(zui.TextArea.init(s.arena));
    if (s.first) {
        try area.setText("no coriander, extra broth please\nfor two");
        area.line_numbers = true;
        area.wrap = true;
        area.fit(s.area);
    }
    try s.show(area, s.area);
}

fn drawSelect(s: *Stage) !void {
    const select = try s.keep(zui.Select{
        .options = &.{ "Window", "Terrace", "Bar", "Booth" },
        .selected = 1,
        .focused = true,
        .placeholder = "choose...",
        .searchable = true,
        .groups = &.{ "Quiet", "Quiet", "Lively", "Lively" },
    });
    if (s.first) select.open();
    const field = s.at(0, 0, 22, 1);
    try s.show(select, field);
    select.renderPopup(select.popupArea(field, s.area), s.buf);
}

fn drawNumberInput(s: *Stage) !void {
    try s.widget(zui.NumberInput{ .value = 1250, .max = 9999, .decimals = 2, .prefix = "$", .focused = true });
}

fn drawSlider(s: *Stage) !void {
    _ = try s.on(s.at(0, 0, 28, 1), zui.Slider{ .value = 10, .min = 0, .max = 30, .suffix = "%", .focused = true });
    _ = try s.on(s.at(0, 1, 28, 2), zui.Slider{ .value = 12, .high = 20, .max = 24, .suffix = "h", .ticks = &.{
        .{ .value = 0, .label = "0" }, .{ .value = 12, .label = "noon" }, .{ .value = 24, .label = "24" },
    } });
}

fn drawCheckbox(s: *Stage) !void {
    _ = try s.on(s.at(0, 0, 20, 1), zui.Checkbox{ .label = "Show prices", .checked = true });
    _ = try s.on(s.at(0, 1, 20, 1), zui.Checkbox{ .label = "Vegetarian only", .focused = true });
    _ = try s.on(s.at(0, 2, 20, 1), zui.Checkbox{ .label = "Allergens", .mixed = true });
}

fn drawRadioGroup(s: *Stage) !void {
    try s.widget(zui.RadioGroup{
        .options = &.{ "small", "regular", "large" },
        .selected = 1,
        .focused = true,
    });
}

fn drawMultiSelect(s: *Stage) !void {
    const checked = try s.keep([_]bool{ true, false, true, false });
    try s.widget(zui.MultiSelect{
        .options = &.{ "Ramen", "Pasta", "Tacos", "Pho" },
        .checked = checked,
        .cursor = 1,
        .focused = true,
    });
}

fn drawSwitch(s: *Stage) !void {
    _ = try s.on(s.at(0, 0, 22, 1), zui.Switch{ .on = true, .label = "Newsletter", .focused = true });
    _ = try s.on(s.at(0, 1, 22, 1), zui.Switch{ .on = false, .label = "SMS alerts" });
}

fn drawButton(s: *Stage) !void {
    const book = try s.keep(zui.Button{ .label = "Book", .focused = true });
    try s.show(book, s.at(0, 0, book.width(), 1));
    const send = try s.keep(zui.Button{ .label = "Send", .busy = true });
    try s.show(send, s.at(book.width() + 1, 0, send.width(), 1));
    const cancel = try s.keep(zui.Button{ .label = "Cancel", .variant = .danger });
    try s.show(cancel, s.at(book.width() + send.width() + 2, 0, cancel.width(), 1));
}

fn drawField(s: *Stage) !void {
    const field = try s.keep(zui.Field{
        .label = "Name",
        .required = true,
        .label_width = 9,
        .error_message = "Required",
        .count = 0,
        .max_count = 40,
    });
    try s.show(field, s.area);
    const input = try s.once(zui.TextInput.init(s.arena));
    if (s.first) {
        input.placeholder = "your name";
        input.focused = true;
    }
    try s.show(input, field.inputArea(s.area));
}

fn drawDialog(s: *Stage) !void {
    try s.widget(zui.Paragraph{ .content = "Menu\nRamen\nPasta\nTacos\nSushi\nPho\nWine\nTea\nCoffee" });
    try s.widget(zui.Clear{ .dim = true });
    _ = try s.on(zui.centered(s.area, 32, 7), zui.Dialog{
        .title = " Quit ",
        .message = "Leave without ordering?",
        .buttons = &.{ "Yes", "No" },
        .selected = 1,
    });
}

fn drawGauge(s: *Stage) !void {
    _ = try s.on(s.at(0, 0, 24, 1), zui.Gauge{ .ratio = 0.68, .label = "68%" });
    _ = try s.on(s.at(0, 2, 24, 1), zui.Gauge{
        .ratio = 0.9,
        .segments = 8,
        .thresholds = &.{.{ .from = 0.8, .style = Style.default.withBg(.red) }},
    });
}

fn drawLineGauge(s: *Stage) !void {
    try s.widget(zui.LineGauge{
        .ratio = 0.68,
        .show_percentage = true,
        .filled_style = Style.default.withFg(.green),
    });
}

fn drawSparkline(s: *Stage) !void {
    const covers = [_]u64{ 2, 5, 9, 14, 22, 30, 27, 19, 12, 25, 34, 41, 38, 26, 15, 8 };
    try s.widget(zui.Sparkline{
        .data = &covers,
        .style = Style.default.withFg(.green),
        .thresholds = &.{.{ .from = 30, .style = Style.default.withFg(.yellow) }},
    });
}

fn drawBarChart(s: *Stage) !void {
    try s.widget(zui.BarChart{
        .bars = &.{
            .{ .label = "Ramen", .value = 42 },
            .{ .label = "Pasta", .value = 31 },
            .{ .label = "Tacos", .value = -17, .style = Style.default.withFg(.red) },
        },
        .show_axis = true,
        .bar_style = Style.default.withFg(.yellow),
        .bar_gap = 0,
    });
}

fn drawChart(s: *Stage) !void {
    const lunch = try s.once(@as([48]f64, undefined));
    const dinner = try s.once(@as([48]f64, undefined));
    for (lunch, dinner, 0..) |*a, *b, i| {
        const t = @as(f64, @floatFromInt(i)) * 0.14;
        a.* = 30 + 22 * @sin(t) + 6 * @sin(t * 2.7);
        b.* = 34 - 20 * @cos(t * 0.8);
    }
    try s.widget(zui.Chart{
        .datasets = &.{
            .{ .name = "lunch", .values = lunch, .style = Style.default.withFg(.cyan) },
            .{ .name = "dinner", .values = dinner, .style = Style.default.withFg(.yellow) },
        },
        .x_axis = .{ .labels = &.{ "Mon", "Wed", "Fri", "Sun" } },
        .y_axis = .{ .bounds = .{ 0, 80 } },
        .legend = true,
    });
}

fn drawCanvas(s: *Stage) !void {
    var canvas = zui.Canvas.init(s.buf, s.area);
    // A dot is about square, so equal units keep circles round.
    canvas.x_bounds = .{ 0, 56 };
    canvas.y_bounds = .{ 0, 32 };
    canvas.style = Style.default.withFg(.cyan);
    canvas.circle(14, 16, 12);
    canvas.fillCircle(14, 16, 5);
    canvas.style = Style.default.withFg(.yellow);
    canvas.rect(32, 6, 52, 26);
    canvas.line(32, 6, 52, 26);
    canvas.text(34, 29, "canvas", .{});
}

fn drawSpinner(s: *Stage) !void {
    _ = try s.on(s.at(0, 0, 18, 1), zui.Spinner{ .label = "test", .elapsed_ms = 65_000 });
    _ = try s.on(s.at(0, 1, 18, 1), zui.Spinner{ .label = "build", .elapsed_ms = 4_000, .state = .success });
    _ = try s.on(s.at(0, 2, 18, 1), zui.Spinner{ .label = "deploy", .state = .failure });
}

fn drawKeyMenu(s: *Stage) !void {
    try s.widget(zui.KeyMenu{
        .hints = &.{
            .{ .key = "enter", .description = "View" },
            .{ .key = "n", .description = "New" },
            .{ .key = "e", .description = "Edit" },
            .{ .key = "/", .description = "Filter" },
            .{ .key = "ctrl-d", .description = "Delete" },
        },
        .key_style = Style.default.withFg(.bright_blue).withBold(),
    });
}

fn drawKeyValues(s: *Stage) !void {
    try s.widget(zui.KeyValues{
        .entries = &.{
            .{ .label = "Context", .value = "staging" },
            .{ .label = "User", .value = "admin" },
            .{ .label = "Orders", .value = "31" },
        },
        .label_style = Style.default.withFg(.yellow),
    });
}

fn drawBreadcrumbs(s: *Stage) !void {
    try s.widget(zui.Breadcrumbs{
        .items = &.{ "menu", "orders", "42" },
        .style = Style.default.withFg(.black).withBg(.cyan),
        .active_style = Style.default.withFg(.black).withBg(.yellow),
    });
}

fn drawPrompt(s: *Stage) !void {
    const input = try s.once(@as(zui.TextInput, .init(s.arena)));
    if (s.first) try input.setText("ord");
    const area = s.at(0, 0, 24, 3);
    const prompt = try s.keep(@as(zui.Prompt, .{ .input = input, .suggestion = "orders", .suggestions = &.{ "orders", "ordinals" }, .selected = 0 }));
    try s.show(prompt, area);
    prompt.renderPopup(prompt.popupArea(area, s.area), s.buf);
}

fn drawAnsiText(s: *Stage) !void {
    try s.widget(zui.AnsiText{
        .content = "\x1b[32mINFO\x1b[0m  listening on :8080\n" ++
            "\x1b[33mWARN\x1b[0m  slow query\n" ++
            "\x1b[1;31mERROR\x1b[0m connection reset",
    });
}

fn drawGrid(s: *Stage) !void {
    const grid: zui.Grid = .{
        .columns = &.{ .{ .length = 9 }, .fill, .fill },
        .rows = &.{ .{ .length = 3 }, .fill },
        .overlap = 1,
    };
    const at = grid.named(enum { side, head, a, b }, s.area, &.{ &.{ .side, .head, .head }, &.{ .side, .a, .b } });
    for ([_]Rect{ at.get(.side), at.get(.head), at.get(.a), at.get(.b) }, [_][]const u8{ "side", "head", "a", "b" }) |area, name| {
        const block: zui.Block = .{ .borders = .rounded, .join = true };
        block.render(area, s.buf);
        _ = try s.on(block.innerArea(area), zui.Paragraph{ .content = name, .alignment = .center });
    }
}

fn drawStack(s: *Stage) !void {
    const labels = [_][]const u8{ "Ramen", "Pasta", "Tacos", "Pho", "Sushi", "Curry" };
    const sizes = try s.once(@as([labels.len]zui.Size, undefined));
    for (labels, sizes) |label, *size| size.* = .{ .width = @intCast(label.len + 2), .height = 1 };
    const areas = try s.once(@as([labels.len]Rect, undefined));
    const stack: zui.Stack = .{ .wrap = true, .gap = 1, .line_gap = 1 };
    for (stack.place(areas, s.area, sizes), labels) |area, label| {
        s.buf.fill(area, " ", Style.default.withBg(.blue));
        _ = s.buf.setString(area.x + 1, area.y, label, area.width -| 1, Style.default.withFg(.bright_white).withBg(.blue));
    }
}

fn drawScrollView(s: *Stage) !void {
    const page = try s.once(if (s.first) try zui.Buffer.init(s.arena, .init(0, 0, 48, 14)) else undefined);
    (zui.BarChart{ .bars = &.{
        .{ .label = "Ramen", .value = 42 }, .{ .label = "Pasta", .value = 31 }, .{ .label = "Tacos", .value = 17 },
        .{ .label = "Pho", .value = 24 },   .{ .label = "Sushi", .value = 38 }, .{ .label = "Curry", .value = 12 },
    }, .bar_style = Style.default.withFg(.yellow) }).render(page.area, page);
    try s.widget(zui.ScrollView{ .content = page, .y = 2 });
}

fn drawSplitPane(s: *Stage) !void {
    const split = try s.keep(@as(zui.SplitPane, .{ .ratio = 0.35, .focused = true }));
    const panes = split.panes(s.area);
    try s.show(split, s.area);
    _ = try s.on(panes.first, zui.List{ .items = &.{ "Mains", "Drinks", "Sweets" }, .selected = 0 });
    _ = try s.on(panes.second, zui.Paragraph{ .content = "Ramen\nPasta\nTacos\nPho" });
}

fn drawCollapsible(s: *Stage) !void {
    const open = try s.keep(@as(zui.Collapsible, .{ .title = .{ .text = "Allergens" }, .expanded = true, .focused = true }));
    try s.show(open, s.area);
    _ = try s.on(open.bodyArea(s.area), zui.Paragraph{ .content = "egg\nwheat" });
    _ = try s.on(s.at(0, 3, 24, 1), zui.Collapsible{ .title = .{ .text = "Nutrition" } });
}

fn drawAccordion(s: *Stage) !void {
    const flags = try s.keep([_]bool{ false, true, false });
    const accordion = try s.keep(@as(zui.Accordion, .{
        .sections = &.{ .{ .title = .{ .text = "Mains" } }, .{ .title = .{ .text = "Drinks" } }, .{ .title = .{ .text = "Sweets" } } },
        .open = flags,
        .cursor = 1,
        .focused = true,
    }));
    try s.show(accordion, s.area);
    _ = try s.on(accordion.bodyArea(1, s.area), zui.Paragraph{ .content = "Tea\nWine\nLemonade" });
}

fn drawCard(s: *Stage) !void {
    const card = try s.keep(@as(zui.Card, .{
        .header = .{ .text = "Order 42" },
        .extra = .{ .text = "19:04" },
        .footer = .{ .text = "table 7" },
    }));
    try s.show(card, s.area);
    _ = try s.on(card.bodyArea(s.area), zui.Paragraph{ .content = "2 Ramen\n1 Tea" });
}

fn drawDivider(s: *Stage) !void {
    _ = try s.on(s.at(0, 0, 24, 1), zui.Divider{});
    _ = try s.on(s.at(0, 1, 24, 1), zui.Divider{ .label = .{ .text = "or" } });
    _ = try s.on(s.at(0, 2, 24, 1), zui.Divider{ .label = .{ .text = "today" }, .alignment = .left, .symbol = "┄" });
}

fn drawDrawer(s: *Stage) !void {
    try s.widget(zui.Paragraph{ .content = "Menu\nRamen\nPasta\nTacos\nSushi\nPho" });
    try s.widget(zui.Clear{ .dim = true });
    const drawer = try s.keep(@as(zui.Drawer, .{ .is_open = true, .edge = .right, .size = .{ .length = 14 }, .title = " Cart" }));
    const panel = drawer.place(s.area);
    try s.show(drawer, panel);
    _ = try s.on(drawer.bodyArea(panel), zui.Paragraph{ .content = " 2 Ramen\n 1 Tea" });
}

fn drawStatusBar(s: *Stage) !void {
    try s.widget(zui.StatusBar{
        .left = &.{ .{ .content = .{ .text = "OPEN" }, .style = Style.default.withBold() }, .{ .content = .{ .text = "table 7" } } },
        .center = &.{.{ .content = .{ .text = "3 orders" } }},
        .right = &.{.{ .content = .{ .text = "19:04" } }},
    });
}

fn drawLink(s: *Stage) !void {
    s.text(0, 0, "Read the ");
    _ = try s.on(s.at(9, 0, 15, 1), zui.Link{ .url = "https://ziglang.org", .label = .{ .text = "Zig docs" } });
    _ = try s.on(s.at(0, 1, 24, 1), zui.Link{ .url = "https://ziglang.org" });
}

fn drawBigText(s: *Stage) !void {
    try s.widget(zui.BigText{ .content = "19:04", .style = Style.default.withFg(.cyan), .alignment = .center });
}

fn drawMarkdown(s: *Stage) !void {
    try s.widget(zui.Markdown{ .content =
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
    });
}

fn drawCodeView(s: *Stage) !void {
    try s.widget(zui.CodeView{
        .content = "pub fn total(items: []const Item) u32 {\n    var sum: u32 = 0;\n    for (items) |item| sum += item.price;\n    // Tip not included.\n    return sum;\n}\n",
        .language = &zui.syntax.zig,
        .markers = &.{.{ .line = 3, .style = Style.default.withFg(.red) }},
        .highlighted = .{ 3, 3 },
        .highlighted_line_style = Style.default.withBg(.{ .indexed = 236 }),
    });
}

fn drawDiffView(s: *Stage) !void {
    try s.widget(zui.DiffView{ .content =
        \\@@ -4,4 +4,5 @@ fn menu
        \\ .{ "Tea", 3 },
        \\-.{ "Ramen", 12 },
        \\+.{ "Ramen", 14 },
        \\+.{ "Pho", 11 },
        \\ .{ "Tacos", 9 },
        \\ .{ "Wine", 6 },
        \\
    });
}

fn drawJsonView(s: *Stage) !void {
    try s.widget(zui.JsonView{
        .content = "{\"id\": 42, \"paid\": true, \"items\": [{\"dish\": \"Ramen\", \"count\": 2}, {}], \"table\": {\"number\": 7}}",
        .open_depth = 3,
        .selected = 5,
    });
}

fn drawHexView(s: *Stage) !void {
    try s.widget(zui.HexView{ .content = "\x7fELF\x02\x01\x01\x00Ramen, Pasta\x00Tacos\x00\xff\xfe", .cursor = 8 });
}

fn drawLogView(s: *Stage) !void {
    const bytes = try s.once(@as([512]u8, undefined));
    const entries = try s.once(@as([16]zui.LogEntry, undefined));
    const ring = try s.keep(@as(zui.LogRing, .{ .bytes = bytes, .entries = entries }));
    if (s.first) {
        ring.push(.info, "order 41 paid");
        ring.push(.debug, "kitchen queue: 3");
        ring.push(.warn, "order 42 is late");
        ring.push(.err, "order 43: no more noodles");
    }
    const log = try s.keep(@as(zui.LogView, .{ .ring = ring }));
    if (s.first) {
        for ("order") |c| _ = log.filter.handleKey(.{ .code = .{ .char = c } });
    }
    try s.show(log, s.area);
}

fn drawPager(s: *Stage) !void {
    const pager = try s.keep(@as(zui.Pager, .{
        .content = "Ramen is a noodle soup.\nIt has broth, noodles, a sauce\nand toppings.\n\nThe noodles are made of wheat.\nTsukemen has cold noodles.\nAbura soba has no soup.\n",
        .title = "ramen.txt",
    }));
    if (s.first) {
        for ("noodles") |c| _ = pager.search.handleKey(.{ .code = .{ .char = c } });
    }
    try s.show(pager, s.area);
}

fn drawBadge(s: *Stage) !void {
    var x: u16 = 0;
    for ([_]zui.Badge{
        .{ .label = "open", .level = .success },
        .{ .label = "late", .count = 3, .level = .danger },
        .{ .label = "draft" },
        .{ .label = "v0.1", .variant = .outline, .level = .info },
    }) |badge| {
        badge.render(s.at(x, 0, badge.width(), 1), s.buf);
        x += badge.width() + 1;
    }
}

fn drawAlert(s: *Stage) !void {
    _ = try s.on(s.at(0, 0, 34, 4), zui.Alert{
        .title = "The kitchen closes soon",
        .message = .{ .text = "Last orders are at 21:30." },
        .level = .warning,
        .dismissible = true,
    });
}

fn drawToast(s: *Stage) !void {
    try s.widget(zui.Paragraph{ .content = "Menu\nRamen\nPasta\nTacos\nSushi\nPho\nWine" });
    const toast = try s.keep(@as(zui.Toast, .{}));
    if (s.first) {
        toast.push(.success, "Order sent");
        toast.push(.danger, "No more noodles");
    }
    try s.show(toast, s.area);
}

fn drawPopover(s: *Stage) !void {
    const button = s.at(1, 0, 11, 1);
    _ = try s.on(button, zui.Button{ .label = "Sort by" });
    const popover = try s.keep(@as(zui.Popover, .{ .anchor = button, .size = .{ .width = 14, .height = 3 } }));
    const place = popover.place(s.area);
    try s.show(popover, place);
    _ = try s.on(popover.bodyArea(place), zui.List{ .items = &.{ "Name", "Price", "Rating" }, .selected = 1 });
}

fn drawTooltip(s: *Stage) !void {
    s.text(2, 2, "Extras: egg, nori");
    try s.widget(zui.Tooltip{ .anchor = s.at(10, 2, 9, 1), .content = .{ .text = "Up to four" } });
}

fn drawProgressGroup(s: *Stage) !void {
    try s.widget(zui.ProgressGroup{
        .tasks = &.{
            .{ .label = "base.tar", .done = 48 << 20, .total = 48 << 20, .state = .success },
            .{ .label = "fonts.tar", .done = 9 << 20, .total = 20 << 20 },
            .{ .label = "docs.tar", .total = 12 << 20, .state = .waiting },
        },
        .unit = .bytes,
        .elapsed_ms = 12_000,
    });
}

fn drawStepper(s: *Stage) !void {
    const steps = [_]zui.Step{ .{ .label = "Cart" }, .{ .label = "Pay", .detail = "waiting for the card" }, .{ .label = "Eat" } };
    try s.widget(zui.Stepper{ .steps = &steps, .current = 1, .direction = .vertical });
}

fn drawSkeleton(s: *Stage) !void {
    try s.widget(zui.Skeleton{ .shape = .list, .step = 14 });
}

fn drawEmptyState(s: *Stage) !void {
    try s.widget(zui.EmptyState{
        .icon = "∅",
        .title = "No orders yet",
        .message = .{ .text = "New ones show up here." },
        .action = "Add one",
        .focused = true,
    });
}

fn drawStatTile(s: *Stage) !void {
    const history = [_]f64{ 3, 5, 4, 6, 8, 7, 9, 12, 11, 14, 13, 16, 15, 18 };
    _ = try s.on(s.at(0, 0, 19, 6), zui.StatTile{ .label = "Orders today", .value = "142", .change = 12.5, .history = &history, .big = true });
    _ = try s.on(s.at(21, 0, 21, 6), zui.StatTile{ .label = "Waiting time", .value = "9:30", .change = 4.2, .rising_is = .bad, .history = &history, .big = true });
}

fn drawComboBox(s: *Stage) !void {
    const input = try s.once(@as(zui.TextInput, .init(s.arena)));
    if (s.first) try input.setText("pa");
    const field = s.at(0, 0, 24, 1);
    const combo = try s.keep(@as(zui.ComboBox, .{ .input = input, .options = &.{ "Ramen", "Pasta", "Tacos", "Pad thai" }, .is_open = true, .highlight = 1, .focused = true }));
    try s.show(combo, field);
    combo.renderPopup(combo.popupArea(field, s.area), s.buf);
}

fn drawTagInput(s: *Stage) !void {
    const input = try s.once(@as(zui.TextInput, .init(s.arena)));
    if (s.first) try input.setText("mis");
    const tags = try s.keep(@as(zui.TagInput, .{ .input = input, .focused = true }));
    if (s.first) tags.paste("egg,nori,corn");
    try s.show(tags, s.area);
}

fn drawMaskedInput(s: *Stage) !void {
    const phone = try s.keep(@as(zui.MaskedInput, .{ .pattern = "(###) ###-####" }));
    if (s.first) phone.setText("55512");
    try s.show(phone, s.at(0, 0, 24, 1));
    const date = try s.keep(@as(zui.MaskedInput, .{ .pattern = "####-##-##" }));
    if (s.first) date.setText("2027");
    try s.show(date, s.at(0, 1, 24, 1));
}

fn drawPinInput(s: *Stage) !void {
    const pin = try s.keep(@as(zui.PinInput, .{ .group = 3, .focused = true }));
    if (s.first) pin.paste("190");
    try s.show(pin, s.area);
}

fn drawSegmentedControl(s: *Stage) !void {
    try s.widget(zui.SegmentedControl{ .options = &.{ "Small", "Medium", "Large" }, .selected = 1, .focused = true });
}

fn drawRating(s: *Stage) !void {
    try s.widget(zui.Rating{ .value = 4, .label = " 4 of 5" });
}

fn drawColorPicker(s: *Stage) !void {
    try s.widget(zui.ColorPicker{ .value = .{ .r = 245, .g = 158, .b = 11 }, .cursor = 10, .focused = true });
}

fn drawTransferList(s: *Stage) !void {
    const chosen = try s.keep([_]bool{ false, true, false, true, false });
    try s.widget(zui.TransferList{ .items = &.{ "Egg", "Nori", "Corn", "Miso", "Chili" }, .chosen = chosen, .cursors = .{ 1, 0 }, .focused = true });
}

fn drawKeyRecorder(s: *Stage) !void {
    _ = try s.on(s.at(0, 0, 34, 1), zui.KeyRecorder{ .recording = true, .focused = true });
    _ = try s.on(s.at(0, 1, 34, 1), zui.KeyRecorder{ .value = zui.keymap.parseChord("ctrl+s"), .taken = &.{.{ .key = "ctrl+s", .name = "Save" }} });
}

fn drawForm(s: *Stage) !void {
    const Order = zui.FormOf(enum { name, email, send });
    const form = try s.keep(@as(Order, .{ .fields = .init(.{
        .name = .{ .label = "Name", .required = true },
        .email = .{ .label = "Email", .error_message = "Not an address" },
        .send = .{},
    }) }));
    if (s.first) {
        form.gap = 0;
        form.focus.set(.email);
        form.place(s.area);
    }
    try s.show(form, s.area);
    const line = Style.default.withUnderline();
    for ([_]Rect{ form.inputArea(.name, s.area), form.inputArea(.email, s.area) }, [_][]const u8{ "Kim", "kim@home" }) |area, value| {
        s.buf.fill(area, " ", line);
        _ = s.buf.setString(area.x, area.y, value, area.width, line);
    }
    _ = try s.on(form.inputArea(.send, s.area), zui.Button{ .label = "Send" });
}

fn drawPaginator(s: *Stage) !void {
    try s.widget(zui.Paginator{ .total = 195, .page_size = 10, .page = 8, .focused = true });
}

fn drawFilterBar(s: *Stage) !void {
    const input = try s.once(@as(zui.TextInput, .init(s.arena)));
    if (s.first) try input.setText("status:open price>10 -late cost:3");
    try s.widget(zui.FilterBar{ .input = input, .fields = &.{ "status", "price" }, .focused = true });
}

fn drawDataGrid(s: *Stage) !void {
    const input = try s.once(@as(zui.TextInput, .init(s.arena)));
    const Orders = struct {
        fn commit(_: *anyopaque, _: usize, _: usize, _: []const u8) ?[]const u8 {
            return "Not a number";
        }
        fn isChanged(_: *anyopaque, row: usize, column: usize) bool {
            return row == 0 and column == 1;
        }
    };
    const grid = try s.keep(@as(zui.DataGrid, .{
        .table = .{
            .columns = &.{ .{ .title = "Dish" }, .{ .title = "Count", .width = .{ .length = 7 } }, .{ .title = "Price", .width = .{ .length = 5 }, .alignment = .right } },
            .rows = &.{ &.{ "Ramen", "3", "12" }, &.{ "Tacos", "2", "9" }, &.{ "Tea", "1", "3" } },
            .selected = 1,
            .selected_column = 1,
        },
        .input = input,
        .focused = true,
        .context = input,
        .commit = Orders.commit,
        .isChanged = Orders.isChanged,
    }));
    if (s.first) {
        for ("two") |c| _ = try grid.handleKey(.{ .code = .{ .char = c } }, s.area);
        _ = try grid.handleKey(.{ .code = .enter }, s.area);
    }
    try s.show(grid, s.area);
}

fn drawTreeTable(s: *Stage) !void {
    const Sizes = struct {
        fn cellAt(_: *const anyopaque, node: *const zui.TreeNode, column: usize, scratch: []u8) zui.Content {
            if (column == 2) return .{ .text = if (node.children.len > 0) "folder" else "file" };
            return .{ .text = zui.format.size(node.id, scratch) };
        }
    };
    const widgets = try s.keep([_]zui.TreeNode{ .{ .label = "list.zig", .id = 18_000 }, .{ .label = "table.zig", .id = 34_000 } });
    const files = try s.keep([_]zui.TreeNode{ .{ .label = "widget", .children = widgets, .expanded = true, .id = 52_000 }, .{ .label = "root.zig", .id = 6_100 } });
    const roots = try s.keep([_]zui.TreeNode{.{ .label = "src", .children = files, .expanded = true, .id = 58_100 }});
    try s.widget(zui.TreeTable{
        .tree = .{ .roots = roots, .selected = 2 },
        .columns = &.{ .{ .title = "Name" }, .{ .title = "Size", .width = .{ .length = 8 }, .alignment = .right }, .{ .title = "Kind", .width = .{ .length = 6 } } },
        .context = roots,
        .cellAt = Sizes.cellAt,
    });
}

fn drawGroupedTable(s: *Stage) !void {
    const Menu = struct {
        const rows = [_][2][]const u8{ .{ "Ramen", "12.00" }, .{ "Tacos", "9.00" }, .{ "Tea", "3.00" }, .{ "Wine", "7.00" } };
        fn cellAt(_: *const anyopaque, row: usize, column: usize, _: []u8) zui.Content {
            return .{ .text = rows[row][column] };
        }
    };
    const folded = try s.keep([_]bool{ false, false, true });
    try s.widget(zui.GroupedTable{
        .columns = &.{ .{ .title = "Order" }, .{ .title = "Price", .width = .{ .length = 7 }, .alignment = .right } },
        .source = .{ .context = folded, .count = 4, .cellAt = Menu.cellAt },
        .groups = &.{
            .{ .title = "Mains", .first = 0, .count = 2, .totals = &.{ "", "21.00" } },
            .{ .title = "Drinks", .first = 2, .count = 1, .totals = &.{ "", "3.00" } },
            .{ .title = "Bar", .first = 3, .count = 1, .totals = &.{ "", "7.00" } },
        },
        .folded = folded,
        .selected = 1,
    });
}

fn drawPivotTable(s: *Stage) !void {
    try s.widget(zui.PivotTable{
        .corner = "Dish",
        .rows = &.{ "Ramen", "Pasta", "Tacos" },
        .columns = &.{ "Mon", "Tue", "Wed" },
        .values = &.{ &.{ 14, 12, 19 }, &.{ 8, null, 11 }, &.{ 5, 9, 7 } },
        .label_width = 8,
        .column_width = 6,
        .selected_row = 1,
        .selected_column = 2,
        .focused = true,
    });
}

fn drawPropertyGrid(s: *Stage) !void {
    const name = try s.once(@as(zui.TextInput, .init(s.arena)));
    if (s.first) try name.setText("Kim");
    const window = try s.keep(true);
    const seats = try s.keep(@as(i64, 4));
    const menu = try s.keep(@as(usize, 1));
    try s.widget(zui.PropertyGrid{
        .properties = &.{
            .{ .name = "Booking", .value = .heading },
            .{ .name = "Name", .value = .{ .text = name } },
            .{ .name = "Seats", .value = .{ .number = .{ .value = seats, .min = 1, .max = 12 } }, .help = "Left and Right change it" },
            .{ .name = "By the window", .value = .{ .flag = window } },
            .{ .name = "Menu", .value = .{ .choice = .{ .selected = menu, .options = &.{ "lunch", "dinner" } } } },
            .{ .name = "Number", .value = .{ .fixed = "42" } },
        },
        .selected = 2,
        .focused = true,
    });
}

fn drawMasterDetail(s: *Stage) !void {
    const view = try s.keep(@as(zui.MasterDetail, .{ .min_width = 30 }));
    const at = view.areas(s.area);
    try s.show(view, s.area);
    _ = try s.on(at.master, zui.List{ .items = &.{ "Order 41", "Order 42", "Order 43" }, .selected = 1 });
    _ = try s.on(at.detail, zui.KeyValues{ .entries = &.{ .{ .label = "Table", .value = "7" }, .{ .label = "Items", .value = "2 Ramen, Tea" }, .{ .label = "State", .value = "cooking" } } });
}

fn drawKanban(s: *Stage) !void {
    const cards = try s.keep([_]zui.KanbanCard{
        .{ .title = "Order 43", .detail = "table 2" },
        .{ .title = "Order 44", .detail = "take away" },
        .{ .title = "Order 42", .detail = "table 7", .column = 1 },
        .{ .title = "Order 40", .detail = "table 1", .column = 2 },
    });
    try s.widget(zui.Kanban{ .columns = &.{ "New", "Cooking", "Done" }, .cards = cards, .selected = 2, .column = 1, .focused = true });
}

fn drawTimeline(s: *Stage) !void {
    try s.widget(zui.Timeline{ .events = &.{
        .{ .time = "19:04", .title = .{ .text = "Order sent" }, .detail = .{ .text = "2 Ramen and a tea" }, .level = .info },
        .{ .time = "19:09", .title = .{ .text = "Out of noodles" }, .detail = .{ .text = "Swapped for udon" }, .level = .warning },
        .{ .time = "19:21", .title = .{ .text = "Served" }, .level = .success },
        .{ .time = "19:58", .title = .{ .text = "Paid" }, .level = .success },
    } });
}

fn drawAreaChart(s: *Stage) !void {
    try s.widget(zui.AreaChart{
        .datasets = &.{ .{ .name = "Ramen", .values = &.{ 4, 7, 5, 9, 12, 8, 10 } }, .{ .name = "Tacos", .values = &.{ 3, 4, 6, 5, 4, 7, 6 } }, .{ .name = "Tea", .values = &.{ 1, 2, 2, 4, 3, 3, 1 } } },
        .stacked = true,
        .y_bounds = .{ 0, 25 },
        .x_axis = .{ .labels = &.{ "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" } },
        .y_axis = .{},
        .legend = true,
    });
}

fn drawScatterPlot(s: *Stage) !void {
    try s.widget(zui.ScatterPlot{
        .groups = &.{
            .{ .name = "Lunch", .points = &.{ .{ 8, 12 }, .{ 11, 10 }, .{ 13, 15 }, .{ 15, 14 }, .{ 18, 19 }, .{ 20, 17 } } },
            .{ .name = "Dinner", .points = &.{ .{ 14, 26 }, .{ 19, 31 }, .{ 24, 29 }, .{ 27, 36 }, .{ 32, 41 }, .{ 35, 38 } }, .symbol = "▲" },
        },
        .x_axis = .{ .bounds = .{ 0, 50 }, .title = "min" },
        .y_axis = .{ .bounds = .{ 0, 50 } },
        .legend = true,
    });
}

fn drawHistogram(s: *Stage) !void {
    const bins = try s.keep([_]u64{ 1, 2, 4, 9, 14, 17, 15, 11, 8, 5, 3, 1, 1 });
    try s.widget(zui.Histogram{ .bins = bins, .bounds = .{ 0, 26 }, .x_axis = .{ .title = "min" }, .y_axis = .{} });
}

fn drawHeatmap(s: *Stage) !void {
    try s.widget(zui.Heatmap{
        .values = &.{ &.{ 2, 5, 14, 9, 4, 12 }, &.{ 1, 6, 12, 7, 5, 16 }, &.{ 3, 9, 19, 12, 8, 24 } },
        .row_labels = &.{ "Thu", "Fri", "Sat" },
        .column_labels = &.{ "10h", "11h", "12h", "13h", "18h", "19h" },
        .column_width = 5,
        .gap = 1,
        .show_values = true,
        .show_scale = true,
    });
}

fn drawBoxPlot(s: *Stage) !void {
    const ramen = try s.keep([_]f64{ 8, 9, 10, 11, 12, 12, 13, 14, 16, 24 });
    const tacos = try s.keep([_]f64{ 4, 5, 6, 7, 7, 8, 9, 12 });
    try s.widget(zui.BoxPlot{ .groups = &.{ .of("Ramen", ramen), .of("Tacos", tacos) }, .axis = .{ .title = "min" } });
}

fn drawCandlestickChart(s: *Stage) !void {
    const candles = try s.once(@as([17]zui.Candle, undefined));
    var price: f64 = 20;
    for (candles, 0..) |*candle, i| {
        const t: f64 = @floatFromInt(i);
        const close = price + 3 * @sin(t * 0.9) + 0.4;
        candle.* = .{ .open = price, .close = close, .high = @max(price, close) + 1 + @mod(t, 3) * 0.5, .low = @min(price, close) - 1 - @mod(t, 2), .volume = 4 + @mod(t * 7, 9) };
        price = close;
    }
    candles[0].label = "Mar";
    candles[8].label = "Apr";
    try s.widget(zui.CandlestickChart{ .candles = candles });
}

fn drawPieChart(s: *Stage) !void {
    try s.widget(zui.PieChart{ .slices = &.{ .{ .label = "Ramen", .value = 45 }, .{ .label = "Tacos", .value = 30 }, .{ .label = "Pasta", .value = 17 }, .{ .label = "Tea", .value = 8 } }, .hole = 0.5 });
}

fn drawRadarChart(s: *Stage) !void {
    try s.widget(zui.RadarChart{
        .axes = &.{ .{ .label = "Taste", .max = 5 }, .{ .label = "Price", .max = 5 }, .{ .label = "Speed", .max = 5 }, .{ .label = "Size", .max = 5 }, .{ .label = "Spice", .max = 5 } },
        .datasets = &.{ .{ .name = "Ramen", .values = &.{ 5, 2, 3, 4, 3 } }, .{ .name = "Tacos", .values = &.{ 3.5, 4, 5, 2, 4.5 } } },
        .legend = true,
    });
}

fn drawTreemap(s: *Stage) !void {
    try s.widget(zui.Treemap{ .items = &.{
        .{ .label = "Ramen", .value = 420 }, .{ .label = "Tacos", .value = 260 }, .{ .label = "Pasta", .value = 180 },
        .{ .label = "Tea", .value = 90 },    .{ .label = "Pho", .value = 70 },    .{ .label = "Wine", .value = 60 },
    } });
}

fn drawDialGauge(s: *Stage) !void {
    try s.widget(zui.DialGauge{ .value = 78, .unit = "%", .label = "Tables taken", .thresholds = &.{ .{ .from = 0, .style = Style.default.withFg(.green) }, .{ .from = 50, .style = Style.default.withFg(.yellow) }, .{ .from = 85, .style = Style.default.withFg(.red) } } });
}

fn drawCalendar(s: *Stage) !void {
    try s.widget(zui.Calendar{ .cursor = .init(2027, 3, 18), .selected = .init(2027, 3, 11), .today = .init(2027, 3, 9), .marked = &.{ .init(2027, 3, 5), .init(2027, 3, 24) }, .focused = true });
}

fn drawDatePicker(s: *Stage) !void {
    const picker = try s.keep(@as(zui.DatePicker, .{ .calendar = .{ .cursor = .init(2027, 3, 11) }, .focused = true }));
    if (s.first) {
        picker.setValue(.init(2027, 3, 11));
        _ = picker.handleKey(.{ .code = .down });
    }
    const field = s.at(0, 0, 24, 1);
    try s.show(picker, field);
    picker.renderPopup(picker.popupArea(field, s.area), s.buf);
}

fn drawTimePicker(s: *Stage) !void {
    try s.widget(zui.TimePicker{ .hour = 19, .minute = 30, .part = .minute, .twelve_hour = true, .show_seconds = true, .focused = true });
}

fn drawDateRangePicker(s: *Stage) !void {
    try s.widget(zui.DateRangePicker{ .calendar = .{ .cursor = .init(2027, 3, 18), .today = .init(2027, 3, 18) }, .start = .init(2027, 3, 12), .end = .init(2027, 3, 18), .focused = true });
}

fn drawAgenda(s: *Stage) !void {
    try s.widget(zui.Agenda{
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
    });
}

fn drawClock(s: *Stage) !void {
    try s.widget(zui.Clock{ .ms = (19 * 3600 + 42 * 60 + 8) * 1000 });
}

fn drawPathInput(s: *Stage) !void {
    const input = try s.once(@as(zui.TextInput, .init(s.arena)));
    if (s.first) try input.setText("src/widget/ta");
    const path = try s.keep(@as(zui.PathInput, .{ .input = input, .dir = std.Io.Dir.cwd(), .is_open = true, .highlight = 0, .focused = true }));
    if (s.first) {
        @memcpy(path.names[0..20], "table.ziptabs.zigtag");
        path.names[8] = 'g';
        path.ranges[0] = .{ .start = 0, .len = 9, .folder = false };
        path.ranges[1] = .{ .start = 9, .len = 8, .folder = false };
        path.ranges[2] = .{ .start = 17, .len = 3, .folder = true };
        path.len = 3;
    }
    const field = s.at(0, 0, 30, 1);
    try s.show(path, field);
    path.renderPopup(path.popupArea(field, s.area), s.buf);
}

fn drawFileBrowser(s: *Stage) !void {
    const names = try s.keep("docssrcbuild.zigREADME.md".*);
    const entries = try s.keep([_]zui.FileEntry{
        .{ .start = 0, .len = 4, .folder = true },
        .{ .start = 4, .len = 3, .folder = true },
        .{ .start = 7, .len = 9, .folder = false },
        .{ .start = 16, .len = 9, .folder = false },
    });
    const browser = try s.keep(@as(zui.FileBrowser, .{ .names = names, .entries = entries, .len = 4, .selected = 3, .preview = 55 }));
    const path = "/home/kim/zigtui";
    @memcpy(browser.path_bytes[0..path.len], path);
    if (s.first) browser.path_len = path.len;
    try s.show(browser, s.area);
    _ = try s.on(browser.areas(s.area).preview, zui.Markdown{ .content = "# zigtui\n\nTerminal apps in **Zig**." });
}

fn drawImage(s: *Stage) !void {
    const picture = try s.once(@as([64 * 36]zui.Color.Rgb, undefined));
    for (picture, 0..) |*p, i| {
        const x: f64 = @floatFromInt(i % 64);
        const y: f64 = @floatFromInt(i / 64);
        const hill = 25 - 5 * @sin(x / 9) - 2 * @sin(x / 3.7);
        const sun = std.math.hypot(x - 45, y - 12);
        p.* = if (y > hill) .{ .r = 20, .g = @intFromFloat(70 + (y - hill) * 5), .b = 60 } else if (sun < 7) .{ .r = 255, .g = 225, .b = 130 } else .{ .r = @intFromFloat(70 + y * 5), .g = @intFromFloat(60 + y * 3), .b = @intFromFloat(140 - y * 2) };
    }
    try s.widget(zui.Image{ .pixels = picture, .width = 64, .height = 36 });
}

fn drawQrCode(s: *Stage) !void {
    (try zui.QrCode.init("https://github.com/dbrrt/zigtui", .low)).render(s.area, s.buf);
}

fn drawStatusGrid(s: *Stage) !void {
    const items = try s.keep(@as([60]zui.StatusItem, @splat(.{ .name = "table" })));
    if (s.first) {
        items[7].level = .warning;
        items[21] = .{ .name = "oven-2", .level = .danger, .detail = "door open for 4 min" };
        items[35].level = .neutral;
        items[44].level = .warning;
    }
    try s.widget(zui.StatusGrid{ .items = items, .selected = 21 });
}

fn drawCoreMeters(s: *Stage) !void {
    try s.widget(zui.CoreMeters{ .values = &.{ 0.34, 0.91, 0.12, 0.66, 0.48, 0.05, 0.73, 0.27 } });
}

fn drawGanttChart(s: *Stage) !void {
    try s.widget(zui.GanttChart{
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
    });
}

fn drawTraceWaterfall(s: *Stage) !void {
    try s.widget(zui.TraceWaterfall{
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
    });
}

fn drawFlamegraph(s: *Stage) !void {
    const frames = try zui.FlameFrame.fromFolded(s.arena, "main;serve;order;parse 14\nmain;serve;order;save 22\nmain;serve;order 6\nmain;serve;menu;render 18\nmain;serve 4\nmain;idle 9\nmain;cook;stir 12\nmain;cook;chop 15\n");
    try s.widget(zui.Flamegraph{ .frames = frames, .selected = 7, .focused = true });
}

fn drawGraphView(s: *Stage) !void {
    try s.widget(zui.GraphView{
        .nodes = &.{ .{ .label = "order" }, .{ .label = "kitchen" }, .{ .label = "bar" }, .{ .label = "stock" }, .{ .label = "table" } },
        .edges = &.{ .{ .from = 0, .to = 1 }, .{ .from = 0, .to = 2 }, .{ .from = 0, .to = 3 }, .{ .from = 1, .to = 4 }, .{ .from = 2, .to = 4 } },
        .selected = 1,
        .focused = true,
    });
}

fn drawGitGraph(s: *Stage) !void {
    try s.widget(zui.GitGraph{ .commits = &.{
        .{ .id = "7", .parents = &.{ "5", "6" }, .summary = "Merge soups", .refs = &.{"main"}, .author = "Kim" },
        .{ .id = "6", .parents = &.{"4"}, .summary = "Add ramen", .author = "Noor" },
        .{ .id = "5", .parents = &.{ "3", "t" }, .summary = "Merge drinks", .author = "Kim" },
        .{ .id = "t", .parents = &.{"3"}, .summary = "Add tea", .refs = &.{"drinks"}, .author = "Lee" },
        .{ .id = "4", .parents = &.{"3"}, .summary = "Add broth", .author = "Noor" },
        .{ .id = "3", .parents = &.{"2"}, .summary = "Fix prices", .author = "Kim" },
        .{ .id = "2", .summary = "First menu", .author = "Kim" },
    }, .author_width = 6, .selected = 1, .focused = true });
}

fn drawMergeView(s: *Stage) !void {
    const merge = try s.once(if (s.first) try zui.Merge.init(s.arena, "# Menu\nramen 12\ntacos 9\n\nOpen daily\n", "# Menu\nramen 13\ntacos 9\n\nOpen daily\ntea 3\n", "# Menu\nramen 14\ntacos 9\n\nClosed on Monday\n") else undefined);
    const choices = try s.keep([_]zui.MergeChoice{ .theirs, .open });
    try s.widget(zui.MergeView{ .chunks = merge.chunks, .choices = choices, .current = 1, .focused = true });
}

fn drawTerminalPane(s: *Stage) !void {
    const cells = try s.once(@as([44 * 20]zui.Cell, undefined));
    const emulator = try s.once(@as(zui.Emulator, if (s.first) .init(cells, 44, .{ .width = 42, .height = 5 }) else undefined));
    if (s.first) emulator.write("\x1b[1;32m~/menu\x1b[m $ zig build test\r\n\x1b[32m✓\x1b[m 512 tests passed\r\n\x1b[1;32m~/menu\x1b[m $ git status -s\r\n\x1b[31m M\x1b[m soups.md\r\n\x1b[1;32m~/menu\x1b[m $ ");
    const box = try s.keep(@as(zui.Block, .{ .title = " zsh ", .style = zui.Style.default.withDim() }));
    try s.show(box, s.area);
    _ = try s.on(box.innerArea(s.area), zui.TerminalPane{ .emulator = emulator, .focused = true });
}

fn drawMenuBar(s: *Stage) !void {
    const file = [_]zui.MenuItem{
        .{ .label = "New order", .key = "ctrl+n" },
        .{ .label = "Open recent", .items = &.{ .{ .label = "Table 4" }, .{ .label = "Table 7" } } },
        .separator,
        .{ .label = "Sound", .checked = true },
        .{ .label = "Print", .key = "ctrl+p", .disabled = true },
        .{ .label = "Quit", .key = "q" },
    };
    const bar = try s.once(@as(zui.MenuBar, .{ .menus = &.{ .{ .label = "File", .items = &file }, .{ .label = "Edit", .items = &.{} }, .{ .label = "View", .items = &.{} } } }));
    if (s.first) {
        bar.open(0, s.area);
        bar.popup.path[0] = 1;
        bar.popup.path[1] = 0;
        bar.popup.depth = 1;
    }
    try s.show(bar, s.area);
    bar.renderPopup(s.area, s.buf);
}

fn drawContextMenu(s: *Stage) !void {
    try s.widget(zui.Paragraph{ .content = "ramen      12\ntacos       9\npho        11\ndal         8" });
    const menu = try s.keep(@as(zui.ContextMenu, .{ .items = &.{ .{ .label = "Edit", .key = "e" }, .{ .label = "Duplicate", .key = "d" }, .separator, .{ .label = "Delete", .key = "del" } } }));
    if (s.first) {
        menu.openAt(.init(6, 1, 1, 1));
        menu.path[0] = 1;
    }
    try s.show(menu, s.area);
}

fn drawCommandPalette(s: *Stage) !void {
    const palette = try s.keep(@as(zui.CommandPalette, .{ .commands = &.{
        .{ .id = 0, .name = "Open file", .key = "ctrl+o", .group = "File" },
        .{ .id = 1, .name = "Open folder", .group = "File" },
        .{ .id = 2, .name = "Toggle focus mode", .key = "f11", .group = "View" },
        .{ .id = 3, .name = "Close all", .group = "File" },
        .{ .id = 4, .name = "Reopen first tab", .group = "View" },
    }, .max_rows = 5 }));
    if (s.first) {
        palette.open();
        for ("opf") |c| _ = palette.handleKey(.{ .code = .{ .char = c } }, s.area);
    }
    try s.show(palette, s.area);
}

fn drawHelpOverlay(s: *Stage) !void {
    try s.widget(zui.HelpOverlay{ .is_open = true, .column_width = 28, .key_width = 13, .items = &.{
        .{ .keys = &.{ "q", "ctrl+c" }, .description = "Quit", .group = "App" },
        .{ .keys = &.{"?"}, .description = "This help", .group = "App" },
        .{ .keys = &.{ "up", "k" }, .description = "Previous", .group = "List" },
        .{ .keys = &.{ "down", "j" }, .description = "Next", .group = "List" },
        .{ .keys = &.{"/"}, .description = "Search", .group = "List" },
        .{ .keys = &.{"enter"}, .description = "Open", .group = "Order" },
        .{ .keys = &.{"ctrl+p"}, .description = "Print", .group = "Order" },
    } });
}

fn drawViewStackOf(s: *Stage) !void {
    const Screen = enum { orders, order, dish };
    const views = try s.keep(@as(zui.ViewStackOf(Screen), .init(.orders, "Orders")));
    if (s.first) {
        views.push(.order, "Order 42", 0);
        views.push(.dish, "Ramen", 0);
    }
    try s.show(views, s.area);
    _ = try s.on(views.bodyArea(s.area), zui.Paragraph{ .content = "\nNo egg, extra noodles\nTable 7, in 12 minutes" });
}

fn drawWizard(s: *Stage) !void {
    const wizard = try s.keep(@as(zui.Wizard, .{ .steps = &.{ .{ .label = "Table" }, .{ .label = "Guests" }, .{ .label = "Confirm" } }, .current = 1, .focused = true, .error_message = "At least one guest" }));
    try s.show(wizard, s.area);
    _ = try s.on(wizard.bodyArea(s.area), zui.Paragraph{ .content = "How many guests?\n0" });
}

fn drawNotificationCenter(s: *Stage) !void {
    const center = try s.keep(@as(zui.NotificationCenter, .{ .now = 10_000, .focused = true }));
    if (s.first) {
        center.push(.info, "New menu from Monday", .{ .at = 1000 });
        center.push(.success, "Backup done", .{ .at = 6000 });
        center.push(.danger, "Kitchen printer has no paper", .{ .at = 9500, .action = "Retry" });
        center.items[1].read = true;
        center.items[2].read = true;
        center.selected = 0;
    }
    try s.show(center, s.area);
}

fn drawSettingsView(s: *Stage) !void {
    const sound = try s.keep(true);
    const volume = try s.keep(@as(i64, 60));
    const theme = try s.keep(@as(usize, 1));
    try s.widget(zui.SettingsView{ .sections = &.{
        .{ .name = "General", .properties = &.{
            .{ .name = "Theme", .value = .{ .choice = .{ .selected = theme, .options = &.{ "Light", "Dark" } } } },
            .{ .name = "Sound", .value = .{ .flag = sound }, .help = "Ring when an order is ready" },
            .{ .name = "Volume", .value = .{ .number = .{ .value = volume, .unit = "%" } } },
        } },
        .{ .name = "Kitchen", .properties = &.{} },
        .{ .name = "Printing", .properties = &.{} },
    }, .part = .settings, .focused = true, .sidebar_width = 11, .grid = .{ .properties = &.{}, .selected = 1, .name_width = 10 } });
}

fn drawChatView(s: *Stage) !void {
    const composer = try s.once(@as(zui.TextArea, .init(s.arena)));
    if (s.first) composer.placeholder = "Write a message";
    try s.widget(zui.ChatView{ .messages = &.{
        .{ .author = "Kim", .note = "12:04", .text = "Is the ramen for table 7 ready?" },
        .{ .author = "Noor", .note = "12:05", .text = "Two more minutes", .own = true },
        .{ .author = "Kim", .text = "Great, they are", .streaming = true },
    }, .composer = composer, .focused = true });
}

fn drawDockLayout(s: *Stage) !void {
    const dock = try s.keep(@as(zui.DockLayout, .init(&.{ "Files", "menu.md", "soups.md", "Log" }, 0)));
    if (s.first) {
        dock.add(1, 0, .right);
        dock.add(2, 1, .tab);
        dock.add(3, 2, .below);
        dock.focus(2);
        dock.nodes[0].split.pane.ratio = 0.3;
    }
    try s.show(dock, s.area);
    if (dock.paneArea(0, s.area)) |pane| _ = try s.on(pane, zui.Paragraph{ .content = "menu.md\nsoups.md" });
    if (dock.paneArea(2, s.area)) |pane| _ = try s.on(pane, zui.Paragraph{ .content = "# Soups\nramen 12" });
    if (dock.paneArea(3, s.area)) |pane| _ = try s.on(pane, zui.Paragraph{ .content = "saved soups.md" });
}
