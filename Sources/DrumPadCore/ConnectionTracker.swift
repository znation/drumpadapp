// ConnectionTracker.swift — Connection status derivation from endpoint events.

/// Whether any MIDI endpoint is currently registered.
public enum ConnectionStatus: Equatable {
    case disconnected
    case connected
}

/// Derives a connected/disconnected status from endpoint appearance and
/// disappearance events, for the connection status dot (PLAN.md §7).
///
/// All endpoint bookkeeping is delegated to `EndpointRegistry`; only the
/// status derivation is new here. The status is `connected` exactly when
/// at least one endpoint is registered.
final class ConnectionTracker {
    private let registry = EndpointRegistry()

    /// The current status: `connected` when at least one endpoint is
    /// registered, `disconnected` when none are.
    var status: ConnectionStatus {
        registry.currentEndpoints().isEmpty ? .disconnected : .connected
    }

    /// The name of the first-registered endpoint — the controller the
    /// grown-ups sheet's Connection row names — or `nil` when no endpoint is
    /// registered. The registry updates an existing id's info in place, so a
    /// reappearance that renames the endpoint refreshes the reported name too.
    var connectedControllerName: String? {
        registry.currentEndpoints().first?.name
    }

    /// Registers an endpoint and reports whether the status changed as a
    /// result. Only the first endpoint flipping the tracker from
    /// disconnected to connected returns `true`; a second endpoint (or a
    /// reappearance that updates one in place) returns `false`.
    @discardableResult
    func endpointAppeared(_ info: MIDIEndpointInfo) -> Bool {
        let wasEmpty = registry.currentEndpoints().isEmpty
        registry.endpointAppeared(info)
        return wasEmpty
    }

    /// Removes the endpoint with `id` and reports whether the status
    /// changed as a result. Only the removal of the last registered
    /// endpoint — flipping the tracker from connected to disconnected —
    /// returns `true`; removing a non-last endpoint or an unknown id
    /// returns `false`.
    @discardableResult
    func endpointDisappeared(id: String) -> Bool {
        let count = registry.currentEndpoints().count
        registry.endpointDisappeared(id: id)
        let removed = registry.currentEndpoints().count < count
        return removed && count == 1
    }
}
