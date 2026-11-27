import AppKit
import AVFoundation
import Foundation
import NotchPrompterCore
import Speech

public enum MicrophonePermissionState: Equatable, Sendable {
    case notDetermined
    case authorized
    case denied
    case restricted
}

public enum SpeechAssetReadiness: Equatable, Sendable {
    case checking
    case ready(resolvedLocaleID: String)
    case needsDownload(resolvedLocaleID: String)
    case downloading(resolvedLocaleID: String, progress: Double)
    case unsupportedDevice(reason: String)
    case unsupportedLanguage(reason: String)
    case failed(reason: String)
}

public struct PreflightSnapshot: Equatable, Sendable {
    public var microphone: MicrophonePermissionState
    public var assetReadiness: SpeechAssetReadiness

    public init(
        microphone: MicrophonePermissionState = .notDetermined,
        assetReadiness: SpeechAssetReadiness = .checking
    ) {
        self.microphone = microphone
        self.assetReadiness = assetReadiness
    }

    public var canStartVoiceFollow: Bool {
        if case .authorized = microphone, case .ready = assetReadiness {
            return true
        }
        return false
    }
}

@MainActor
public protocol SpeechPreflightChecking: AnyObject {
    func currentMicrophoneStatus() -> MicrophonePermissionState
    func requestMicrophoneAccess() async -> MicrophonePermissionState
    func openMicrophonePrivacySettings()
    func checkLanguageReadiness(for language: RecognitionLanguage) async -> SpeechAssetReadiness
    func downloadModel(
        for language: RecognitionLanguage,
        onProgress: @escaping @MainActor (Double) -> Void
    ) async -> SpeechAssetReadiness
}

@MainActor
public final class SpeechPreflightService: SpeechPreflightChecking {
    public init() {}

    public func currentMicrophoneStatus() -> MicrophonePermissionState {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .notDetermined:
            return .notDetermined
        case .authorized:
            return .authorized
        case .denied:
            return .denied
        case .restricted:
            return .restricted
        @unknown default:
            return .denied
        }
    }

    public func requestMicrophoneAccess() async -> MicrophonePermissionState {
        let current = currentMicrophoneStatus()
        guard current == .notDetermined else {
            return current
        }
        _ = await AVCaptureDevice.requestAccess(for: .audio)
        return currentMicrophoneStatus()
    }

    public func openMicrophonePrivacySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    public func checkLanguageReadiness(for language: RecognitionLanguage) async -> SpeechAssetReadiness {
        switch await resolveTranscriber(for: language) {
        case .unavailable(let readiness):
            return readiness
        case .resolved(let resolvedLocale, let resolvedLocaleID, let transcriber):
            do {
                let request = try await SpeechAssetSupport.installationRequest(
                    supporting: [transcriber],
                    for: resolvedLocale
                )
                if request == nil {
                    return .ready(resolvedLocaleID: resolvedLocaleID)
                }

                let updatedStatus = await AssetInventory.status(forModules: [transcriber])
                if updatedStatus == .downloading {
                    return .downloading(resolvedLocaleID: resolvedLocaleID, progress: 0)
                }
                return .needsDownload(resolvedLocaleID: resolvedLocaleID)
            } catch {
                return .failed(
                    reason: "無法檢查「\(language.displayName)」語音模型狀態：\(error.localizedDescription)"
                )
            }
        }
    }

    public func downloadModel(
        for language: RecognitionLanguage,
        onProgress: @escaping @MainActor (Double) -> Void
    ) async -> SpeechAssetReadiness {
        switch await resolveTranscriber(for: language) {
        case .unavailable(let readiness):
            return readiness
        case .resolved(let resolvedLocale, let resolvedLocaleID, let transcriber):
            do {
                guard let request = try await SpeechAssetSupport.installationRequest(
                    supporting: [transcriber],
                    for: resolvedLocale
                ) else {
                    onProgress(1.0)
                    return .ready(resolvedLocaleID: resolvedLocaleID)
                }

                let progress = request.progress
                let observation = progress.observe(\.fractionCompleted, options: [.initial, .new]) { observedProgress, _ in
                    let fraction = min(1.0, max(0.0, observedProgress.fractionCompleted))
                    Task { @MainActor in
                        onProgress(fraction)
                    }
                }
                defer { observation.invalidate() }

                try await request.downloadAndInstall()
                observation.invalidate()

                let readiness = await checkLanguageReadiness(for: language)
                if case .ready = readiness {
                    onProgress(1.0)
                }
                return readiness
            } catch is CancellationError {
                return .failed(reason: "已取消下載「\(language.displayName)」語音模型。")
            } catch {
                return .failed(
                    reason: "下載「\(language.displayName)」語音模型失敗：\(error.localizedDescription)"
                )
            }
        }
    }

    private enum TranscriberResolution {
        case resolved(locale: Locale, localeID: String, transcriber: SpeechTranscriber)
        case unavailable(SpeechAssetReadiness)
    }

    private func resolveTranscriber(for language: RecognitionLanguage) async -> TranscriberResolution {
        guard SpeechTranscriber.isAvailable else {
            return .unavailable(
                .unsupportedDevice(
                    reason: "此裝置不支援 macOS 26 即時裝置端語音辨識（SpeechTranscriber），仍可使用手動提詞。"
                )
            )
        }

        guard let resolvedLocale = await SpeechTranscriber.supportedLocale(equivalentTo: language.locale) else {
            return .unavailable(
                .unsupportedLanguage(
                    reason: "系統目前不支援 \(language.displayName) 的裝置端辨識，仍可使用手動提詞。"
                )
            )
        }

        let resolvedLocaleID = resolvedLocale.identifier(.bcp47)
        let transcriber = SpeechAssetSupport.makeTranscriber(for: resolvedLocale)
        let moduleStatus = await AssetInventory.status(forModules: [transcriber])
        if moduleStatus == .unsupported {
            return .unavailable(
                .unsupportedLanguage(
                    reason: "系統目前不支援 \(language.displayName) 的裝置端辨識，仍可使用手動提詞。"
                )
            )
        }

        return .resolved(locale: resolvedLocale, localeID: resolvedLocaleID, transcriber: transcriber)
    }
}

