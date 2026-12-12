// PadDisplay.swift — The app's single definition of the 1-based pad-display
// convention: every surface that names a pad to a human (the grid's number
// overlay, the VoiceOver pad label and announcements, the grown-ups sheet's
// monitor and Recordings rows) renders pad N as N + 1, so the top-left pad is
// "Pad 1" and the labels run 1…16 matching the hardware grid. One definition,
// so a convention change lands everywhere at once instead of drifting between
// surfaces.

/// The 1-based display number for a pad index (`PadLayout.padRange` values).
enum PadDisplay {
    /// The number a pad shows and is announced as: its index plus one.
    static func number(of pad: Int) -> Int { pad + 1 }
}
