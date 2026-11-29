import SwiftUI

@main
struct XNXXLoaderApp: App {
    var body: some Scene {
        WindowGroup {
            WebShell()
                .ignoresSafeArea()
                .preferredColorScheme(.dark)
                .background(Color.black)
        }
    }
}
