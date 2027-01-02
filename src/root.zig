//! zui — a terminal UI library for Zig.
//!
//! Rendering is inspired by Ratatui: widgets draw into a cell `Buffer`
//! over `Rect` areas computed by constraint-based layout, and only the
//! diff between frames is written to the terminal.
//!
//! The runtime is inspired by Bubbletea: you provide a model with
//! `update` (handle an `Event`, return a `Cmd`) and `view` (draw into a
//! `Frame`), and `run` owns the event loop. See `app.zig` for a sketch,
//! and `testing.zig` for driving a model without a terminal.

const std = @import("std");

// Style
pub const style = @import("style.zig");
pub const Color = style.Color;
pub const Modifier = style.Modifier;
pub const Style = style.Style;
pub const ColorLevel = style.ColorLevel;

pub const theme = @import("theme.zig");
pub const Theme = theme.Theme;

// Geometry & layout
pub const geometry = @import("geometry.zig");
pub const Rect = geometry.Rect;
pub const Size = geometry.Size;
pub const Position = geometry.Position;
pub const Margin = geometry.Margin;
pub const Direction = geometry.Direction;
pub const Constraint = geometry.Constraint;
pub const SplitOptions = geometry.SplitOptions;
pub const areas = geometry.areas;
pub const split = geometry.split;
pub const splitInto = geometry.splitInto;
pub const centered = geometry.centered;
pub const centeredPercent = geometry.centeredPercent;

// Scrolling arithmetic shared by the widgets
pub const viewport = @import("viewport.zig");
pub const Viewport = viewport.Viewport;

// Text measurement and wrapping
pub const bidi = @import("bidi.zig");
pub const text = @import("text.zig");

// Styled text
pub const rich = @import("rich.zig");
pub const Span = rich.Span;
pub const Line = rich.Line;
pub const Text = rich.Text;
pub const Content = rich.Content;
pub const Alignment = rich.Alignment;

// Source code and diffs
pub const syntax = @import("syntax.zig");
pub const diff = @import("diff.zig");

// Buffer
pub const buffer = @import("buffer.zig");
pub const Buffer = buffer.Buffer;
pub const Cell = buffer.Cell;

// Events
pub const event = @import("event.zig");
pub const Event = event.Event;
pub const EventOf = event.EventOf;
pub const Key = event.Key;
pub const MouseEvent = event.MouseEvent;
pub const parseKey = event.parseKey;

// Named actions bound to keys
pub const keymap = @import("keymap.zig");
pub const Keymap = keymap.Keymap;

// Terminal backend
pub const terminal = @import("terminal.zig");
pub const Terminal = terminal.Terminal;
pub const Symbols = @import("symbols.zig").Symbols;
pub const Renderer = @import("renderer.zig").Renderer;

