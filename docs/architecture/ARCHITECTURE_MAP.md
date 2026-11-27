# NotchPrompter Architecture Map

> Last Updated: 2026-11-28 (Baseline → Target Governance Architecture)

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

## 3. Baseline File Size Hotspots (Pre-Governance)

| File | Baseline LOC | Target Action |
| --- | ---: | --- |
| `LiquidGlassParameterSlider.swift` | 1,582 | Split physics / artwork / SwiftUI view; remove duplicate font & hex helpers |
| `ObsidianGlassDesignSystem.swift` | 1,513 | Delete dead `ObsidianGlassStatusPill`; split into Theme / Containers / Controls |
| `TeleprompterMatcher.swift` | 1,114 | Extract `SpokenTokenCanonicalizer` & `SequenceAligner` |
| `MainWindowView.swift` | 991 | Split into HeaderBar / ScriptWorkspacePane / AppearanceControlPane / Shell |
| `TeleprompterCoordinator.swift` | 961 | Extract `SampleScriptPreset` & `ContextualHintExtractor`; adopt `OverlayAppearanceConfig` & `PrompterSessionState` |
| `PrismaticGlowBorder.swift` | 832 | Delete redundant `SpectralLightMap` CPU synthesis & duplicated timeline/stack branches |
| `AppleSpeechEngine.swift` | 659 | Extract `AudioCaptureBridge`; move `UtteranceSegmentTracker` to `NotchPrompterCore`; deduplicate tap install |
| `PrompterPanelController.swift` | 536 | Reuse `GlowBleedInsets` geometry helpers; deduplicate MainActor notification dispatch |
| `NotchFusedShape.swift` | 332 | Delete dead `sampleContour` / `flattenPath` / `rotateClosedLoopToTopLeftTangent` (-175 LOC) |
| `NotchPlacementCalculator.swift` | 326 | Delete dead v1 `defaultPanelFrame` & `resizedFrameKeepingTopAnchor` (-100 LOC) |
