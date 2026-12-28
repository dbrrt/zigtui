//! A small restaurant app with tabs, a form and a dialog. `--screenshot order`
//! prints one frame as text.

const std = @import("std");
const zui = @import("zui");

const menu_items = [_][]const u8{
    "Ramen",      "Tomato Soup", "Hamburgers", "Cheeseburgers",
    "Currywurst", "Okonomiyaki", "Pasta",      "Fillet Mignon",
    "Caviar",     "Just Wine",   "Sushi",      "Pierogi",
    "Falafel",    "Pho",         "Bibimbap",   "Tacos",
};

const stock_rows = [_][]const []const u8{
    &.{ "Ramen", "12", "¥800" },
    &.{ "Pasta", "31", "€9.50" },
    &.{ "Tacos", "0", "$3.00" },
    &.{ "Sushi", "7", "¥1200" },
    &.{ "Pho", "19", "₫45000" },
};

/// Covers per hour, for the sparkline.
const covers = [_]u64{ 2, 5, 9, 14, 22, 30, 27, 19, 12, 25, 34, 41, 38, 26, 15, 8 };

const Tab = enum(usize) { menu = 0, stock = 1, order = 2, stats = 3, setup = 4, form = 5 };

/// Field order for the form tab's focus ring.
const FormField = enum { name, password, table, guests, tip, seating, newsletter, submit, reset };