// Widgets
pub const widget = @import("widget/mod.zig");
pub const Block = widget.Block;
pub const Title = widget.Title;
pub const Padding = widget.Padding;
pub const BorderSet = widget.BorderSet;
pub const Sides = widget.Sides;
pub const Paragraph = widget.Paragraph;
pub const AnsiText = widget.AnsiText;
pub const List = widget.List;
pub const ListEntry = widget.ListEntry;
pub const ListSource = widget.ListSource;
pub const Gauge = widget.Gauge;
pub const Threshold = widget.Threshold;
pub const Tabs = widget.Tabs;
pub const Table = widget.Table;
pub const TableColumn = widget.TableColumn;
pub const TableSource = widget.TableSource;
pub const TableSort = widget.TableSort;
pub const TextInput = widget.TextInput;
pub const Scrollbar = widget.Scrollbar;
pub const Spinner = widget.Spinner;
pub const SpinnerFrames = widget.SpinnerFrames;
pub const Sparkline = widget.Sparkline;
pub const BarChart = widget.BarChart;
pub const Bar = widget.Bar;
pub const BarPart = widget.BarPart;
pub const LineGauge = widget.LineGauge;
pub const Canvas = widget.Canvas;
pub const Chart = widget.Chart;
pub const Dataset = widget.Dataset;
pub const Axis = widget.Axis;
pub const Samples = widget.Samples;
pub const Tree = widget.Tree;
pub const TreeNode = widget.TreeNode;
pub const Checkbox = widget.Checkbox;
pub const RadioGroup = widget.RadioGroup;
pub const Clear = widget.Clear;
pub const Dialog = widget.Dialog;
pub const KeyHints = widget.KeyHints;
pub const Hint = widget.Hint;
pub const KeyMenu = widget.KeyMenu;
pub const KeyValues = widget.KeyValues;
pub const KeyValue = widget.KeyValue;
pub const Breadcrumbs = widget.Breadcrumbs;
pub const Prompt = widget.Prompt;
pub const TextArea = widget.TextArea;
pub const Button = widget.Button;
pub const Switch = widget.Switch;
pub const Select = widget.Select;
pub const NumberInput = widget.NumberInput;
pub const Slider = widget.Slider;
pub const MultiSelect = widget.MultiSelect;
pub const Field = widget.Field;
pub const Grid = widget.Grid;
pub const Stack = widget.Stack;
pub const ScrollView = widget.ScrollView;
pub const SplitPane = widget.SplitPane;
pub const Collapsible = widget.Collapsible;
pub const Accordion = widget.Accordion;
pub const AccordionSection = widget.AccordionSection;
pub const Card = widget.Card;
pub const Divider = widget.Divider;
pub const Drawer = widget.Drawer;
pub const StatusBar = widget.StatusBar;
pub const StatusSegment = widget.StatusSegment;
pub const Link = widget.Link;
pub const BigText = widget.BigText;
pub const Markdown = widget.Markdown;
pub const CodeView = widget.CodeView;
pub const CodeMarker = widget.CodeMarker;
pub const DiffView = widget.DiffView;
pub const JsonView = widget.JsonView;
pub const HexView = widget.HexView;
pub const HexSpan = widget.HexSpan;
pub const HexRange = widget.HexRange;
pub const LogView = widget.LogView;
pub const LogRing = widget.LogRing;
pub const LogEntry = widget.LogEntry;
pub const LogLevel = widget.LogLevel;
pub const Pager = widget.Pager;
pub const Badge = widget.Badge;
pub const Level = widget.Level;
pub const Alert = widget.Alert;
pub const Toast = widget.Toast;
pub const Popover = widget.Popover;
pub const Tooltip = widget.Tooltip;
pub const ProgressGroup = widget.ProgressGroup;
pub const ProgressTask = widget.ProgressTask;
pub const Stepper = widget.Stepper;
pub const Step = widget.Step;
pub const Skeleton = widget.Skeleton;
pub const EmptyState = widget.EmptyState;
pub const StatTile = widget.StatTile;
pub const ComboBox = widget.ComboBox;
pub const TagInput = widget.TagInput;
pub const MaskedInput = widget.MaskedInput;
pub const PinInput = widget.PinInput;
pub const SegmentedControl = widget.SegmentedControl;
pub const Rating = widget.Rating;
pub const ColorPicker = widget.ColorPicker;
pub const TransferList = widget.TransferList;
pub const KeyRecorder = widget.KeyRecorder;
pub const FormOf = widget.FormOf;
pub const isEmail = widget.isEmail;
pub const isFilled = widget.isFilled;
pub const Paginator = widget.Paginator;
pub const FilterBar = widget.FilterBar;
pub const FilterTerm = widget.FilterTerm;
pub const FilterTerms = widget.FilterTerms;
pub const DataGrid = widget.DataGrid;
pub const TreeTable = widget.TreeTable;
pub const GroupedTable = widget.GroupedTable;
pub const TableGroup = widget.TableGroup;
pub const PivotTable = widget.PivotTable;
pub const PropertyGrid = widget.PropertyGrid;
pub const Property = widget.Property;
pub const MasterDetail = widget.MasterDetail;
pub const Kanban = widget.Kanban;
pub const KanbanCard = widget.KanbanCard;
pub const Timeline = widget.Timeline;
pub const TimelineEvent = widget.TimelineEvent;
pub const AreaChart = widget.AreaChart;
pub const ScatterPlot = widget.ScatterPlot;
pub const ScatterGroup = widget.ScatterGroup;
pub const Histogram = widget.Histogram;
pub const Heatmap = widget.Heatmap;
pub const BoxPlot = widget.BoxPlot;
pub const BoxGroup = widget.BoxGroup;
pub const CandlestickChart = widget.CandlestickChart;
pub const Candle = widget.Candle;
pub const PieChart = widget.PieChart;
pub const PieSlice = widget.PieSlice;
pub const RadarChart = widget.RadarChart;
pub const RadarAxis = widget.RadarAxis;
pub const Treemap = widget.Treemap;
pub const TreemapItem = widget.TreemapItem;
pub const DialGauge = widget.DialGauge;
pub const Calendar = widget.Calendar;
pub const DatePicker = widget.DatePicker;
pub const TimePicker = widget.TimePicker;
pub const DateRangePicker = widget.DateRangePicker;
pub const Agenda = widget.Agenda;
pub const AgendaEntry = widget.AgendaEntry;
pub const Clock = widget.Clock;
pub const PathInput = widget.PathInput;
pub const FileBrowser = widget.FileBrowser;
pub const FileEntry = widget.FileEntry;
pub const Image = widget.Image;
pub const QrCode = widget.QrCode;
pub const StatusGrid = widget.StatusGrid;
pub const StatusItem = widget.StatusItem;
pub const CoreMeters = widget.CoreMeters;
pub const GanttChart = widget.GanttChart;
pub const GanttTask = widget.GanttTask;
pub const TraceWaterfall = widget.TraceWaterfall;
pub const TraceSpan = widget.TraceSpan;
pub const Flamegraph = widget.Flamegraph;
pub const FlameFrame = widget.FlameFrame;
pub const GraphView = widget.GraphView;
pub const GraphNode = widget.GraphNode;
pub const GraphEdge = widget.GraphEdge;
pub const GitGraph = widget.GitGraph;
pub const GitCommit = widget.GitCommit;
pub const MergeView = widget.MergeView;
pub const MergeChoice = widget.MergeChoice;
pub const TerminalPane = widget.TerminalPane;
pub const MenuBar = widget.MenuBar;
pub const Menu = widget.Menu;
pub const ContextMenu = widget.ContextMenu;
pub const MenuItem = widget.MenuItem;
pub const CommandPalette = widget.CommandPalette;
pub const Command = widget.Command;
pub const HelpOverlay = widget.HelpOverlay;
pub const HelpItem = widget.HelpItem;
pub const ViewStackOf = widget.ViewStackOf;
pub const Wizard = widget.Wizard;
pub const NotificationCenter = widget.NotificationCenter;
pub const SettingsView = widget.SettingsView;
pub const SettingsSection = widget.SettingsSection;
pub const ChatView = widget.ChatView;
pub const ChatMessage = widget.ChatMessage;
pub const DockLayout = widget.DockLayout;
pub const Banner = widget.Banner;
pub const BannerRequest = widget.BannerRequest;
pub const Callout = widget.Callout;
pub const CalloutKind = widget.CalloutKind;
pub const ShortcutBar = widget.ShortcutBar;
pub const Shortcut = widget.Shortcut;
pub const CsvView = widget.CsvView;
pub const CsvDelimiter = widget.CsvDelimiter;
pub const ChipList = widget.ChipList;
pub const Chip = widget.Chip;
pub const AvatarGroup = widget.AvatarGroup;
pub const Avatar = widget.Avatar;
pub const AvatarStatus = widget.AvatarStatus;
pub const DurationInput = widget.DurationInput;
pub const DurationField = widget.DurationField;
pub const SchemaView = widget.SchemaView;
pub const SchemaField = widget.SchemaField;
pub const Carousel = widget.Carousel;
pub const CarouselSlide = widget.CarouselSlide;
pub const ComparisonTable = widget.ComparisonTable;
pub const ComparisonOption = widget.ComparisonOption;
pub const ComparisonFeature = widget.ComparisonFeature;
pub const FacetFilter = widget.FacetFilter;
pub const FacetGroup = widget.FacetGroup;
pub const FacetItem = widget.FacetItem;
pub const OutlineView = widget.OutlineView;
pub const OutlineHeading = widget.OutlineHeading;
pub const StopwatchLap = widget.StopwatchLap;
pub const LapEntry = widget.LapEntry;
pub const StopwatchAction = widget.StopwatchAction;
pub const Masonry = widget.Masonry;
pub const MasonryCard = widget.MasonryCard;
pub const ResizableBox = widget.ResizableBox;
pub const ResizeEdge = widget.ResizeEdge;
pub const XmlView = widget.XmlView;
pub const XmlNode = widget.XmlNode;
pub const InspectorPane = widget.InspectorPane;
pub const InspectorTab = widget.InspectorTab;
pub const InspectorField = widget.InspectorField;
pub const InspectorEvent = widget.InspectorEvent;
pub const Waveform = widget.Waveform;
pub const WaveformMarker = widget.WaveformMarker;
pub const PianoRoll = widget.PianoRoll;
pub const PianoNote = widget.PianoNote;
pub const CronBuilder = widget.CronBuilder;
pub const CronField = widget.CronField;
pub const JsonDiff = widget.JsonDiff;
pub const JsonDiffEntry = widget.JsonDiffEntry;
pub const JsonDiffKind = widget.JsonDiffKind;
pub const JsonDiffFilter = widget.JsonDiffFilter;
pub const ai = widget.ai;
pub const sys = widget.sys;
pub const charts = widget.charts;
pub const net = widget.net;
pub const db = widget.db;
pub const ops = widget.ops;
pub const dev = widget.dev;
pub const git = widget.git;
pub const code = widget.code;

