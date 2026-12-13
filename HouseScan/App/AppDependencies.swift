import Foundation

import HouseApplication
import HouseDomain
import HouseInfrastructure

/// The one place that builds the concrete adapters and hands use cases to view models.
@MainActor
final class AppDependencies {
    private let repository: FileScanRepository
    private let permission: AVCameraPermission
    private let listScans: ListScans
    private let deleteScan: DeleteScan
    private let modelExporter: any ModelExporting

    init(root: URL = AppDependencies.scansRoot()) {
        let repository = FileScanRepository(
            root: root,
            decodeScene: RoomPlanSceneMapper.decodeScene
        )
        self.repository = repository
        self.permission = AVCameraPermission()
        self.listScans = ListScans(repository: repository)
        self.deleteScan = DeleteScan(repository: repository)
        self.modelExporter = RoomPlanModelExporter()
    }

    /// Saved scans live under Application Support, which stays private to the app and is backed up.
    static func scansRoot() -> URL {
        let directories = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        )
        let base = directories.first ?? FileManager.default.temporaryDirectory
        return base.appending(path: "Scans", directoryHint: .isDirectory)
    }

    func makeLibraryView() -> ScanListView {
        ScanListView(
            model: ScanListViewModel(listScans: listScans, deleteScan: deleteScan),
            makeCaptureViewModel: makeCaptureViewModel
        )
    }

    private func makeCaptureViewModel() -> CaptureViewModel {
        let scanner = RoomPlanScanner()
        let session = ScanSession(
            scanner: scanner,
            permission: permission,
            repository: repository
        )
        return CaptureViewModel(
            session: session,
            scanName: CaptureViewModel.defaultName(at: Date()),
            makeCamera: { scanner.cameraView }
        )
    }
}
