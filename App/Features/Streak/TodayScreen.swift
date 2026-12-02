import SwiftUI

/// The core screen. A number, two rings, one button. Everything else is quieter than those.
struct TodayScreen: View {
    let session: StreakSession
    let hub: PairingHub
    let store: ProStore
    /// Driven by `RootView` so the shatter stays in sync with the break overlay.
    var breakProgress: Double = 0
    var onReplayOnboarding: () -> Void = {}

    @State private var confettiTrigger = 0
    @State private var showDemoPanel = false
    @State private var showReactionPicker = false
    @State private var showCamera = false
    @State private var captured: CapturedShot?
    @State private var presenceExpanded = false
    @State private var selectedDay: StreakDay?

    private let reactionChoices = ["🔥", "👀", "💪", "😤", "🫡"]

    /// The backend behind *this* pairing, not whichever one happens to be active.
    private var backend: MockBackend? {
        guard let index = hub.sessions.firstIndex(where: { $0 === session }) else { return nil }
        return hub.backends.indices.contains(index) ? hub.backends[index] as? MockBackend : nil
    }

    /// Gap between your own check-in haptic and the partner-unlock haptic, so the reveal reads as
    /// a second event rather than a smear on the first. Tuned by hand on a device; the demo panel
    /// can fire the candidate values back to back for comparison.
    @AppStorage("revealHapticDelayMs") private var revealHapticDelayMs: Int = 320

    /// Wraps the captured image so it can drive an `item:` sheet, which guarantees the composer
    /// always has a photo rather than reading one out of optional state.
    struct CapturedShot: Identifiable {
        let id = UUID()
        let image: UIImage
    }

    var body: some View {
        // Drives the countdown and the at-risk escalation, which has to happen on its own while
        // the user is just sitting on the screen.
        TimelineView(.periodic(from: .now, by: 15)) { context in
            let now = context.date
            let atRisk = session.isAtRisk(now: now)

            ZStack {
                Palette.canvas.ignoresSafeArea()
                if atRisk { dangerVignette }

                VStack(spacing: 0) {
                    context_
                    Spacer(minLength: Space.xs)
                    streakNumber
                    rankBadge
                    Spacer(minLength: Space.md)
                    rings(atRisk: atRisk)
                    Spacer(minLength: Space.sm)
                    statusRow(now: now, atRisk: atRisk)
                    if presenceExpanded { presenceDetail }
                    Spacer(minLength: Space.sm)
                    RecentStrip(session: session) { selectedDay = $0 }
                    Spacer(minLength: Space.sm)
                    actionRow
                }
                .padding(.horizontal, Space.md)
                .padding(.bottom, Space.xl * 2)

                if showReactionPicker { reactionPicker }
            }
            .animation(Motion.standard, value: atRisk)
        }
        .sheet(isPresented: $showDemoPanel) { demoPanel }
        .sheet(item: $selectedDay) { day in
            NavigationStack { DayDetailView(session: session, day: day) }
                .tint(Grad.signatureStops[0])
        }
        .fullScreenCover(isPresented: $showCamera) {
            ProofCamera(onFinish: handleCapture).ignoresSafeArea()
        }
        .fullScreenCover(item: $captured) { shot in
            CheckInComposer(
                image: shot.image,
                goal: session.pairing?.goal ?? "",
                onPost: post,
                onDiscard: {
                    captured = nil
                    showCamera = true
                }
            )
        }
    }

    // MARK: Context, deliberately the quietest thing on screen

