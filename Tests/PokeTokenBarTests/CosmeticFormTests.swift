import XCTest
@testable import PokeTokenBar

/// File names, upload ids and hatch odds pinned to the PokéAPI sprite tree, Showdown's GIF folder and PokéAPI's
/// `condition_expression` odds (Tests/PokeTokenBarTests/Fixtures/evolution-steps.json).
final class CosmeticFormTests: XCTestCase {
    private func gif(_ speciesID: Int, _ form: String, shiny: Bool = false) -> String {
        let url = SpriteStore.spriteURL(speciesID: speciesID, animated: true, shiny: shiny, form: PokemonForm(form))
        return url.pathComponents.suffix(shiny ? 3 : 2).joined(separator: "/")
    }

    private func still(_ speciesID: Int, _ form: String) -> String {
        SpriteStore.spriteURL(speciesID: speciesID, animated: false, shiny: false, form: PokemonForm(form))
            .lastPathComponent
    }

    func testAFormWithoutAGIFUpstreamIsDrawnStillWhileItsSiblingsAnimate() {
        let noGIF = [(666, "icy-snow")]
        for (speciesID, form) in noGIF {
            XCTAssertFalse(PokemonAssets.hasAnimatedSprite(speciesID: speciesID, form: PokemonForm(form), female: false))
        }
        for (speciesID, form) in [(666, "meadow"), (666, "polar"), (666, "high-plains"), (869, "ruby-cream-love-sweet")] {
            XCTAssertTrue(PokemonAssets.hasAnimatedSprite(speciesID: speciesID, form: PokemonForm(form), female: false),
                          "#\(speciesID) \(form)")
        }
        XCTAssertEqual(still(666, "icy-snow"), "666-icy-snow.png")
    }

    func testAGIFFiledUnderAnotherNameBuildsThatName() {
        XCTAssertEqual(gif(666, "high-plains"), "showdown/666-highplains.gif")
        XCTAssertEqual(gif(666, "poke-ball", shiny: true), "showdown/shiny/666-pokeball.gif")
        XCTAssertEqual(gif(676, "la-reine"), "showdown/676-lareine.gif")
        XCTAssertEqual(gif(869, "ruby-cream-berry-sweet"), "showdown/869-ruby-cream-berry.gif")
        XCTAssertEqual(gif(925, "family-of-four"), "showdown/925-four.gif")
        XCTAssertEqual(gif(925, "family-of-three"), "showdown/925.gif")
        XCTAssertEqual(gif(666, "polar"), "showdown/666-polar.gif")
        XCTAssertEqual(gif(774, "red"), "showdown/10136.gif")
        XCTAssertEqual(still(666, "high-plains"), "666-high-plains.png")
        XCTAssertEqual(still(676, "la-reine"), "676-la-reine.png")
        XCTAssertEqual(still(869, "ruby-cream-berry-sweet"), "869-ruby-cream-berry-sweet.png")
        XCTAssertEqual(still(925, "family-of-four"), "925.png")
        XCTAssertEqual(still(925, "family-of-three"), "10257.png")
        XCTAssertEqual(still(774, "violet"), "10142.png")
    }

    func testADrawnOnlyVarietyUploadsItsSpeciesAndAVarietyWithItsOwnDataUploadsItsID() {
        let drawnOnly = [(774, "red"), (774, "violet"), (925, "family-of-three"), (982, "three-segment"), (893, "dada")]
        for (speciesID, form) in drawnOnly {
            XCTAssertNil(PokemonForm.varietyID(speciesID: speciesID, form: PokemonForm(form), gender: nil),
                         "#\(speciesID) \(form)")
        }
        let ownData = [(710, "small", 10027), (711, "super", 10032), (801, "original", 10147), (931, "blue-plumage", 10260),
                       (978, "droopy", 10258), (978, "stretchy", 10259), (999, "roaming", 10263)]
        for (speciesID, form, pokemonID) in ownData {
            XCTAssertEqual(PokemonForm.varietyID(speciesID: speciesID, form: PokemonForm(form), gender: nil), pokemonID)
            XCTAssertNotNil(FormBattleData.byPokemonID[pokemonID], "#\(pokemonID)")
        }
        XCTAssertNil(PokemonForm.varietyID(speciesID: 978, form: PokemonForm("curly"), gender: nil))
    }

    func testMausholdAndDudunsparceHatchTheirRareFormOnceInAHundredAndOtherLinesEvenly() {
        func counts(baseID: Int) -> [PokemonForm: Int] {
            let forms = PokemonForm.hatchForms(baseID: baseID)
            let total = forms.map { 2 * PokemonForm.lineWeight(baseID: baseID, form: $0) }.reduce(0, +)
            var counts: [PokemonForm: Int] = [:]
            for roll in 0..<UInt64(total) {
                counts[PokemonForm.roll(roll, among: forms, collected: [],
                                        baseWeight: { PokemonForm.lineWeight(baseID: baseID, form: $0) }), default: 0] += 1
            }
            return counts
        }
        XCTAssertEqual(counts(baseID: 924), [PokemonForm("family-of-four"): 198, PokemonForm("family-of-three"): 2])
        XCTAssertEqual(counts(baseID: 206), [PokemonForm("two-segment"): 198, PokemonForm("three-segment"): 2])
        XCTAssertEqual(Set(counts(baseID: 664).values), [2])
        XCTAssertEqual(counts(baseID: 664).count, 20)
        XCTAssertEqual(Set(counts(baseID: 868).values), [2])
        XCTAssertEqual(counts(baseID: 868).count, 63)
    }

    func testEggsOfEachCosmeticLineCarryTheFormTheirLastStageShows() {
        XCTAssertEqual(PokemonForm.formSpecies(baseID: 669), [669, 670, 671])
        XCTAssertEqual(PokemonForm.hatchForms(baseID: 669).map(\.rawValue), ["red", "yellow", "orange", "blue", "white"])
        XCTAssertEqual(PokemonForm.formSpecies(baseID: 710), [710, 711])
        XCTAssertEqual(PokemonForm.formSpecies(baseID: 664), [666])
        XCTAssertEqual(PokemonForm.formSpecies(baseID: 868), [869])
        XCTAssertEqual(PokemonForm.formSpecies(baseID: 924), [925])
        XCTAssertEqual(PokemonForm.formSpecies(baseID: 206), [982])
        XCTAssertEqual(PokemonForm.resolved(speciesID: 665, form: PokemonForm("polar")), nil, "Spewpa has one look")
        XCTAssertEqual(PokemonForm.resolved(speciesID: 666, form: PokemonForm("polar")), PokemonForm("polar"))
    }
}
