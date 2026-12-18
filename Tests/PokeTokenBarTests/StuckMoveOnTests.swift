import SwiftUI
import XCTest
@testable import PokeTokenBar

/// A raised Pokémon whose full XP waits on the player moves on after 30 unseen minutes.
final class StuckMoveOnTests: StoredLineHarness {
    static let munchID = "munch"
    static let nearID = "near"
    static let farID = "far"

    func fullXP(_ mon: MonState) -> Int { mon.phaseThreshold }

    func munchlax(short: Int = 0) -> MonState {
        var mon = storedMon(Self.munchID, path: [446, 143])
        mon.usedAtStage = fullXP(mon) - short
        return mon
    }

    func stuckState(short: Int = 0) -> CompanionState {
        var state = baseState()
        state.active = munchlax(short: short)
        return state
    }

    func addCandidates(to state: inout CompanionState) {
        var near = storedMon(Self.nearID, path: [4, 5, 6], seed: 31)
        near.usedAtStage = fullXP(near) - 100
        store(near, in: &state, inParty: false)
        store(storedMon(Self.farID, path: [704, 705, 706], seed: 32), in: &state, inParty: false)
    }

    func loadedStore(_ state: CompanionState) async throws -> CompanionStore {
        let store = try makeStore(state)
        feed(store, 0)
        try await waitUntil("the raised line to load") { store.currentLine != nil }
        return store
    }

    func waitOutTheDelay(_ store: CompanionStore) {
        store.checkEvolutionGate()
        now += CompanionStore.stuckMoveOnDelay
        store.checkEvolutionGate()
    }

    func testAPetsStuckLineGoesToTheBoxAndAnEggStartsAfterThirtyUnseenMinutesWhenNoOneElseNeedsXP() async throws {
        let store = try await loadedStore(stuckState())
        store.checkEvolutionGate()
        XCTAssertEqual(store.state.stuckWatch?.id, Self.munchID)
        now += CompanionStore.stuckMoveOnDelay - 1
        store.checkEvolutionGate()
        XCTAssertEqual(store.state.active?.profile?.instanceID, Self.munchID, "not before 30 minutes")

        now += 1
        store.checkEvolutionGate()
        XCTAssertTrue(store.isEgg)
        XCTAssertNil(store.state.stuckWatch)
        let stored = try storedMon(store, Self.munchID)
        XCTAssertEqual(stored.usedAtStage, fullXP(stored), "its progress goes along")
        XCTAssertEqual(Array(store.state.party.dropFirst()), [Self.munchID])
    }

    func testOpeningThePopoverRestartsTheWaitAndNothingMovesWhileItIsOpen() async throws {
        let store = try await loadedStore(stuckState())
        store.checkEvolutionGate()
        now += 10 * 60
        XCTAssertEqual(store.moveOnStatus?.minutes, 20)
        XCTAssertEqual(store.moveOnStatus?.next, .egg)

        store.setAttended(true)
        XCTAssertEqual(store.moveOnStatus?.minutes, 30)
        now += CompanionStore.stuckMoveOnDelay * 2
        store.checkEvolutionGate()
        XCTAssertEqual(store.state.active?.profile?.instanceID, Self.munchID, "open popover")

        store.setAttended(false)
        now += CompanionStore.stuckMoveOnDelay - 60
        store.checkEvolutionGate()
        XCTAssertEqual(store.state.active?.profile?.instanceID, Self.munchID, "the wait restarted on close")
        now += 60
        store.checkEvolutionGate()
        XCTAssertTrue(store.isEgg)
    }

    func testAStepThatOnlyWaitsForTheClockNeverMovesOn() async throws {
        var state = baseState()
        var riolu = storedMon("riolu", path: [447, 448])
        riolu.usedAtStage = fullXP(riolu)
        riolu.evolution.pets = 30
        state.active = riolu
        let night = DayPeriod.at(now) == .night ? now : now + DayPeriod.length
        now = night
        let store = try await loadedStore(state)
        store.checkEvolutionGate()
        now += 6 * DayPeriod.length
        XCTAssertEqual(DayPeriod.at(now), .night)
        store.checkEvolutionGate()
        XCTAssertEqual(store.state.active?.profile?.instanceID, "riolu")
        XCTAssertNil(store.state.stuckWatch)
        XCTAssertNil(store.moveOnStatus)
    }

