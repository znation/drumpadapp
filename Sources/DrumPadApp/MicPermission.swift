// MicPermission.swift — App-layer microphone-permission seam: the access
// state `RecordingGesture` gates the record gesture on, and the provider
// protocol the gesture (and `AppState.requestMicPermission`) ask for access.
// Split out of MicCapture.swift by the organize role 2026-12-11 so each
// seam lives in its own file, like the app's other seams (RemapStore,
// VolumeStore, ScreenAwake, AudioSessionConfig). The capture side stays in
// MicCapture.swift.

import AVFoundation

// MARK: - MicPermission seam

/// The microphone-access state the permission seam reports.
enum MicPermission: Equatable {
    case granted
    case denied
    case notDetermined
}

/// Seam for microphone permission: RecordingGesture gates the record gesture on
/// `status` and asks RootView's pre-prompt to `request()` when it is
/// `.notDetermined`. Injectable so tests (and the default backend) never hit
/// the system permission dialog.
protocol MicPermissionProvider {
    /// The current access state.
    var status: MicPermission { get }
    /// Requests access; the completion reports whether it was granted. The
    /// request and completion run on the main actor so callers (RootView's
    /// pre-prompt) can hand the result straight to `@State` mutation.
    @MainActor func request(completion: @escaping @MainActor @Sendable (Bool) -> Void)
}

/// Default provider used in tests and previews: access is always granted, so
/// the record lifecycle proceeds without any permission machinery.
struct GrantedMicPermissionProvider: MicPermissionProvider {
    var status: MicPermission { .granted }
    @MainActor func request(completion: @escaping @MainActor @Sendable (Bool) -> Void) { completion(true) }
}

/// The system provider: `AVAudioApplication`'s record-permission status and
/// request under iOS 17 / macOS 14; older hosts report granted so dev builds
/// proceed without a permission dialog.
struct SystemMicPermissionProvider: MicPermissionProvider {
    var status: MicPermission {
        if #available(iOS 17, macOS 14, *) {
            switch AVAudioApplication.shared.recordPermission {
            case .granted: return .granted
            case .denied: return .denied
            case .undetermined: return .notDetermined
            @unknown default: return .notDetermined
            }
        }
        return .granted
    }

    @MainActor func request(completion: @escaping @MainActor @Sendable (Bool) -> Void) {
        if #available(iOS 17, macOS 14, *) {
            AVAudioApplication.requestRecordPermission { granted in
                // The system callback arrives off the main actor; hop back
                // before handing the result to the main-actor completion.
                Task { @MainActor in completion(granted) }
            }
        } else {
            completion(true)
        }
    }
}
