import Foundation
import UIKit

import HouseApplication
import Observation

/// Drives one scan session and follows the states that arrive without a call of its own.
@MainActor
@Observable
final class CaptureViewModel {
    private(set) var state: ScanState = .ready
    private(set) var roomCount = 0
    /// The plan of the scan while it runs, with the camera on it.
    private(set) var livePlan = LiveFloorPlan()
    let scanName: String

    private let session: ScanSession
    private let makeCamera: @MainActor () -> UIView

    init(
        session: ScanSession,
        scanName: String,
        makeCamera: @escaping @MainActor () -> UIView
    ) {
        self.session = session
        self.scanName = scanName
        self.makeCamera = makeCamera
    }

    /// The camera preview of the scanner. It is only asked for while the session captures.
    var cameraView: UIView { makeCamera() }

    /// The record the session saves as soon as its first room is done.
    var scanID: UUID { session.scanID }

    /// Whether this device can scan at all. The mini plan follows it.
    var isScanSupported: Bool { session.isSupported }

    var isBusy: Bool {
        state == .processingRoom || state == .merging
    }

    var canAddRoom: Bool {
        state == .scanning
    }

    var canFinish: Bool {
        state == .scanning || state == .betweenRooms || state == .trackingInterrupted
    }

    func run() async {
        await session.setScanName(scanName)
        await session.start()
        refresh()

        let session = session
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                await session.consumeEvents()
            }
            group.addTask {
                await self.observeStates()
            }
            group.addTask {
                await self.observeLivePlan()
            }
        }
    }

    func nextRoom() async {
        await session.nextRoom()
        refresh()
    }

    func finish() async {
        await session.finishStructure()
        refresh()
    }

    /// Leaves the scan. A scan that already saved a room keeps it; any other scan is discarded.
    func leave() async {
        if state != .complete && state != .failed {
            await session.cancel()
        }
        refresh()
    }

    private func refresh() {
        state = session.state
        roomCount = session.rooms.count
    }

    private func observeStates() async {
        for await state in session.stateChanges {
            self.state = state
            roomCount = session.rooms.count
        }
    }

    private func observeLivePlan() async {
        for await plan in session.livePlanChanges {
            livePlan = plan
        }
    }

    /// The name a scan carries until the result screen lets the user change it.
    static func defaultName(at date: Date) -> String {
        let stamp = date.formatted(
            Date.FormatStyle(date: .numeric, time: .shortened, locale: Locale(identifier: "ko_KR"))
        )
        return "스캔 \(stamp)"
    }
}