    private var context_: some View {
        VStack(spacing: Space.xs) {
            Text(session.pairing?.goal ?? "…")
                .font(Typo.body)
                .foregroundStyle(Palette.textSecondary)

            if let stake = session.pairing?.stake, !stake.isEmpty {
                // Always visible. A stake you cannot see is not a stake.
                HStack(spacing: Space.xs) {
                    Image(systemName: "flame.fill").font(.system(size: 10, weight: .heavy))
                    Text(stake).font(Typo.caption)
                }
                .foregroundStyle(Grad.signatureStops[0].opacity(0.9))
            }
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        // Hidden demo entry. Debug only, and a long press because it is the one gesture that
        // lands reliably on the first take while filming.
        .onLongPressGesture(minimumDuration: 0.8) {
            guard AppConfig.demoControlsEnabled else { return }
            showDemoPanel = true
        }
    }

    private var streakNumber: some View {
        VStack(spacing: 0) {
            Text("\(session.currentStreak)")
                .font(Typo.displayHero)
                .foregroundStyle(
                    session.phase == .broken
                        ? AnyShapeStyle(Palette.textTertiary)
                        : AnyShapeStyle(Grad.signature)
                )
                .contentTransition(.numericText(value: Double(session.currentStreak)))
                .animation(Motion.respecting(Motion.bouncy), value: session.currentStreak)
                .shadow(
                    color: Grad.signatureStops[0].opacity(session.phase == .broken ? 0 : 0.3),
                    radius: Space.lg
                )

            Text("DAY STREAK")
                .font(Typo.label)
                .kerning(2.4)
                .foregroundStyle(Palette.textSecondary)
        }
    }

    /// Rank, with progress to the next one expressed as a fill behind the label rather than as a
    /// separate progress bar or a plain "3 more to" string.
    private var rankBadge: some View {
        let tier = session.tier
        let progress = tierProgress

        return VStack(spacing: Space.xs) {
            Text(tier.title)
                .font(Typo.label)
                .kerning(2.2)
                .foregroundStyle(Grad.signature)
                .padding(.horizontal, Space.sm)
                .padding(.vertical, Space.xs)
                .background(Capsule().fill(Grad.signatureStops[0].opacity(0.12)))
                .overlay(Capsule().strokeBorder(Grad.signatureStops[0].opacity(0.35), lineWidth: 1))

            // Progress to the next rank as a hairline bar rather than a "3 more to X" string.
            // Behind the label it read as a smudge; underneath it reads as progress.
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.ringTrack)
                    Capsule().fill(Grad.signature).frame(width: max(4, geo.size.width * progress))
                }
            }
            .frame(width: 120, height: 3)

