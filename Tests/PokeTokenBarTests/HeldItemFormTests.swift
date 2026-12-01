import XCTest
@testable import PokeTokenBar

private struct HeldFormProvider: PokeProviding, PokemonDetailProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine { throw URLError(.notConnectedToInternet) }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
    func pokemonDetails(speciesID: Int) async throws -> PokemonDetails {
        try SpeciesFacts.details(speciesID)
    }
}

@MainActor
final class HeldItemFormTests: XCTestCase {
    private typealias Member = (id: String, species: Int, item: ItemKind?)

    // MARK: data/battle/items.json is the source

    func testEveryFormeItemInTheBotDataGivesTheSameSpeciesAndVariety() throws {
        var bound: Set<ItemKind> = []
        for (slug, args, effects) in try formeRows() where !effects.isDisjoint(with: ["primal-orb", "ultra-burst", "form-item"]) {
            let kind = try XCTUnwrap(ItemKind.allCases.first { $0.heldItemSlug == slug }, slug)
            let species = try XCTUnwrap(args["species"] as? Int, slug)
            let holder = (args["holders"] as? [String: Int])?.keys.compactMap { Int($0) }.min()
            let form = try XCTUnwrap(HeldItemForm.of(kind, speciesID: species, pokemonID: holder), slug)
            XCTAssertEqual(form.pokemonID, args["form"] as? Int, slug)
            XCTAssertEqual(form.takesMegaSlot, !effects.contains("form-item"), slug)
            bound.insert(kind)
        }
        XCTAssertEqual(bound, Set(HeldItemForm.varietyIDs.keys))
    }

    func testEveryPlateDriveAndMemoryInTheBotDataGivesItsForme() throws {
        var counts: [String: Int] = [:]
        for (slug, args, effects) in try formeRows() {
            guard let effect = effects.first(where: { ["plate", "drive", "memory"].contains($0) }) else { continue }
            let kind = try XCTUnwrap(ItemKind.allCases.first { $0.heldItemSlug == slug }, slug)
            let species = effect == "plate" ? HeldItemForm.arceus : try XCTUnwrap(args["species"] as? Int, slug)
            let form = try XCTUnwrap(HeldItemForm.of(kind, speciesID: species), slug)
            let name = effect == "plate" ? try XCTUnwrap(args["type"] as? String, slug)
                : String(slug.dropLast("-\(effect)".count))
            XCTAssertEqual(form.form?.rawValue, name, slug)
            XCTAssertNil(form.pokemonID, slug)
            XCTAssertEqual(form.types, effect == "drive" ? nil : [name], slug)
            counts[effect, default: 0] += 1
        }
        XCTAssertEqual(counts, ["plate": 17, "drive": 4, "memory": 17])
    }

    // MARK: Trigger

    func testAFormeNeedsItsItemOnItsOwnSpecies() {
        XCTAssertNil(HeldItemForm.of(nil, speciesID: 382))
        XCTAssertNil(HeldItemForm.of(.blueOrb, speciesID: 383))
        XCTAssertNil(HeldItemForm.of(.rustedSword, speciesID: 889))
        XCTAssertNil(HeldItemForm.of(.ultranecroziumZ, speciesID: 382))
        XCTAssertNil(HeldItemForm.of(.griseousCore, speciesID: 483))
        XCTAssertNil(HeldItemForm.of(.flamePlate, speciesID: 773))
        XCTAssertNil(HeldItemForm.of(.fireMemory, speciesID: 493))
        XCTAssertNil(HeldItemForm.of(.douseDrive, speciesID: 493))
        XCTAssertNil(HeldItemForm.of(.leftovers, speciesID: 493))
        XCTAssertEqual(HeldItemForm.of(.blueOrb, speciesID: 382)?.kind, .primal)
        XCTAssertEqual(HeldItemForm.of(.ultranecroziumZ, speciesID: 800, pokemonID: 10155)?.kind, .ultra)
        XCTAssertEqual(HeldItemForm.of(.griseousCore, speciesID: 487)?.kind, .origin)
        XCTAssertEqual(HeldItemForm.of(.rustedShield, speciesID: 889)?.kind, .crowned)
    }

    func testUltranecroziumZUltraBurstsOnlyDuskManeAndDawnWings() {
        XCTAssertNil(HeldItemForm.of(.ultranecroziumZ, speciesID: 800))
        XCTAssertNil(HeldItemForm.of(.ultranecroziumZ, speciesID: 800, pokemonID: 10157))
        XCTAssertEqual(HeldItemForm.of(.ultranecroziumZ, speciesID: 800, pokemonID: 10155)?.pokemonID, 10157)
        XCTAssertEqual(HeldItemForm.of(.ultranecroziumZ, speciesID: 800, pokemonID: 10156)?.pokemonID, 10157)
    }

