// BluetoothStatus.swift — App-layer Bluetooth-status seam: the blocker the
// grown-ups sheet's Connection section reads out when no pad can be
// discovered because Bluetooth is denied for DrumPad or switched off on the
// device. One seam per file, like MicPermission, RemapStore, VolumeStore:
// `AppState` stores the provider and re-reads `blocker` at render.

import CoreBluetooth

// MARK: - Bluetooth blocker seam

/// The definitive Bluetooth states that block pad discovery. Every other
/// state (`.notDetermined`, `.unknown`, `.resetting`, `.unauthorized`,
/// `.poweredOn`) reports no blocker — the row renders only on negatives the
/// system states plainly, so a host that never reports one degrades to no
/// row, never a wrong row.
enum BluetoothBlocker: Equatable {
    /// The user denied or restricted Bluetooth for the app (Settings app).
    case denied
    /// The device's Bluetooth radio is off or unsupported.
    case poweredOff
}

/// Seam for the Bluetooth blocker: `AppState.bluetoothBlocker` reads it live
/// at render. Injectable so tests and previews never touch CoreBluetooth.
protocol BluetoothStatusProvider {
    /// The current blocker, or nil when discovery is not (definitively)
    /// blocked by Bluetooth.
    var blocker: BluetoothBlocker? { get }
}

/// Default provider used in tests and previews: no blocker ever, so the
/// Connection section shows only its existing rows.
struct AllowedBluetoothStatusProvider: BluetoothStatusProvider {
    var blocker: BluetoothBlocker? { nil }
}

/// The system provider, over CoreBluetooth: a `.denied`/`.restricted`
/// authorization reports `.denied`; otherwise a lazily-created central whose
/// state is `.poweredOff` or `.unsupported` reports `.poweredOff`; every
/// other state (including `.notDetermined` — the prompt may still be coming)
/// reports nil. The central is created once at init (when authorization
/// allows), because `CBCentralManager` must be constructed on a thread with
/// a run loop — the app's main thread at launch.
struct SystemBluetoothStatusProvider: BluetoothStatusProvider {
    private let central: CBCentralManager?

    init() {
        switch CBManager.authorization {
        case .denied, .restricted:
            central = nil
        default:
            central = CBCentralManager()
        }
    }

    var blocker: BluetoothBlocker? {
        switch CBManager.authorization {
        case .denied, .restricted:
            return .denied
        default:
            break
        }
        switch central?.state {
        case .poweredOff, .unsupported:
            return .poweredOff
        default:
            return nil
        }
    }
}
