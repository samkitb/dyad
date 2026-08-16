import SwiftUI

/// One day, opened up: both photos full size, what each of them said, and the thread underneath.
/// This is where the app stops being a tracker.
struct DayDetailView: View {
    let session: StreakSession
    let day: StreakDay

    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @FocusState private var composerFocused: Bool

    private var mine: CheckIn? { session.checkIn(for: session.me, on: day) }
    private var theirs: CheckIn? { session.checkIn(for: session.partner, on: day) }

    var body: some View {
        ZStack {
            Palette.canvas.ignoresSafeArea()

            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: Space.md) {
                        if let mine {
                            ProofPost(checkIn: mine, name: "You", stops: Grad.signatureStops)
                        }
                        if let theirs {
                            ProofPost(
                                checkIn: theirs,
                                name: session.partner?.displayName ?? "Them",
                                stops: Grad.partnerStops
                            )
                        }
                        if mine == nil || theirs == nil { missingNotice }
                        thread
                    }
                    .padding(.horizontal, Space.md)
                    .padding(.bottom, Space.md)
                }

                composer
            }
        }
        .navigationTitle(day.friendlyLabel)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Palette.canvas, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { dismiss() }
                    .font(Typo.body)
                    .foregroundStyle(Palette.textSecondary)
            }
        }
    }

    private var missingNotice: some View {
        HStack(spacing: Space.xs) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .heavy))
            Text("Only one of you showed up. This day didn't count.")
                .font(Typo.caption)
        }
        .foregroundStyle(Palette.danger.opacity(0.9))
        .padding(Space.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.danger.opacity(0.08))
        .squircle(Radius.sm)
    }

    private var thread: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            let comments = session.comments(on: day)

            Text(comments.isEmpty ? "NOTHING SAID YET" : "\(comments.count) COMMENT\(comments.count == 1 ? "" : "S")")
                .font(Typo.label)
                .kerning(1.6)
                .foregroundStyle(Palette.textTertiary)

            ForEach(comments) { comment in
                CommentRow(
                    comment: comment,
                    author: session.person(id: comment.authorID),
                    isMine: comment.authorID == session.me?.id
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var composer: some View {
        HStack(spacing: Space.xs) {
            TextField("", text: $draft, prompt: Text("Say something…").foregroundStyle(Palette.textTertiary))
                .font(Typo.body)
                .foregroundStyle(Palette.textPrimary)
                .tint(Grad.signatureStops[0])
                .focused($composerFocused)
                .submitLabel(.send)
                .onSubmit(send)
                .padding(Space.sm)
                .background(Palette.surface)
                .squircle(Radius.md)

            Button(action: send) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundStyle(.white)
                    .frame(width: Space.xl, height: Space.xl)
                    .background(Grad.signature)
                    .clipShape(Circle())
            }
            .buttonStyle(.pressable)
            .disabled(trimmedDraft.isEmpty)
            .opacity(trimmedDraft.isEmpty ? 0.4 : 1)
            .animation(Motion.snappy, value: draft)
        }
        .padding(Space.sm)
        .background(.ultraThinMaterial)
    }

    private var trimmedDraft: String {
        draft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func send() {
        let text = draft
        draft = ""
        Task { await session.postComment(text, on: day) }
    }
}

/// One person's check-in shown the way a post should be: photo first, then what they said.
private struct ProofPost: View {
    let checkIn: CheckIn
    let name: String
    let stops: [Color]

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            HStack(spacing: Space.xs) {
                Circle()
                    .fill(Grad.linear(stops))
                    .frame(width: 22, height: 22)
                Text(name.uppercased())
                    .font(Typo.label)
                    .kerning(0.8)
                    .foregroundStyle(Palette.textSecondary)
                Spacer()
                Text(checkIn.timestamp.shortTime)
                    .font(Typo.caption)
                    .foregroundStyle(Palette.textTertiary)
            }

            if let proofID = checkIn.proofID, let image = ProofStore.shared.load(proofID) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 300)
                    .clipped()
                    .squircle(Radius.md)
            }

            if let note = checkIn.note, !note.isEmpty {
                Text(note)
                    .font(Typo.body)
                    .foregroundStyle(Palette.textPrimary)
            }
        }
    }
}

private struct CommentRow: View {
    let comment: Comment
    let author: Person?
    let isMine: Bool

    var body: some View {
        HStack(alignment: .top, spacing: Space.xs) {
            Circle()
                .fill(Grad.linear(isMine ? Grad.signatureStops : Grad.partnerStops))
                .frame(width: 26, height: 26)
                .overlay(
                    Text(author?.initial ?? "?")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(isMine ? "You" : (author?.displayName ?? "Them"))
                    .font(Typo.label)
                    .foregroundStyle(Palette.textSecondary)
                Text(comment.text)
                    .font(Typo.body)
                    .foregroundStyle(Palette.textPrimary)
            }

            Spacer(minLength: 0)
        }
    }
}