    func testBaseNecrozmaWithUltranecroziumZStaysBaseAndLeavesTheMegaSlot() async throws {
        let members: [Member] = [("necrozma", 800, .ultranecroziumZ), ("kyogre", 382, .blueOrb)]
        let store = try await store(members)
        let lineup = try members.map { try candidate($0.id, in: store) }

        XCTAssertNil(store.heldItemForm(of: "necrozma", speciesID: 800))
        XCTAssertEqual(BattleStatPreview.types(for: lineup[0], speciesID: 800, in: store), ["psychic"])
        XCTAssertFalse(BattleStatPreview.takesMegaSlot(lineup[0], in: store))
        XCTAssertEqual(BattleStatPreview.megaSlotHolder(in: lineup, benched: [], store: store), "kyogre")
    }

    func testTheOldOrbsKeepTheBaseForme() {
        XCTAssertNil(HeldItemForm.of(.adamantOrb, speciesID: 483))
        XCTAssertNil(HeldItemForm.of(.lustrousOrb, speciesID: 484))
        XCTAssertNil(HeldItemForm.of(.griseousOrb, speciesID: 487))
    }

    // MARK: Sprites

    func testVarietyFormesDrawTheirVarietyAndCatalogFormesDrawByName() {
        XCTAssertEqual(HeldItemForm.of(.blueOrb, speciesID: 382)?.spriteID, 10077)
        XCTAssertEqual(HeldItemForm.of(.redOrb, speciesID: 383)?.spriteID, 10078)
        XCTAssertEqual(HeldItemForm.of(.ultranecroziumZ, speciesID: 800, pokemonID: 10156)?.spriteID, 10157)
        XCTAssertEqual(HeldItemForm.of(.adamantCrystal, speciesID: 483)?.spriteID, 10245)
        XCTAssertEqual(HeldItemForm.of(.lustrousGlobe, speciesID: 484)?.spriteID, 10246)
        XCTAssertEqual(HeldItemForm.of(.rustedSword, speciesID: 888)?.spriteID, 10188)
        XCTAssertEqual(HeldItemForm.of(.rustedShield, speciesID: 889)?.spriteID, 10189)
        let core = HeldItemForm.of(.griseousCore, speciesID: 487)
        XCTAssertNil(core?.spriteID)
        XCTAssertEqual(core?.form, PokemonForm("origin"))
    }

    func testEveryVarietyFormeAnimates() {
        for id in HeldItemForm.varietyIDs.values {
            XCTAssertTrue(PokemonAssets.hasAnimatedSprite(speciesID: id), "\(id)")
        }
        XCTAssertTrue(PokemonAssets.hasAnimatedSprite(speciesID: MegaStone.rayquaza.megaID))
    }

    func testPlateDriveAndMemoryFormesLoadTheirOwnFiles() {
        let cases = ItemKind.plates.compactMap { item in item.plateType.map { (HeldItemForm.arceus, $0, item) } }
            + ItemKind.memories.compactMap { item in item.memoryType.map { (HeldItemForm.silvally, $0, item) } }
            + [(HeldItemForm.genesect, "douse", ItemKind.douseDrive), (HeldItemForm.genesect, "shock", .shockDrive),
               (HeldItemForm.genesect, "burn", .burnDrive), (HeldItemForm.genesect, "chill", .chillDrive)]
        XCTAssertEqual(cases.count, 38)
        for (species, name, item) in cases {
            let form = HeldItemForm.of(item, speciesID: species)?.form
            let folder = species == HeldItemForm.silvally ? "/other/showdown/" : "/black-white/animated/"
            let moving = SpriteStore.spriteURL(speciesID: species, animated: true, shiny: true, form: form)
            XCTAssertTrue(moving.path.hasSuffix("\(folder)shiny/\(species)-\(name).gif"), moving.path)
            let still = SpriteStore.spriteURL(speciesID: species, animated: false, shiny: false, form: form)
            XCTAssertEqual(still.lastPathComponent, "\(species)-\(name).png")
            XCTAssertNotEqual(SpriteStore.cacheKey(speciesID: species, animated: true, shiny: false, form: form),
                              SpriteStore.cacheKey(speciesID: species, animated: true, shiny: false))
        }
    }

    func testSilvallyMemoryFormesStayOutOfTheFormCatalog() {
        XCTAssertFalse(PokemonForm.hasForms(speciesID: HeldItemForm.silvally))
        XCTAssertTrue(HeldItemForm.isUncataloguedForm(speciesID: HeldItemForm.silvally, form: PokemonForm("fire")))
        XCTAssertFalse(HeldItemForm.isUncataloguedForm(speciesID: HeldItemForm.silvally, form: PokemonForm("douse")))
        XCTAssertFalse(HeldItemForm.isUncataloguedForm(speciesID: HeldItemForm.arceus, form: PokemonForm("fire")))
    }

