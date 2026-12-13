import SwiftUI

@main
struct HouseScanApp: App {
    private let dependencies = AppDependencies()

    var body: some Scene {
        WindowGroup {
            dependencies.makeLibraryView()
                .environment(\.locale, Locale(identifier: "ko_KR"))
        }
    }
}
