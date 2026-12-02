import SwiftUI

/// Routes onboarding to the app, owns the break choreography, and pages between pairings.
struct RootView: View {
    let flow: AppFlow
    let hub: PairingHub
    let auth: any AuthProvider
    let store: ProStore

    @State private var breakProgress: Double = 0
    @State private var showBreakMessage = false
    @State private var lostStreak = 0
    @State private var lostTier: StreakTier = .spark
    @State private var tab: AppTab = .today
    @Environment(\.scenePhase) private var scenePhase

    private var session: StreakSession? { hub.active }

    var body: some View {
        ZStack {
            Palette.canvas.ignoresSafeArea()

            switch flow.step {
            case .welcome:
                WelcomeView(auth: auth) { flow.didSignIn($0) }
                    .transition(.opacity)

            case .goal:
                GoalSetupView { goal in Task { await flow.setGoal(goal) } }
                    .overlay(alignment: .top) { goalExtras }
                    .transition(.asymmetric(
                        insertion: .move(edge: .trailing).combined(with: .opacity),
                        removal: .move(edge: .leading).combined(with: .opacity)
                    ))

            case .join:
                JoinCodeView(
                    isBusy: flow.isBusy,
                    errorMessage: flow.errorMessage,
                    onJoin: { code in Task { await flow.join(code: code) } },
                    onBack: flow.backToGoal
                )
                .transition(.move(edge: .trailing).combined(with: .opacity))

            case .waiting:
                InviteWaitingView(
                    goal: session?.pairing?.goal ?? "",
                    inviteCode: flow.inviteCode,
                    myInitial: String(flow.user?.displayName.prefix(1) ?? "Y").uppercased(),
                    showsSimulateButton: !flow.isLive
                ) {
                    Task { await flow.partnerJoined() }
                }
                .transition(.asymmetric(
                    insertion: .move(edge: .trailing).combined(with: .opacity),
                    removal: .move(edge: .leading).combined(with: .opacity)
                ))

            case .active:
                if let session { activeApp(session).transition(.opacity) }
            }
        }
        .animation(Motion.standard, value: flow.step)
        .onOpenURL { flow.handle(url: $0) }
        .onChange(of: session?.phase) { _, phase in
            if phase == .breaking { runBreakSequence() }
        }
        .onChange(of: scenePhase) { _, phase in
            // A break can happen while the app is closed, so re-check on every return.
            if phase == .active { session?.refreshBreakStateIfNeeded() }
        }
    }

