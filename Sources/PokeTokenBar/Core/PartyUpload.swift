import Foundation
import Observation

/// One party slot in the YPoke bot's `POST /v1/party` body (`bot/API.md`).
struct PartyMember: Encodable, Equatable, Sendable {
    var pokemonID: Int
    let level: Int
    let shiny: Bool
    let ivs: PokemonIVs?
    /// PokéAPI move ids; nil lets the bot pick the 4 most recently learned.
    var moves: [Int]? = nil
    /// True only for the loaner sent before the first hatch; the bot then sets its level. Nil is left out of the JSON.
    var rental: Bool? = nil
    /// Lowercase `PokemonNature` name; nil is left out of the JSON and the bot treats it as neutral.
    var nature: String? = nil
    /// PokéAPI ability name of the individual (`"huge-power"`); nil is left out of the JSON and the bot gives it none.
    var ability: String? = nil
    /// `ItemKind.heldItemSlug` of the item it holds; nil is left out of the JSON.
    var heldItem: String? = nil
    /// True when a Mirror Herb was used on it, so the bot accepts its attacking egg moves; nil is left out of the JSON.
    var mirrorHerb: Bool? = nil
    /// The individual's instance id, so Slack can name it in a `lineup` op; nil for a rental.
    var id: String? = nil
    /// The inventory key and Korean name of the item it holds.
    var itemKey: String? = nil
    var itemName: String? = nil
    /// The entries of `moves` that are TM moves.
    var machine: [Int]? = nil
    /// What Slack's `/트레이닝` needs to check a `train` op the way the app will (`bot/API.md` "The `train` op").
    var abilitySlot: Int? = nil
    var abilityHidden: Bool? = nil
    var eggMoves: Bool? = nil
    var form: String? = nil
    /// The inventory key of the item that switches its forms; the form fields below are set only with it.
    var formTool: String? = nil
    var ownAbility: String? = nil
    var forms: [RemoteFormOption]? = nil
    var evolution: RemoteEvolution? = nil
}

/// An evolution the player can start by hand now: `item` is the inventory key it spends, `heldItem` the slug of the
/// held item the step uses up.
struct RemoteEvolution: Encodable, Equatable, Sendable {
    let item: String
    let pokemonID: Int
    var heldItem: String? = nil
}

/// A form a form-tool species can switch to. `ability` is the form's fixed ability; nil keeps the individual's own.
/// `tools` are the inventory keys this form takes when the species has several tools; nil means `formTool`.
struct RemoteFormOption: Encodable, Equatable, Sendable {
    let form: String
    let pokemonID: Int
    var ability: String? = nil
    var tools: [String]? = nil
}

struct PartyPayload: Encodable, Equatable, Sendable {
    let appVersion: String?
    let party: [PartyMember]
    var dex: DexSummary? = nil
    /// `1` from an app that applies remote ops; the fields below go with it (`bot/API.md` "Remote ops").
    var remoteOps: Int? = nil
    var appliedOpID: Int? = nil
    var bag: [RemoteBagLine]? = nil
    var shop: [RemoteShopLine]? = nil
    var remoteOpsKinds: [String]? = nil
    var opsEpoch: String? = nil

    init(appVersion: String?, party: [PartyMember], dex: DexSummary? = nil) {
        self.appVersion = appVersion
        self.party = party
        self.dex = dex
    }

    init(appVersion: String?, party: [PartyMember], dex: DexSummary?, appliedOpID: Int, snapshot: RemoteSnapshot,
         kinds: [String] = [], epoch: String? = nil) {
        self.init(appVersion: appVersion, party: party, dex: dex)
        remoteOps = 1
        self.appliedOpID = appliedOpID
        bag = snapshot.bag
        shop = snapshot.shop
        remoteOpsKinds = kinds
        opsEpoch = epoch
    }