    func testTheSpriteViewKeepsTheMemoryFormeItIsGiven() {
        let fire = PokemonForm("fire")
        XCTAssertEqual(PokemonForm.resolved(speciesID: HeldItemForm.silvally, form: fire), fire)
        XCTAssertNotEqual(SpriteView.frameTaskID(speciesID: HeldItemForm.silvally, shiny: false, floor: 0, form: fire),
                          SpriteView.frameTaskID(speciesID: HeldItemForm.silvally, shiny: false, floor: 0))
        XCTAssertEqual(SpriteSubject().startingLoad(cachedImage: nil, for: HeldItemForm.silvally, shiny: false,
                                                    form: fire).loadedForm, fire)
        XCTAssertNil(PokemonForm.resolved(speciesID: HeldItemForm.silvally, form: PokemonForm("douse")))
    }

    func testMegaZygardeHasASpriteButBaseZygardeStaysBase() async throws {
        let zygardite = try XCTUnwrap(MegaStone.stone(slug: "zygardite"))
        let store = try await store([("zygarde", 718, nil)], held: ["zygarde": zygardite.inventoryKey])

        XCTAssertNil(store.megaSpriteID(instanceID: "zygarde", speciesID: 718), "only Zygarde-Complete Mega Evolves")
        XCTAssertEqual(SpriteStore.spriteURL(speciesID: 10301, animated: false, shiny: false).lastPathComponent,
                       "10301.png")
    }

    // MARK: Surfaces

    func testTheRaisedPokemonAndItsFriendsAreDrawnInTheirHeldForme() async throws {
        let store = try await store([("arceus", 493, .flamePlate), ("kyogre", 382, .blueOrb),
                                     ("silvally", 773, .fireMemory)], raised: "arceus", friends: ["kyogre", "silvally"])

        XCTAssertEqual(store.currentHeldForm, PokemonForm("fire"))
        XCTAssertNil(store.currentMegaSpriteID)
        let kyogre = try XCTUnwrap(store.friendSubjects.first { $0.speciesID == 382 })
        XCTAssertEqual(kyogre.megaSpriteID, 10077)
        let silvally = try XCTUnwrap(store.friendSubjects.first { $0.speciesID == 773 })
        XCTAssertEqual(silvally.spriteForm, PokemonForm("fire"))
        XCTAssertNil(silvally.megaSpriteID)
    }

    func testAPinnedRepresentativeIsDrawnInTheFormeItsHolderGets() async throws {
        let store = try await store([("arceus", 493, .flamePlate), ("kyogre", 382, .blueOrb)])

        XCTAssertTrue(store.setRepresentativeSpeciesID(493))
        XCTAssertEqual(store.representativeSubject.spriteForm, PokemonForm("fire"))
        XCTAssertTrue(store.setRepresentativeSpeciesID(382))
        XCTAssertEqual(store.representativeSubject.spriteSpeciesID, 10077)
        XCTAssertNil(store.representativeSubject.spriteForm)
    }

    func testAPinnedRepresentativeWithoutItsItemKeepsItsOwnLook() async throws {
        let store = try await store([("arceus", 493, .leftovers)])

        XCTAssertTrue(store.setRepresentativeSpeciesID(493))
        XCTAssertNil(store.representativeSubject.spriteForm)
        XCTAssertEqual(store.representativeSubject.spriteSpeciesID, 493)
    }

    func testTheSlotStripDrawsEachHolderInItsForme() async throws {
        let store = try await store([("arceus", 493, .flamePlate), ("kyogre", 382, .blueOrb),
                                     ("plain", 493, .leftovers)])

        XCTAssertTrue(store.drawnSprite(instanceID: "arceus", speciesID: 493, form: nil, female: false)
            == (493, PokemonForm("fire"), false))
        XCTAssertTrue(store.drawnSprite(instanceID: "kyogre", speciesID: 382, form: nil, female: true)
            == (10077, nil, false))
        XCTAssertTrue(store.drawnSprite(instanceID: "plain", speciesID: 493, form: nil, female: false)
            == (493, nil, false))
    }

    func testAPrimalFormeNamesTheAbilityItFightsWith() throws {
        XCTAssertEqual(HeldItemForm.of(.blueOrb, speciesID: 382)?.battleData?.abilities.first?.name, "primordial-sea")
        XCTAssertEqual(HeldItemForm.of(.redOrb, speciesID: 383)?.battleData?.abilities.first?.name, "desolate-land")
        XCTAssertEqual(HeldItemForm.of(.ultranecroziumZ, speciesID: 800, pokemonID: 10155)?.battleData?.abilities
            .first?.name, "neuroforce")
        XCTAssertNil(HeldItemForm.of(.flamePlate, speciesID: 493)?.battleData, "a plate keeps Multitype")
    }

