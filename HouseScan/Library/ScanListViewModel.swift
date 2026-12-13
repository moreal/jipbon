import Foundation

import HouseApplication
import Observation

@MainActor
@Observable
final class ScanListViewModel {
    enum Phase: Equatable {
        case loading
        case empty
        case list
        case failed
    }

    enum Destination: Hashable {
        case capture
        case result(name: String, roomCount: Int)
    }

    struct Row: Identifiable, Equatable {
        let id: UUID
        let name: String
        let createdAt: Date
        let roomCount: Int
        let isPartial: Bool
    }

    var destination: Destination?
    private(set) var phase: Phase = .loading
    private(set) var rows: [Row] = []
    private(set) var unreadableCount = 0
    private(set) var deleteFailed = false

    private let listScans: ListScans
    private let deleteScan: DeleteScan

    init(listScans: ListScans, deleteScan: DeleteScan) {
        self.listScans = listScans
        self.deleteScan = deleteScan
    }

    func load() async {
        do {
            let summaries = try await listScans.execute()
            let unreadable = try await listScans.unreadableScanIDs()
            rows = summaries.map { summary in
                Row(
                    id: summary.id,
                    name: summary.name,
                    createdAt: summary.createdAt,
                    roomCount: summary.roomCount,
                    isPartial: summary.isPartial
                )
            }
            unreadableCount = unreadable.count
            phase = rows.isEmpty ? .empty : .list
        } catch {
            phase = .failed
        }
    }

    func startNewScan() {
        destination = .capture
    }

    func open(_ row: Row) {
        destination = .result(name: row.name, roomCount: row.roomCount)
    }

    func delete(atOffsets offsets: IndexSet) async {
        deleteFailed = false
        let targets = offsets.map { rows[$0] }
        for target in targets {
            do {
                try await deleteScan.execute(id: target.id)
            } catch {
                deleteFailed = true
            }
        }
        await load()
    }
}