    func testKeepWaitingFromTheControlAPIStopsTheCountdown() async throws {
        let store = try await loadedStore(stuckState())
        store.checkEvolutionGate()
        XCTAssertNotNil(store.moveOnStatus)
        let kept = try await postControlAction(store, "keep_waiting")
        XCTAssertEqual(kept.status, 200)
        XCTAssertEqual(store.state.keepWaiting, [Self.munchID: 446])
        XCTAssertNil(store.moveOnStatus)
        let again = try await postControlAction(store, "keep_waiting")
        XCTAssertEqual(again.status, 422)
    }

    func testKeepWaitingStopsItForThatPokemon() async throws {
        let store = try await loadedStore(stuckState())
        store.checkEvolutionGate()
        store.keepWaitingOnStuck()
        XCTAssertEqual(store.state.keepWaiting, [Self.munchID: 446])
        XCTAssertNil(store.moveOnStatus)
        waitOutTheDelay(store)
        XCTAssertEqual(store.state.active?.profile?.instanceID, Self.munchID)
        XCTAssertNil(store.state.stuckWatch)
    }

    func testTheSettingOffStopsItAndIsRemembered() async throws {
        let store = try await loadedStore(stuckState())
        store.checkEvolutionGate()
        store.autoMoveOn = false
        XCTAssertEqual(store.defaults.object(forKey: CompanionStore.autoMoveOnKey) as? Bool, false)
        waitOutTheDelay(store)
        XCTAssertEqual(store.state.active?.profile?.instanceID, Self.munchID)
        XCTAssertNil(store.state.stuckWatch)
    }

    func testAPokemonShortOfXPNeverMovesOn() async throws {
        let store = try await loadedStore(stuckState(short: 1))
        waitOutTheDelay(store)
        XCTAssertEqual(store.state.active?.profile?.instanceID, Self.munchID)
        XCTAssertNil(store.state.stuckWatch)
    }

    func testAStuckRaisedGraduateGoesBackToTheGraduatesAndTheParkedLineResumes() async throws {
        var state = baseState()
        state.dex.append(graduate("munch-grad", species: 446, seed: 41, caught: 4_000))
        state.raisedEntryID = "munch-grad"
        state.parkedSpentTokens = 0
        let store = try makeStore(state)
        await store.checkRaisedGraduateEvolution()
        let parked = try XCTUnwrap(store.parkedLineName)
        XCTAssertEqual(store.moveOnStatus?.next, .resume(parked))
        waitOutTheDelay(store)
        XCTAssertNil(store.state.raisedEntryID)
        XCTAssertEqual(store.state.active?.profile?.instanceID, Self.lineID)
        XCTAssertTrue(store.state.dex.contains { $0.id == "munch-grad" && !$0.isReleased })
        XCTAssertEqual(store.state.party, [Self.lineID, "munch-grad"])
    }

    func testTheClosestStoredCandidateIsRaised() async throws {
        var state = stuckState()
        addCandidates(to: &state)
        let store = try await loadedStore(state)
        XCTAssertEqual(store.moveOnStatus?.next, .raise(store.candidateName(Self.nearID)))
        waitOutTheDelay(store)
        XCTAssertEqual(store.state.active?.profile?.instanceID, Self.nearID)
        XCTAssertNotNil(store.state.storedLines[Self.munchID])
        XCTAssertEqual(Array(store.state.party.dropFirst()), [Self.munchID])
    }