// Focus management for forms
pub const focus = @import("focus.zig");
pub const filter = @import("filter.zig");
pub const folder = @import("folder.zig");
pub const FolderReader = folder.FolderReader;
pub const expandHome = folder.expandHome;
pub const format = @import("format.zig");
pub const emulator = @import("emulator.zig");
pub const Emulator = emulator.Emulator;
pub const pty = @import("pty.zig");
pub const Pty = pty.Pty;
pub const PtyOptions = pty.PtyOptions;
pub const fuzzy = @import("fuzzy.zig");
pub const merge = @import("merge.zig");
pub const Merge = merge.Merge;
pub const MergeChunk = merge.Chunk;
pub const date = @import("date.zig");
pub const Date = date.Date;
pub const Weekday = date.Weekday;
pub const bars = @import("bars.zig");
pub const icons = @import("icons.zig");
pub const Icon = icons.Icon;
pub const Focus = focus.Focus;
pub const Filter = filter.Filter;
pub const FocusOf = focus.FocusOf;
pub const Layers = focus.Layers;

// App runtime
pub const app = @import("app.zig");
pub const Cmd = app.Cmd;
pub const CmdOf = app.CmdOf;
pub const Frame = app.Frame;
pub const PixelImage = @import("image.zig").PixelImage;
pub const PointerShape = @import("terminal.zig").PointerShape;
pub const RunOptions = app.RunOptions;
pub const run = app.run;

/// Test harness: drive a model and assert on rendered output with no
/// terminal involved.
pub const testing = @import("testing.zig");

test {
    std.testing.refAllDecls(@This());
    _ = widget;
    _ = @import("rows.zig");
    _ = testing;
}