    /// `tradePool` is added after the snake-case pass, which would rename the keys inside its entries. `wallet` is
    /// added here too, so a body without it can serve as the resend key while the wallet ticks up.
    func encoded(tradePool: [TradePoolEntry]? = nil, wallet: Int? = nil) throws -> Data {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.outputFormatting = .sortedKeys
        let base = try encoder.encode(self)
        guard tradePool != nil || wallet != nil else { return base }
        var object = try JSONSerialization.jsonObject(with: base) as? [String: Any] ?? [:]
        if let tradePool {
            object["trade_pool"] = try JSONSerialization.jsonObject(with: TradePool.encode(tradePool))
        }
        if let wallet { object["wallet"] = wallet }
        return try JSONSerialization.data(withJSONObject: object, options: .sortedKeys)
    }
}

enum PartyBuilder {
    /// The Pokémon being raised now, sent when no battle entry is chosen; an egg has none.
    static func party(from state: CompanionState) -> [PartyMember] {
        if let graduate = state.raisedEntry {
            let raised = member(speciesID: graduate.finalID, form: graduate.form, shiny: graduate.isShiny,
                                profile: graduate.profile, nature: graduate.nature)
            return isAcceptedPokemonID(raised.pokemonID) ? [raised] : []
        }
        guard let active = state.active else { return [] }
        let raised = member(speciesID: active.currentID, form: active.form,
                            shiny: active.displaysShiny, profile: active.profile, nature: active.nature)
        return isAcceptedPokemonID(raised.pokemonID) ? [raised] : []
    }

    static func member(speciesID: Int, form: PokemonForm?, shiny: Bool, profile: PokemonProfile?,
                       nature: PokemonNature? = nil, heldItem: String? = nil) -> PartyMember {
        let variety = PokemonForm.varietyID(speciesID: speciesID, form: form, gender: profile?.gender)
        return PartyMember(pokemonID: variety ?? speciesID,
                           level: min(100, max(1, profile?.level ?? 1)),
                           shiny: shiny,
                           ivs: profile?.ivs,
                           nature: nature?.rawValue,
                           ability: profile.flatMap { FormBattleData.abilityName(speciesID: speciesID, form: form, profile: $0) },
                           heldItem: heldItem,
                           mirrorHerb: profile?.mirrorHerb == true ? true : nil)
    }

    static func isAcceptedPokemonID(_ id: Int) -> Bool {
        (1...1025).contains(id) || (10001...10999).contains(id)
    }
}

/// `poketokenbar://ypoke-register?token=…&server=…`, the link the bot DMs on `/포켓몬연결`.
struct PartyRegistrationLink: Sendable {
    static let host = "ypoke-register"

    let token: String
    /// Nil when the link has no valid `server`; the app then keeps the server it has.
    let server: String?

    init?(url: URL) {
        guard url.scheme?.lowercased() == AgentActivityEvent.scheme,
              url.host?.lowercased() == Self.host,
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let token = items.first(where: { $0.name == "token" })?.value.flatMap(PartyTokenStore.normalize)
        else { return nil }
        self.token = token
        server = items.first(where: { $0.name == "server" })?.value
            .flatMap { PartyUploader.baseURL($0) != nil ? $0.trimmingCharacters(in: .whitespacesAndNewlines) : nil }
    }
}

/// Upload token file, owner-only (0600). Not an app-owned Keychain item: those prompt after every
/// re-sign (see `SessionKeyStore`).
struct PartyTokenStore: Sendable {
    let fileURL: URL

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? AppStatePaths.directory().appendingPathComponent("party-upload-token")
    }

    func load() -> String? {
        guard let data = try? Data(contentsOf: fileURL),
              let token = String(data: data, encoding: .utf8), !token.isEmpty
        else { return nil }
        return token
    }

    func save(_ token: String) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: fileURL)
        FileManager.default.createFile(
            atPath: fileURL.path, contents: nil,
            attributes: [.posixPermissions: NSNumber(value: Int16(0o600))])
        try Data(token.utf8).write(to: fileURL, options: .atomic)
        try? FileManager.default.setAttributes(
            [.posixPermissions: NSNumber(value: Int16(0o600))], ofItemAtPath: fileURL.path)
    }

    func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }

    static func normalize(_ raw: String) -> String? {
        let token = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty, token.count <= 512,
              !token.unicodeScalars.contains(where: {
                  CharacterSet.controlCharacters.contains($0) || CharacterSet.whitespaces.contains($0)
              })
        else { return nil }
        return token
    }
}

