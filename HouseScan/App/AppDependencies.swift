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
    private let loadScan: LoadScan
    private let renameScan: RenameScan
    private let makeFloorPlan: MakeFloorPlan
    private let setDoorSwing: SetDoorSwing
    private let exportScan: ExportScan
    private let modelExporter: any ModelExporting
    private let modelPreviewRoot: URL

    init(
        root: URL = AppDependencies.scansRoot(),
        modelPreviewRoot: URL = AppDependencies.modelPreviewRoot()
    ) {
        let modelExporter = RoomPlanModelExporter()
        let repository = FileScanRepository(
            root: root,
            decodeScene: AppDependencies.sceneDecoder
        )

        self.repository = repository
        self.permission = AVCameraPermission()
        self.listScans = ListScans(repository: repository)
        self.deleteScan = DeleteScan(repository: repository)
        self.loadScan = LoadScan(repository: repository)
        self.renameScan = RenameScan(repository: repository)
        self.makeFloorPlan = MakeFloorPlan(repository: repository)
        self.setDoorSwing = SetDoorSwing(repository: repository)
        self.modelExporter = modelExporter
        self.modelPreviewRoot = modelPreviewRoot
        self.exportScan = ExportScan(
            repository: repository,
            root: AppDependencies.exportRoot(),
            formatting: HouseExportFormatter(),
            rasterizer: CoreGraphicsPlanRasterizer(),
            archiver: ZipArchiver(),
            modelExporter: modelExporter
        )
    }

    /// Prepares the sample scans of a debug build before the list is shown.
    func prepare() async {
        #if DEBUG
        await DebugSampleScans.seedIfRequested(repository: repository)
        #endif
    }

    func makeLibraryView() -> ScanListView {
        ScanListView(
            model: ScanListViewModel(listScans: listScans, deleteScan: deleteScan),
            makeCaptureViewModel: makeCaptureViewModel,
            makeResultViewModel: makeResultViewModel
        )
    }

    func makeResultViewModel(scanID: UUID) -> ResultViewModel {
        ResultViewModel(
            scanID: scanID,
            loadScan: loadScan,
            makeFloorPlan: makeFloorPlan,
            renameScan: renameScan,
            setDoorSwing: setDoorSwing,
            exportScan: exportScan,
            modelExporter: modelExporter,
            modelPreviewRoot: modelPreviewRoot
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

    /// Saved scans live under Application Support, which stays private to the app and is backed up.
    static func scansRoot() -> URL {
        let directories = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        )
        let base = directories.first ?? FileManager.default.temporaryDirectory
        return base.appending(path: "Scans", directoryHint: .isDirectory)
    }

    /// A 3D preview is derived data, so it lives in the cache folder the system may reclaim.
    static func modelPreviewRoot() -> URL {
        let directories = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)
        let base = directories.first ?? FileManager.default.temporaryDirectory
        return base.appending(path: "ModelPreview", directoryHint: .isDirectory)
    }

    private static var sceneDecoder: @Sendable (RawCapture) throws -> ScannedScene {
        #if DEBUG
        return DebugSceneDecoder.scene(from:)
        #else
        return RoomPlanSceneMapper.decodeScene
        #endif
    }

    private static func exportRoot() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "Exports", directoryHint: .isDirectory)
    }
}
