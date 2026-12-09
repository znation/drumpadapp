// KitSound.swift — The 16-kit-sound catalog and render spec.

// MARK: - SynthSpec

/// Describes how to render a single sound.
struct SynthSpec {
    let name: String
    let duration: Double
    let render: (Double) throws -> [Float]
}

// MARK: - KitSound

/// The 16 procedural kit sounds: 8 drums and 8 fun/melodic.
///
/// Each case's render function lives in `SynthKitDrums.swift` (drums) or
/// `SynthKitFun.swift` (fun/melodic); both build on the shared primitives in
/// `SynthPrimitives.swift`.
public enum KitSound: CaseIterable, Sendable {
    // Drums
    case kick, snare, closedHat, openHat, clap, tomLow, tomHigh, rim
    // Fun/melodic
    case xylophone, bubblePop, laser, shaker, toyPiano, marimba, thunder, animalBlip

    /// The sound's spec (name, duration, render closure).
    var spec: SynthSpec {
        switch self {
        case .kick:
            return SynthSpec(name: "Kick", duration: 0.4) { sr in
                try renderKick(sampleRate: sr)
            }
        case .snare:
            return SynthSpec(name: "Snare", duration: 0.2) { sr in
                try renderSnare(sampleRate: sr)
            }
        case .closedHat:
            return SynthSpec(name: "Closed Hat", duration: 0.05) { sr in
                try renderClosedHat(sampleRate: sr)
            }
        case .openHat:
            return SynthSpec(name: "Open Hat", duration: 0.6) { sr in
                try renderOpenHat(sampleRate: sr)
            }
        case .clap:
            return SynthSpec(name: "Clap", duration: 0.3) { sr in
                try renderClap(sampleRate: sr)
            }
        case .tomLow:
            return SynthSpec(name: "Tom Low", duration: 0.3) { sr in
                try renderTomLow(sampleRate: sr)
            }
        case .tomHigh:
            return SynthSpec(name: "Tom High", duration: 0.25) { sr in
                try renderTomHigh(sampleRate: sr)
            }
        case .rim:
            return SynthSpec(name: "Rim", duration: 0.05) { sr in
                try renderRim(sampleRate: sr)
            }
        case .xylophone:
            return SynthSpec(name: "Xylophone", duration: 0.5) { sr in
                try renderXylophone(sampleRate: sr)
            }
        case .bubblePop:
            return SynthSpec(name: "Bubble Pop", duration: 0.15) { sr in
                try renderBubblePop(sampleRate: sr)
            }
        case .laser:
            return SynthSpec(name: "Laser", duration: 0.3) { sr in
                try renderLaser(sampleRate: sr)
            }
        case .shaker:
            return SynthSpec(name: "Shaker", duration: 0.1) { sr in
                try renderShaker(sampleRate: sr)
            }
        case .toyPiano:
            return SynthSpec(name: "Toy Piano", duration: 0.6) { sr in
                try renderToyPiano(sampleRate: sr)
            }
        case .marimba:
            return SynthSpec(name: "Marimba", duration: 0.5) { sr in
                try renderMarimba(sampleRate: sr)
            }
        case .thunder:
            return SynthSpec(name: "Thunder", duration: 1.5) { sr in
                try renderThunder(sampleRate: sr)
            }
        case .animalBlip:
            return SynthSpec(name: "Animal Blip", duration: 0.2) { sr in
                try renderAnimalBlip(sampleRate: sr)
            }
        }
    }

    /// The sound's display name.
    var name: String { spec.name }

    /// The sound's duration in seconds.
    var duration: Double { spec.duration }
}