/// Posts the party to the YPoke bot while a token is set. Every failure is silent; the bot keeps the last party.
@MainActor
@Observable
final class PartyUploader {
    static let serverURLDefaultsKey = "partyUploadServerURL"
    static let lastSuccessDefaultsKey = "partyUploadLastSuccessAt"
    static let battleInfoDefaultsKey = "partyUploadBattleInfo"
    static let checkInterval: TimeInterval = 60
    nonisolated static let resendInterval: TimeInterval = 300

    typealias Send = @Sendable (URLRequest) async throws -> Int
    typealias Exchange = @Sendable (URLRequest) async throws -> (Data, Int)
    typealias Fetch = @Sendable (URLRequest) async throws -> (Data, Int)

    private(set) var hasToken: Bool
    private(set) var lastSuccessAt: Date? {
        didSet { defaults.set(lastSuccessAt, forKey: Self.lastSuccessDefaultsKey) }
    }
    /// The latest attempt got no answer or an error other than 401; cleared by the next success.
    private(set) var lastAttemptFailed = false
    private(set) var tokenRejected = false
    /// The recent battles and coworkers from the last upload reply that carried them; kept across restarts.
    private(set) var battleInfo: BattleInfo? {
        didSet { defaults.set(battleInfo.flatMap { try? $0.encoded() }, forKey: Self.battleInfoDefaultsKey) }
    }
    var serverURL: String {
        didSet {
            defaults.set(serverURL, forKey: Self.serverURLDefaultsKey)
            resetThrottle()
        }
    }

    @ObservationIgnored private let tokenStore: PartyTokenStore
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let exchange: Exchange
    @ObservationIgnored private let fetch: Fetch
    @ObservationIgnored private let appVersion: String?
    @ObservationIgnored private let partySource: @MainActor () -> [PartyMember]
    @ObservationIgnored private let dexSource: @MainActor () -> DexSummary?
    @ObservationIgnored private let trades: TradeSync?
    @ObservationIgnored private var tradesUnsupported = false
    @ObservationIgnored private let remoteOps: RemoteOpsSync?
    @ObservationIgnored private var opsUnsupported = false
    /// The `applied_op_id` of the last upload the bot took; results up to it are safe to acknowledge.
    @ObservationIgnored private var uploadedAppliedOpID: Int?
    @ObservationIgnored private var learnableCache: [String: LearnableMoves] = [:]
    @ObservationIgnored var onBattleInfo: (@MainActor (BattleInfo) -> Void)?
    @ObservationIgnored private var lastAttemptAt: Date?
    @ObservationIgnored private var lastAttemptBody: Data?
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private(set) var isSending = false

    init(tokenStore: PartyTokenStore = PartyTokenStore(),
         defaults: UserDefaults = .standard,
         appVersion: String? = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
         exchange: @escaping Exchange = PartyUploader.urlSessionExchange,
         fetch: @escaping Fetch = PartyUploader.urlSessionFetch,
         partySource: @escaping @MainActor () -> [PartyMember],
         dexSource: @escaping @MainActor () -> DexSummary? = { nil },
         trades: TradeSync? = nil,
         remoteOps: RemoteOpsSync? = nil) {
        self.trades = trades
        self.remoteOps = remoteOps
        self.tokenStore = tokenStore
        self.defaults = defaults
        self.appVersion = appVersion
        self.exchange = exchange
        self.fetch = fetch
        self.partySource = partySource
        self.dexSource = dexSource
        hasToken = tokenStore.load() != nil
        serverURL = defaults.string(forKey: Self.serverURLDefaultsKey) ?? ""
        lastSuccessAt = hasToken ? defaults.object(forKey: Self.lastSuccessDefaultsKey) as? Date : nil
        battleInfo = hasToken ? defaults.data(forKey: Self.battleInfoDefaultsKey).flatMap(BattleInfo.decode) : nil
    }

