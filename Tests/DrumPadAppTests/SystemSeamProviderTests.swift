// SystemSeamProviderTests.swift — Pins the two *system* seam backends that
// `AppState`'s launch factory installs (Sources/DrumPadApp/AppState.swift:
// `SystemMicPermissionProvider()` and `SystemBluetoothStatusProvider()`)
// directly. Every other test injects a fake or default provider, so these
// two never run unless pinned here — the default-seam trap the
// `UnavailableMicCapture`/`VolumeStore.load` pins closed the same way.
//
// Both providers map live system state, so each test recomputes the
// documented mapping from the same live state independently: a swapped or
// dropped case arm in the provider fails the comparison. Neither test calls
// `request()` — that raises the system permission dialog, which a test host
// cannot answer.

import XCTest
import AVFoundation
import CoreBluetooth
@testable import DrumPadApp

/// `SystemMicPermissionProvider.status` maps `AVAudioApplication`'s live
/// record-permission state through the documented table (granted →
/// `.granted`, denied → `.denied`, undetermined → `.notDetermined`).
final class SystemMicPermissionProviderTests: XCTestCase {
    func testStatusMapsTheLiveRecordPermission() throws {
        if #available(iOS 17, macOS 14, *) {
            // The documented mapping, recomputed here from the live system
            // value — the test holds its own copy of the table, so a swap
            // inside the provider disagrees.
            let expected: MicPermission
            switch AVAudioApplication.shared.recordPermission {
            case .granted: expected = .granted
            case .denied: expected = .denied
            case .undetermined: expected = .notDetermined
            @unknown default: expected = .notDetermined
            }
            XCTAssertEqual(SystemMicPermissionProvider().status, expected)
        } else {
            throw XCTSkip("AVAudioApplication requires iOS 17 / macOS 14")
        }
    }
}

/// `SystemBluetoothStatusProvider.blocker` reports `.denied` exactly when
/// `CBManager.authorization` is `.denied` or `.restricted`; any other
/// authorization must never report `.denied` (the `.poweredOff` arm reads
/// live central state a test cannot force, so it is not asserted).
final class SystemBluetoothStatusProviderTests: XCTestCase {
    func testBlockerIsDeniedOnlyWhenAuthorizationIsDeniedOrRestricted() {
        switch CBManager.authorization {
        case .denied, .restricted:
            // Init takes the nil-central path here: no CBCentralManager is
            // constructed, and the blocker must still read `.denied`.
            XCTAssertEqual(SystemBluetoothStatusProvider().blocker, .denied)
        default:
            XCTAssertNotEqual(SystemBluetoothStatusProvider().blocker, .denied)
        }
    }
}
