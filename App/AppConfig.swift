import Foundation

/// Every external credential in one file, so wiring the real accounts later is a diff you can
/// read in ten seconds. Nothing here is a secret: the RevenueCat SDK key is public by design.
enum AppConfig {
    /// RevenueCat **public** SDK key. Never a secret (`sk_…`) key.
    ///
    /// Currently pointed at the Test Store project carried over from Symmetry, which lets the
    /// paywall run in the Simulator with no App Store Connect setup. A `test_` key crashes
    /// release builds by design, so shipping requires the real `appl_` key.
    static var revenueCatAPIKey: String {
        #if DEBUG
        return "test_NNYYSwDRqIFtYIgZgEUXUCNfXDF"
        #else
        return "appl_REPLACE_WITH_YOUR_APP_STORE_KEY"
        #endif
    }

    /// The entitlement that unlocks Pro. Confirm this against the RevenueCat dashboard; the
    /// carried-over project uses `premium`.
    static let proEntitlementID = "premium"

    static let monthlyProductID = "dyad_monthly"
    static let annualProductID = "dyad_annual"

    /// Prices shown when RevenueCat has no offering configured yet, so the paywall still reads
    /// correctly on camera. Replaced by live `StoreProduct.localizedPriceString` the moment real
    /// products exist.
    static let fallbackMonthlyPrice = "$4.99"
    static let fallbackAnnualPrice = "$29.99"

    // MARK: Supabase

    /// Project URL from Supabase > Project Settings > API, e.g. `https://abcd1234.supabase.co`.
    /// Leave empty to run on local demo data with no account at all.
    static let supabaseURL = ""

    /// The project's **anon / publishable** key. Public by design: every table is protected by
    /// row level security (see `supabase/migrations`). Never put the `service_role` key here.
    static let supabaseAnonKey = ""

    /// True once both values above are filled in. Everything else follows from this one switch.
    static var usesLiveBackend: Bool {
        URL(string: supabaseURL)?.host != nil && !supabaseAnonKey.isEmpty
    }

    /// Display name for the local demo profile and seeded pairings. Sign in with Apple replaces it
    /// with the user's real given name.
    static let demoUserName = "Sam"

    /// Demo controls (long-press the goal name on the streak screen). DEBUG only, so there is no
    /// chance of it appearing in a shipped build or on camera by accident.
    static var demoControlsEnabled: Bool {
        #if DEBUG
        // The demo panel rewrites local mock history; against real data it would only mislead.
        return !usesLiveBackend
        #else
        return false
        #endif
    }
}