    /// For a sender that reports only the status code and has no reply body to read.
    convenience init(tokenStore: PartyTokenStore = PartyTokenStore(),
                     defaults: UserDefaults = .standard,
                     appVersion: String? = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
                     send: @escaping Send,
                     fetch: @escaping Fetch = PartyUploader.urlSessionFetch,
                     partySource: @escaping @MainActor () -> [PartyMember]) {
        self.init(tokenStore: tokenStore, defaults: defaults, appVersion: appVersion,
                  exchange: { (Data(), try await send($0)) }, fetch: fetch, partySource: partySource)
    }

    var hasServer: Bool { Self.baseURL(serverURL) != nil }

    /// The server and token the gym calls need; nil until the bot link is set.
    var gymLink: GymService.Link? {
        guard hasServer, let token = tokenStore.load() else { return nil }
        return GymService.Link(server: serverURL, token: token)
    }

    func register(_ link: PartyRegistrationLink) -> Bool {
        guard saveToken(link.token) else { return false }
        if let server = link.server { serverURL = server }
        return true
    }

    func start() {
        guard loop == nil else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.tick()
                try? await Task.sleep(nanoseconds: UInt64(Self.checkInterval * 1_000_000_000))
            }
        }
    }

    /// False when the token is invalid; the stored token is left as it was.
    @discardableResult
    func saveToken(_ raw: String) -> Bool {
        guard let token = PartyTokenStore.normalize(raw), (try? tokenStore.save(token)) != nil else { return false }
        hasToken = true
        tokenRejected = false
        lastAttemptFailed = false
        lastSuccessAt = nil
        resetThrottle()
        return true
    }

    func clearToken() {
        tokenStore.clear()
        hasToken = false
        tokenRejected = false
        lastAttemptFailed = false
        lastSuccessAt = nil
        battleInfo = nil
        resetThrottle()
    }

    /// Remote ops are applied before the upload and acknowledged after it, so the bot never sees an op settled
    /// before it has a party that includes it.
    func tick(now: Date = Date()) async {
        guard let token = tokenStore.load() else { return }
        await applyRemoteOps(token: token)
        await uploadParty(token: token, now: now)
        await acknowledgeRemoteOps(token: token)
        await syncTrades(token: token)
    }

    /// A bot without remote ops answers 404 and is left alone until the token or server changes.
    private func applyRemoteOps(token: String) async {
        guard let remoteOps, !tokenRejected, !opsUnsupported,
              let request = Self.get(serverURL: serverURL, token: token, path: "v1/ops"),
              let (data, status) = try? await fetch(request)
        else { return }
        if status == 404 { opsUnsupported = true }
        guard status == 200 else { return }
        if let epoch = RemoteOp.epoch(of: data) { remoteOps.adoptEpoch(epoch) }
        guard let ops = RemoteOp.decodeList(data), !ops.isEmpty else { return }
        await remoteOps.prepare(ops)
        await remoteOps.apply(ops)
    }

    private func uploadParty(token: String, now: Date) async {
        let evolutions = remoteOps?.evolutions() ?? [:]
        let party = partySource().map { Self.adding(evolutions, to: $0) }
        guard !party.isEmpty else { return }
        let appliedOpID = remoteOps?.lastID()
        let snapshot = remoteOps?.snapshot()
        let payload = if let remoteOps, let appliedOpID, let snapshot {
            PartyPayload(appVersion: appVersion, party: party, dex: dexSource(), appliedOpID: appliedOpID,
                         snapshot: snapshot, kinds: remoteOps.kinds, epoch: remoteOps.epoch())
        } else {
            PartyPayload(appVersion: appVersion, party: party, dex: dexSource())
        }
        let pool = trades?.pool().map { entry in
            var entry = entry
            entry.member = entry.member.map { Self.adding(evolutions, to: $0) }
            return entry
        }
        guard let key = try? payload.encoded(tradePool: pool),
              Self.shouldSend(body: key, lastBody: lastAttemptBody, lastAttemptAt: lastAttemptAt, now: now),
              let body = snapshot == nil ? key : try? payload.encoded(tradePool: pool, wallet: snapshot?.wallet),
              let request = Self.request(serverURL: serverURL, token: token, body: body)
        else { return }
        lastAttemptAt = now
        lastAttemptBody = key
        isSending = true
        defer { isSending = false }
        guard let (reply, status) = try? await exchange(request) else {
            lastAttemptFailed = true
            return
        }
        switch status {
        case 200:
            lastSuccessAt = now
            tokenRejected = false
            lastAttemptFailed = false
            uploadedAppliedOpID = appliedOpID
            if let info = BattleInfo.decode(reply) {
                battleInfo = info
                onBattleInfo?(info)
            }
        case 401: tokenRejected = true; lastAttemptFailed = false
        default: lastAttemptFailed = true
        }
    }

    /// Nil when there is no token or server, or the bot cannot answer. Answers are kept until the app quits.
    /// `egg` also lists the attacking egg moves (`egg=1`).
    func learnableMoves(pokemonID: Int, level: Int, egg: Bool = false) async -> LearnableMoves? {
        let key = "\(serverURL)|\(pokemonID)-\(level)\(egg ? "-egg" : "")"
        if let cached = learnableCache[key] { return cached }
        guard let token = tokenStore.load(),
              let request = Self.movesRequest(serverURL: serverURL, token: token, pokemonID: pokemonID, level: level,
                                              egg: egg),
              let (data, status) = try? await fetch(request), status == 200,
              let moves = try? LearnableMoves.decode(data)
        else { return nil }
        learnableCache[key] = moves
        return moves
    }

    /// A lost acknowledgement keeps the results, and the next sync sends them again; the bot ignores repeats.
    private func acknowledgeRemoteOps(token: String) async {
        guard let remoteOps, let uploadedAppliedOpID else { return }
        let ready = remoteOps.results().filter { $0.id <= uploadedAppliedOpID }
        guard !ready.isEmpty,
              let request = Self.post(serverURL: serverURL, token: token, path: "v1/ops/ack",
                                      body: Self.opsAckBody(ready)),
              let (_, status) = try? await fetch(request), status == 200
        else { return }
        remoteOps.acknowledged(ready.map(\.id))
    }

    nonisolated static func adding(_ evolutions: [String: RemoteEvolution], to member: PartyMember) -> PartyMember {
        guard let id = member.id, let evolution = evolutions[id] else { return member }
        var member = member
        member.evolution = evolution
        return member
    }

    nonisolated static func opsAckBody(_ results: [RemoteOpResult]) -> [String: Any] {
        ["applied": results.filter { $0.reason == nil }.map(\.id),
         "cancelled": results.compactMap { result in result.reason.map { ["id": result.id, "reason": $0] as [String: Any] } }]
    }

    /// Applies the trades the bot completed and acknowledges them. A bot without trades answers 404 and
    /// is left alone until the token or server changes.
    private func syncTrades(token: String) async {
        guard let trades, !tokenRejected, !tradesUnsupported,
              let request = Self.tradesRequest(serverURL: serverURL, token: token),
              let (data, status) = try? await fetch(request)
        else { return }
        if status == 404 { tradesUnsupported = true }
        guard status == 200 else { return }
        let reply = TradeSyncReply.decode(data)
        trades.setLocked(reply.lockedIDs)
        let deliveries = reply.deliveries
        guard !deliveries.isEmpty else { return }
        let settled = trades.apply(deliveries)
        guard !settled.isEmpty,
              let ack = Self.ackRequest(serverURL: serverURL, token: token, tradeIDs: settled) else { return }
        _ = try? await fetch(ack)   // A lost acknowledgement only makes the bot send it again; the store skips it.
    }

    /// Nil when the bot cannot be reached or is too old to trade.
    func coworkers() async -> [TradeCoworker]? {
        guard let token = tokenStore.load(),
              let request = Self.coworkersRequest(serverURL: serverURL, token: token),
              let (data, status) = try? await fetch(request), status == 200
        else { return nil }
        struct Reply: Decodable { let coworkers: [TradeCoworker] }
        return (try? JSONDecoder().decode(Reply.self, from: data))?.coworkers
    }

    enum TradeProposal: Equatable, Sendable {
        case sent
        /// The bot said no; the text is its short reason.
        case refused(String)
        case failed
    }

    /// Uploads the current pool first, so the offer is checked against what the app holds now.
    func proposeTrade(to coworkerID: String, give individualID: String) async -> TradeProposal {
        guard let token = tokenStore.load() else { return .failed }
        resetThrottle()
        await uploadParty(token: token, now: Date())
        guard let request = Self.proposeRequest(serverURL: serverURL, token: token, to: coworkerID, give: individualID),
              let (data, status) = try? await fetch(request)
        else { return .failed }
        if status == 200 {
            trades?.lock(individualID)
            return .sent
        }
        struct Refusal: Decodable { let message: String? }
        if status == 400, let message = (try? JSONDecoder().decode(Refusal.self, from: data))?.message, !message.isEmpty {
            return .refused(message)
        }
        return .failed
    }

    /// Nil when the bot cannot be reached. A 404 (no battle channel, or a bot without the feature) is `.unavailable`.
    func miracleStatus() async -> MiracleStatus? {
        guard let token = tokenStore.load(),
              let request = Self.get(serverURL: serverURL, token: token, path: "v1/miracle"),
              let (data, status) = try? await fetch(request)
        else { return nil }
        if status == 404 { return .unavailable }
        guard status == 200, let reply = try? JSONDecoder().decode(MiracleReply.self, from: data) else { return nil }
        return reply.offer.map(MiracleStatus.open) ?? .nothingListed
    }

    /// Uploads the current pool first, so the offer is checked against what the app holds now.
    func postMiracle(give individualID: String) async -> MiraclePost {
        guard let token = tokenStore.load() else { return .failed }
        resetThrottle()
        await uploadParty(token: token, now: Date())
        guard let request = Self.post(serverURL: serverURL, token: token, path: "v1/miracle",
                                      body: ["give": individualID]),
              let (data, status) = try? await fetch(request)
        else { return .failed }
        switch status {
        case 200:
            guard let offer = (try? JSONDecoder().decode(MiracleReply.self, from: data))?.offer else { return .failed }
            trades?.lock(individualID)
            return .posted(offer)
        case 404: return .unavailable
        case 400:
            struct Refusal: Decodable { let message: String? }
            guard let message = (try? JSONDecoder().decode(Refusal.self, from: data))?.message, !message.isEmpty
            else { return .failed }
            return .refused(message)
        default: return .failed
        }
    }

    /// True once the bot holds no open offer for this player (taken down now, or already gone). The trade lock
    /// set is refreshed right away so the held item frees up.
    func cancelMiracle() async -> Bool {
        guard let token = tokenStore.load(),
              let request = Self.post(serverURL: serverURL, token: token, path: "v1/miracle/cancel", body: [:]),
              let (_, status) = try? await fetch(request), status == 200 || status == 400
        else { return false }
        await syncTrades(token: token)
        return true
    }

    private func resetThrottle() {
        lastAttemptAt = nil
        lastAttemptBody = nil
        tradesUnsupported = false
        opsUnsupported = false
        uploadedAppliedOpID = nil
    }

    nonisolated static func shouldSend(body: Data, lastBody: Data?, lastAttemptAt: Date?, now: Date) -> Bool {
        guard let lastAttemptAt, body == lastBody else { return true }
        return now.timeIntervalSince(lastAttemptAt) >= resendInterval
    }

    nonisolated static func baseURL(_ serverURL: String) -> URL? {
        let trimmed = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let base = URL(string: trimmed), let scheme = base.scheme?.lowercased(),
              scheme == "http" || scheme == "https", base.host?.isEmpty == false
        else { return nil }
        return base
    }

    nonisolated static func request(serverURL: String, token: String, body: Data) -> URLRequest? {
        guard let base = baseURL(serverURL) else { return nil }
        var request = URLRequest(url: base.appending(path: "v1/party"), timeoutInterval: 5)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = body
        return request
    }

    nonisolated static func tradesRequest(serverURL: String, token: String) -> URLRequest? {
        get(serverURL: serverURL, token: token, path: "v1/trades")
    }

    nonisolated static func coworkersRequest(serverURL: String, token: String) -> URLRequest? {
        get(serverURL: serverURL, token: token, path: "v1/coworkers")
    }

    nonisolated static func ackRequest(serverURL: String, token: String, tradeIDs: [String]) -> URLRequest? {
        post(serverURL: serverURL, token: token, path: "v1/trades/ack", body: ["trade_ids": tradeIDs])
    }

    nonisolated static func proposeRequest(serverURL: String, token: String, to: String, give: String) -> URLRequest? {
        post(serverURL: serverURL, token: token, path: "v1/trades", body: ["to": to, "give": give])
    }

    private nonisolated static func get(serverURL: String, token: String, path: String) -> URLRequest? {
        guard let base = baseURL(serverURL) else { return nil }
        var request = URLRequest(url: base.appending(path: path), timeoutInterval: 5)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return request
    }

    private nonisolated static func post(serverURL: String, token: String, path: String,
                                         body: [String: Any]) -> URLRequest? {
        guard let base = baseURL(serverURL), let data = try? JSONSerialization.data(withJSONObject: body) else { return nil }
        var request = URLRequest(url: base.appending(path: path), timeoutInterval: 10)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = data
        return request
    }

    nonisolated static func movesRequest(serverURL: String, token: String, pokemonID: Int, level: Int,
                                         egg: Bool = false) -> URLRequest? {
        guard let base = baseURL(serverURL) else { return nil }
        let url = base.appending(path: "v1/moves").appending(queryItems: [
            URLQueryItem(name: "pokemon_id", value: String(pokemonID)),
            URLQueryItem(name: "level", value: String(level)),
            URLQueryItem(name: "machine", value: "1"),
            URLQueryItem(name: "status", value: "1"),
        ] + (egg ? [URLQueryItem(name: "egg", value: "1")] : []))
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return request
    }

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 5
        config.timeoutIntervalForResource = 5
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }()

    static let urlSessionExchange: Exchange = { request in
        let (data, response) = try await session.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    static let urlSessionFetch: Fetch = { request in
        let (data, response) = try await URLSession.shared.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }
}

