import HouseDomain

/// What a scanner reports about a running scan, not only when a room ends.
///
/// A scanner may drop updates it cannot keep up with; the last update of each kind is the current
/// one, and a scanner that has nothing to report sends nothing.
public enum ScanLiveUpdate: Sendable, Equatable {
    /// The room being captured, as the scanner sees it right now.
    case room(ScannedScene)
    /// Where the camera is and which way it faces, in the world space of the whole session.
    case pose(ScannerPose)
}
