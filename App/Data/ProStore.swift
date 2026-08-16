import Foundation
import Observation
import RevenueCat

/// Everything the paywall needs from RevenueCat, behind one observable object.
///
/// Copy, plan order, and which plan is highlighted all come from Offering metadata rather than
/// from code, so the paywall is tunable from the dashboard without a rebuild. The layout stays
/// entirely ours, which is the point: remote configuration without a template look.
///
/// Until products exist in the dashboard this falls back to hardcoded display plans so the screen
/// still reads correctly. **Those must be replaced by real products before any recorded demo.**
@MainActor
@Observable
final class ProStore {
    struct Plan: Identifiable {
        let id: String
        let title: String
        let price: String
        let caption: String?
        /// Nil when this is a fallback plan with no real product behind it.
        let package: Package?
    }

    private(set) var isPro = false
    private(set) var plans: [Plan] = []
    private(set) var headline = "Go further, together"
    private(set) var subhead = "One pairing is free forever. Pro is for when one isn't enough."
    private(set) var highlightedPlanID: String?
    private(set) var isPurchasing = false
    private(set) var usingFallbackPricing = true

    func start() async {
        Purchases.logLevel = .warn
        Purchases.configure(withAPIKey: AppConfig.revenueCatAPIKey)
        await refresh()
    }

    func refresh() async {
        await refreshEntitlement()
        await refreshOfferings()
    }

    private func refreshEntitlement() async {
        guard let info = try? await Purchases.shared.customerInfo() else { return }
        isPro = info.entitlements[AppConfig.proEntitlementID]?.isActive == true
    }

    private func refreshOfferings() async {
        guard
            let offerings = try? await Purchases.shared.offerings(),
            let current = offerings.current,
            !current.availablePackages.isEmpty
        else {
            plans = Self.fallbackPlans
            highlightedPlanID = AppConfig.annualProductID
            usingFallbackPricing = true
            return
        }

        usingFallbackPricing = false
        headline = current.metadata["headline"] as? String ?? headline
        subhead = current.metadata["subhead"] as? String ?? subhead
        highlightedPlanID = current.metadata["highlight"] as? String

        // Dashboard order is respected, so reordering plans is a dashboard change.
        plans = current.availablePackages.map { package in
            Plan(
                id: package.storeProduct.productIdentifier,
                title: package.storeProduct.localizedTitle,
                price: package.storeProduct.localizedPriceString,
                caption: package.packageType == .annual ? "Best value" : nil,
                package: package
            )
        }
        if highlightedPlanID == nil {
            highlightedPlanID = plans.first { $0.caption != nil }?.id ?? plans.last?.id
        }
    }

    func purchase(_ plan: Plan) async {
        guard let package = plan.package else { return }
        isPurchasing = true
        defer { isPurchasing = false }
        guard let result = try? await Purchases.shared.purchase(package: package) else { return }
        guard !result.userCancelled else { return }
        isPro = result.customerInfo.entitlements[AppConfig.proEntitlementID]?.isActive == true
        if isPro { Haptics.success() }
    }

    func restore() async {
        guard let info = try? await Purchases.shared.restorePurchases() else { return }
        isPro = info.entitlements[AppConfig.proEntitlementID]?.isActive == true
        if isPro { Haptics.success() }
    }

    /// Shown when the dashboard has no offering yet, so the paywall still reads correctly during
    /// development. Prices here are display-only and cannot be purchased.
    private static let fallbackPlans: [Plan] = [
        Plan(
            id: AppConfig.monthlyProductID,
            title: "Monthly",
            price: AppConfig.fallbackMonthlyPrice,
            caption: nil,
            package: nil
        ),
        Plan(
            id: AppConfig.annualProductID,
            title: "Annual",
            price: AppConfig.fallbackAnnualPrice,
            caption: "Best value",
            package: nil
        ),
    ]
}
