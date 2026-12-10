import AppKit
import Observation

/// How the floating pet's party stands around the main pet. `rowMainLarge` is the layout from before presets.
enum FloatingPetPreset: String, CaseIterable, Codable, Sendable {
    case rowMainLarge, rowEqual, twoRows, mainOnly

    /// A friend's size before its own size step, as a share of the pet size.
    var friendScale: CGFloat { self == .rowEqual ? 1 : PetRowLayout.friendScale }
}

enum FloatingPetMemberSize: String, CaseIterable, Codable, Sendable {
    case small, normal, large

    var scale: CGFloat {
        switch self {
        case .small: 0.75
        case .normal: 1
        case .large: 1.3
        }
    }
}

/// One party member's floating settings, keyed by its party id so they follow it through reorder and the Box.
struct FloatingPetMemberPrefs: Codable, Equatable, Sendable {
    var hidden = false
    var size: FloatingPetMemberSize = .normal
    /// Where a dragged member stands: its origin from the main pet's origin, in pet sizes. Nil follows the preset.
    var position: CGPoint?

    var isDefault: Bool { self == FloatingPetMemberPrefs() }

    init(hidden: Bool = false, size: FloatingPetMemberSize = .normal, position: CGPoint? = nil) {
        self.hidden = hidden
        self.size = size
        self.position = position
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        hidden = (try? c.decodeIfPresent(Bool.self, forKey: .hidden)) ?? false
        size = (try? c.decodeIfPresent(FloatingPetMemberSize.self, forKey: .size)) ?? .normal
        position = try? c.decodeIfPresent(CGPoint.self, forKey: .position)
    }
}

/// The floating pet's layout on this Mac. A missing or unreadable value is the pre-preset layout.
struct FloatingPetLayoutPrefs: Codable, Equatable, Sendable {
    var preset: FloatingPetPreset = .rowMainLarge
    var members: [String: FloatingPetMemberPrefs] = [:]

    init(preset: FloatingPetPreset = .rowMainLarge, members: [String: FloatingPetMemberPrefs] = [:]) {
        self.preset = preset
        self.members = members
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        preset = (try? c.decodeIfPresent(FloatingPetPreset.self, forKey: .preset)) ?? .rowMainLarge
        members = ((try? c.decodeIfPresent([String: FloatingPetMemberPrefs].self, forKey: .members)) ?? [:])
            .filter { !$0.value.isDefault }
    }

    func member(_ id: String?) -> FloatingPetMemberPrefs {
        id.flatMap { members[$0] } ?? FloatingPetMemberPrefs()
    }
}

/// The one copy of the layout prefs for the app: Settings and the floating pet both read and write it.
@MainActor
@Observable
final class FloatingPetLayoutStore {
    static let shared = FloatingPetLayoutStore(defaults: .standard)
    static let defaultsKey = "floatingPetLayout"

    private(set) var prefs: FloatingPetLayoutPrefs
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        prefs = defaults.data(forKey: Self.defaultsKey)
            .flatMap { try? JSONDecoder().decode(FloatingPetLayoutPrefs.self, from: $0) } ?? FloatingPetLayoutPrefs()
    }

    /// A preset starts from its own arrangement: dragged positions go, hidden members and sizes stay.
    func setPreset(_ preset: FloatingPetPreset) {
        update {
            $0.preset = preset
            for id in $0.members.keys { $0.members[id]?.position = nil }
        }
    }

    func setHidden(_ id: String, _ hidden: Bool) { update { $0.members[id, default: .init()].hidden = hidden } }

    func setSize(_ id: String, _ size: FloatingPetMemberSize) { update { $0.members[id, default: .init()].size = size } }

    func setPosition(_ id: String, _ position: CGPoint?) {
        update { $0.members[id, default: .init()].position = position }
    }

    func showAll(_ ids: [String]) { update { for id in ids { $0.members[id]?.hidden = false } } }

    func resetPositions() { update { for id in $0.members.keys { $0.members[id]?.position = nil } } }

    /// Forgets members that no longer exist anywhere (released, traded away, another save imported).
    func forget(keeping exists: (String) -> Bool) {
        guard prefs.members.keys.contains(where: { !exists($0) }) else { return }
        update { $0.members = $0.members.filter { exists($0.key) } }
    }

    private func update(_ change: (inout FloatingPetLayoutPrefs) -> Void) {
        var next = prefs
        change(&next)
        next.members = next.members.filter { !$0.value.isDefault }
        guard next != prefs else { return }
        prefs = next
        if next == FloatingPetLayoutPrefs() {
            defaults.removeObject(forKey: Self.defaultsKey)
        } else if let data = try? JSONEncoder().encode(next) {
            defaults.set(data, forKey: Self.defaultsKey)
        }
    }
}

/// Where each shown party member stands, relative to the main pet's origin (y up). Slot 0 is the main pet,
/// slot `i + 1` the friend at `friendSubjects[i]`. Pure geometry.
struct FloatingPetArrangement: Equatable {
    struct Pet: Equatable {
        let slot: Int
        let frame: CGRect
    }

