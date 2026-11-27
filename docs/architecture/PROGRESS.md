# Architectural Governance Progress Log

## Baseline Metrics (`d0f6993`, `2026-11-28`)
- **Worktree**: `/Volumes/512GB/AGY/NotchPrompter-refactor` (branch `refactor/arch-governance`)
- **Production Files**: 20 Swift/Metal files, **11,833 LOC**
- **Largest Production Files**:
  - `LiquidGlassParameterSlider.swift`: 1,582 LOC
  - `ObsidianGlassDesignSystem.swift`: 1,513 LOC
  - `TeleprompterMatcher.swift`: 1,114 LOC
  - `MainWindowView.swift`: 991 LOC
  - `TeleprompterCoordinator.swift`: 961 LOC
  - `PrismaticGlowBorder.swift`: 832 LOC
  - `AppleSpeechEngine.swift`: 659 LOC
- **Unit Tests**: 44 tests (`NotchPrompterTests`), 0 failures
- **Automated Arch Gate**: None

## Wave Execution History
- **Wave 0 (`0f944dd`)**: Initialized Git baseline (`d0f6993`), isolated worktree `refactor/arch-governance`, and created Architecture Map, ADR log, Task Pool, and Progress tracker.
- **Wave 1 (`50b46b3`) — Core SSOT & Matcher Decomposition**: Completed & verified (`47/47` tests pass, Debug/Release 0 warnings, `TeleprompterMatcher.swift` 1,114→478 LOC, `NotchPlacementCalculator.swift` 326→229 LOC, deleted legacy `GlowIntensityPreset`/`NotchPlacementResult`/`defaultPanelFrame`/`resizedFrameKeepingTopAnchor`, live Release idle CPU `0.0%–0.1%`).
- **Wave 2 (`20e3051`) — Design System & Metal SSOT**: Completed & verified (`MetalShaderRegistry` SSOT, `NotchFusedShape` 332→162 LOC, `PrismaticGlowBorder` 832→564 LOC, `PrismaticGlow.metal` deduplicated, `ObsidianGlassDesignSystem` & `LiquidGlassParameterSlider` split into cohesive ≤576 LOC files, deleted `SpectralLightMap`/`ObsidianGlassStatusPill`/`sampleContour`/`makeSlashedZeroMonospaceFont`, 47/47 tests, 2x Retina parity, `0.0%` idle CPU).
- **Wave 3 (`820e02b`) — Coordinator, Speech & MainWindow**: Completed & verified (`PrompterSessionState` canonical state machine, `TeleprompterCoordinator` 961→578 LOC, deleted dead `hideOverlayFromHotKey()`, `SampleScriptPreset.swift` 62 LOC, `AudioCaptureBridge.swift` 234 LOC + `AppleSpeechEngine.swift` 659→401 LOC + `SpeechEngineControlling`/`SpeechPreflightChecking` seams, `PrompterPanelController` 521→488 LOC, `MainWindowView` 991→4 panes ≤320 LOC; all 36 production files ≤622 LOC; Debug/Release 0 warnings, 47/47 tests, 2x Retina parity, `0.0%` idle CPU).
- **Wave 4 — Enforceable Guards, Contract Tests & Docs Sync**: Completed (`scripts/arch_check.sh` 6-gate automated check, `ArchitectureContractTests.swift` bringing test suite to `51/51`, `README.md` & architecture docs synchronized).

## Final Post-Governance Metrics (`2026-11-28`)
| Metric | Baseline (`d0f6993`) | Post-Governance (Wave 4) | Delta |
| --- | ---: | ---: | ---: |
| Production Source Files (`.swift` / `.metal`) | 20 | 36 | +16 cohesive modules |
| Total Production LOC | 11,833 | 11,184 | **−649 LOC** (net deletion) |
| Largest Production File LOC | 1,582 | 622 | **−60.7%** (all `<= 650 LOC`) |
| Production Files `> 650 LOC` | 7 | **0** | **−100%** |
| Unit & Contract Tests (`NotchPrompterTests`) | 44 | **51** | **+7** (`0` failures) |
| Compiler / Metal Warnings (Debug & Release) | 0 | **0** | Maintained |
| Privacy Logging / Persistence Hits | 0 | **0** | Enforced by `arch_check.sh` |
| Live Release Idle CPU | 0.0%–0.3% | **0.0%** | Verified |
| Automated Architecture Guard | None | `scripts/arch_check.sh` | 6 automated gates |
