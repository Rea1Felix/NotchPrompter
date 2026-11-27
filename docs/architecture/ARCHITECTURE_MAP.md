# NotchPrompter Architecture Map

> Last Updated: 2026-11-28 (Post-Governance Converged Architecture — Waves 1–4 Complete)

## 1. Module Architecture & Strict Unidirectional Dependencies

```mermaid
flowchart TD
    App["NotchPrompter/App<br/>(NotchPrompterApp, TeleprompterCoordinator, SampleScriptPreset)"]
    Views["NotchPrompter/Views<br/>(MainWindowView + Panes, PrompterOverlayView)"]
    DS["NotchPrompter/Views/DesignSystem<br/>(ObsidianGlass*, LiquidGlassSlider*, PrismaticGlow*, LiveNotchPreviewCard, NotchFusedShape, MetalShaderRegistry)"]
    AppKit["NotchPrompter/AppKit<br/>(PrompterPanel, PrompterPanelController, MenuBarController, GlobalHotKeyManager)"]
    Speech["NotchPrompter/Speech<br/>(AppleSpeechEngine, AudioCaptureBridge, SpeechPreflightService)"]
    Core["NotchPrompterCore<br/>(Models, OverlayAppearanceConfig, OverlayColumnLayout, NotchPlacementCalculator,<br/>ScriptSegmenter, TextNormalizer, SpokenTokenCanonicalizer, SequenceAligner,<br/>TeleprompterMatcher, UtteranceSegmentTracker, ContextualHintExtractor)"]

    App --> Views
    App --> AppKit
    App --> Speech
    App --> Core
    Views --> DS
    Views --> Core
    Views --> App
    DS --> Core
    AppKit --> Core
    Speech --> Core
```

### Enforced Dependency Invariants
1. **`NotchPrompterCore`** MUST import ONLY `Foundation` and `CoreGraphics` (NEVER `SwiftUI`, `AppKit`, `Speech`, `AVFoundation`, `Carbon`, or `Metal`).
2. **`NotchPrompter/Views/DesignSystem`** MUST NEVER import `AppKit`, `Speech`, `AVFoundation`, or reference `TeleprompterCoordinator` (pure, stateless/self-contained visual & physics components).
3. **`NotchPrompter/Speech`** MUST NEVER import `SwiftUI` or reference `Views/` or `AppKit/`.
4. **Zero Disk/Log Privacy Invariant**: Production code under `NotchPrompter/` and `NotchPrompterCore/` MUST NEVER log transcripts/audio (`print`, `debugPrint`, `NSLog`, `os.Logger`, `OSLog`) or persist script/audio data (`UserDefaults`, `AppStorage`, file writes).

## 2. State Ownership Map (Single Source of Truth)

| State Domain | Authoritative Owner | Storage Type | Consumers |
| --- | --- | --- | --- |
| Script text, sentences, cursor index, completion | `TeleprompterMatcher` (in `NotchPrompterCore`), projected by `TeleprompterCoordinator` | In-memory only | `ScriptWorkspacePane`, `PrompterOverlayView`, `LiveNotchPreviewCard`, `MenuBarController` |
| Active reading window (`prev`, `curr`, `next`, progress) | `ReadingContextSnapshot` (computed via `NotchPrompterCore`) | Derived value | `PrompterOverlayView`, `LiveNotchPreviewCard` |
| Overlay appearance (font, panel W/H, primary column W, left/right context toggles, glow level/enabled) | `OverlayAppearanceConfig` (in `NotchPrompterCore`), held on `TeleprompterCoordinator.appearance` | Value struct in memory | `AppearanceControlPane`, `LiveNotchPreviewCard`, `PrompterOverlayView`, `PrompterPanelController` |
| Session lifecycle (`idle`, `manual`, `voiceFollowing`, `paused`, `completed`) & overlay visibility | `PrompterSessionState` + `isOverlayVisible` on `TeleprompterCoordinator` | Enum state machine | `MainWindowView`, `PrompterOverlayView`, `MenuBarController` |
| Preflight (microphone permission, offline asset readiness/download progress) | `PreflightSnapshot` (from `SpeechPreflightService`) on `TeleprompterCoordinator` | Value struct | `MainWindowHeaderBar`, `TeleprompterCoordinator` |
| Notch docking, detached floating coordinates, bleed insets, hover state | `PrompterPanelController` (projected read-only to `TeleprompterCoordinator`) | AppKit controller | `PrompterOverlayView` |
| Global Carbon hotkey registration | `GlobalHotKeyManager` | Carbon wrapper | `TeleprompterCoordinator`, `MainWindowHeaderBar`, `AppearanceControlPane` |
| Compiled Metal shaders (`prismaticGlow*`, `liquidGlassThumb`) | `MetalShaderRegistry` (cached once from `Bundle.main` `default.metallib`) | Static singleton | `PrismaticGlowBorder`, `LiquidGlassParameterSlider` |