    private func activeApp(_ session: StreakSession) -> some View {
        ZStack(alignment: .bottom) {
            Group {
                switch tab {
                case .today:
                    TodayPager(
                        hub: hub,
                        store: store,
                        breakProgress: breakProgress,
                        onReplayOnboarding: flow.replayOnboarding
                    )
                case .timeline:
                    ActivityView(hub: hub)
                case .history:
                    HistoryView(session: session)
                case .stats:
                    StatsView(session: session)
                case .wrapped:
                    WrappedView(session: session, isPro: store.isPro) { tab = .settings }
                case .settings:
                    SettingsView(
                        session: session,
                        store: store,
                        onLeavePairing: { Task { await flow.leavePairing() } }
                    )
                }
            }
            .blur(radius: showBreakMessage ? 2 : 0)
            .overlay(alignment: .top) {
                if let message = session.lastSyncError {
                    Button { session.clearSyncError() } label: {
                        Label(message, systemImage: "exclamationmark.triangle.fill")
                            .font(Typo.caption)
                            .foregroundStyle(Palette.textPrimary)
                            .padding(Space.sm)
                            .background(Capsule().fill(Palette.danger.opacity(0.9)))
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, Space.md)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }

            // The break takes over the screen. A tab bar mid-shatter would let the user navigate
            // away from the one moment the app is built around.
            if !showBreakMessage {
                AppTabBar(selection: $tab, tabs: availableTabs)
                    .padding(.bottom, Space.xs)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if showBreakMessage {
                BreakOverlay(
                    lostStreak: lostStreak,
                    lostTier: lostTier,
                    partnerName: session.partner?.displayName ?? "your partner",
                    onRestart: restart
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(Motion.standard, value: showBreakMessage)
        // Presented above whatever tab is showing, because a milestone is worth interrupting for.
        .sheet(item: Binding(
            get: { session.pendingMilestone },
            set: { if $0 == nil { session.clearMilestone() } }
        )) { milestone in
            MilestoneSheet(milestone: milestone, session: session) { session.clearMilestone() }
        }
    }

    /// Live only: the invited friend's way in, plus any error from creating the pairing.
    @ViewBuilder
    private var goalExtras: some View {
        if flow.isLive {
            VStack(spacing: Space.xs) {
                HStack {
                    Spacer()
                    Button("Have an invite code?") { flow.showJoin() }
                        .font(Typo.label)
                        .foregroundStyle(Grad.signature)
                        .padding(.top, Space.xs)
                }
                if let message = flow.errorMessage {
                    Text(message)
                        .font(Typo.caption)
                        .foregroundStyle(Palette.danger)
                }
                if flow.isBusy { ProgressView().tint(Palette.textSecondary) }
            }
            .padding(.horizontal, Space.md)
        }
    }

    /// Your Activity only earns a tab once there is more than one pairing to merge. With a single
    /// pairing it would be History with extra steps.
    private var availableTabs: [AppTab] {
        hub.hasMultiple ? AppTab.allCases : AppTab.allCases.filter { $0 != .timeline }
    }

    private func runBreakSequence() {
        guard let session else { return }
        // `currentStreak` has already fallen to zero by now, so the number worth showing is the
        // one the session remembers from before the miss.
        lostStreak = max(session.currentStreak, session.lastNonZeroStreak)
        // Captured before the reset, so the copy names the rank they actually fell from rather
        // than Spark, which is what `session.tier` reports once the streak is already zero.
        lostTier = .tier(for: lostStreak)
        withAnimation(Motion.respecting(Motion.shatter)) { breakProgress = 1 }
        Task {
            try? await Task.sleep(for: .milliseconds(650))
            session.finishBreakAnimation()
            withAnimation(Motion.standard) { showBreakMessage = true }
        }
    }

    private func restart() {
        session?.restartTogether()
        withAnimation(Motion.standard) { showBreakMessage = false }
        withAnimation(Motion.standard.delay(0.1)) { breakProgress = 0 }
    }
}

/// Today, plus a way to move between pairings when there is more than one.
///
/// This is the scrolling the product actually needed: across your own pairings, not across
/// strangers' content.
struct TodayPager: View {
    let hub: PairingHub
    let store: ProStore
    var breakProgress: Double = 0
    var onReplayOnboarding: () -> Void = {}

    var body: some View {
        VStack(spacing: 0) {
            if hub.hasMultiple { switcher }

            TabView(selection: Binding(get: { hub.activeIndex }, set: { hub.select($0) })) {
                ForEach(Array(hub.sessions.enumerated()), id: \.offset) { index, session in
                    TodayScreen(
                        session: session,
                        hub: hub,
                        store: store,
                        breakProgress: breakProgress,
                        onReplayOnboarding: onReplayOnboarding
                    )
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
        }
    }

    /// A row of pills rather than a system segmented control, which cannot be styled to the design
    /// system and would be the first flat grey thing in the app.
    private var switcher: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Space.xs) {
                ForEach(Array(hub.pairings.enumerated()), id: \.element.id) { index, pairing in
                    let selected = index == hub.activeIndex
                    Button {
                        Haptics.tick()
                        withAnimation(Motion.snappy) { hub.select(index) }
                    } label: {
                        HStack(spacing: Space.xs) {
                            if pairing.isSolo {
                                Image(systemName: "person.fill")
                                    .font(.system(size: 10, weight: .heavy))
                            }
                            Text(pairing.goal).font(Typo.label)
                        }
                        .foregroundStyle(
                            selected ? AnyShapeStyle(Grad.signature) : AnyShapeStyle(Palette.textTertiary)
                        )
                        .padding(.horizontal, Space.sm)
                        .padding(.vertical, Space.xs)
                        .background(
                            Capsule().fill(selected ? Grad.signatureStops[0].opacity(0.12) : Palette.surface)
                        )
                        .overlay(
                            Capsule().strokeBorder(
                                selected ? Grad.signatureStops[0].opacity(0.6) : Color.clear,
                                lineWidth: 1.5
                            )
                        )
                    }
                    .buttonStyle(.pressable)
                }
            }
            .padding(.horizontal, Space.md)
        }
        .padding(.vertical, Space.xs)
    }
}