enum SpeechAssetSupport {
    static func makeTranscriber(for resolvedLocale: Locale) -> SpeechTranscriber {
        SpeechTranscriber(
            locale: resolvedLocale,
            transcriptionOptions: [],
            reportingOptions: [.volatileResults, .fastResults],
            attributeOptions: [.audioTimeRange]
        )
    }

    static func installationRequest(
        supporting modules: [any SpeechModule],
        for locale: Locale
    ) async throws -> AssetInstallationRequest? {
        do {
            return try await AssetInventory.assetInstallationRequest(supporting: modules)
        } catch {
            let reserved = await AssetInventory.reservedLocales
            let isTooManyLocalesError = (error as? SFSpeechError)?.code == .tooManyAssetLocalesAllocated
            guard isTooManyLocalesError || reserved.count >= AssetInventory.maximumReservedLocales else {
                throw error
            }

            let unrelated = reserved.filter { candidate in
                !localesMatch(candidate, locale)
            }
            guard let victim = unrelated.first(where: { !isAppSupportedLocale($0) }) ?? unrelated.first else {
                throw error
            }

            _ = await AssetInventory.release(reservedLocale: victim)
            return try await AssetInventory.assetInstallationRequest(supporting: modules)
        }
    }

    private static func isAppSupportedLocale(_ candidate: Locale) -> Bool {
        RecognitionLanguage.allCases.contains { localesMatch(candidate, $0.locale) }
    }

    private static func localesMatch(_ lhs: Locale, _ rhs: Locale) -> Bool {
        if lhs.identifier(.bcp47).caseInsensitiveCompare(rhs.identifier(.bcp47)) == .orderedSame {
            return true
        }
        if let lhsRegion = lhs.region,
           let rhsRegion = rhs.region,
           lhs.language.languageCode == rhs.language.languageCode,
           lhsRegion == rhsRegion {
            return true
        }
        return lhs == rhs
    }
}