const Model = struct {
    tabs: zui.Tabs = .{ .titles = &.{ "Menu", "Stock", "Order", "Stats", "Setup", "Form" } },
    list: zui.List = .{ .items = &menu_items, .selected = 0 },
    table: zui.Table = .{
        .header = &.{ "item", "qty", "price" },
        .rows = &stock_rows,
        .widths = &.{ .fill, .{ .length = 5 }, .{ .length = 8 } },
        .selected = 0,
        .sortable = true,
    },
    input: zui.TextInput,
    spinner: zui.Spinner = .{ .frames = .dot },
    orders: std.ArrayList([]const u8) = .empty,
    allocator: std.mem.Allocator,
    status: []const u8 = "",

    // Where the last frame drew things, for the mouse.
    screen: zui.Rect = .{},
    tabs_area: zui.Rect = .{},
    body_area: zui.Rect = .{},
    /// Scroll to the selection on the next frame. Not on every frame, or
    /// the wheel could not move away from it.
    follow: bool = true,
    stock_order: [stock_rows.len]usize = undefined,

    // Stats tab.
    series: [48]f64 = @splat(0),

    // Setup tab. The tree's child slices point back into this struct, so
    // `wire` re-establishes them rather than storing them at init time
    // (the struct is copied out of `init` by value).
    mains: [4]zui.TreeNode = .{
        .{ .label = "Ramen" },
        .{ .label = "Pasta" },
        .{ .label = "Tacos" },
        .{ .label = "Pho" },
    },
    drinks: [2]zui.TreeNode = .{ .{ .label = "Tea" }, .{ .label = "Wine" } },
    tree_roots: [2]zui.TreeNode = .{
        .{ .label = "Mains", .expanded = true },
        .{ .label = "Drinks" },
    },
    tree: zui.Tree = .{ .roots = &.{} },
    options: [3]zui.Checkbox = .{
        .{ .label = "Show prices", .checked = true },
        .{ .label = "Vegetarian only" },
        .{ .label = "Large print" },
    },
    portion: zui.RadioGroup = .{ .options = &.{ "small", "regular", "large" }, .selected = 1 },

    // Form tab. `focus` owns which field is active; each widget's own
    // `focused` flag is synced from it before keys are dispatched.
    focus: zui.FocusOf(FormField) = .{},
    name: zui.TextInput,
    password: zui.TextInput,
    table_select: zui.Select = .{
        .options = &.{ "Window", "Terrace", "Bar", "Booth", "Chef's counter" },
        .placeholder = "choose...",
    },
    guests: zui.NumberInput = .{ .value = 2, .min = 1, .max = 12, .suffix = "" },
    tip: zui.Slider = .{ .value = 10, .min = 0, .max = 30, .suffix = "%" },
    seating: zui.RadioGroup = .{
        .options = &.{ "indoor", "outdoor" },
        .direction = .horizontal,
    },
    newsletter: zui.Switch = .{},
    submit: zui.Button = .{ .label = "Book" },
    reset_button: zui.Button = .{ .label = "Reset" },
    name_error: ?[]const u8 = null,
    password_error: ?[]const u8 = null,
    /// Recorded during `view` so the dropdown popup can be drawn last.
    select_area: zui.Rect = .{},

    /// Quit confirmation, shown over the rest of the frame.
    confirm: ?zui.Dialog = null,

    fn init(allocator: std.mem.Allocator) Model {
        var model: Model = .{
            .input = .init(allocator),
            .name = .init(allocator),
            .password = .initPassword(allocator),
            .allocator = allocator,
        };
        for (&model.series, 0..) |*v, i| {
            const t = @as(f64, @floatFromInt(i)) * 0.28;
            v.* = @sin(t) + 0.35 * @sin(t * 2.7);
        }
        return model;
    }

    fn deinit(self: *Model) void {
        self.input.deinit();
        self.name.deinit();
        self.password.deinit();
        for (self.orders.items) |order| self.allocator.free(order);
        self.orders.deinit(self.allocator);
    }

    /// Re-points the tree at this model's own node arrays. Cheap, and
    /// safe to call every frame.
    fn wire(self: *Model) void {
        self.tree_roots[0].children = &self.mains;
        self.tree_roots[1].children = &self.drinks;
        self.tree.roots = &self.tree_roots;
        self.syncFormFocus();
    }

    /// Pushes the focus ring's index out to each widget's own flag.
    fn syncFormFocus(self: *Model) void {
        self.name.focused = self.focus.isAt(.name);
        self.password.focused = self.focus.isAt(.password);
        self.table_select.focused = self.focus.isAt(.table);
        self.guests.focused = self.focus.isAt(.guests);
        self.tip.focused = self.focus.isAt(.tip);
        self.seating.focused = self.focus.isAt(.seating);
        self.newsletter.focused = self.focus.isAt(.newsletter);
        self.submit.focused = self.focus.isAt(.submit);
        self.reset_button.focused = self.focus.isAt(.reset);
    }

    fn currentTab(self: *const Model) Tab {
        return @enumFromInt(self.tabs.selected);
    }

    pub fn update(self: *Model, event: zui.Event) zui.Cmd {
        self.wire();
        switch (event) {
            .tick => self.spinner.tick(),
            else => {},
            .key => |key| return self.onKey(key),
            .mouse => |mouse| self.onMouse(mouse),
            .paste => |text| self.onPaste(text),
            .resize => self.follow = true,
        }
        return .none;
    }

    fn onKey(self: *Model, key: zui.Key) zui.Cmd {
        // Ctrl-C always quits, even mid-typing and over the dialog.
        if (key.matches('c', .{ .ctrl = true })) return .quit;

        // The dialog is modal: while it is up it owns every key.
        if (self.confirm) |*dialog| {
            if (key.is(.left)) dialog.selectPrevious();
            if (key.is(.right)) dialog.selectNext();
            if (key.is(.escape)) self.confirm = null;
            if (key.is(.enter)) {
                const choice = dialog.selectedButton() orelse "No";
                self.confirm = null;
                if (std.mem.eql(u8, choice, "Yes")) return .quit;
            }
            return .none;
        }

        // Ctrl-N / Ctrl-P switch tabs from anywhere. The Form tab needs
        // this because Tab is spoken for there — it moves between fields.
        if (key.matches('n', .{ .ctrl = true })) {
            self.tabs.selectNext();
            self.input.focused = self.currentTab() == .order;
            return .none;
        }
        if (key.matches('p', .{ .ctrl = true })) {
            self.tabs.selectPrevious();
            self.input.focused = self.currentTab() == .order;
            return .none;
        }

        if (self.currentTab() == .form) return self.onFormKey(key);

        // On the Order tab the input gets first refusal on every key, so
        // typing "q" inserts a character instead of quitting.
        if (self.currentTab() == .order) {
            if (self.input.handleKey(key) catch false) return .none;
            if (key.is(.enter)) {
                self.submitOrder();
                return .none;
            }
        } else if (key.matches('q', .{})) {
            self.askToQuit();
            return .none;
        }

        if (key.is(.tab)) {
            if (key.mods.shift) self.tabs.selectPrevious() else self.tabs.selectNext();
            self.input.focused = self.currentTab() == .order;
            return .none;
        }
        if (key.is(.escape)) {
            self.askToQuit();
            return .none;
        }

        switch (self.currentTab()) {
            .menu => {
                self.follow = self.list.handleKey(arrows(key));
            },
            .stock => {
                self.follow = self.table.handleKey(arrows(key));
            },
            .order, .stats, .form => {},
            .setup => self.onSetupKey(key),
        }
        return .none;
    }

    /// `j` and `k` work like the arrows.
    fn arrows(key: zui.Key) zui.Key {
        if (key.matches('j', .{})) return .{ .code = .down };
        if (key.matches('k', .{})) return .{ .code = .up };
        return key;
    }

    fn onMouse(self: *Model, mouse: zui.MouseEvent) void {
        if (self.confirm != null) return;
        self.follow = false;
        if (self.tabs.handleMouse(mouse, self.tabs_area)) {
            self.input.focused = self.currentTab() == .order;
            return;
        }
        _ = switch (self.currentTab()) {
            .menu => self.list.handleMouse(mouse, self.body_area),
            .stock => self.table.handleMouse(mouse, self.body_area),
            .setup => self.tree.handleMouse(mouse, self.body_area),
            .order => self.input.handleMouse(mouse, self.body_area),
            .form => self.onFormMouse(mouse),
            .stats => false,
        };
        self.table.applySort(&self.stock_order);
    }

    fn onPaste(self: *Model, text: []const u8) void {
        const input = switch (self.currentTab()) {
            .order => &self.input,
            .form => switch (self.focus.current) {
                .name => &self.name,
                .password => &self.password,
                else => return,
            },
            else => return,
        };
        input.paste(text) catch {
            self.status = "Out of memory";
        };
    }

    fn onFormMouse(self: *Model, mouse: zui.MouseEvent) bool {
        // An open dropdown gets everything first.
        if (self.table_select.is_open) return self.table_select.handleMouse(
            mouse,
            self.select_area,
            self.table_select.popupArea(self.select_area, self.screen),
        );
        _ = self.focus.handleMouse(mouse);
        self.syncFormFocus();
        const area = self.focus.areas.get(self.focus.current);
        switch (self.focus.current) {
            .name => return self.name.handleMouse(mouse, area),
            .password => return self.password.handleMouse(mouse, area),
            .table => return self.table_select.handleMouse(mouse, area, .{}),
            .guests => return self.guests.handleMouse(mouse, area),
            .tip => return self.tip.handleMouse(mouse, area),
            .seating => return self.seating.handleMouse(mouse, area),
            .newsletter => return self.newsletter.handleMouse(mouse, area),
            .submit => if (self.submit.handleMouse(mouse, area)) self.submitForm() else return false,
            .reset => if (self.reset_button.handleMouse(mouse, area)) self.resetForm() else return false,
        }
        return true;
    }

    fn onSetupKey(self: *Model, key: zui.Key) void {
        if (key.is(.left)) return self.portion.selectPrevious();
        if (key.is(.right)) return self.portion.selectNext();
        self.follow = self.tree.handleKey(arrows(key));
        if (self.follow) return;
        // Number keys toggle the matching option.
        if (key.code == .char) {
            const cp = key.code.char;
            if (cp >= '1' and cp <= '3') {
                const idx: usize = @intCast(cp - '1');
                if (idx < self.options.len) self.options[idx].toggle();
            }
        }
    }

    fn onFormKey(self: *Model, key: zui.Key) zui.Cmd {
        self.syncFormFocus();

        // The focused field gets first refusal, then Tab moves on. Every
        // field declines Tab, so focus movement always wins in the end.
        if (self.dispatchToField(key)) {
            self.syncFormFocus();
            return .none;
        }
        if (self.focus.handleKey(key)) {
            self.syncFormFocus();
            return .none;
        }
        if (key.is(.escape)) self.askToQuit();
        return .none;
    }

    fn dispatchToField(self: *Model, key: zui.Key) bool {
        return switch (self.focus.current) {
            .name => self.name.handleKey(key) catch false,
            .password => self.password.handleKey(key) catch false,
            .table => self.table_select.handleKey(key),
            .guests => self.guests.handleKey(key),
            .tip => self.tip.handleKey(key),
            .seating => self.seating.handleKey(key),
            .newsletter => self.newsletter.handleKey(key),
            .submit => blk: {
                if (!self.submit.handleKey(key)) break :blk false;
                self.submitForm();
                break :blk true;
            },
            .reset => blk: {
                if (!self.reset_button.handleKey(key)) break :blk false;
                self.resetForm();
                break :blk true;
            },
        };
    }

    fn submitForm(self: *Model) void {
        self.name_error = if (self.name.text().len == 0) "Required" else null;
        self.password_error = if (self.password.text().len < 6)
            "At least 6 characters"
        else
            null;

        if (self.name_error == null and self.password_error == null) {
            self.status = "Table booked";
        } else {
            self.status = "Check the highlighted fields";
        }
    }

    fn resetForm(self: *Model) void {
        self.name.clear();
        self.password.clear();
        self.table_select.selected = null;
        self.table_select.is_open = false;
        self.guests.setValue(2);
        self.tip.setValue(10);
        self.seating.selected = 0;
        self.newsletter.on = false;
        self.name_error = null;
        self.password_error = null;
        self.focus.set(.name);
        self.status = "Form reset";
    }

    fn askToQuit(self: *Model) void {
        self.confirm = .{
            .title = " Quit ",
            .message = "Leave without ordering?",
            .buttons = &.{ "Yes", "No" },
            .selected = 1,
        };
    }

    fn submitOrder(self: *Model) void {
        const value = self.input.text();
        if (value.len == 0) {
            self.status = "Type something first";
            return;
        }
        const owned = self.allocator.dupe(u8, value) catch {
            self.status = "Out of memory";
            return;
        };
        self.orders.append(self.allocator, owned) catch {
            self.status = "Out of memory";
            return;
        };
        self.input.clear();
        self.status = "Order added";
    }

    pub fn view(self: *Model, frame: *zui.Frame) void {
        self.wire();
        const buf = frame.buffer;

        const rows = zui.areas(4, frame.area, .vertical, .{
            .{ .length = 1 }, // tab bar
            .fill, // body
            .{ .length = 1 }, // status
            .{ .length = 1 }, // key hints
        }, .{});

        self.screen = frame.area;
        self.focus.areas = .initFill(.{});
        self.tabs_area = rows[0];
        self.tabs.render(rows[0], buf);
        self.renderBody(rows[1], frame);
        self.renderStatus(rows[2], buf);
        self.hints().render(rows[3], buf);

        // The dropdown floats over the form but under the dialog.
        if (self.currentTab() == .form and self.table_select.is_open) {
            self.table_select.renderPopup(
                self.table_select.popupArea(self.select_area, frame.area),
                buf,
            );
        }

        // The dialog is modal, so it draws last and owns the cursor.
        if (self.confirm) |dialog| {
            const area = zui.centered(frame.area, 34, 7);
            dialog.render(area, buf);
            frame.setCursor(null);
        }
    }

    fn hints(self: *const Model) zui.KeyHints {
        const set: []const zui.Hint = switch (self.currentTab()) {
            .order => &.{
                .{ .key = "enter", .description = "add" },
                .{ .key = "tab", .description = "switch" },
                .{ .key = "^c", .description = "quit" },
            },
            .form => &.{
                .{ .key = "tab", .description = "field" },
                .{ .key = "^n", .description = "tab" },
                .{ .key = "^c", .description = "quit" },
            },
            .setup => &.{
                .{ .key = "↑↓", .description = "move" },
                .{ .key = "space", .description = "fold" },
                .{ .key = "1-3", .description = "toggle" },
                .{ .key = "q", .description = "quit" },
            },
            else => &.{
                .{ .key = "↑↓", .description = "move" },
                .{ .key = "tab", .description = "switch" },
                .{ .key = "q", .description = "quit" },
            },
        };
        return .{ .hints = set, .alignment = .center };
    }

    fn renderBody(self: *Model, area: zui.Rect, frame: *zui.Frame) void {
        const buf = frame.buffer;
        switch (self.currentTab()) {
            .menu => self.renderMenuTab(area, buf),
            .stock => {
                const block = zui.Block{ .title = " stock ", .borders = .rounded };
                block.render(area, buf);
                const inner = block.innerArea(area);
                self.body_area = inner;
                if (self.follow) self.table.scrollToSelected(inner.height);
                self.table.render(inner, buf);
            },
            .order => self.renderOrderTab(area, frame),
            .stats => self.renderStatsTab(area, buf),
            .setup => self.renderSetupTab(area, buf),
            .form => self.renderFormTab(area, frame),
        }
    }

    fn renderMenuTab(self: *Model, area: zui.Rect, buf: *zui.Buffer) void {
        const block = zui.Block{ .title = " menu ", .borders = .rounded };
        block.render(area, buf);
        var inner = block.innerArea(area);

        // Reserve the last column for the scrollbar.
        const bar = zui.Rect.init(inner.right() -| 1, inner.y, 1, inner.height);
        inner.width -|= 1;

        self.body_area = inner;
        if (self.follow) self.list.scrollToSelected(inner.height);
        self.list.selected_style = zui.Style.default.withBold().withFg(.black).withBg(.cyan);
        self.list.render(inner, buf);

        (zui.Scrollbar{ .total = menu_items.len, .offset = self.list.offset })
            .render(bar, buf);
    }

    fn renderOrderTab(self: *Model, area: zui.Rect, frame: *zui.Frame) void {
        const buf = frame.buffer;

        const parts = zui.areas(2, area, .vertical, .{
            .{ .length = 3 },
            .fill,
        }, .{});

        const field_block = zui.Block{ .title = " new order ", .borders = .rounded };
        field_block.render(parts[0], buf);
        const field = field_block.innerArea(parts[0]);

        self.body_area = field;
        self.input.placeholder = "what would you like?";
        self.input.scrollToCursor(field.width);
        self.input.render(field, buf);
        // Park the terminal cursor in the field so typing feels native.
        frame.setCursor(self.input.cursorPosition(field));

        const list_block = zui.Block{ .title = " placed ", .borders = .rounded };
        list_block.render(parts[1], buf);
        // No selection here, so this is a plain list; `highlight_symbol`
        // would only ever draw on a selected row.
        (zui.List{ .items = self.orders.items, .highlight_symbol = "" })
            .render(list_block.innerArea(parts[1]), buf);
    }

    fn renderStatsTab(self: *Model, area: zui.Rect, buf: *zui.Buffer) void {
        const parts = zui.areas(3, area, .vertical, .{
            .{ .percentage = 45 },
            .fill,
            .{ .length = 3 },
        }, .{});

        // Braille line chart of the day's trend.
        const trend = zui.Block{ .title = " trend ", .borders = .rounded };
        trend.render(parts[0], buf);
        (zui.Chart{ .series = &self.series, .style = zui.Style.default.withFg(.cyan) })
            .render(trend.innerArea(parts[0]), buf);

        // Covers per hour as a sparkline, with popularity bars beside it.
        const cols = zui.areas(2, parts[1], .horizontal, .{
            .{ .percentage = 50 },
            .fill,
        }, .{});

        const covers_block = zui.Block{ .title = " covers/hr ", .borders = .rounded };
        covers_block.render(cols[0], buf);
        (zui.Sparkline{ .data = &covers, .style = zui.Style.default.withFg(.green) })
            .render(covers_block.innerArea(cols[0]), buf);

        const top_block = zui.Block{ .title = " top sellers ", .borders = .rounded };
        top_block.render(cols[1], buf);
        (zui.BarChart{
            .bars = &.{
                .{ .label = "Ramen", .value = 42 },
                .{ .label = "Pasta", .value = 31 },
                .{ .label = "Tacos", .value = 17 },
            },
            .bar_style = zui.Style.default.withFg(.yellow),
            // The panel is only a few rows tall; a gap would push the
            // last bar out of view.
            .bar_gap = 0,
        }).render(top_block.innerArea(cols[1]), buf);

        const goal = zui.Block{ .title = " daily goal ", .borders = .rounded };
        goal.render(parts[2], buf);
        (zui.LineGauge{
            .ratio = 0.68,
            .show_percentage = true,
            .filled_style = zui.Style.default.withFg(.green),
        }).render(goal.innerArea(parts[2]), buf);
    }

    fn renderSetupTab(self: *Model, area: zui.Rect, buf: *zui.Buffer) void {
        const cols = zui.areas(2, area, .horizontal, .{
            .{ .percentage = 50 },
            .fill,
        }, .{});

        const tree_block = zui.Block{ .title = " categories ", .borders = .rounded };
        tree_block.render(cols[0], buf);
        const tree_area = tree_block.innerArea(cols[0]);
        self.body_area = tree_area;
        if (self.follow) self.tree.scrollToSelected(tree_area.height);
        self.tree.selected_style = zui.Style.default.withBold().withFg(.black).withBg(.cyan);
        self.tree.render(tree_area, buf);

        const opts_block = zui.Block{ .title = " options ", .borders = .rounded };
        opts_block.render(cols[1], buf);
        const opts = opts_block.innerArea(cols[1]);

        var y = opts.y;
        for (self.options) |option| {
            if (y >= opts.bottom()) return;
            option.render(.init(opts.x, y, opts.width, 1), buf);
            y += 1;
        }
        y += 1;
        if (y < opts.bottom()) {
            _ = buf.setString(opts.x, y, "Portion", opts.width, zui.Style.default.withDim());
            y += 1;
        }
        if (y < opts.bottom())
            self.portion.render(.init(opts.x, y, opts.width, opts.bottom() - y), buf);
    }

    fn renderFormTab(self: *Model, area: zui.Rect, frame: *zui.Frame) void {
        const buf = frame.buffer;
        const block = zui.Block{ .title = " reservation ", .borders = .rounded };
        block.render(area, buf);
        const inner = block.innerArea(area);
        if (inner.isEmpty()) return;

        const label_width: u16 = 9;
        var y = inner.y;

        // Each field is laid out as a slot tall enough for its input plus
        // an error line, so an invalid field pushes the rest down.
        const name_field = zui.Field{
            .label = "Name",
            .required = true,
            .label_width = label_width,
            .error_message = self.name_error,
        };
        y = self.placeTextField(.name, &self.name, name_field, inner, y, "your name", frame);

        const password_field = zui.Field{
            .label = "Password",
            .required = true,
            .label_width = label_width,
            .error_message = self.password_error,
        };
        y = self.placeTextField(.password, &self.password, password_field, inner, y, "min 6 chars", frame);

        // Dropdown: remember where it landed so the popup can float over
        // the rest of the frame later.
        {
            const field = zui.Field{ .label = "Table", .label_width = label_width };
            const slot = zui.Rect.init(inner.x, y, inner.width, field.height());
            if (slot.bottom() > inner.bottom()) return;
            field.render(slot, buf);
            self.select_area = field.inputArea(slot);
            self.focus.place(.table, self.select_area);
            self.table_select.render(self.select_area, buf);
            y += field.height();
        }

        y = self.placeSimple(.guests, zui.Field{ .label = "Guests", .label_width = label_width }, self.guests, inner, y, buf);
        y = self.placeSimple(.tip, zui.Field{ .label = "Tip", .label_width = label_width }, self.tip, inner, y, buf);
        y = self.placeSimple(.seating, zui.Field{ .label = "Seating", .label_width = label_width }, self.seating, inner, y, buf);
        y = self.placeSimple(.newsletter, zui.Field{ .label = "News", .label_width = label_width }, self.newsletter, inner, y, buf);

        // Buttons on the last row of the panel.
        y += 1;
        if (y >= inner.bottom()) return;
        const button_y = @min(y, inner.bottom() - 1);
        const submit: zui.Rect = .init(inner.x + label_width + 1, button_y, self.submit.width(), 1);
        const reset: zui.Rect = .init(submit.right() + 1, button_y, self.reset_button.width(), 1);
        self.focus.place(.submit, submit);
        self.focus.place(.reset, reset);
        self.submit.render(submit, buf);
        self.reset_button.render(reset, buf);
    }

    /// Places a text field and parks the cursor in it when focused.
    fn placeTextField(
        self: *Model,
        id: FormField,
        input: *zui.TextInput,
        field: zui.Field,
        inner: zui.Rect,
        y: u16,
        placeholder: []const u8,
        frame: *zui.Frame,
    ) u16 {
        const slot = zui.Rect.init(inner.x, y, inner.width, field.height());
        if (slot.bottom() > inner.bottom()) return y;
        field.render(slot, frame.buffer);
        const area = field.inputArea(slot);
        self.focus.place(id, area);
        input.placeholder = placeholder;
        input.scrollToCursor(area.width);
        input.render(area, frame.buffer);
        if (input.focused) frame.setCursor(input.cursorPosition(area));
        return y + field.height();
    }

    /// Places a widget that needs no cursor or scrolling.
    fn placeSimple(self: *Model, id: FormField, field: zui.Field, widget: anytype, inner: zui.Rect, y: u16, buf: *zui.Buffer) u16 {
        const slot = zui.Rect.init(inner.x, y, inner.width, field.height());
        if (slot.bottom() > inner.bottom()) return y;
        field.render(slot, buf);
        const area = field.inputArea(slot);
        self.focus.place(id, area);
        widget.render(area, buf);
        return y + field.height();
    }

    fn renderStatus(self: *Model, area: zui.Rect, buf: *zui.Buffer) void {
        // The spinner shows the event loop is alive.
        self.spinner.label = if (self.status.len > 0) self.status else "idle";
        self.spinner.style = zui.Style.default.withFg(.cyan);
        self.spinner.render(area, buf);
    }
};

