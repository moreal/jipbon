import SwiftUI

@main
struct HouseScanApp: App {
    private let dependencies = AppDependencies()
    @State private var isPrepared = false

    var body: some Scene {
        WindowGroup {
            Group {
                if isPrepared {
                    dependencies.makeLibraryView()
                } else {
                    ProgressView()
                        .task { await prepare() }
                }
            }
            .environment(\.locale, Locale(identifier: "ko_KR"))
        }
    }

    private func prepare() async {
        await dependencies.prepare()
        isPrepared = true
    }
}
