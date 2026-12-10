/// Refino alpha public facade. Contracts are not stable until validated.
library;

export 'src/model.dart';
export 'src/commands.dart' show parseArgs, RunPlan, commandReference;
export 'src/discovery.dart' show discover, Snapshot;
export 'src/engines.dart' show evaluate, implementedIds;

export 'src/recommendations/recommendation_model.dart';
export 'src/recommendations/recommendation_engine.dart' show recommend;

export 'src/semantic/semantic_engine.dart'
    show
        scanSemantics,
        SemanticScan,
        SemanticSymbol,
        SemanticReference,
        SemanticCall,
        SemanticIssue;

export 'src/capture/runtime_capture.dart'
    show
        CaptureOptions,
        CaptureEvent,
        CaptureSummary,
        runAuthorizedCapture,
        redactVmUri;
export 'src/storage/cache_and_lock.dart'
    show
        ScopeLock,
        CachedAudit,
        computeCacheKey,
        readOutcomeCache,
        writeOutcomeCache,
        changedFilesClosure;
export 'src/reporting/workspace_consolidation.dart'
    show
        WorkspaceOccurrence,
        WorkspaceBatch,
        WorkspaceResult,
        WorkspaceReviewTask,
        ReviewAreaSummary,
        WorkspaceModel,
        consolidateWorkspace,
        workspaceEscape,
        buildWorkspaceModel;