pub fn main(init: std.process.Init) !void {
    const allocator = init.arena.allocator();
    const args = try init.minimal.args.toSlice(allocator);

    // `--screenshot [tab]` renders a single frame as plain text and
    // exits. It needs no TTY, so it works piped or in CI.
    for (args[1..]) |arg| {
        if (std.mem.eql(u8, arg, "--screenshot")) {
            const tab = if (args.len > 2) args[2] else "menu";
            return screenshot(allocator, init.io, tab);
        }
    }

    var model = Model.init(allocator);
    try zui.run(Model, &model, .{
        .mouse = true,
        .paste = true,
        .allocator = allocator,
        .io = init.io,
        .colors = .detect(init.environ_map),
    });
}

fn tabByName(name: []const u8) Tab {
    inline for (@typeInfo(Tab).@"enum".fields) |field| {
        if (std.mem.eql(u8, name, field.name)) return @enumFromInt(field.value);
    }
    return .menu;
}

fn screenshot(allocator: std.mem.Allocator, io: std.Io, tab_name: []const u8) !void {
    var model = Model.init(allocator);
    // A few names aren't tabs but states worth capturing.
    if (std.mem.eql(u8, tab_name, "quit")) {
        model.askToQuit();
    } else if (std.mem.eql(u8, tab_name, "form-errors")) {
        model.tabs.selected = @intFromEnum(Tab.form);
        model.focus.set(.submit);
        model.submitForm();
    } else if (std.mem.eql(u8, tab_name, "form-open")) {
        model.tabs.selected = @intFromEnum(Tab.form);
        model.focus.set(.table);
        model.syncFormFocus();
        model.table_select.open();
    } else {
        model.tabs.selected = @intFromEnum(tabByName(tab_name));
    }
    model.input.focused = model.currentTab() == .order;

    var buffer = try zui.Buffer.init(allocator, zui.Rect.init(0, 0, 54, 16));
    defer buffer.deinit();
    var frame: zui.Frame = .{ .buffer = &buffer, .area = buffer.area };
    model.view(&frame);

    const art = try zui.testing.dump(allocator, &buffer);
    var out_buf: [8 * 1024]u8 = undefined;
    var stdout: std.Io.File.Writer = .init(.stdout(), io, &out_buf);
    try stdout.interface.print("{s}\n", .{art});
    try stdout.interface.flush();
}

