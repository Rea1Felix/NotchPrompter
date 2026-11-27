# Architectural Governance Task Pool

Status Legend: `[ ]` Pending · `[/]` In Progress · `[x]` Done · `[?]` Deferred (Needs Product Decision)

## Wave 1 — Core Domain SSOT, Deep Modules & Legacy Deletion
- [x] **T-01**: Delete dead v1 placement APIs (`defaultPanelFrame`, `resizedFrameKeepingTopAnchor`, `NotchPlacementResult`), unify `defaultGlowBleed = 40`, and add `GlowBleedInsets.expand(_:)` / `inset(_:)`.
- [x] **T-02**: Introduce `GlowConfiguration`, `OverlayAppearanceConfig`, `ReadingContextSnapshot`, and `OverlaySizeLimits` font bounds in `NotchPrompterCore/Models.swift`; delete `GlowIntensityPreset` and legacy sync code.
- [x] **T-03**: Extract `SpokenTokenCanonicalizer.swift` and `SequenceAligner.swift` from `TeleprompterMatcher.swift` (zero behavioral change).
- [x] **T-04**: Move pure `UtteranceSegmentTracker.swift` and `ContextualHintExtractor.swift` into `NotchPrompterCore` and add focused unit tests.
- [x] **T-05**: Migrate all callers (`TeleprompterCoordinator`, `PrompterPanelController`, `AppleSpeechEngine`, `PrompterOverlayView`, `LiveNotchPreviewCard`, `MainWindowView`, `project.pbxproj`) in closed loop and verify full build + tests.

## Wave 2 — Design System & Metal Shaders SSOT & Modularization
- [x] **T-06**: Create canonical `MetalShaderRegistry.swift` loading `default.metallib` once for both `PrismaticGlowBorder` and `LiquidGlassParameterSlider`.
- [x] **T-07**: Delete dead code: `NotchFusedShape.sampleContour`/`flattenPath`/`rotateClosedLoopToTopLeftTangent`, `ObsidianGlassStatusPill`, `SpectralLightMap` CPU table duplication, and duplicated timeline/opaque-stack branches in `PrismaticGlowBorder.swift`.
- [x] **T-08**: Deduplicate `PrismaticGlow.metal` under-fill/over-fill kernels via shared inline helpers.
- [x] **T-09**: Split `ObsidianGlassDesignSystem.swift` into `ObsidianGlassTheme.swift`, `ObsidianGlassContainers.swift`, `ObsidianGlassControls.swift`; delete monolith.
- [x] **T-10**: Split `LiquidGlassParameterSlider.swift` into `LiquidGlassSliderPhysics.swift`, `LiquidGlassSliderArtwork.swift`, `LiquidGlassParameterSlider.swift`; reuse `ObsidianGlassFont` & `ObsidianGlassPalette`.

## Wave 3 — App State Machine, Speech, AppKit & MainWindow Decomposition
- [x] **T-11**: Refactor `TeleprompterCoordinator` with canonical `PrompterSessionState`, extract `SampleScriptPreset.swift`, remove dead `hideOverlayFromHotKey()`, deduplicate download progress, and add injectable protocol seams.
- [x] **T-12**: Split `MainWindowView.swift` into `MainWindowHeaderBar.swift`, `ScriptWorkspacePane.swift`, `AppearanceControlPane.swift`, and `MainWindowView.swift`.
- [x] **T-13**: Extract `AudioCaptureBridge.swift` from `AppleSpeechEngine.swift`, deduplicate tap installation, and simplify `PrompterPanelController.swift` MainActor notification dispatch + bleed rect math.

## Wave 4 — Enforceable Architecture Guards, Contract Tests & Docs Sync
- [/] **T-14**: Create `scripts/arch_check.sh` enforcing privacy, dependency boundaries, banned legacy symbols, file LOC budget (`<= 650`), orphan file detection, `plutil -lint`, Metal kernels, and tests.
- [/] **T-15**: Add `NotchPrompterTests/ArchitectureContractTests.swift` verifying domain contracts, placement/column invariants, and session/config boundaries.
- [/] **T-16**: Update `README.md` and `docs/architecture/*` to reflect final post-governance state; run final convergence audit, 2x Retina visual check, and live runtime CPU/RSS verification.

## Pending Product / Breaking Decisions
- *(None so far — all tasks preserve 100% of user-visible features, visual polish, and voice-following behavior.)*
