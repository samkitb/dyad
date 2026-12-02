import Foundation
import Supabase

/// The one Supabase client for the process, or nil when `AppConfig` has no project configured
/// and the app is running on demo data.
enum Cloud {
    static let client: SupabaseClient? = {
        guard AppConfig.usesLiveBackend, let url = URL(string: AppConfig.supabaseURL) else { return nil }
        return SupabaseClient(
            supabaseURL: url,
            supabaseKey: AppConfig.supabaseAnonKey,
            options: SupabaseClientOptions(
                auth: .init(emitLocalSessionAsInitialSession: true)
            )
        )
    }()

    static let proofsBucket = "proofs"

    /// Photos live at `<pairing>/<user>/<proof>.jpg`, which is exactly what the storage policies
    /// check: the first folder must be a pairing you are in, the second must be you.
    static func proofPath(pairingID: UUID, userID: UUID, proofID: String) -> String {
        "\(pairingID.uuidString.lowercased())/\(userID.uuidString.lowercased())/\(proofID).jpg"
    }
}

// MARK: - Rows

/// Database rows, decoded by hand from plain strings. Dates and `date` columns come back in a few
/// shapes depending on whether they arrive over REST or Realtime, so one tolerant parser handles
/// both instead of two decoders that disagree.
struct PairingRow: Decodable, Sendable {
    let id: UUID
    let goal: String
    let stake: String?
    let timeZone: String
    let isSolo: Bool
    let inviteCode: String
    let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id, goal, stake
        case timeZone = "time_zone"
        case isSolo = "is_solo"
        case inviteCode = "invite_code"
        case createdAt = "created_at"
    }

    var model: Pairing {
        Pairing(
            id: id,
            goal: goal,
            timeZoneIdentifier: timeZone,
            stake: stake,
            isSolo: isSolo,
            createdAt: Timestamp.parse(createdAt) ?? Date()
        )
    }
}

private struct MemberRow: Decodable, Sendable {
    let userID: UUID
    enum CodingKeys: String, CodingKey { case userID = "user_id" }
}

struct ProfileRow: Codable, Sendable {
    let id: UUID
    let displayName: String
    enum CodingKeys: String, CodingKey {
        case id
        case displayName = "display_name"
    }
}

private struct CheckInRow: Codable, Sendable {
    let id: UUID
    let pairingID: UUID
    let userID: UUID
    let day: String
    let proofID: String?
    let note: String?
    let createdAt: String?

    enum CodingKeys: String, CodingKey {
        case id, day, note
        case pairingID = "pairing_id"
        case userID = "user_id"
        case proofID = "proof_id"
        case createdAt = "created_at"
    }

    init(_ checkIn: CheckIn) {
        id = checkIn.id
        pairingID = checkIn.pairingID
        userID = checkIn.personID
        day = checkIn.day.description
        proofID = checkIn.proofID
        note = checkIn.note
        createdAt = nil
    }

    init?(record: [String: AnyJSON]) {
        guard
            let id = record["id"]?.stringValue.flatMap(UUID.init(uuidString:)),
            let pairingID = record["pairing_id"]?.stringValue.flatMap(UUID.init(uuidString:)),
            let userID = record["user_id"]?.stringValue.flatMap(UUID.init(uuidString:)),
            let day = record["day"]?.stringValue
        else { return nil }
        self.id = id
        self.pairingID = pairingID
        self.userID = userID
        self.day = day
        proofID = record["proof_id"]?.stringValue
        note = record["note"]?.stringValue
        createdAt = record["created_at"]?.stringValue
    }

    /// Inserts omit `created_at`; the server stamps it.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(pairingID, forKey: .pairingID)
        try c.encode(userID, forKey: .userID)
        try c.encode(day, forKey: .day)
        try c.encodeIfPresent(proofID, forKey: .proofID)
        try c.encodeIfPresent(note, forKey: .note)
    }

    var model: CheckIn? {
        guard let streakDay = StreakDay(isoDate: day) else { return nil }
        return CheckIn(
            id: id,
            pairingID: pairingID,
            personID: userID,
            day: streakDay,
            timestamp: createdAt.flatMap(Timestamp.parse) ?? Date(),
            proofID: proofID,
            note: note
        )
    }
}

private struct CommentRow: Codable, Sendable {
    let id: UUID
    let pairingID: UUID
    let authorID: UUID
    let day: String
    let body: String
    let createdAt: String?

    enum CodingKeys: String, CodingKey {
        case id, day, body
        case pairingID = "pairing_id"
        case authorID = "author_id"
        case createdAt = "created_at"
    }

    init(_ comment: Comment) {
        id = comment.id
        pairingID = comment.pairingID
        authorID = comment.authorID
        day = comment.day.description
        body = comment.text
        createdAt = nil
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(pairingID, forKey: .pairingID)
        try c.encode(authorID, forKey: .authorID)
        try c.encode(day, forKey: .day)
        try c.encode(body, forKey: .body)
    }

