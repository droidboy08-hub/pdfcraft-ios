import SwiftUI

@main
struct PdfCraftApp: App {
    @StateObject private var library = LibraryStore()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(library)
                .onOpenURL { url in
                    library.openIncoming(url)
                }
        }
    }
}
