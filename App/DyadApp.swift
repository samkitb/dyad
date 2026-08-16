import SwiftUI

@main
struct DyadApp: App {
    /// The two lines that change when the real services land: `MockBackend` becomes
    /// `SupabaseBackend(pairingID:)` inside `PairingHub`, and `MockAuthProvider` becomes
    /// `AppleAuthProvider`. Both are already written against the same protocols, so no screen is
    /// affected.
    @State private var hub = PairingHub()
    @State private var auth = MockAuthProvider()
    @State private var store = ProStore()
    @State private var flow: AppFlow

    init() {
        let hub = PairingHub()
        let auth = MockAuthProvider()
        _hub = State(initialValue: hub)
        _auth = State(initialValue: auth)
        _flow = State(initialValue: AppFlow(auth: auth, hub: hub))
    }

    var body: some Scene {
        WindowGroup {
            RootView(flow: flow, hub: hub, auth: auth, store: store)
                .preferredColorScheme(.dark)   // dark-mode-first; light mode still renders correctly
                .task {
                    await store.start()
                    await flow.start()
                }
        }
    }
}