    func testARaisedPokemonWithoutItsItemKeepsItsOwnForm() async throws {
        let store = try await store([("arceus", 493, .leftovers)], raised: "arceus")

        XCTAssertNil(store.currentHeldForm)
        XCTAssertNil(store.currentMegaSpriteID)
    }

    // MARK: Battle tab

    func testTheBattleTabShowsTheFormeTypes() async throws {
        let rows: [(Member, [String])] = [
            (("kyogre", 382, .blueOrb), ["water"]),
            (("groudon", 383, .redOrb), ["ground", "fire"]),
            (("dialga", 483, .adamantCrystal), ["steel", "dragon"]),
            (("palkia", 484, .lustrousGlobe), ["water", "dragon"]),
            (("giratina", 487, .griseousCore), ["ghost", "dragon"]),
            (("zacian", 888, .rustedSword), ["fairy", "steel"]),
            (("zamazenta", 889, .rustedShield), ["fighting", "steel"]),
            (("arceus", 493, .flamePlate), ["fire"]),
            (("silvally", 773, .fireMemory), ["fire"]),
            (("genesect", 649, .douseDrive), ["bug", "steel"]),
            (("plain", 888, .rustedShield), ["fairy"]),
        ]
        let store = try await store(rows.map(\.0))
        for (member, types) in rows {
            let fighter = try candidate(member.id, in: store)
            XCTAssertEqual(BattleStatPreview.types(for: fighter, speciesID: member.species, in: store), types, member.id)
        }
    }

    func testOnlyTheFirstPrimalOrUltraFormeInTheLineupChanges() async throws {
        let members: [Member] = [("kyogre", 382, .blueOrb), ("groudon", 383, .redOrb), ("zacian", 888, .rustedSword)]
        let store = try await store(members)
        let lineup = try members.map { try candidate($0.id, in: store) }

        XCTAssertEqual(BattleStatPreview.megaSlotHolder(in: lineup, benched: [], store: store), "kyogre")
        XCTAssertEqual(BattleStatPreview.megaSlotHolder(in: lineup, benched: ["kyogre"], store: store), "groudon")
        let groudon = BattleStatPreview.forms(for: lineup[1], speciesID: 383, megaSlotTaken: true, in: store)
        XCTAssertNil(groudon.held)
        XCTAssertEqual(BattleStatPreview.types(for: lineup[1], speciesID: 383, forms: groudon, in: store), ["ground"])
        let zacian = BattleStatPreview.forms(for: lineup[2], speciesID: 888, megaSlotTaken: true, in: store)
        XCTAssertEqual(zacian.held?.kind, .crowned, "the Rusted Sword leaves the Mega slot free")
    }

    // MARK: Helpers

    private func formeRows() throws -> [(slug: String, args: [String: Any], effects: Set<String>)] {
        let data = try Data(contentsOf: BattleData.url("items.json"))
        let items = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: [String: Any]])
        return items.map { slug, row in
            let effect = row["effect"]
            let effects = (effect as? [String]) ?? (effect as? String).map { [$0] } ?? []
            return (slug, row["args"] as? [String: Any] ?? [:], Set(effects))
        }
    }

    private func candidate(_ id: String, in store: CompanionStore) throws -> BattleCandidate {
        try XCTUnwrap(BattleEntry.candidates(in: store.state).first { $0.id == id }, id)
    }

    private func store(_ members: [Member], held: [String: String] = [:], raised: String? = nil,
                       friends: [String] = []) async throws -> CompanionStore {
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("held-form-\(UUID())")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: scratch) }
        var state = CompanionState()
        state.installBaselineSet = true
        for (index, member) in members.enumerated() {
            var profile = PokemonProfile.generate(seed: UInt64(member.species), instanceID: member.id)
            profile.level = 62
            var entry = DexEntry(baseID: member.species, finalID: member.species, chainOrder: [member.species],
                                 rarity: .legendary, caughtAt: Date(timeIntervalSince1970: 1_700_000_000 + Double(index)),
                                 profile: profile, names: [member.species: try SpeciesFacts.names(member.species)])
            entry.id = member.id
            entry.nature = .adamant
            state.dex.append(entry)
            if let item = member.item { state.heldItems[member.id] = item.rawValue }
        }
        state.heldItems.merge(held) { $1 }
        state.raisedEntryID = raised
        state.friendEntryIDs = friends
        let file = scratch.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: file)
        let store = CompanionStore(provider: HeldFormProvider(), fileURL: file)
        for species in Set(members.map(\.species)) { await store.loadPokemonDetails(speciesID: species) }
        return store
    }
}
