//! Writes the home page of the website, a catalog of the widgets. The docs it
//! links to are made by OpenMint and go in `docs/`, see `openmint.zig`. The
//! compiler's own reference of the library goes in `api/`. Run it with
//! `zig build site`.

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
    .{ .name = "Layout", .widgets = &.{ "Block", "Card", "Grid", "Masonry", "Stack", "SplitPane", "ResizableBox", "DockLayout", "MasterDetail", "ScrollView", "Collapsible", "Accordion", "Carousel", "Drawer", "Divider", "Clear" } },
    .{ .name = "Text and media", .widgets = &.{ "Paragraph", "Markdown", "OutlineView", "CodeView", "DiffView", "JsonView", "JsonDiff", "XmlView", "HexView", "LogView", "Pager", "AnsiText", "BigText", "Link", "ChatView", "Image", "QrCode", "Waveform", "PianoRoll" } },
    .{ .name = "Lists and tables", .widgets = &.{ "List", "Table", "ComparisonTable", "Tree", "DataGrid", "TreeTable", "GroupedTable", "PivotTable", "PropertyGrid", "InspectorPane", "KeyValues", "Kanban", "Timeline", "FilterBar", "FacetFilter", "Paginator", "Scrollbar", "CsvView", "SchemaView" } },
    .{ .name = "Inputs", .widgets = &.{ "TextInput", "TextArea", "NumberInput", "MaskedInput", "PinInput", "TagInput", "ChipList", "PathInput", "Prompt", "Select", "ComboBox", "MultiSelect", "TransferList", "Checkbox", "RadioGroup", "Switch", "SegmentedControl", "Slider", "Rating", "ColorPicker", "FileBrowser", "KeyRecorder", "Button", "Field", "Form" } },
    .{ .name = "Dates and time", .widgets = &.{ "Calendar", "DatePicker", "DateRangePicker", "TimePicker", "DurationInput", "CronBuilder", "Agenda", "Clock", "StopwatchLap" } },
    .{ .name = "Charts", .widgets = &.{ "Chart", "AreaChart", "StreamGraph", "ConfidenceBand", "BarChart", "ErrorBarChart", "Sparkline", "ScatterPlot", "ResidualPlot", "TernaryPlot", "QqPlot", "EcdfPlot", "KernelDensity", "BeeswarmPlot", "StemLeafPlot", "Histogram", "Heatmap", "AdjacencyMatrix", "VoronoiMap", "ContourPlot", "VectorField", "BoxPlot", "ViolinPlot", "RaincloudPlot", "CandlestickChart", "PieChart", "RoseChart", "SunburstChart", "PolarChart", "RadarChart", "SpiderComparison", "ParallelCoords", "Treemap", "IcicleChart", "Dendrogram", "DialGauge", "Canvas", "HorizonChart", "BulletChart", "SlopeChart", "StateTimeline", "WaffleChart", "FunnelChart", "DumbbellChart", "WaterfallChart", "RidgelinePlot", "BumpChart", "CohortTable", "SankeyDiagram", "AlluvialChart", "ArcDiagram", "ChordMatrix", "ParetoChart", "LollipopChart", "DotPlot", "ControlChart", "MarimekkoChart", "RocCurve", "CalibrationCurve", "BodePlot", "NyquistPlot", "SmithChart", "Spectrogram", "PhasorDiagram", "PhasePortrait", "AutocorrelationPlot", "PowerSpectrum", "EyeDiagram", "ConstellationPlot", "BurnupChart", "BurndownChart", "CumulativeFlow", "VelocityChart", "LeadTimeChart", "RetentionCurve", "KpiScorecard", "VarianceBridge", "DepthChart", "VolumeProfile", "RenkoChart", "HeikinAshiChart", "PointFigureChart", "YieldCurve", "PayoffDiagram", "DrawdownChart", "CorrelationGrid", "RiskHeatmap", "AbTestCard", "GoalFunnel", "OptionChain", "PortfolioWeights", "PositionTable", "TradeTape", "GreeksMatrix", "SharpeTile", "TaxLotList", "CashflowLadder", "FxCrossMatrix", "CandleScanner", "OrderBook", "TickerTape" } },
    .{ .name = "Status and feedback", .widgets = &.{ "Gauge", "LineGauge", "ProgressGroup", "Spinner", "Skeleton", "Stepper", "Badge", "AvatarGroup", "Alert", "Banner", "Callout", "Toast", "NotificationCenter", "EmptyState", "StatTile", "StatusGrid", "CoreMeters" } },
    .{ .name = "Navigation and popups", .widgets = &.{ "Tabs", "Breadcrumbs", "MenuBar", "ContextMenu", "CommandPalette", "Dialog", "Popover", "Tooltip", "StatusBar", "ShortcutBar", "KeyHints", "KeyMenu", "HelpOverlay", "ViewStackOf", "Wizard", "SettingsView" } },
    .{ .name = "Developer tools", .widgets = &.{ "TerminalPane", "GitGraph", "MergeView", "GraphView", "GanttChart", "TraceWaterfall", "Flamegraph" } },
    .{ .name = "AI and agents", .widgets = &.{
        "StreamingMarkdown",
        "ToolCallCard",
        "ApprovalPrompt",
        "PromptComposer",
        "ThinkingBlock",
        "TokenMeter",
        "AgentTree",
        "DiffPatchCard",
        "CitationList",
        "ContextPillBar",
        "SlashMenu",
        "ModelSelector",
        "SessionPicker",
        "PlanChecklist",
        "EvalMatrix",
        "CostTicker",
        "PromptTemplateEditor",
        "GuardrailBanner",
        "ArtifactPane",
        "RagChunks",
        "McpServers",
        "AgentMemory",
        "BatchJobs",
        "SafetyScores",
        "TraceTimeline",
        "SubagentBoard",
        "ToolCatalog",
        "HandoffCard",
        "FewShotList",
        "SandboxMonitor",
        "PromptDiff",
        "StructuredOutput",
        "DatasetViewer",
        "EmbeddingPlot",
        "SystemPromptCard",
        "ContextWindowMap",
        "CacheHitMeter",
        "LogprobView",
        "TokenStreamView",
        "StopReasonBadge",
        "TemperatureDial",
        "VariableBindings",
        "PromptLibrary",
        "PersonaPicker",
        "WorkflowDag",
        "BlackboardView",
        "ConsensusVote",
        "ToolRetryCard",
        "McpResourceTree",
        "McpPromptList",
        "WebhookToolCard",
        "BrowserStepCard",
        "CodeExecCard",
        "HumanQueue",
        "IndexStatusCard",
        "ChunkSplitter",
        "HybridRanker",
        "RerankComparison",
        "VectorCollectionList",
        "KnowledgeTriples",
        "CitationGraph",
        "QueryRewriteCard",
        "DocIngestionQueue",
        "DriftAlertCard",
        "JudgeRubricCard",
        "PairwiseArena",
        "RegressionDiff",
        "HallucinationList",
        "PiiRedactionView",
        "JailbreakMonitor",
        "PolicyRuleList",
        "ToxicityMeter",
        "LatencyHistogram",
        "GoldenSetBrowser",
        "LossCurve",
        "LoraAdapterList",
        "QuantizationTable",
        "KvCacheMeter",
        "BatchThroughput",
        "ModelRouterCard",
        "FallbackChain",
        "CheckpointBrowser",
        "InferenceQueue",
        "ProviderHealth",
    } },
    .{ .name = "Code editing", .widgets = &.{
        "CodeEditor",
        "CompletionPopup",
        "SignatureHelp",
        "DiagnosticsList",
        "DiagnosticSnippet",
        "SymbolOutline",
        "Minimap",
        "FindReplaceBar",
        "SearchResults",
        "BlameView",
        "RegexTester",
        "StickyContext",
        "RenamePreview",
        "CallHierarchy",
        "CodeActions",
        "TypeHierarchy",
        "TodoScanner",
        "ReferencesView",
        "ProblemSummary",
        "WorkspaceBuffers",
        "SnippetPicker",
        "SymbolBreadcrumb",
        "ModeLine",
        "RegisterList",
        "MarkList",
        "JumpStack",
        "UndoTree",
        "MultiCursorBar",
        "FoldMap",
        "IndentGuides",
        "HoverCard",
        "CodeLensBar",
        "ExtractPreview",
        "StructuralSearch",
        "ComplexityTable",
        "CloneDetector",
        "DeadCodeList",
        "ImportOrganizer",
        "ApiDiffView",
        "TraitMatrix",
        "CouplingMatrix",
        "CodeMetricsCard",
        "LintRuleBrowser",
        "FormatDiffCard",
        "DocCoverageTable",
        "DoctestRunner",
        "NotebookCell",
        "NotebookOutline",
        "ReplHistory",
        "SpellcheckList",
        "SemanticTokensView",
        "LspStatusPanel",
        "DependencyTree",
        "LockfileDiff",
        "LicenseMatrix",
        "WorkspacePackages",
        "ActivityBar",
        "FileExplorer",
        "EditorTabs",
        "QuickOpen",
        "PeekView",
        "OutputPanel",
        "ExtensionList",
        "FeatureFlagMatrix",
        "ToolchainPicker",
        "CrossTargetGrid",
        "FfiBindingsView",
        "VendorAuditList",
        "AffectedTargets",
        "SettingsEditor",
        "KeybindingsEditor",
        "TimelineView",
        "WelcomePage",
        "MergeEditor",
        "WorkspaceSearch",
    } },
    .{ .name = "Git and review", .widgets = &.{
        "StagingView",
        "LinePicker",
        "BranchList",
        "RebaseTodo",
        "ReviewThread",
        "CommitComposer",
        "DiffStat",
        "CheckRuns",
        "StashList",
        "WorktreeList",
        "TagList",
        "SubmoduleList",
        "ReflogView",
        "BisectLog",
        "PullRequestCard",
        "PullRequestList",
        "CherryPickQueue",
        "CodeOwnersView",
        "ConflictQueue",
        "HunkNavigator",
        "FileHistoryList",
        "LineLogView",
        "RangeDiffView",
        "PatchSeries",
        "StackGraph",
        "RerereList",
        "LfsObjects",
        "SparseCheckoutTree",
        "ReviewerMatrix",
        "SuggestionCard",
        "FileViewedTree",
        "MergeQueueView",
        "BranchProtectionCard",
        "CommitLintCard",
        "TrailerEditor",
        "LabelPicker",
        "MilestoneCard",
        "ContributorGrid",
        "ReleaseAssets",
        "SignatureCard",
        "SbomBrowser",
        "ProvenanceCard",
        "SecretScanAlerts",
        "HookRunner",
        "MirrorStatus",
        "BundleInspector",
        "PackfileStats",
        "BackportMatrix",
    } },
    .{ .name = "Build, test and debug", .widgets = &.{
        "TestExplorer",
        "PipelineView",
        "CoverageView",
        "CallStack",
        "VariableInspector",
        "MemoryMap",
        "RegisterView",
        "DisassemblyView",
        "BenchmarkCompare",
        "TaskRunner",
        "BreakpointList",
        "EnvEditor",
        "WatchList",
        "ThreadList",
        "ProfilerList",
        "HeapView",
        "StructLayout",
        "BitfieldView",
        "FuzzDashboard",
        "SyscallTrace",
        "DebugToolbar",
        "StepTimeline",
        "SignalTable",
        "SimdRegisters",
        "FpuStateCard",
        "StackLayoutView",
        "WatchpointList",
        "SourceAsmSplit",
        "ExceptionCard",
        "CoreThreadMatrix",
        "AsyncTaskTree",
        "IrPassDiff",
        "CfgGraph",
        "ComptimeTrace",
        "SymbolDemangler",
        "RelocationTable",
        "DwarfBrowser",
        "LinkerMapView",
        "AbiCheckTable",
        "PropertyShrinkView",
        "ProofObligations",
        "PmuCounters",
        "CacheLineView",
        "BranchHotspots",
        "LockContentionTable",
        "OffCpuFlame",
        "IoLatencyGrid",
        "ArenaInspector",
        "LeakSuspects",
        "FramePacingBar",
        "GpuKernelTimeline",
        "CacheStatsCard",
        "BuildWorkerList",
        "CompilerTimings",
        "FlakyTestTable",
        "SnapshotReview",
        "MutationScoreCard",
        "CoverageDiffView",
        "TestShardMatrix",
        "FixtureInspector",
        "ReproCommandCard",
        "LaunchConfigPicker",
        "DebugConsole",
    } },
    .{ .name = "Operations", .widgets = &.{
        "UptimeBar",
        "RolloutProgress",
        "ErrorBudget",
        "IncidentCard",
        "OnCallSchedule",
        "AlertList",
        "LogPatterns",
        "QueueMonitor",
        "CronList",
        "FeatureFlagList",
        "QuotaBars",
        "CircuitBreakers",
        "SecretList",
        "RunbookSteps",
        "AuditLog",
        "TerraformPlan",
        "SloMatrix",
        "BackupStatus",
        "CostBreakdown",
        "RegionMap",
        "NodeAllocatable",
        "WorkloadTree",
        "PvcVolumeList",
        "HpaScalerCard",
        "DaemonsetGrid",
        "NetworkPolicyMap",
        "ConfigDiffCard",
        "ClusterEventStream",
        "ProbeHealthList",
        "ResourceQuotaTable",
        "IncidentTimeline",
        "ResponderRoster",
        "EscalationLadder",
        "AlertCorrelation",
        "StatusPageEditor",
        "PostmortemActions",
        "ChaosExperimentCard",
        "DependencyHealthGraph",
        "MaintenanceCalendar",
        "PagerSilenceList",
        "GitopsSyncTree",
        "CanaryScorecard",
        "TrafficSplitBar",
        "BlueGreenSwitch",
        "EnvironmentMatrix",
        "FreezeBanner",
        "ArtifactPromotion",
        "StateLockList",
        "DriftReportList",
        "SecretRotationTable",
        "RbacMatrix",
        "IamPolicyView",
        "AccessRequestQueue",
        "SessionAuditList",
        "ComplianceChecklist",
        "UnitEconomicsCard",
        "IdleResourcesList",
        "ReservationCoverage",
        "TagComplianceTable",
        "CarbonFootprintCard",
    } },
    .{ .name = "Databases", .widgets = &.{
        "ExplainPlan",
        "TableStructure",
        "QueryHistory",
        "MigrationList",
        "LockTree",
        "KeyBrowser",
        "RowChanges",
        "SlowQueryList",
        "IndexList",
        "PoolMeter",
        "ReplicaList",
        "TableSizes",
        "ConsumerGroups",
        "DeadLetterQueue",
        "VacuumMonitor",
        "BucketBrowser",
        "WalMonitor",
        "BufferCacheMap",
        "BtreePageInspector",
        "DeadlockGraph",
        "TransactionList",
        "ReplicationSlots",
        "TablePartitions",
        "ConstraintList",
        "TriggerList",
        "SequenceMonitor",
        "RaftClusterCard",
        "HashRingView",
        "LsmLevels",
        "CompactionQueue",
        "TtlHistogram",
        "HotKeyTracker",
        "ShardAllocationGrid",
        "AnalyzerPreview",
        "TimeSeriesChunks",
        "CacheTierMeter",
        "CdcConnectors",
        "SchemaRegistryBrowser",
        "PipelineRunGrid",
        "BackfillProgress",
        "DataQualityCard",
        "FreshnessMatrix",
        "LakehouseSnapshots",
        "SmallFilesGauge",
        "WatermarkTimeline",
        "WarehouseCredits",
        "QueryParamsBar",
        "ColumnProfiler",
        "ResultDiffView",
        "JoinBuilder",
        "ImportWizardCard",
        "ExportFormatBar",
        "DataDictionary",
        "MaskingRulesList",
        "SavedQueriesTree",
        "TransactionBar",
    } },
    .{ .name = "Network", .widgets = &.{
        "RequestList",
        "TimingPhases",
        "ConnectionList",
        "RouteTrace",
        "SequenceDiagram",
        "MessageStream",
        "EndpointList",
        "ThroughputChart",
        "HeaderEditor",
        "DnsRecords",
        "CertificateCard",
        "FirewallRules",
        "WebhookLog",
        "PortList",
        "ProxyUpstreams",
        "RateLimitMeter",
        "JwtInspector",
        "VulnerabilityList",
        "SshSessions",
        "TlsHandshake",
        "RoutingTable",
        "BgpPeersList",
        "WireguardPeers",
        "ArpNeighborTable",
        "VlanTrunkMap",
        "SubnetMap",
        "DhcpLeases",
        "WifiScanner",
        "QosQueues",
        "MulticastGroups",
        "QuicStreamsView",
        "CdnCacheCard",
        "MeshMtlsMatrix",
        "RetryBudgetMeter",
        "LoadBalancerPools",
        "SseEventViewer",
        "WebsocketFrames",
        "OpenapiExplorer",
        "GraphqlTraceCard",
        "MockRoutesList",
        "WafEventsList",
        "IdsAlertStream",
        "IpReputationCard",
        "KeyringBrowser",
        "CertChainTree",
        "CtLogMonitor",
        "OauthFlowView",
        "CspPolicyView",
        "DnssecChain",
        "PortKnockStatus",
        "PacketList",
        "PacketDetailTree",
        "DisplayFilterBar",
        "StreamReassembly",
        "ConversationTable",
        "ProtocolHierarchy",
    } },
    .{ .name = "System", .widgets = &.{
        "ProcessList",
        "DiskUsage",
        "ServiceList",
        "ContainerList",
        "SensorList",
        "BatteryMeter",
        "PackageUpdates",
        "PermissionEditor",
        "MountList",
        "NetworkInterfaces",
        "GpuMeter",
        "OpenFiles",
        "SmartHealth",
        "KernelLog",
        "AudioMixer",
        "MuxBar",
        "SystemdUnitCard",
        "IrqMatrix",
        "KernelModules",
        "SysctlEditor",
        "EbpfPrograms",
        "PsiPressureMeters",
        "SlabTopTable",
        "ZfsPoolTree",
        "RaidStatusCard",
        "LvmVolumeMap",
        "IpcResources",
        "CpuFreqBars",
        "ThermalZones",
        "PowerDrawCard",
        "DisplayTopology",
        "BluetoothDevices",
        "InputDevicesList",
        "PrintQueue",
        "BootBlameChart",
        "LoginSessions",
        "CronTimersTable",
        "GpioPinout",
        "LogicAnalyzer",
        "UartConsole",
        "I2cAddressGrid",
        "CanBusMonitor",
        "ModbusRegisters",
        "FlashPartitionMap",
        "RtosTasks",
        "RosTopicList",
        "WatchdogCard",
    } },
};