// ---------------------------------------------------------------------
// Tests: the whole app is driven through the harness, no terminal needed.
// ---------------------------------------------------------------------

const testing = std.testing;
const Harness = zui.testing.Harness(Model);

fn harness(model: *Model) !Harness {
    return Harness.init(testing.allocator, model, 46, 18);
}

test "the menu tab lists items and moves the selection" {
    var model = Model.init(testing.allocator);
    defer model.deinit();

    var h = try harness(&model);
    defer h.deinit();

    try h.expectVisible("Ramen");
    try h.send("jj");
    try testing.expectEqual(@as(?usize, 2), model.list.selected);
    // Moving up past the top clamps rather than wrapping.
    try h.send("kkkk");
    try testing.expectEqual(@as(?usize, 0), model.list.selected);
}

test "tab key cycles through every tab" {
    var model = Model.init(testing.allocator);
    defer model.deinit();

    var h = try harness(&model);
    defer h.deinit();

    try h.expectVisible("Ramen");
    try h.send("\t");
    try h.expectVisible("price"); // stock table header
    // "Ramen" is a stock row too, so assert on a menu-only item.
    try h.expectNotVisible("Okonomiyaki");
    try h.send("\t");
    try h.expectVisible("new order");
    try h.send("\t");
    try h.expectVisible("top sellers");
    try h.send("\t");
    try h.expectVisible("categories");
    try h.send("\t");
    try h.expectVisible("reservation");
    // Tab moves between fields on the Form tab, so leaving it takes
    // Ctrl-N — which also wraps back around to the start.
    _ = h.pressWith(.{ .char = 'n' }, .{ .ctrl = true });
    try h.expectVisible("Okonomiyaki");
}