    /// Back to front.
    let pets: [Pet]
    /// Pet size after fitting the screen; the main pet's size before its own size step.
    let petSize: CGFloat

    var main: CGRect { pets.first { $0.slot == 0 }?.frame ?? CGRect(x: 0, y: 0, width: petSize, height: petSize) }

    func frame(slot: Int) -> CGRect? { pets.first { $0.slot == slot }?.frame }

    /// Slots left to right, for who faces whom.
    var order: [Int] { pets.sorted { ($0.frame.midX, $0.slot) < ($1.frame.midX, $1.slot) }.map(\.slot) }

    var petBounds: CGRect { pets.map(\.frame).reduce(main) { $0.union($1) } }

    /// The panel's content: every pet, plus the speech bubble's room over the main pet while it shows.
    func bounds(showingBubble: Bool) -> CGRect {
        guard showingBubble else { return petBounds }
        let main = main
        let bubble = CGRect(x: main.midX - FloatingPetController.bubbleMinWidth / 2, y: main.maxY,
                            width: FloatingPetController.bubbleMinWidth, height: FloatingPetController.bubbleHeadroom)
        return petBounds.union(bubble)
    }

    /// The main pet's origin from the panel's bottom-left corner.
    func mainInset(showingBubble: Bool) -> CGPoint {
        let b = bounds(showingBubble: showingBubble)
        return CGPoint(x: main.minX - b.minX, y: main.minY - b.minY)
    }

    /// The pet under `point` (from the main pet's origin, y up): the front-most box holding it, else the front-most
    /// pet standing on the ground whose column holds its x, else the main pet.
    func hit(_ point: CGPoint) -> PetRowLayout.Hit {
        let front = pets.reversed()
        let pet = front.first { $0.frame.contains(point) }
            ?? front.first { $0.frame.minY <= 0 && point.x >= $0.frame.minX && point.x < $0.frame.maxX }
        guard let pet, pet.slot > 0 else { return .main }
        return .friend(pet.slot - 1)
    }

    /// The pre-preset layout: friends split around the main pet.
    static func row(petSize: CGFloat, friendCount: Int, leftCount: Int) -> FloatingPetArrangement {
        make(prefs: FloatingPetLayoutPrefs(), mainID: nil, friendIDs: Array(repeating: nil, count: friendCount),
             petSize: petSize, leftCount: leftCount)
    }

    /// `friendIDs` are the friends' party ids in party order; a nil id has default settings.
    static func make(prefs: FloatingPetLayoutPrefs, mainID: String?, friendIDs: [String?], petSize: CGFloat,
                     leftCount: Int) -> FloatingPetArrangement {
        let preset = prefs.preset
        let mainSize = (petSize * prefs.member(mainID).size.scale).rounded()
        let main = Pet(slot: 0, frame: CGRect(x: 0, y: 0, width: mainSize, height: mainSize))
        guard preset != .mainOnly else { return FloatingPetArrangement(pets: [main], petSize: petSize) }

        func size(_ index: Int) -> CGFloat {
            (petSize * preset.friendScale * prefs.member(friendIDs[index]).size.scale).rounded()
        }
        let shown = friendIDs.indices.filter { !prefs.member(friendIDs[$0]).hidden }
        let moved = shown.compactMap { index in
            prefs.member(friendIDs[index]).position.map { position -> Pet in
                let s = size(index)
                return Pet(slot: index + 1, frame: CGRect(x: (position.x * petSize).rounded(),
                                                          y: (position.y * petSize).rounded(), width: s, height: s))
            }
        }
        let flowing = shown.filter { prefs.member(friendIDs[$0]).position == nil }
        let backCount = preset == .twoRows ? flowing.count / 2 : 0
        let front = Array(flowing.prefix(flowing.count - backCount))
        let back = Array(flowing.suffix(backCount))
        let left = preset == .twoRows ? (front.count + 1) / 2 : min(max(0, leftCount), front.count)
        let frontPets = rowPets(front, left: left, mainSize: mainSize, size: size)
        let backPets = backRow(back, over: main.frame, size: size)
        return FloatingPetArrangement(pets: backPets + frontPets + [main] + moved, petSize: petSize)
    }

    /// Friends `indices[0..<left]` stand left of the main pet, the rest right; each side's first stands nearest. A
    /// friend reaches into its nearer neighbour's box by `PetRowLayout.friendOverlapScale`. Back to front.
    private static func rowPets(_ indices: [Int], left: Int, mainSize: CGFloat,
                                size: (Int) -> CGFloat) -> [Pet] {
        var pets: [Pet] = []
        var edge: CGFloat = 0
        for index in indices.prefix(left) {
            let s = size(index)
            edge -= s - (s * PetRowLayout.friendOverlapScale).rounded()
            pets.append(Pet(slot: index + 1, frame: CGRect(x: edge, y: 0, width: s, height: s)))
        }
        edge = mainSize
        for index in indices.dropFirst(left) {
            let s = size(index)
            edge += s - (s * PetRowLayout.friendOverlapScale).rounded()
            pets.append(Pet(slot: index + 1, frame: CGRect(x: edge - s, y: 0, width: s, height: s)))
        }
        return pets.sorted { $0.slot > $1.slot }
    }