pub fn readFile(arena: Allocator, io: std.Io, path: []const u8) ![]const u8 {
    return std.Io.Dir.cwd().readFileAlloc(io, path, arena, .unlimited);
}

pub fn snake(arena: Allocator, name: []const u8) ![]const u8 {
    return samples.snakeCase(name, try arena.alloc(u8, name.len * 2));
}

/// Everything but `docs/` and `api/`.
fn makeFiles(arena: Allocator, io: std.Io) ![]const File {
    var files: std.ArrayList(File) = .empty;
    try files.append(arena, .{ .path = "style.css", .data = @embedFile("site/style.css") });
    try files.append(arena, .{ .path = "site.js", .data = @embedFile("site/site.js") });

    var catalog: Writer.Allocating = .init(arena);
    for (categories) |category| {
        const id = try slug(arena, category.name);
        try catalog.writer.print("<section class=\"group\" id=\"{s}\">\n<h2>{s}</h2>\n<div class=\"cards\">\n", .{ id, category.name });
        for (category.widgets) |name| {
            const file = try snake(arena, name);
            const markdown = try readFile(arena, io, try std.fmt.allocPrint(arena, "docs/reference/{s}.md", .{file}));
            const picture = try readFile(arena, io, try std.fmt.allocPrint(arena, "docs/screenshots/{s}.png", .{file}));
            try files.append(arena, .{ .path = try std.fmt.allocPrint(arena, "screenshots/{s}.png", .{file}), .data = picture });

            const about = try summary(arena, markdown);
            const size = try pngSize(picture);
            try catalog.writer.print(
                \\<a class="card" href="docs/reference/{s}/">
                \\<span class="shot"><img src="screenshots/{s}.png" alt="" width="{d}" height="{d}" loading="lazy"></span>
                \\<strong>{s}</strong>
                \\<span class="about">
            , .{ file, file, size.width, size.height, name });
            try writeInline(&catalog.writer, about);
            try catalog.writer.writeAll("</span>\n</a>\n");
        }
        try catalog.writer.writeAll("</div>\n</section>\n");
    }

    var index: Writer.Allocating = .init(arena);
    try writeHead(&index.writer);
    try index.writer.print(
        \\<main>
        \\<header class="hero">
        \\<h1>Beautiful terminal apps in Zig</h1>
        \\<p>{d} widgets. Mouse and keyboard. No dependencies.</p>
        \\<p class="actions"><a class="button" href="docs/">Get started</a> <a href="api/index.html">Browse the API</a></p>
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
    try writeFoot(&index.writer);
    try files.append(arena, .{ .path = "index.html", .data = index.written() });
    return files.items;
}

/// The README from how to install to the first app.
pub fn startSection(arena: Allocator, readme: []const u8) ![]const u8 {
    const start = std.mem.indexOf(u8, readme, "\n## Install\n") orelse return error.NoInstallSection;
    const end = std.mem.indexOfPos(u8, readme, start, "\n## Learn more\n") orelse readme.len;
    return std.fmt.allocPrint(arena, "# Get started\n{s}\n", .{readme[start..end]});
}

fn writeHead(w: *Writer) !void {
    try w.writeAll(
        \\<!doctype html>
        \\<html lang="en">
        \\<head>
        \\<meta charset="utf-8">
        \\<meta name="viewport" content="width=device-width, initial-scale=1">
        \\<title>zigtui</title>
        \\<meta name="description" content="Beautiful terminal apps in Zig. A catalog of every widget, with examples and the API.">
        \\<link rel="icon" href="data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 16 16'%3E%3Crect width='16' height='16' rx='3' fill='%231c1c1c'/%3E%3Cpath d='M4 4l4 4-4 4M9 12h4' fill='none' stroke='%23f7a41d' stroke-width='2'/%3E%3C/svg%3E">
        \\<link rel="stylesheet" href="style.css">
        \\<script src="site.js" defer></script>
        \\</head>
        \\<body>
        \\<header class="top">
        \\<a class="logo" href="index.html">zigtui</a>
        \\<nav aria-label="Site">
        \\<a href="index.html" class="current">Widgets</a>
        \\<a href="docs/">Get started</a>
        \\<a href="docs/guide/">Guide</a>
        \\<a href="api/index.html">API</a>
        \\<a href="
    ++ repository ++
        \\">GitHub</a>
        \\</nav>
        \\</header>
        \\
    );
}

fn writeFoot(w: *Writer) !void {
    try w.writeAll(
        \\<footer>
        \\<a href="docs/migration/">Moving to 1.0</a>
        \\<a href="docs/gaps/">Known gaps</a>
        \\<a href="
    ++ repository ++
        \\">Source</a>
        \\</footer>
        \\</body>
        \\</html>
        \\
    );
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

/// The id of a category.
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

/// Text with code in it, as the summaries have.
fn writeInline(w: *Writer, text: []const u8) !void {
    var parts = std.mem.splitScalar(u8, text, '`');
    var in_code = false;
    while (parts.next()) |part| : (in_code = !in_code) {
        if (in_code) try w.writeAll("<code>");
        try escape(w, part);
        if (in_code) try w.writeAll("</code>");
    }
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
    for ([_][]const u8{ "screenshots", "api" }) |folder| try out.createDirPath(io, folder);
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
    // Made by OpenMint and by the compiler.
    if (std.mem.eql(u8, path, "docs") or std.mem.startsWith(u8, path, "docs/")) return true;
    if (std.mem.eql(u8, path, "api/index.html")) return true;
    for (files) |file| {
        if (!std.mem.eql(u8, file.path, path)) continue;
        if (hash == address.len) return true;
        const id = try std.fmt.allocPrint(arena, " id=\"{s}\"", .{address[hash + 1 ..]});
        return std.mem.indexOf(u8, file.data, id) != null;
    }
    return false;
}

test "code in a summary" {
    var out: Writer.Allocating = .init(std.testing.allocator);
    defer out.deinit();
    try writeInline(&out.writer, "A & `<b>`.");
    try std.testing.expectEqualStrings("A &amp; <code>&lt;b&gt;</code>.", out.written());
}
