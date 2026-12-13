import Foundation
import Observation

import HouseApplication
import HouseDomain

/// Owns the result screen: one saved scan, its floor plans, the door decisions and the exports.
/// Every dependency is a use case or a port, so the screen never reaches a store by itself.
@MainActor
@Observable
final class ResultViewModel {
    enum Phase: Equatable {
        case loading
        case ready
        case missing
        case failed
    }

    struct DoorEdit: Identifiable, Equatable {
        let id: UUID
        let door: FloorPlanModel.Door
    }

    struct PreviewFile: Identifiable, Equatable {
        let url: URL

        var id: String { url.path(percentEncoded: false) }
    }

    struct ShareItem: Identifiable, Equatable {
        let url: URL

        var id: String { url.path(percentEncoded: false) }
    }

    /// The one presentation the screen can show, so two sheets never race.
    enum Sheet: Identifiable, Equatable {
        case doorEditor(DoorEdit)
        case share(ShareItem)
        case modelPreview(PreviewFile)

        var id: String {
            switch self {
            case .doorEditor(let edit):
                return "door-\(edit.id.uuidString)"
            case .share(let item):
                return "share-\(item.id)"
            case .modelPreview(let file):
                return "preview-\(file.id)"
            }
        }
    }

    let scanID: UUID

    private(set) var phase: Phase = .loading
    private(set) var plans: [FloorPlanModel] = []
    /// The level the screen shows. A value outside the plans falls back to the previous one.
    var levelIndex = 0 {
        didSet {
            guard !plans.isEmpty, !plans.indices.contains(levelIndex) else { return }
            levelIndex = oldValue
        }
    }
    private(set) var name = ""
    private(set) var isPartial = false
    private(set) var roomCount = 0
    private(set) var overrides: [DoorOverride] = []
    private(set) var isSavingName = false
    private(set) var nameSaveFailed = false
    private(set) var doorSaveFailed = false
    private(set) var isPreparingPreview = false
    private(set) var previewFailed = false
    private(set) var exporting: ExportKind?
    private(set) var exportFailure: String?

    var nameDraft = ""
    var sheet: Sheet?

    private let loadScan: LoadScan
    private let makeFloorPlan: MakeFloorPlan
    private let renameScan: RenameScan
    private let setDoorSwing: SetDoorSwing
    private let exportScan: ExportScan
    private let modelExporter: any ModelExporting
    private let modelPreviewRoot: URL

    init(
        scanID: UUID,
        loadScan: LoadScan,
        makeFloorPlan: MakeFloorPlan,
        renameScan: RenameScan,
        setDoorSwing: SetDoorSwing,
        exportScan: ExportScan,
        modelExporter: any ModelExporting,
        modelPreviewRoot: URL
    ) {
        self.scanID = scanID
        self.loadScan = loadScan
        self.makeFloorPlan = makeFloorPlan
        self.renameScan = renameScan
        self.setDoorSwing = setDoorSwing
        self.exportScan = exportScan
        self.modelExporter = modelExporter
        self.modelPreviewRoot = modelPreviewRoot
    }
}

extension ResultViewModel {
    /// The plan of the chosen level.
    var plan: FloorPlanModel? {
        plans.indices.contains(levelIndex) ? plans[levelIndex] : nil
    }

    var hasLevels: Bool { plans.count > 1 }

    /// Doors whose wall the scan never reported. They mark a position and cut no wall.
    var detachedDoors: [FloorPlanModel.Door] {
        plan?.doors.filter(\.isDetached) ?? []
    }

    var doorBeingEdited: DoorEdit? {
        guard case .doorEditor(let edit) = sheet else { return nil }
        return edit
    }

    var selectedDoorID: UUID? { doorBeingEdited?.id }

    func override(for doorID: UUID) -> DoorOverride? {
        overrides.first { $0.doorID == doorID }
    }

    func load() async {
        do {
            let record = try await loadScan.execute(id: scanID)
            let floorPlan = try await makeFloorPlan.execute(scanID: scanID)
            name = record.summary.name
            nameDraft = record.summary.name
            isPartial = record.summary.isPartial
            roomCount = record.summary.roomCount
            overrides = record.overrides
            plans = floorPlan.models
            levelIndex = plans.isEmpty ? 0 : min(levelIndex, plans.count - 1)
            phase = .ready
        } catch ScanRepositoryError.notFound {
            phase = .missing
        } catch {
            phase = .failed
        }
    }

    func selectLevel(_ index: Int) {
        guard plans.indices.contains(index) else { return }
        levelIndex = index
    }

    func selectDoor(_ doorID: UUID) {
        guard let door = plan?.doors.first(where: { $0.id == doorID }) else { return }
        sheet = .doorEditor(DoorEdit(id: door.id, door: door))
    }