/// `GET /v1/moves`: the attacking moves usable at a level, level-up ones oldest first, then egg ones (only with
/// `egg=1`), then machine (TM) ones, then the battle's status moves. A bot that predates status moves sends none.
struct LearnableMoves: Decodable, Equatable, Sendable {
    let moves: [LearnableMove]
    let `default`: [Int]

    var levelUpMoves: [LearnableMove] { moves.filter { !$0.isMachine && !$0.isEgg && !$0.isStatus } }
    var eggMoves: [LearnableMove] { moves.filter { $0.isEgg && !$0.isStatus } }
    var machineMoves: [LearnableMove] { moves.filter { $0.isMachine && !$0.isStatus } }
    var statusMoves: [LearnableMove] { moves.filter(\.isStatus) }

    static func decode(_ data: Data) throws -> LearnableMoves {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(LearnableMoves.self, from: data)
    }
}

struct LearnableMove: Decodable, Equatable, Sendable, Identifiable {
    let id: Int
    let name: String
    let type: String
    let power: Int
    let damageClass: String
    let accuracy: Int?
    let level: Int
    /// `"level"`, `"machine"` or `"egg"` (attacking ones only with `egg=1`); nil from bots that predate TM moves, where every move
    /// is a level-up move.
    var source: String? = nil
    /// The fields below are nil from bots older than yp8.
    var pp: Int? = nil
    var critRate: Int? = nil
    var ailment: String? = nil
    var ailmentChance: Int? = nil
    var statChanges: [StatChange]? = nil
    var statTarget: String? = nil
    var statChance: Int? = nil
    /// Nil from bots older than the status update; positive heals the user, negative is recoil (percent of damage).
    var drain: Int? = nil
    var minHits: Int? = nil
    var maxHits: Int? = nil

    /// "sun", "rain", … for the moves that set weather; nil otherwise.
    var weather: String? = nil

    var isMachine: Bool { source == "machine" }
    var isEgg: Bool { source == "egg" }
    var isWeather: Bool { weather != nil }
    var isStatus: Bool { damageClass == "status" && !isWeather }

    struct StatChange: Decodable, Equatable, Sendable {
        let stat: String
        let change: Int
    }
}