            // A reason to open the app on a day you have already checked in.
            if let days = session.daysToNextTier, let next = tier.next, days > 0 {
                Text("\(days) \(days == 1 ? "day" : "days") to \(next.title)")
                    .font(Typo.caption)
                    .foregroundStyle(Palette.textTertiary)
                    .contentTransition(.numericText(value: Double(days)))
            }
        }
        .padding(.top, Space.sm)
        .animation(Motion.bouncy, value: session.tier)
    }

    private var tierProgress: Double {
        guard let next = session.tier.next else { return 1 }
        let span = Double(next.threshold - session.tier.threshold)
        guard span > 0 else { return 1 }
        return min(1, max(0, Double(session.currentStreak - session.tier.threshold) / span))
    }

    // MARK: Rings

    /// When both have checked in the rings slide together and overlap into the app's logo mark.
    /// That interlock is the day's actual reward.
    private func rings(atRisk: Bool) -> some View {
        HStack(spacing: session.dayIsComplete ? -Space.md : Space.md) {
            ZStack {
                DyadRing(
                    initial: session.me?.initial ?? "?",
                    name: "You",
                    isFilled: session.iCheckedInToday,
                    stops: Grad.signatureStops,
                    tier: session.tier,
                    proofID: session.checkIn(for: session.me, on: session.today)?.proofID,
                    breakProgress: breakProgress,
                    isAtRisk: atRisk
                )
                ConfettiBurst(trigger: confettiTrigger).offset(y: -Space.md)
            }
            .zIndex(1)

            if !session.isSolo {
            DyadRing(
                initial: session.partner?.initial ?? "?",
                name: session.partner?.displayName ?? "Waiting",
                isFilled: session.partnerCheckedInToday,
                stops: Grad.partnerStops,
                tier: session.tier,
                proofID: session.checkIn(for: session.partner, on: session.today)?.proofID,
                // The blind reveal. You always see *that* they showed up, never *what* they
                // posted, until you have shown up too.
                isLocked: !session.iCheckedInToday,
                breakProgress: breakProgress,
                isPulsing: session.partnerCheckInPulse,
                isAtRisk: atRisk,
                reactions: session.reactions
            )
            .onTapGesture {
                guard session.partner != nil, session.phase == .active else { return }
                Haptics.tick()
                withAnimation(Motion.bouncy) { showReactionPicker.toggle() }
            }
            }
        }
        .animation(Motion.respecting(Motion.bouncy), value: session.dayIsComplete)
    }

    private var reactionPicker: some View {
        VStack {
            Spacer()
            HStack(spacing: Space.xs) {
                ForEach(reactionChoices, id: \.self) { emoji in
                    Button {
                        session.sendReaction(emoji)
                        withAnimation(Motion.snappy) { showReactionPicker = false }
                    } label: {
                        Text(emoji)
                            .font(.system(size: 30))
                            .frame(width: Space.xl, height: Space.xl)
                    }
                    .buttonStyle(.pressable)
                }
            }
            .padding(Space.xs)
            .background(.ultraThinMaterial)
            .card(Radius.lg)
            .padding(.bottom, Space.xl * 3)
            .transition(.scale(scale: 0.85).combined(with: .opacity))
        }
    }

    // MARK: Status

    private func statusRow(now: Date, atRisk: Bool) -> some View {
        HStack(spacing: Space.xs) {
            Button {
                guard session.partner != nil else { return }
                Haptics.tick()
                withAnimation(Motion.bouncy) { presenceExpanded.toggle() }
            } label: {
                StatusPill(
                    text: partnerStatusText,
                    systemImage: session.partnerCheckedInToday ? "checkmark" : "clock",
                    tint: statusTint(atRisk: atRisk)
                )
            }
            .buttonStyle(.pressable)

            StatusPill(
                text: countdownText(now: now),
                systemImage: atRisk ? "exclamationmark.triangle.fill" : "moon",
                tint: atRisk ? Palette.danger : Palette.textSecondary
            )
            // Unobtrusive until the risk escalates, then it takes over.
            .scaleEffect(atRisk ? 1.18 : 1)
        }
        .animation(Motion.standard, value: atRisk)
        .animation(Motion.standard, value: session.partnerCheckedInToday)
    }

    /// The status pill opened up. Everything here is already known to the app; the pill was just
    /// too small to say it.
    private var presenceDetail: some View {
        VStack(spacing: Space.xs) {
            presenceRow(
                label: "Last checked in",
                value: session.mostRecentCheckIn(for: session.partner)
                    .map { $0.day.friendlyLabel + " at " + $0.timestamp.shortTime } ?? "Never"
            )
            presenceRow(
                label: "Their run",
                value: runLabel(session.currentSoloRun(session.partner))
            )
            presenceRow(
                label: "Your run",
                value: runLabel(session.currentSoloRun(session.me))
            )
        }
        .padding(Space.sm)
        .background(Palette.surface)
        .card(Radius.md)
        .padding(.top, Space.xs)
        .transition(.scale(scale: 0.94, anchor: .top).combined(with: .opacity))
    }

    private func runLabel(_ days: Int) -> String {
        days == 1 ? "1 day in a row" : "\(days) days in a row"
    }

    private func presenceRow(label: String, value: String) -> some View {
        HStack(spacing: Space.sm) {
            Text(label)
                .font(Typo.caption)
                .foregroundStyle(Palette.textTertiary)
            Spacer(minLength: 0)
            Text(value)
                .font(Typo.label)
                .foregroundStyle(Palette.textPrimary)
        }
    }

    private func statusTint(atRisk: Bool) -> Color {
        if session.partnerCheckedInToday { return Grad.partnerStops[1] }
        return atRisk ? Palette.danger : Palette.textSecondary
    }

    private var partnerStatusText: String {
        // A solo goal has nobody to be waiting on, so "No partner yet" would read as a defect.
        if session.isSolo { return "Just you" }
        guard let partner = session.partner else { return "No partner yet" }
        if session.partnerCheckedInToday {
            return session.iCheckedInToday ? "\(partner.displayName) checked in" : "\(partner.displayName) is waiting"
        }
        return "\(partner.displayName) hasn't yet"
    }

    private func countdownText(now: Date) -> String {
        let remaining = session.deadline.timeIntervalSince(now)
        guard remaining > 0 else { return "Window closed" }
        let hours = Int(remaining) / 3600
        let minutes = (Int(remaining) % 3600) / 60
        return hours > 0 ? "\(hours)h \(minutes)m left" : "\(minutes)m left"
    }

    private var dangerVignette: some View {
        RadialGradient(
            colors: [.clear, Palette.danger.opacity(0.22)],
            center: .center,
            startRadius: 130,
            endRadius: 480
        )
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .transition(.opacity)
    }

    // MARK: Actions

    private var actionRow: some View {
        HStack(spacing: Space.sm) {
            PrimaryButton(
                title: session.iCheckedInToday ? "Checked in" : "Check In",
                icon: session.iCheckedInToday ? "checkmark.circle.fill" : "camera.fill",
                enabled: !session.iCheckedInToday && session.phase == .active
            ) {
                showCamera = true
            }

            if session.partner != nil, !session.partnerCheckedInToday, session.phase == .active {
                IconButton(systemImage: "hand.tap.fill") {
                    Haptics.nudge()
                    session.sendReaction("👀")
                }
                .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(Motion.standard, value: session.partnerCheckedInToday)
    }

    // MARK: Check-in flow

    /// Cancelling the camera cancels the check-in. Checking in without proof would quietly make
    /// proof optional, and the whole point is that it is not.
    private func handleCapture(_ image: UIImage?) {
        showCamera = false
        guard let image else { return }
        captured = CapturedShot(image: image)
    }

    private func post(caption: String?) {
        guard let shot = captured else { return }
        captured = nil
        let proofID = ProofStore.shared.save(shot.image)
        let partnerWasWaiting = session.partnerCheckedInToday
        Task {
            await session.checkIn(proofID: proofID, note: caption)
            confettiTrigger += 1
            // Their photo unlocks at this exact moment, so it gets its own beat of feedback.
            if partnerWasWaiting {
                try? await Task.sleep(for: .milliseconds(revealHapticDelayMs))
                Haptics.partnerCheckedIn()
            }
        }
    }

    // MARK: Demo panel

    private var demoPanel: some View {
        NavigationStack {
            List {
                Section("Today") {
                    Button("Partner checks in now") {
                        backend?.simulatePartnerCheckIn()
                        showDemoPanel = false
                    }
                }
                // Haptics cannot be judged from a screenshot or a log, so this fires the real
                // two-beat sequence on demand at each candidate gap. Pick whichever reads as two
                // events in the hand; the choice persists.
                Section("Reveal haptic (feel these on a device)") {
                    ForEach([250, 320, 400], id: \.self) { delay in
                        Button {
                            Task {
                                Haptics.success()
                                try? await Task.sleep(for: .milliseconds(delay))
                                Haptics.partnerCheckedIn()
                            }
                        } label: {
                            HStack {
                                Text("Play \(delay)ms")
                                Spacer()
                                if revealHapticDelayMs == delay {
                                    Image(systemName: "checkmark").foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    Picker("Use", selection: $revealHapticDelayMs) {
                        Text("250").tag(250)
                        Text("320").tag(320)
                        Text("400").tag(400)
                    }
                    .pickerStyle(.segmented)
                }
                // The share flow should be demoable without waiting weeks for a real milestone.
                Section("Milestones") {
                    Button("Force a rank-up") {
                        session.forceMilestone(.rankUp(session.tier.next ?? .unbreakable))
                        showDemoPanel = false
                    }
                    Button("Force a streak record") {
                        session.forceMilestone(.streakRecord(max(session.currentStreak, 1)))
                        showDemoPanel = false
                    }
                }
                Section("Pairings") {
                    Button("Add a second pairing (Jordan)") {
                        Task {
                            await hub.add(seed: .reading)
                            showDemoPanel = false
                        }
                    }
                    Button("Add a solo goal") {
                        Task {
                            await hub.add(seed: .solo)
                            showDemoPanel = false
                        }
                    }
                }
                Section("Break moment") {
                    Button("Force the break", role: .destructive) {
                        Task {
                            backend?.simulateMissedDay()
                            await session.reload()
                            session.enterBreak()
                            showDemoPanel = false
                        }
                    }
                }
                Section("Rank") {
                    ForEach(StreakTier.allCases, id: \.self) { tier in
                        Button("Jump to \(tier.title) (\(max(tier.threshold, 1)) days)") {
                            Task {
                                backend?.seedStreak(ofLength: max(tier.threshold, 1))
                                await session.reload()
                                session.restartTogether()
                                showDemoPanel = false
                            }
                        }
                    }
                }
                Section("Reset") {
                    Button("Back to a 12 day streak") {
                        Task {
                            backend?.resetToSeeded()
                            await session.reload()
                            session.restartTogether()
                            showDemoPanel = false
                        }
                    }
                    Button("Replay onboarding from the top") {
                        showDemoPanel = false
                        onReplayOnboarding()
                    }
                }
            }
            .navigationTitle("Demo controls")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
    }
}
