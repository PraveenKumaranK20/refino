/// Refino Beta public facade.
library;

export 'src/model.dart';
export 'src/commands.dart' show parseArgs, RunPlan, commandReference;
export 'src/discovery.dart' show discover, Snapshot;
export 'src/engines.dart' show evaluate, implementedIds;

export 'src/recommendations/recommendation_model.dart';
export 'src/recommendations/recommendation_engine.dart' show recommend;
export 'src/recommendations/resolution_engine.dart'
    show ResolutionEngine, buildLiveResolutionBundle;

export 'src/intelligence/intelligence_models.dart'
    show
        intelligenceSchemaVersion,
        resolutionSchemaVersion,
        workspaceAuditSchemaVersion,
        widgetTreeSchemaVersion,
        frameTimingSchemaVersion,
        dnaSchemaVersion,
        proofPlanSchemaVersion,
        proofResultSchemaVersion,
        guardrailSchemaVersion,
        ImportValidationResult,
        safeEmbedJson,
        redactSourceExcerpt,
        validateWidgetTreeImport,
        validateFrameTimingImport,
        validateDnaImport,
        validateProofResultImport;
export 'src/intelligence/application_intelligence.dart'
    show collectApplicationIntelligence;

export 'src/framework/widget_tree_analyzer.dart' show analyzeSourceWidgetTree;
export 'src/runtime/engine_intelligence.dart' show collectEngineIntelligence;

export 'src/labs/labs_coordinator.dart'
    show
        buildLabsBundle,
        buildApplicationDna,
        compareApplicationDna,
        executeProofPlan;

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
export 'src/reporting/v25_adapter.dart'
    show buildV25AuditPayload, buildV25ResolutionPayload;