    var model: Comment? {
        guard let streakDay = StreakDay(isoDate: day) else { return nil }
        return Comment(
            id: id,
            pairingID: pairingID,
            authorID: authorID,
            day: streakDay,
            text: body,
            timestamp: createdAt.flatMap(Timestamp.parse) ?? Date()
        )
    }
}

private struct ReactionRow: Codable, Sendable {
    let pairingID: UUID
    let senderID: UUID
    let emoji: String
    enum CodingKeys: String, CodingKey {
        case emoji
        case pairingID = "pairing_id"
        case senderID = "sender_id"
    }
}

enum Timestamp {
    /// Postgres `timestamptz` as it arrives over REST (`2026-12-02T07:00:00.123456+00:00`) or
    /// Realtime (`2026-12-02T07:00:00.123456Z` or with a space instead of the `T`).
    static func parse(_ raw: String) -> Date? {
        let normalized = raw.replacingOccurrences(of: " ", with: "T")
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: normalized) { return date }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: normalized)
    }
}

extension StreakDay {
    /// From a Postgres `date` column: `YYYY-MM-DD`.
    init?(isoDate: String) {
        let parts = isoDate.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
    }
}

// MARK: - Backend

/// The real `StreakBackend`: one per pairing, the same shape as `MockBackend`.
///
/// Check-ins and comments are rows; photos are files in the private `proofs` bucket; partner
/// check-ins arrive over Realtime. Photos are always downloaded into `ProofStore` *before* a
/// check-in reaches the UI, so every view keeps loading images synchronously exactly as it did
/// against the mock.
@MainActor
final class SupabaseBackend: StreakBackend {
    let pairingID: UUID
    private let me: Person
    private let client: SupabaseClient
    private(set) var inviteCode: String = ""
    private(set) var partnerHasJoined = false

    private var channel: RealtimeChannelV2?
    private var checkInContinuation: AsyncStream<CheckIn>.Continuation?
    private var changesContinuation: AsyncStream<Void>.Continuation?

    init(pairingID: UUID, me: Person, client: SupabaseClient) {
        self.pairingID = pairingID
        self.me = me
        self.client = client
    }

    // MARK: Snapshot

    func loadSnapshot() async throws -> SessionSnapshot {
        let id = pairingID.uuidString

        async let pairingQuery: PairingRow = client.from("pairings")
            .select().eq("id", value: id).single().execute().value
        async let membersQuery: [MemberRow] = client.from("pairing_members")
            .select("user_id").eq("pairing_id", value: id).execute().value
        async let checkInsQuery: [CheckInRow] = client.from("checkins")
            .select().eq("pairing_id", value: id).order("day", ascending: false).limit(2000)
            .execute().value
        async let commentsQuery: [CommentRow] = client.from("comments")
            .select().eq("pairing_id", value: id).order("created_at").limit(2000).execute().value
        async let reactionsQuery: [ReactionRow] = client.from("reactions")
            .select("pairing_id, sender_id, emoji").eq("pairing_id", value: id).limit(5000)
            .execute().value

        let pairingRow = try await pairingQuery
        let members = try await membersQuery
        let checkInRows = try await checkInsQuery
        let commentRows = try await commentsQuery
        let reactionRows = (try? await reactionsQuery) ?? []

        inviteCode = pairingRow.inviteCode

        let partnerID = members.map(\.userID).first { $0 != me.id }
        var partner: Person?
        if let partnerID {
            let profiles: [ProfileRow] = try await client.from("profiles")
                .select().eq("id", value: partnerID.uuidString).execute().value
            partner = Person(id: partnerID, displayName: profiles.first?.displayName ?? "Partner")
        }
        partnerHasJoined = partner != nil

        let checkIns = checkInRows.compactMap(\.model)
        await downloadMissingProofs(for: checkIns)

        var reactionCounts: [UUID: Int] = [:]
        var emojiCounts: [String: Int] = [:]
        for row in reactionRows {
            reactionCounts[row.senderID, default: 0] += 1
            emojiCounts[row.emoji, default: 0] += 1
        }

        startRealtimeIfNeeded()

        return SessionSnapshot(
            me: me,
            partner: partner,
            pairing: pairingRow.model,
            checkIns: checkIns,
            comments: commentRows.compactMap(\.model),
            reactionCounts: reactionCounts,
            reactionEmojiCounts: emojiCounts
        )
    }

    // MARK: Writes

    func recordCheckIn(_ checkIn: CheckIn) async throws {
        if let proofID = checkIn.proofID, ProofStore.shared.hasLocal(proofID) {
            let data = try Data(contentsOf: ProofStore.shared.url(for: proofID))
            try await client.storage.from(Cloud.proofsBucket).upload(
                Cloud.proofPath(pairingID: pairingID, userID: me.id, proofID: proofID),
                data: data,
                options: FileOptions(contentType: "image/jpeg", upsert: true)
            )
        }
        try await client.from("checkins").insert(CheckInRow(checkIn)).execute()
    }

