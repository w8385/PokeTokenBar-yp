import XCTest
@testable import PokeTokenBar

final class EntryLabelTermTests: XCTestCase {
    private static let lineupWord: [AppLanguage: String] = [
        .ko: "엔트리", .en: "lineup", .ja: "エントリー", .es: "alineación", .fr: "sélection", .pt: "escalação",
        .de: "kader", .ru: "состав",
    ]
    private static let partyWord: [AppLanguage: String] = [
        .ko: "파티", .en: "party", .ja: "パーティ", .es: "equipo", .fr: "équipe", .pt: "equipe", .de: "team",
        .ru: "команд",
    ]

    private static func namingStrings(_ l: L) -> [String: String] {
        [
            "battleSubTabEntry": l.battleSubTabEntry,
            "boxFilterInLineup": l.boxFilterInLineup,
            "battleEntryLabel": l.battleEntryLabel,
            "lineupJoin": l.lineupJoin,
            "lineupLeave": l.lineupLeave,
            "battleLineupFull": l.battleLineupFull(6),
            "partyUploadHint": l.partyUploadHint,
            "battleSlotPlace": l.battleSlotPlace(2),
            "battleSlotRemove": l.battleSlotRemove(2),
            "battleSlotLast": l.battleSlotLast,
            "battleSlotLocked": l.battleSlotLocked,
            "battleItemClause": l.battleItemClause,
            "battleItemDuplicateWarning": l.battleItemDuplicateWarning,
            "battleSpeciesClause": l.battleSpeciesClause,
            "moveTrainingHint": l.moveTrainingHint,
            "towerModeEntry": l.towerModeName(.entry),
            "towerEntryLocked": l.towerEntryLocked,
            "towerTeamLocked": l.towerFailure(.refused("team_locked")),
            "gymTeamNote": l.gymTeamNote,
            "gymYourTeam": l.gymYourTeam,
            "gymTheirTeam": l.gymTheirTeam,
            "ghostHint": l.ghostHint,
            "ghostLine": l.ghostLine,
            "ghostEmpty": l.ghostEmpty,
            "tradeFighting": l.tradeRefusalText(.fighting),
        ]
    }

    func testEveryLineupStringUsesTheLineupWordAndNeverThePartyWord() {
        for language in AppLanguage.allCases {
            let l = L(language)
            let lineup = Self.lineupWord[language]!
            let party = Self.partyWord[language]!
            for (key, text) in Self.namingStrings(l) {
                let lowered = text.lowercased()
                XCTAssertTrue(lowered.contains(lineup), "\(language) \(key) lacks \(lineup): \(text)")
                XCTAssertFalse(lowered.contains(party),
                               "\(language) \(key) uses the party word: \(text)")
            }
            XCTAssertFalse(l.gymRunRule.lowercased().contains(party),
                           "\(language) gymRunRule uses the party word: \(l.gymRunRule)")
        }
    }

    func testPartyStringsKeepThePartyWord() {
        for language in AppLanguage.allCases {
            let l = L(language)
            let party = Self.partyWord[language]!
            for text in [l.friendAdd, l.friendLabel, l.lineupGrowthBadge(grows: true),
                         l.lineupGrowthBadge(grows: false), l.battleEntryGrowthHint] {
                XCTAssertTrue(text.lowercased().contains(party),
                              "\(language) party string lost the party word: \(text)")
                XCTAssertFalse(text.lowercased().contains(Self.lineupWord[language]!), "\(language): \(text)")
            }
        }
    }
}