test "typing on the order tab inserts text instead of quitting" {
    var model = Model.init(testing.allocator);
    defer model.deinit();

    var h = try harness(&model);
    defer h.deinit();

    try h.send("\t\t"); // to the Order tab
    try h.send("quiche");
    try h.expectStillRunning();
    try testing.expectEqualStrings("quiche", model.input.text());
    try h.expectVisible("quiche");
}

test "enter submits an order and clears the field" {
    var model = Model.init(testing.allocator);
    defer model.deinit();

    var h = try harness(&model);
    defer h.deinit();

    try h.send("\t\tsushi\r");
    try testing.expectEqual(@as(usize, 1), model.orders.items.len);
    try testing.expectEqualStrings("sushi", model.orders.items[0]);
    try testing.expectEqualStrings("", model.input.text());
    try h.expectVisible("sushi");
    try h.expectVisible("Order added");
}

test "the cursor sits in the input only on the order tab" {
    var model = Model.init(testing.allocator);
    defer model.deinit();

    var h = try harness(&model);
    defer h.deinit();

    try h.expectCursor(null);
    try h.send("\t\tab");
    // One column in for the block border, plus the two typed characters.
    try h.expectCursor(.{ .x = 3, .y = 2 });
}

test "ctrl-c quits from any tab, including mid-typing" {
    var model = Model.init(testing.allocator);
    defer model.deinit();

    var h = try harness(&model);
    defer h.deinit();

    try h.send("\t\thello");
    try h.expectStillRunning();
    _ = h.pressWith(.{ .char = 'c' }, .{ .ctrl = true });
    try h.expectQuit();
}