    /// The second row stands behind the main pet's head, centred on it.
    private static func backRow(_ indices: [Int], over main: CGRect, size: (Int) -> CGFloat) -> [Pet] {
        let slots = indices.map { size($0) - (size($0) * PetRowLayout.friendOverlapScale).rounded() }
        let width = slots.reduce(0, +) + (indices.last.map { (size($0) * PetRowLayout.friendOverlapScale).rounded() } ?? 0)
        var x = (main.midX - width / 2).rounded()
        let y = (main.height * 0.8).rounded()
        var pets: [Pet] = []
        for (index, slot) in zip(indices, slots) {
            pets.append(Pet(slot: index + 1, frame: CGRect(x: x, y: y, width: size(index), height: size(index))))
            x += slot
        }
        return pets.reversed()
    }

    /// Smallest pet size a screen squeeze goes down to.
    static let minimumPetSize: CGFloat = 16

    /// Fits the arrangement in `visibleFrame` (shrinking every pet if it is wider or taller) and moves `home` so every
    /// pet is on screen. The prefs are left alone; the panel saves the moved home once it lands there.
    static func placed(prefs: FloatingPetLayoutPrefs, mainID: String?, friendIDs: [String?], petSize: CGFloat,
                       leftCount: Int, home: CGPoint, visibleFrame: CGRect?) -> (arrangement: FloatingPetArrangement, home: CGPoint) {
        guard let visible = visibleFrame, visible.width > 0, visible.height > 0 else {
            return (make(prefs: prefs, mainID: mainID, friendIDs: friendIDs, petSize: petSize, leftCount: leftCount), home)
        }
        var arrangement = fitted(prefs: prefs, mainID: mainID, friendIDs: friendIDs, petSize: petSize,
                                 leftCount: leftCount, visible: visible)
        if !arrangement.fits(visible) {
            var flowing = prefs
            for id in flowing.members.keys { flowing.members[id]?.position = nil }
            arrangement = fitted(prefs: flowing, mainID: mainID, friendIDs: friendIDs, petSize: petSize,
                                 leftCount: leftCount, visible: visible)
        }
        let b = arrangement.petBounds
        func clamp(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat { max(low, min(value, max(low, high))) }
        let x = clamp(home.x, visible.minX - b.minX, visible.maxX - b.maxX)
        let y = clamp(home.y, visible.minY - b.minY, visible.maxY - b.maxY)
        return (arrangement, CGPoint(x: x, y: y))
    }

    /// Shrinks every pet until the arrangement fits `visible` or the pets reach `minimumPetSize`.
    private static func fitted(prefs: FloatingPetLayoutPrefs, mainID: String?, friendIDs: [String?], petSize: CGFloat,
                               leftCount: Int, visible: CGRect) -> FloatingPetArrangement {
        var size = petSize
        var arrangement = make(prefs: prefs, mainID: mainID, friendIDs: friendIDs, petSize: size, leftCount: leftCount)
        for _ in 0..<6 {
            guard !arrangement.fits(visible), size > minimumPetSize else { break }
            let b = arrangement.petBounds
            size = max(minimumPetSize, (size * min(visible.width / b.width, visible.height / b.height)).rounded(.down))
            arrangement = make(prefs: prefs, mainID: mainID, friendIDs: friendIDs, petSize: size, leftCount: leftCount)
        }
        return arrangement
    }

    func fits(_ visible: CGRect) -> Bool {
        petBounds.width <= visible.width && petBounds.height <= visible.height
    }

    /// How many flowing friends stand left: an even split, shifted only as far as the room on each side needs.
    static func leftCount(prefs: FloatingPetLayoutPrefs, flowingCount: Int, home: CGPoint, petSize: CGFloat,
                          visibleFrame: CGRect) -> Int {
        let friend = (petSize * prefs.preset.friendScale).rounded()
        let slot = max(1, friend - (friend * PetRowLayout.friendOverlapScale).rounded())
        let mainSize = (petSize * FloatingPetMemberSize.normal.scale).rounded()
        let leftRoom = Int(max(0, home.x - visibleFrame.minX) / slot)
        let rightRoom = Int(max(0, visibleFrame.maxX - home.x - mainSize) / slot)
        return PetRowLayout.leftCount(friendCount: flowingCount, leftRoom: leftRoom, rightRoom: rightRoom)
    }
}

/// The arrangement the controller placed, pushed into the SwiftUI pet so view and panel never disagree.
@MainActor
@Observable
final class FloatingPetArrangementModel {
    var arrangement: FloatingPetArrangement?
}