    func dismissSheet() {
        if case .share(let item) = sheet {
            try? FileManager.default.removeItem(at: item.url.deletingLastPathComponent())
            exporting = nil
        }
        sheet = nil
    }
}

extension ResultViewModel {
    /// Saves the edited name through RenameScan, which leaves the geometry and the doors alone.
    func commitName() async {
        let trimmed = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != name else {
            nameDraft = name
            return
        }

        isSavingName = true
        defer { isSavingName = false }
        do {
            let record = try await renameScan.execute(id: scanID, name: trimmed)
            name = record.summary.name
            nameDraft = name
            nameSaveFailed = false
        } catch {
            nameDraft = name
            nameSaveFailed = true
        }
    }

    /// Stores or clears one door decision, then rebuilds the plan so the leaf and arc follow it.
    func setSwing(_ swing: DoorOverride?) async {
        guard let doorID = doorBeingEdited?.id else { return }

        do {
            let record = try await setDoorSwing.execute(
                scanID: scanID,
                doorID: doorID,
                swing: swing
            )
            overrides = record.overrides
            doorSaveFailed = false
            await reloadPlans()
            sheet = nil
        } catch {
            doorSaveFailed = true
        }
    }

    private func reloadPlans() async {
        guard let floorPlan = try? await makeFloorPlan.execute(scanID: scanID) else { return }
        plans = floorPlan.models
        levelIndex = plans.isEmpty ? 0 : min(levelIndex, plans.count - 1)
    }
}

extension ResultViewModel {
    /// Exports one format and hands the finished file to the share sheet. A running export blocks
    /// the next one, and a failure names the format that broke so nothing misleading is shared.
    func export(_ kind: ExportKind) async {
        guard exporting == nil else { return }
        exporting = kind
        exportFailure = nil

        do {
            let url = try await exportScan.execute(kind, scanID: scanID)
            exporting = nil
            sheet = .share(ShareItem(url: url))
        } catch let error as ExportFormatError {
            exporting = nil
            exportFailure = Self.failureMessage(kind: kind, format: error.format.name)
        } catch {
            exporting = nil
            exportFailure = Self.failureMessage(kind: kind, format: nil)
        }
    }

    static func label(for kind: ExportKind) -> String {
        switch kind {
        case .bundle:
            return "전체 묶음"
        case .model3D:
            return "3D 모델"
        case .plan2D:
            return "평면도"
        case .data:
            return "구조 데이터"
        }
    }

    private static func failureMessage(kind: ExportKind, format: String?) -> String {
        let head = "\(label(for: kind)) 내보내기에 실패했습니다"
        guard let format else {
            return head + ". 아무 파일도 공유하지 않았습니다."
        }
        return head + ": \(format) 형식을 만들지 못했습니다. 아무 파일도 공유하지 않았습니다."
    }
}

extension ResultViewModel {
    /// Builds the USDZ once per structure and reuses it while the record keeps the same geometry.
    func preparePreview() async {
        guard !isPreparingPreview else { return }
        previewFailed = false
        isPreparingPreview = true
        defer { isPreparingPreview = false }

        do {
            let record = try await loadScan.execute(id: scanID)
            let file = try await modelFile(for: record)
            sheet = .modelPreview(PreviewFile(url: file))
        } catch {
            previewFailed = true
        }
    }

    private func modelFile(for record: ScanRecord) async throws -> URL {
        let fileManager = FileManager.default
        let folder = modelPreviewRoot.appending(
            path: scanID.uuidString,
            directoryHint: .isDirectory
        )
        let keyFile = folder.appending(path: "structure")
        let modelFile = folder.appending(path: "model.usdz")
        let key = Self.previewKey(for: record)

        if let stored = try? String(contentsOf: keyFile, encoding: .utf8), stored == key,
            fileManager.fileExists(atPath: modelFile.path(percentEncoded: false))
        {
            return modelFile
        }

        try? fileManager.removeItem(at: folder)
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            try await modelExporter.usdz(for: record, to: modelFile)
        } catch {
            try? fileManager.removeItem(at: folder)
            throw error
        }
        try? Data(key.utf8).write(to: keyFile, options: .atomic)
        return modelFile
    }

    /// Identity of the geometry a USDZ is built from. A rename or a door decision leaves it alone.
    private static func previewKey(for record: ScanRecord) -> String {
        if let structure = record.structure {
            return "structure:\(structure.id.uuidString)"
        }
        let rooms = record.rooms.map(\.id.uuidString).sorted().joined(separator: ",")
        return "rooms:\(rooms)"
    }
}