## 3. Before / After Structural Convergence Summary

| Baseline Hotspot File | Baseline LOC | Post-Governance Outcome |
| --- | ---: | --- |
| `LiquidGlassParameterSlider.swift` | 1,582 | Split into `LiquidGlassSliderPhysics.swift` (`496`), `LiquidGlassSliderArtwork.swift` (`576`), `LiquidGlassParameterSlider.swift` (`320`); duplicate font/hex/shader loader deleted |
| `ObsidianGlassDesignSystem.swift` | 1,513 | Deleted monolith & dead `ObsidianGlassStatusPill`; split into `ObsidianGlassTheme.swift` (`332`), `ObsidianGlassContainers.swift` (`442`), `ObsidianGlassControls.swift` (`496`) |
| `TeleprompterMatcher.swift` | 1,114 | Split into `TeleprompterMatcher.swift` (`478`), `SpokenTokenCanonicalizer.swift` (`363`), `SequenceAligner.swift` (`272`); bit-for-bit identical scoring |
| `MainWindowView.swift` | 991 | Split into `MainWindowHeaderBar.swift` (`220`), `ScriptWorkspacePane.swift` (`258`), `AppearanceControlPane.swift` (`320`), `MainWindowView.swift` (`184`) |
| `TeleprompterCoordinator.swift` | 961 | `578` LOC: canonical `PrompterSessionState`, `OverlayAppearanceConfig` SSOT, extracted `SampleScriptPreset.swift` (`62`) & `ContextualHintExtractor.swift` (`56`), deleted `hideOverlayFromHotKey()`, added `SpeechEngineControlling`/`SpeechPreflightChecking` seams |
| `PrismaticGlowBorder.swift` | 832 | `564` LOC: deleted unused 720-entry `SpectralLightMap` CPU table, duplicated shader loader, and duplicated timeline/stack branches |
| `AppleSpeechEngine.swift` | 659 | `401` LOC: extracted `AudioCaptureBridge.swift` (`234`), moved `UtteranceSegmentTracker.swift` (`45`) to `NotchPrompterCore`, deduplicated `installInputTap` |
| `PrompterPanelController.swift` | 536 | `488` LOC: reused `GlowBleedInsets.expand(_:)`/`inset(_:)`, deduplicated `addMainActorObserver` & `applyPlacement` |
| `NotchFusedShape.swift` | 332 | `162` LOC: deleted dead `sampleContour`/`flattenPath`/`rotateClosedLoopToTopLeftTangent` |
| `NotchPlacementCalculator.swift` | 326 | `229` LOC: deleted dead v1 `defaultPanelFrame`/`resizedFrameKeepingTopAnchor`/`NotchPlacementResult`; aligned `defaultGlowBleed = 40` |

### Automated Enforcement
All architectural boundaries, privacy invariants, banned legacy symbols, file size limits (`<= 650 LOC`), Xcode project integrity (`plutil -lint`, zero orphan files), Metal shader exports, and XCTest suites (`51` tests) are enforced by [`scripts/arch_check.sh`](../../scripts/arch_check.sh) (`./scripts/arch_check.sh --build`).