test "q opens a confirm dialog rather than quitting outright" {
    var model = Model.init(testing.allocator);
    defer model.deinit();

    var h = try harness(&model);
    defer h.deinit();

    try h.send("q");
    try h.expectStillRunning();
    try h.expectVisible("Leave without ordering?");

    // "No" is preselected, so Enter dismisses the dialog.
    try h.send("\r");
    try h.expectStillRunning();
    try h.expectNotVisible("Leave without ordering?");
}

test "choosing Yes in the dialog quits" {
    var model = Model.init(testing.allocator);
    defer model.deinit();

    var h = try harness(&model);
    defer h.deinit();

    try h.send("q");
    _ = h.press(.left); // move from "No" to "Yes"
    try h.send("\r");
    try h.expectQuit();
}

test "the dialog is modal and swallows navigation keys" {
    var model = Model.init(testing.allocator);
    defer model.deinit();

    var h = try harness(&model);
    defer h.deinit();

    try h.send("q");
    // Tab would normally switch tabs; the dialog absorbs it.
    try h.send("\tjjj");
    try h.expectVisible("Leave without ordering?");
    try testing.expectEqual(@as(usize, 0), model.tabs.selected);
    try testing.expectEqual(@as(?usize, 0), model.list.selected);
}

test "escape dismisses the dialog" {
    var model = Model.init(testing.allocator);
    defer model.deinit();

    var h = try harness(&model);
    defer h.deinit();

    try h.send("q");
    _ = h.press(.escape);
    try h.expectNotVisible("Leave without ordering?");
    try h.expectStillRunning();
}

