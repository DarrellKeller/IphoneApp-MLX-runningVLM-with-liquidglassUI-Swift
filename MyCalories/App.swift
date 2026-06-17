import SwiftUI

@main
struct MLXVLMApp: App {
    var body: some Scene {
        WindowGroup {
            ChatView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(.systemGroupedBackground))
                .ignoresSafeArea(.container, edges: .top)
        }
    }
}
