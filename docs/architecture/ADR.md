# Architecture Decision Records (ADR)

Every structural deletion, consolidation, and boundary decision passes John Ousterhout's **Deletion Test** and preserves 100% of active product behavior and user contracts.

---

## ADR-001: Remove Legacy v1 Placement APIs (`defaultPanelFrame`, `resizedFrameKeepingTopAnchor`, `NotchPlacementResult`)
- **Status**: Accepted (Wave 1)
- **Context**: `NotchPlacementCalculator` retained v1 non-fused placement methods (`defaultPanelFrame`, `resizedFrameKeepingTopAnchor`) and `NotchPlacementResult` alongside canonical v2 fused placement (`fusedDockedPlacement`, `detachedFloatingPlacement`, `FusedPanelPlacement`). Zero production code called v1.
- **Decision**: Delete `defaultPanelFrame`, `resizedFrameKeepingTopAnchor`, and `NotchPlacementResult`; align default `glowBleed` to `OverlaySizeLimits.defaultGlowBleed` (`40`); place `expand(_:)` and `inset(_:)` on `GlowBleedInsets` so `PrompterPanelController` eliminates duplicated rect math.
- **Consequences**: Single canonical placement pipeline across Core and AppKit; ~110 LOC deleted.

## ADR-002: Consolidate Appearance & Glow State into `OverlayAppearanceConfig` (Delete `GlowIntensityPreset`)
- **Status**: Accepted (Wave 1)
- **Context**: `TeleprompterCoordinator` carried 8 separate appearance fields plus legacy `GlowIntensityPreset`, `isSyncingGlowState`, and `legacyPreset(for:)`. `OverlayContextOptions` was defined in Core but unused by callers. `LiveNotchPreviewCard` accepted 12 separate appearance parameters including an unused legacy `glowIntensity: GlowIntensityPreset?`.
- **Decision**: Consolidate all overlay visual configuration into value types `GlowConfiguration` + `OverlayAppearanceConfig` in `NotchPrompterCore`, plus derived `ReadingContextSnapshot`. Delete `GlowIntensityPreset` and all legacy sync code.
- **Consequences**: Single Source of Truth with centralized clamping & unit tests; adding/changing any appearance constraint touches one Core model.

## ADR-003: Decompose `TeleprompterMatcher` into Cohesive Pure Algorithms + Cursor State Machine
- **Status**: Accepted (Wave 1)
- **Context**: `TeleprompterMatcher.swift` grew to 1,114 LOC mixing English contraction/number canonicalization, semi-global DP alignment/Levenshtein similarity, and stateful cursor advancement.
- **Decision**: Extract `SpokenTokenCanonicalizer` and `SequenceAligner` as internal/public pure modules in `NotchPrompterCore`, and move `UtteranceSegmentTracker` and `ContextualHintExtractor` into `NotchPrompterCore` for direct unit testing. Keep all matching thresholds and scoring math **bit-for-bit identical**.
- **Consequences**: Each algorithm is independently readable and unit-tested; zero behavioral drift on voice-following.

## ADR-004: Consolidate Metal Shader Loading, Typography & Palette SSOT; Delete Dead DesignSystem Code
- **Status**: Accepted (Wave 2)
- **Context**: `PrismaticGlowBorder` and `LiquidGlassParameterSlider` duplicated `Bundle.main` `default.metallib` loading; `LiquidGlassParameterSlider` duplicated `makeSlashedZeroMonospaceFont` and `srgbHex` palette values; `NotchFusedShape` carried 175 lines of dead `sampleContour` CPU code; `ObsidianGlassDesignSystem` carried dead `ObsidianGlassStatusPill`; `PrismaticGlowBorder` carried 150 lines of unused 720-sample CPU spectrum synthesis and duplicated phase/scale math; `PrismaticGlow.metal` duplicated under-fill and over-fill kernels.
- **Decision**: Introduce single `MetalShaderRegistry`; delete all dead/duplicate code; factor shared `evalUnderFill`/`evalOverFill` helpers in `PrismaticGlow.metal`; split oversized `ObsidianGlassDesignSystem.swift` and `LiquidGlassParameterSlider.swift` into cohesive `<500 LOC` files by responsibility.
- **Consequences**: Zero parallel color/font/shader implementations; clean parallel-agent file ownership; identical 2x Retina GPU output.

## ADR-005: Replace Coordinator Boolean Flags with Canonical `PrompterSessionState` & Decompose `MainWindowView`
- **Status**: Accepted (Wave 3)
- **Context**: `TeleprompterCoordinator` (961 LOC) tracked session status via 6 loose booleans (`isSessionActive`, `isVoiceFollowing`, `isPaused`, `isManualOnlyMode`, `isCompleted`, `isOverlayVisible`), retained dead `hideOverlayFromHotKey()`, and duplicated download progress state. `MainWindowView` (991 LOC) combined header, script workspace, appearance pane, and dock in one file.
- **Decision**: Model session lifecycle via canonical `PrompterSessionState`, extract `SampleScriptPreset`, introduce lightweight `SpeechEngineControlling`/`SpeechPreflightChecking` protocols for testability, split `AudioCaptureBridge` out of `AppleSpeechEngine`, and split `MainWindowView` into `MainWindowHeaderBar`, `ScriptWorkspacePane`, `AppearanceControlPane`, and shell.
- **Consequences**: Impossible session states become unrepresentable; every file stays well under 650 LOC; coordinator lifecycle becomes directly unit-testable.

## ADR-006: Enforce Architecture & Privacy Invariants via Automated `scripts/arch_check.sh`
- **Status**: Accepted (Wave 4)
- **Context**: Privacy zero-logging/zero-persistence, module dependency direction, Xcode project file registration, and file-size discipline were previously enforced only by manual checks.
- **Decision**: Add `scripts/arch_check.sh` + `ArchitectureContractTests.swift` verifying privacy, unidirectional imports, banned legacy symbols, file LOC budget, `plutil -lint`, zero orphan files, Metal shader symbols, and full unit tests.
- **Consequences**: Automated machine-checkable regression barrier for future agents and contributors.