test "the setup tree folds and unfolds" {
    var model = Model.init(testing.allocator);
    defer model.deinit();

    var h = try harness(&model);
    defer h.deinit();

    try h.send("\t\t\t\t"); // to the Setup tab
    // "Mains" starts expanded, so its children are on screen.
    try h.expectVisible("Ramen");
    try h.send(" "); // collapse the selected root
    try h.expectNotVisible("Ramen");
    try h.send(" "); // and back
    try h.expectVisible("Ramen");
}

test "number keys toggle the setup checkboxes" {
    var model = Model.init(testing.allocator);
    defer model.deinit();

    var h = try harness(&model);
    defer h.deinit();

    try h.send("\t\t\t\t");
    try testing.expect(model.options[1].checked == false);
    try h.send("2");
    try testing.expect(model.options[1].checked);
    try h.send("2");
    try testing.expect(!model.options[1].checked);
}

test "left and right change the portion radio group" {
    var model = Model.init(testing.allocator);
    defer model.deinit();

    var h = try harness(&model);
    defer h.deinit();

    try h.send("\t\t\t\t");
    try testing.expectEqual(@as(usize, 1), model.portion.selected);
    _ = h.press(.right);
    try testing.expectEqual(@as(usize, 2), model.portion.selected);
    _ = h.press(.left);
    _ = h.press(.left);
    try testing.expectEqual(@as(usize, 0), model.portion.selected);
}

test "the stats tab draws its charts" {
    var model = Model.init(testing.allocator);
    defer model.deinit();

    var h = try harness(&model);
    defer h.deinit();

    try h.send("\t\t\t");
    try h.expectVisible("trend");
    try h.expectVisible("covers/hr");
    try h.expectVisible("Ramen"); // top-sellers bar label
    try h.expectVisible("68%"); // the line gauge
}

test "key hints follow the active tab" {
    var model = Model.init(testing.allocator);
    defer model.deinit();

    var h = try harness(&model);
    defer h.deinit();

    try h.expectVisible("switch");
    try h.send("\t\t\t\t");
    try h.expectVisible("fold");
}

test "the spinner advances on tick events" {
    var model = Model.init(testing.allocator);
    defer model.deinit();

    var h = try harness(&model);
    defer h.deinit();

    const first = model.spinner.currentFrame();
    _ = h.tick();
    try testing.expect(!std.mem.eql(u8, first, model.spinner.currentFrame()));
}

test "every tab still renders in a very small terminal" {
    var model = Model.init(testing.allocator);
    defer model.deinit();

    var h = try Harness.init(testing.allocator, &model, 8, 5);
    defer h.deinit();

    // Mostly a check that nothing panics or writes out of bounds.
    for (0..5) |_| {
        h.render();
        _ = h.press(.tab);
    }
    _ = try h.resize(1, 1);
    for (0..5) |_| {
        h.render();
        _ = h.press(.tab);
    }
}

test "tab moves between form fields instead of switching tabs" {
    var model = Model.init(testing.allocator);
    defer model.deinit();

    var h = try harness(&model);
    defer h.deinit();

    // One shift-tab wraps from Menu round to Form; any more would move
    // focus backwards *within* the form.
    try h.send("\x1b[Z");
    try h.expectVisible("reservation");

    try testing.expect(model.name.focused);
    try h.send("\t");
    try testing.expect(!model.name.focused);
    try testing.expect(model.password.focused);

    // Shift-Tab goes back.
    try h.send("\x1b[Z");
    try testing.expect(model.name.focused);
}

test "typing fills the focused field only" {
    var model = Model.init(testing.allocator);
    defer model.deinit();

    var h = try harness(&model);
    defer h.deinit();

    model.tabs.selected = @intFromEnum(Tab.form);
    try h.send("Ada");
    try testing.expectEqualStrings("Ada", model.name.text());
    try testing.expectEqualStrings("", model.password.text());

    try h.send("\ts3cret");
    try testing.expectEqualStrings("Ada", model.name.text());
    try testing.expectEqualStrings("s3cret", model.password.text());
}

test "the password field is masked on screen but not in the model" {
    var model = Model.init(testing.allocator);
    defer model.deinit();

    var h = try harness(&model);
    defer h.deinit();

    model.tabs.selected = @intFromEnum(Tab.form);
    try h.send("\thunter2");

    try testing.expectEqualStrings("hunter2", model.password.text());
    try h.expectVisible("•••••••");
    try h.expectNotVisible("hunter2");
}

test "submitting an incomplete form reports errors" {
    var model = Model.init(testing.allocator);
    defer model.deinit();

    var h = try harness(&model);
    defer h.deinit();

    model.tabs.selected = @intFromEnum(Tab.form);
    model.focus.set(.submit);
    try h.send("\r");

    try testing.expect(model.name_error != null);
    try testing.expect(model.password_error != null);
    try h.expectVisible("Required");
    try h.expectVisible("At least 6 characters");
    try h.expectVisible("Check the highlighted fields");
}