    func postComment(_ comment: Comment) async throws {
        try await client.from("comments").insert(CommentRow(comment)).execute()
    }

    func recordReaction(_ emoji: String, from personID: UUID) async throws {
        try await client.from("reactions")
            .insert(ReactionRow(pairingID: pairingID, senderID: personID, emoji: emoji))
            .execute()
    }

    // MARK: Live

    func partnerCheckIns() -> AsyncStream<CheckIn> {
        AsyncStream { continuation in
            self.checkInContinuation = continuation
        }
    }

    func otherChanges() -> AsyncStream<Void> {
        AsyncStream { continuation in
            self.changesContinuation = continuation
        }
    }

    /// One channel per pairing carrying three feeds: check-ins, comments, and the partner joining.
    private func startRealtimeIfNeeded() {
        guard channel == nil else { return }
        let channel = client.channel("pairing-\(pairingID.uuidString.lowercased())")
        self.channel = channel
        let filter = RealtimePostgresFilter.eq("pairing_id", value: pairingID.uuidString.lowercased())

        let checkIns = channel.postgresChange(InsertAction.self, table: "checkins", filter: filter)
        let comments = channel.postgresChange(InsertAction.self, table: "comments", filter: filter)
        let members = channel.postgresChange(InsertAction.self, table: "pairing_members", filter: filter)

        Task { [weak self] in
            for await action in checkIns {
                guard let self else { return }
                guard
                    let row = CheckInRow(record: action.record),
                    row.userID != self.me.id,
                    let checkIn = row.model
                else { continue }
                await self.downloadMissingProofs(for: [checkIn])
                self.checkInContinuation?.yield(checkIn)
            }
        }
        Task { [weak self] in
            for await _ in comments { self?.changesContinuation?.yield() }
        }
        Task { [weak self] in
            for await _ in members { self?.changesContinuation?.yield() }
        }
        Task { try? await channel.subscribeWithError() }
    }

    func stop() {
        checkInContinuation?.finish()
        changesContinuation?.finish()
        if let channel {
            Task { await channel.unsubscribe() }
        }
        channel = nil
    }

    // MARK: Photos

    private func downloadMissingProofs(for checkIns: [CheckIn]) async {
        let missing = checkIns.compactMap { checkIn -> (String, String)? in
            guard let proofID = checkIn.proofID, !ProofStore.shared.hasLocal(proofID) else { return nil }
            return (proofID, Cloud.proofPath(pairingID: pairingID, userID: checkIn.personID, proofID: proofID))
        }
        guard !missing.isEmpty else { return }

        let storage = client.storage.from(Cloud.proofsBucket)
        let downloaded = await withTaskGroup(of: (String, Data?).self) { group in
            for (proofID, path) in missing {
                group.addTask { (proofID, try? await storage.download(path: path)) }
            }
            var results: [(String, Data)] = []
            for await (proofID, data) in group {
                if let data { results.append((proofID, data)) }
            }
            return results
        }
        for (proofID, data) in downloaded {
            ProofStore.shared.storeDownloaded(data, id: proofID)
        }
    }
}

// MARK: - Account-level calls

/// Things that are about the user rather than one pairing: which pairings they are in, creating
/// one, joining one by code, leaving one.
@MainActor
enum LiveDirectory {
    private struct CreateParams: Encodable, Sendable {
        let p_goal: String
        let p_time_zone: String
        let p_stake: String?
    }

    private struct JoinParams: Encodable, Sendable {
        let p_code: String
    }

    static func myPairingIDs(client: SupabaseClient, userID: UUID) async throws -> [UUID] {
        struct Row: Decodable { let pairing_id: UUID }
        let rows: [Row] = try await client.from("pairing_members")
            .select("pairing_id")
            .eq("user_id", value: userID.uuidString)
            .order("joined_at")
            .execute().value
        return rows.map(\.pairing_id)
    }

    static func createPairing(client: SupabaseClient, goal: String, stake: String? = nil) async throws -> PairingRow {
        try await client.rpc(
            "create_pairing",
            params: CreateParams(p_goal: goal, p_time_zone: TimeZone.current.identifier, p_stake: stake)
        )
        .execute().value
    }

    static func joinPairing(client: SupabaseClient, code: String) async throws -> UUID {
        try await client.rpc("join_pairing", params: JoinParams(p_code: code)).execute().value
    }

    static func leavePairing(client: SupabaseClient, pairingID: UUID, userID: UUID) async throws {
        try await client.from("pairing_members")
            .delete()
            .eq("pairing_id", value: pairingID.uuidString)
            .eq("user_id", value: userID.uuidString)
            .execute()
    }

    /// Turns Postgres' raised exceptions into the sentence the SQL function wrote.
    static func message(for error: Error) -> String {
        if let postgrest = error as? PostgrestError {
            return postgrest.message
        }
        return "Something went wrong. Check your connection and try again."
    }
}