    func testTheWatchAndKeepWaitingSurviveARoundTripAndOldOrBrokenSavesDecode() throws {
        var state = stuckState()
        state.stuckWatch = StuckWatch(id: Self.munchID, since: now)
        state.keepWaiting = ["other": 4]
        let data = try JSONEncoder().encode(state)
        let roundTrip = try JSONDecoder().decode(CompanionState.self, from: data)
        XCTAssertEqual(roundTrip.stuckWatch, state.stuckWatch)
        XCTAssertEqual(roundTrip.keepWaiting, ["other": 4])

        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        json["stuckWatch"] = nil
        json["keepWaiting"] = nil
        let old = try JSONDecoder().decode(CompanionState.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(old.stuckWatch)
        XCTAssertEqual(old.keepWaiting, [:])
        XCTAssertEqual(old.active?.profile?.instanceID, Self.munchID)

        json["stuckWatch"] = 7
        json["keepWaiting"] = "x"
        let broken = try JSONDecoder().decode(CompanionState.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(broken.stuckWatch)
        XCTAssertEqual(broken.keepWaiting, [:])
        XCTAssertEqual(broken.active?.profile?.instanceID, Self.munchID)
    }
}

final class MoveOnCandidateTests: XCTestCase {
    func testTheLeastXPLeftWinsThenTheOneBoxedLongest() {
        let old = Date(timeIntervalSince1970: 1_000)
        let new = Date(timeIntervalSince1970: 2_000)
        let candidates = [
            MoveOnCandidate(id: "done", xpLeft: 0, boxedAt: old),
            MoveOnCandidate(id: "far", xpLeft: 500, boxedAt: old),
            MoveOnCandidate(id: "near-new", xpLeft: 100, boxedAt: new),
            MoveOnCandidate(id: "near-old", xpLeft: 100, boxedAt: old),
        ]
        XCTAssertEqual(CompanionStore.closestCandidate(candidates)?.id, "near-old")
        XCTAssertEqual(CompanionStore.closestCandidate(candidates, excluding: ["near-old"])?.id, "near-new")
        XCTAssertEqual(CompanionStore.closestCandidate(candidates, excluding: ["near-old", "near-new"])?.id, "far")
        XCTAssertNil(CompanionStore.closestCandidate(Array(candidates.prefix(1))), "nothing left to earn")
    }

    func testOnlyAStepThePlayerMustActOnWaits() {
        var ctx = EvolutionContext()
        ctx.stageThreshold = 100
        ctx.stageXP = 100
        let pets = EvolutionRule(species: 143, covers: [], original: [], paths: [[.pets(30)]])
        let rain = EvolutionRule(species: 706, covers: [], original: [], paths: [[.tokenRain], [.longStage(percent: 200)]])
        let dusk = EvolutionRule(species: 448, covers: [], original: [], paths: [[.pets(30), .time(.day)]])
        ctx.period = .night
        XCTAssertTrue(pets.waitsOnPlayer(in: ctx))
        XCTAssertFalse(rain.waitsOnPlayer(in: ctx))
        XCTAssertEqual(rain.stageXPLeft(in: ctx), 100)
        XCTAssertTrue(dusk.waitsOnPlayer(in: ctx), "pets unmet")
        ctx.progress.pets = 30
        XCTAssertFalse(dusk.waitsOnPlayer(in: ctx), "only the clock is left")
    }
}

@MainActor
final class MoveOnCountdownLayoutTests: XCTestCase {
    func testTheCountdownLineIsNeverTruncatedInEveryLanguage() {
        for language in AppLanguage.allCases {
            let l = L(language)
            let needs = [EvolutionRequirement.pets(30), .holds(.kingsRock)]
                .map { l.evolutionRequirementText($0, speciesName: { _ in "Fletchinder" }) }
                .joined(separator: " + ")
            let text = l.moveOnCountdown(needs, minutes: 30, next: .raise("Fletchinder"), toGraduates: true)
            let button = LayoutMeasure.size(Button(l.keepWaiting) {}.buttonStyle(.bordered).controlSize(.mini).fixedSize())
            for width: CGFloat in [180, 240, PopoverMetrics.contentWidth] {
                let textWidth = width - button.width - 6 - 4
                let wrapped = LayoutMeasure.size(Text(text).font(.caption2), width: textWidth).height
                let row = LayoutMeasure.size(MoveOnCountdownRow(text: text, keepWaiting: l.keepWaiting) {}, width: width)
                XCTAssertGreaterThanOrEqual(row.height, wrapped - 0.5, "\(language) at \(width)pt")
                XCTAssertLessThanOrEqual(row.width, width + 0.5, "\(language) at \(width)pt")
            }
        }
    }
}
