import SwiftUI

@main
struct DyadApp: App {
    /// With `AppConfig.supabaseURL` and `supabaseAnonKey` filled in, sign-in is a real emailed
    /// code and every pairing is a `SupabaseBackend`. Left empty, the app runs on the seeded demo
    /// data exactly as before, which is what the screenshots and tests use.
    @State private var hub: PairingHub
    @State private var store = ProStore()
    @State private var flow: AppFlow
    private let auth: any AuthProvider

    init() {
        let hub = PairingHub()
        let auth: any AuthProvider = Cloud.client.map { EmailAuthProvider(client: $0) } ?? MockAuthProvider()
        self.auth = auth
        _hub = State(initialValue: hub)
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