test "a valid form submits cleanly" {
    var model = Model.init(testing.allocator);
    defer model.deinit();

    var h = try harness(&model);
    defer h.deinit();

    model.tabs.selected = @intFromEnum(Tab.form);
    try h.send("Ada"); // name
    try h.send("\tlongenough"); // password
    model.focus.set(.submit);
    try h.send("\r");

    try testing.expect(model.name_error == null);
    try testing.expect(model.password_error == null);
    try h.expectVisible("Table booked");
}

test "the dropdown opens, picks a table and closes" {
    var model = Model.init(testing.allocator);
    defer model.deinit();

    var h = try harness(&model);
    defer h.deinit();

    model.tabs.selected = @intFromEnum(Tab.form);
    model.focus.set(.table);
    try h.expectVisible("choose...");

    try h.send("\r"); // open
    try testing.expect(model.table_select.is_open);
    try h.expectVisible("Terrace"); // an option only visible while open

    _ = h.press(.down);
    try h.send("\r"); // commit
    try testing.expect(!model.table_select.is_open);
    try testing.expectEqualStrings("Terrace", model.table_select.value().?);
    try h.expectNotVisible("Chef's counter");
}

test "the number and slider fields step with the arrow keys" {
    var model = Model.init(testing.allocator);
    defer model.deinit();

    var h = try harness(&model);
    defer h.deinit();

    model.tabs.selected = @intFromEnum(Tab.form);
    model.focus.set(.guests);
    _ = h.press(.up);
    _ = h.press(.up);
    try testing.expectEqual(@as(i64, 4), model.guests.value);

    model.focus.set(.tip);
    _ = h.press(.right);
    try testing.expectEqual(@as(i64, 11), model.tip.value);
    _ = h.press(.home);
    try testing.expectEqual(@as(i64, 0), model.tip.value);
}

test "the seating radio and newsletter switch respond to their keys" {
    var model = Model.init(testing.allocator);
    defer model.deinit();

    var h = try harness(&model);
    defer h.deinit();

    model.tabs.selected = @intFromEnum(Tab.form);
    model.focus.set(.seating);
    _ = h.press(.right);
    try testing.expectEqual(@as(usize, 1), model.seating.selected);
    try h.expectVisible("(•) outdoor");

    model.focus.set(.newsletter);
    try h.send(" ");
    try testing.expect(model.newsletter.on);
    try h.expectVisible("on");
}

test "reset clears the form and returns focus to the first field" {
    var model = Model.init(testing.allocator);
    defer model.deinit();

    var h = try harness(&model);
    defer h.deinit();

    model.tabs.selected = @intFromEnum(Tab.form);
    try h.send("Ada\tpw");
    model.guests.setValue(9);
    model.newsletter.on = true;

    model.focus.set(.reset);
    try h.send("\r");

    try testing.expectEqualStrings("", model.name.text());
    try testing.expectEqualStrings("", model.password.text());
    try testing.expectEqual(@as(i64, 2), model.guests.value);
    try testing.expect(!model.newsletter.on);
    try testing.expect(model.focus.isAt(.name));
    try h.expectVisible("Form reset");
}

test "the cursor follows the focused text field" {
    var model = Model.init(testing.allocator);
    defer model.deinit();

    var h = try harness(&model);
    defer h.deinit();

    model.tabs.selected = @intFromEnum(Tab.form);
    try h.send("Ada");
    h.render(); // the cursor is recorded during rendering
    const on_name = h.cursor;
    try h.send("\t");
    h.render();
    const on_password = h.cursor;

    try testing.expect(on_name != null);
    try testing.expect(on_password != null);
    // Same column rules, one row further down the form.
    try testing.expectEqual(on_name.?.y + 1, on_password.?.y);
}

test "the mouse changes tabs, sorts the stock and scrolls the menu" {
    var model: Model = .init(std.testing.allocator);
    defer model.deinit();
    var h = try zui.testing.Harness(Model).init(std.testing.allocator, &model, 60, 12);
    defer h.deinit();

    try h.send("\x1b[<65;5;5M"); // wheel down over the list
    try std.testing.expectEqual(3, model.list.offset);
    try std.testing.expectEqual(0, model.list.selected);

    try h.send("\x1b[<0;11;1M"); // the second tab
    try h.expectVisible("price");
    try h.send("\x1b[<0;3;3M"); // the title of the first column
    try h.expectVisible("item ▲");
}

test "the form works with the mouse and takes a paste" {
    var model: Model = .init(testing.allocator);
    defer model.deinit();
    model.tabs.selected = @intFromEnum(Tab.form);
    var h = try harness(&model);
    defer h.deinit();
    h.render();

    const click = struct {
        fn at(harn: *Harness, m: *Model, field: FormField, x: u16) void {
            const area = m.focus.areas.get(field);
            _ = harn.click(area.x + x, area.y);
        }
    };
    click.at(&h, &model, .name, 0);
    _ = h.paste("Ann");
    try testing.expectEqualStrings("Ann", model.name.text());
    click.at(&h, &model, .newsletter, 0);
    try testing.expect(model.newsletter.on);
    click.at(&h, &model, .table, 0);
    try testing.expect(model.table_select.is_open);
    _ = h.click(model.select_area.x + 2, model.select_area.y + 3);
    try testing.expectEqual(1, model.table_select.selected);
    click.at(&h, &model, .submit, 1);
    try h.expectVisible("At least 6 characters");
}
