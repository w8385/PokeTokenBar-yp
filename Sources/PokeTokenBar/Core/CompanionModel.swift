import Foundation

/// 표시 상태 — 사용량/burn 으로 결정(스프라이트 모션 강도·상태 문구).
/// `sulk`: no token usage for `PokemonBalance.sulkAfterIdle` — the companion turns its back.
enum CompanionStateKind: String, Sendable {
    case egg, idle, working, focus, tired, sleep, sulk, levelUp
}

/// 앱 언어. 포켓몬 이름은 PokéAPI 다국어 names 에서 가져온다.
enum AppLanguage: String, Codable, Sendable, CaseIterable {
    case ko, en, ja, es, fr, pt, de, ru
    /// PokéAPI language.name 후보(첫 매칭 사용)
    var apiCodes: [String] {
        switch self {
        case .ko: return ["ko"]
        case .en: return ["en"]
        case .ja: return ["ja-hrkt", "ja"]
        case .es: return ["es"]
        case .fr: return ["fr"]
        case .pt: return ["pt-br", "pt"]
        case .de: return ["de"]
        // 공식 러시아어 이름(Пикачу·Иви 등)은 있지만 PokéAPI 에 ru 데이터가 아직 없어 지금은 영어로 폴백된다 —
        // 데이터 부재에 따른 임시 범위이지 러시아의 표기 관행이 아니다. PokéAPI 가 ru 를 제공하면 그대로 쓰인다.
        case .ru: return ["ru"]
        }
    }
    var label: String {
        switch self { case .ko: return "한국어"; case .en: return "English"; case .ja: return "日本語"; case .es: return "Español"; case .fr: return "Français"; case .pt: return "Português"; case .de: return "Deutsch"; case .ru: return "Русский" }
    }

    var displayLocale: Locale { Locale(identifier: rawValue) }

    /// byLang(langCode→name) 에서 이 언어의 이름을 고른다(apiCodes 첫 매칭 → 영어 폴백).
    func resolveName(_ byLang: [String: String]) -> String? {
        PokemonNameLocalization.resolve(byLang, preferredCodes: apiCodes)
    }

    /// 신규 설치 기본 언어 — 시스템 선호 언어에서 유추(글로벌 출시: 한국어 강제 금지).
    /// ko/ja/es/fr/pt/de/ru 만 매칭, 그 외 전부 영어(fallback-of-fallback). 기존 사용자는 저장된 언어를 그대로 쓴다.
    static var systemDefault: AppLanguage {
        systemDefault(for: Locale.preferredLanguages.first)
    }

    /// 시스템 언어 매핑의 순수 판정 — 실제 환경을 바꾸지 않고 locale 분기를 검증할 수 있게 분리한다.
    static func systemDefault(for preferredLanguage: String?) -> AppLanguage {
        switch preferredLanguage?.prefix(2).lowercased() {
        case "ko": return .ko
        case "ja": return .ja
        case "es": return .es
        case "fr": return .fr
        case "pt": return .pt
        case "de": return .de
        case "ru": return .ru
        default:   return .en
        }
    }
}

/// 희귀도 — PokéAPI capture_rate / is_legendary 로 판정.
enum Rarity: String, Codable, Sendable, CaseIterable {
    case common, uncommon, rare, legendary
    /// 등급 크기(높을수록 희귀) — 두 `Rarity` 를 비교하기 위한 순위.
    /// **목록 정렬용이 아니다**: 박스는 기록 시각순, 도감은 도감 번호순이고 희귀도는 필터로만 좁힌다.
    /// 유일한 소비자는 프리미엄 알의 보증 관문(`hatch` 의 `line.rarity.sortRank < tier.sortRank`) —
    /// 뽑힌 등급이 산 보증보다 낮은지 판정한다. 순서가 뒤집히면 고급/희귀 알이 조용히 낮은 등급을
    /// 통과시키므로 `testSortRankOrdersRarityAscendingByValue` 가 순서를 고정한다.
    var sortRank: Int {
        switch self {
        case .common:    return 0
        case .uncommon:  return 1
        case .rare:      return 2
        case .legendary: return 3
        }
    }
    /// 이 등급의 capture_rate 상한 — 이 값 이하면 그 종은 이 등급 **이상**이다.
    /// `from(captureRate:…)` 의 분류 임계이자, 프리미엄 알이 부화 후보를 미리 거르는 기준이다.
    /// 두 곳에 임계를 따로 적으면 한쪽만 바뀌었을 때 등급 보증이 조용히 깨지므로 **여기가 단일 소스**다.
    ///
    /// nil = capture_rate 로 표현할 수 없는 등급. 전설은 `is_legendary`/`is_mythical` 로만 판정되는데
    /// 부화 후보 인덱스(`BaseSpecies`)에는 그 플래그가 없다 → 전설 **전용** 알은 만들 수 없다(팔지도 않는다).
    /// 반대로 전설은 전원 capture_rate ≤ 45 라 하한을 *위로만* 벗어나므로, 고급/희귀 알의 capture_rate
    /// 필터에는 자연스럽게 포함된다("고급 이상"·"희귀 이상" 규칙이 그대로 성립).
    var captureRateCeiling: Int? {
        switch self {
        case .rare:      return 45
        case .uncommon:  return 120
        case .common:    return 255
        case .legendary: return nil
        }
    }
    /// capture_rate 가 이 등급 이상을 뜻하는지 — 전설은 capture_rate 로 판정할 수 없어 항상 false.
    func includes(captureRate: Int) -> Bool {
        guard let ceiling = captureRateCeiling else { return false }
        return captureRate <= ceiling
    }
    static func from(captureRate: Int, isLegendary: Bool, isMythical: Bool) -> Rarity {
        if isLegendary || isMythical { return .legendary }
        if Rarity.rare.includes(captureRate: captureRate) { return .rare }
        if Rarity.uncommon.includes(captureRate: captureRate) { return .uncommon }
        return .common
    }
}

/// Where new growth and wallet income come from. Banked progress is the same in both modes.
enum GrowthMode: String, Codable, Sendable, CaseIterable {
    /// Real usage from the coding agents (the original behaviour).
    case token
    /// Virtual tokens for time the Mac is in active use. Real token usage earns nothing here.
    case time
}

/// Growth from clicking the pet. Every click counts: no daily limit and no interval.
enum ClickGrowth {
    /// About 300 clicks take a common line from a new egg to graduation.
    static let tokensPerClick = PokemonBalance.tokensPerPet
}

/// 인벤토리 아이템 종류 — 확장 대비 enum(현재 이상한 사탕 1종). rawValue 로 CompanionState.inventory 에 저장.
enum ItemKind: String, Codable, Sendable, CaseIterable {
    case rareCandy
    case mint
    case shinyCharm
    case fireStone, waterStone, thunderStone, leafStone, moonStone
    case sunStone, shinyStone, duskStone, dawnStone, iceStone
    case linkingCord
    case leftovers, choiceScarf, choiceBand, focusSash, lifeOrb, expertBelt, charcoal
    case everstone
    case choiceSpecs, assaultVest, eviolite, rockyHelmet, sitrusBerry, lumBerry, whiteHerb, blackSludge, shellBell, bigRoot
    case muscleBand, wiseGlasses, scopeLens, quickClaw, brightPowder, wideLens, weaknessPolicy, focusBand, flameOrb, toxicOrb
    case mysticWater, miracleSeed, magnet, neverMeltIce, blackBelt, poisonBarb, softSand, sharpBeak, twistedSpoon
    case silverPowder, hardStone, spellTag, dragonFang, blackGlasses, silkScarf, fairyFeather
    case heatRock, dampRock, smoothRock, icyRock
    /// NPC battle items: signature forms, Punching Glove, resist berries and plates (`ChampionItems.swift`).
    case redOrb, blueOrb, adamantCrystal, lustrousGlobe, griseousCore, punchingGlove
    case rustedSword, rustedShield, ultranecroziumZ
    case occaBerry, passhoBerry, wacanBerry, rindoBerry, yacheBerry, chopleBerry, kebiaBerry, shucaBerry, cobaBerry
    case payapaBerry, tangaBerry, chartiBerry, kasibBerry, habanBerry, colburBerry, babiriBerry, chilanBerry, roseliBerry
    case flamePlate, splashPlate, zapPlate, meadowPlate, iciclePlate, fistPlate, toxicPlate, earthPlate, skyPlate
    case mindPlate, insectPlate, stonePlate, spookyPlate, dracoPlate, dreadPlate, ironPlate, pixiePlate
    /// Ogerpon's masks and Terapagos' Stellar Crystal; each works only on its own species.
    case tealMask, wellspringMask, hearthflameMask, cornerstoneMask, stellarCrystal
    /// Evolution items the games use up like a stone.
    case tartApple, sweetApple, syrupyApple, crackedPot, chippedPot, auspiciousArmor, maliciousArmor
    case galaricaCuff, galaricaWreath, unremarkableTeacup, masterpieceTeacup, metalAlloy, peatBlock
    case blackAugurite, scrollOfDarkness, scrollOfWaters
    /// Evolution items a Pokémon holds while it evolves. The battle bot never sees them.
    case ovalStone, razorClaw, razorFang, strawberrySweet
    /// Items a Pokémon holds when it evolves by trade. They travel with it and are used up by the evolution.
    case metalCoat, kingsRock, dragonScale, upGrade, dubiousDisc, electirizer, magmarizer, protector
    case reaperCloth, deepSeaTooth, deepSeaScale, sachet, whippedDream, prismScale
    /// Change one owned individual's ability or IVs; used up.
    case abilityCapsule, abilityPatch, bottleCap, goldBottleCap
    /// Key items: bought once, never used up. Each switches the forms of its own species.
    case revealGlass, dnaSplicers, reinsOfUnity, prisonBottle, gracidea, rotomCatalog, meteorite
    case redNectar, yellowNectar, pinkNectar, purpleNectar, nSolarizer, nLunarizer, zygardeCube
    /// Unlocks one individual's attacking egg moves for good; used up.
    case mirrorHerb
    /// The rest of the battle items, whose bot slug is the case name in kebab case (`ChampionItems.swift`).
    case normalGem, fireGem, waterGem, electricGem, grassGem, iceGem, fightingGem, poisonGem, groundGem
    case flyingGem, psychicGem, bugGem, rockGem, ghostGem, dragonGem, darkGem, steelGem, fairyGem
    case fireMemory, waterMemory, electricMemory, grassMemory, iceMemory, fightingMemory, poisonMemory, groundMemory
    case flyingMemory, psychicMemory, bugMemory, rockMemory, ghostMemory, dragonMemory, darkMemory, steelMemory, fairyMemory
    case burnDrive, chillDrive, douseDrive, shockDrive
    case seaIncense, waveIncense, rockIncense, roseIncense, oddIncense, laxIncense, fullIncense
    case cheriBerry, chestoBerry, pechaBerry, rawstBerry, aspearBerry, persimBerry, oranBerry, leppaBerry
    case figyBerry, wikiBerry, magoBerry, aguavBerry, iapapaBerry
    case liechiBerry, ganlonBerry, salacBerry, petayaBerry, apicotBerry, lansatBerry, starfBerry, micleBerry, custapBerry
    case enigmaBerry, keeBerry, marangaBerry, jabocaBerry, rowapBerry
    case electricSeed, grassySeed, mistySeed, psychicSeed
    case machoBrace, powerWeight, powerBracer, powerBelt, powerLens, powerBand, powerAnklet
    case lightBall, thickClub, metalPowder, quickPowder, luckyPunch, stick, adamantOrb, lustrousOrb, griseousOrb, soulDew
    case absorbBulb, cellBattery, luminousMoss, snowball
    case abilityShield, adrenalineOrb, airBalloon, bindingBand, blunderPolicy, boosterEnergy, clearAmulet, covertCloak
    case floatStone, gripClaw, heavyDutyBoots, ironBall, laggingTail, loadedDice, mentalHerb, metronome, powerHerb
    case protectivePads, ringTarget, roomService, safetyGoggles, stickyBarb, throatSpray, utilityUmbrella, zoomLens
    case lightClay, terrainExtender
    case ejectButton, ejectPack, redCard

    /// 봇에 보내는 지닌 도구 슬러그(PokéAPI 아이템 이름, `bot/API.md` `held_item`). nil = 지닌 도구 아님.
    var heldItemSlug: String? {
        switch self {
        case .leftovers: return "leftovers"
        case .choiceScarf: return "choice-scarf"
        case .choiceBand: return "choice-band"
        case .focusSash: return "focus-sash"
        case .lifeOrb: return "life-orb"
        case .expertBelt: return "expert-belt"
        case .charcoal: return "charcoal"
        case .everstone: return "everstone"
        case .choiceSpecs: return "choice-specs"
        case .assaultVest: return "assault-vest"
        case .eviolite: return "eviolite"
        case .rockyHelmet: return "rocky-helmet"
        case .sitrusBerry: return "sitrus-berry"
        case .lumBerry: return "lum-berry"
        case .whiteHerb: return "white-herb"
        case .blackSludge: return "black-sludge"
        case .shellBell: return "shell-bell"
        case .bigRoot: return "big-root"
        case .muscleBand: return "muscle-band"
        case .wiseGlasses: return "wise-glasses"
        case .scopeLens: return "scope-lens"
        case .quickClaw: return "quick-claw"
        case .brightPowder: return "bright-powder"
        case .wideLens: return "wide-lens"
        case .weaknessPolicy: return "weakness-policy"
        case .focusBand: return "focus-band"
        case .flameOrb: return "flame-orb"
        case .toxicOrb: return "toxic-orb"
        case .mysticWater: return "mystic-water"
        case .miracleSeed: return "miracle-seed"
        case .magnet: return "magnet"
        case .neverMeltIce: return "never-melt-ice"
        case .blackBelt: return "black-belt"
        case .poisonBarb: return "poison-barb"
        case .softSand: return "soft-sand"
        case .sharpBeak: return "sharp-beak"
        case .twistedSpoon: return "twisted-spoon"
        case .silverPowder: return "silver-powder"
        case .hardStone: return "hard-stone"
        case .spellTag: return "spell-tag"
        case .dragonFang: return "dragon-fang"
        case .blackGlasses: return "black-glasses"
        case .silkScarf: return "silk-scarf"
        case .fairyFeather: return "fairy-feather"
        case .heatRock: return "heat-rock"
        case .dampRock: return "damp-rock"
        case .smoothRock: return "smooth-rock"
        case .icyRock: return "icy-rock"
        case .tealMask: return "teal-mask"
        case .wellspringMask: return "wellspring-mask"
        case .hearthflameMask: return "hearthflame-mask"
        case .cornerstoneMask: return "cornerstone-mask"
        case .stellarCrystal: return "stellar-crystal"
        case .metalCoat, .razorClaw, .kingsRock, .razorFang, .deepSeaTooth, .deepSeaScale: return evolutionHeldSlug
        default: return championItemSlug
        }
    }
    /// The type whose moves the item boosts ×1.2 in battle.
    var boostedType: String? {
        switch self {
        case .charcoal: return "fire"
        case .mysticWater: return "water"
        case .miracleSeed: return "grass"
        case .magnet: return "electric"
        case .neverMeltIce: return "ice"
        case .blackBelt: return "fighting"
        case .poisonBarb: return "poison"
        case .softSand: return "ground"
        case .sharpBeak: return "flying"
        case .twistedSpoon: return "psychic"
        case .silverPowder: return "bug"
        case .hardStone: return "rock"
        case .spellTag: return "ghost"
        case .dragonFang: return "dragon"
        case .blackGlasses: return "dark"
        case .metalCoat: return "steel"
        case .silkScarf: return "normal"
        case .fairyFeather: return "fairy"
        default: return nil
        }
    }
    /// The only species the item works on; nil for an item anyone can hold.
    var holderSpeciesID: Int? {
        switch self {
        case .tealMask, .wellspringMask, .hearthflameMask, .cornerstoneMask: return TeraForm.ogerpon
        case .stellarCrystal: return TeraForm.terapagos
        default: return championHolderSpeciesID
        }
    }
    /// A battle item sold in the held-item tier. The evolution items that act in battle stay evolution items.
    var isHeldItem: Bool { heldItemSlug != nil && !isEvolutionHeld }
    /// The shop sells one copy at a time, counting the bag and every holder.
    var isSingleCopy: Bool { self == .stellarCrystal }

    /// The stat an Ogerpon mask raises by one stage when its holder enters a battle (PokéAPI stat key).
    var maskEntryStat: String? {
        switch self {
        case .tealMask: return "speed"
        case .wellspringMask: return "special_defense"
        case .hearthflameMask: return "attack"
        case .cornerstoneMask: return "defense"
        default: return nil
        }
    }

    /// The form the holder is drawn in. Teal Mask is the base form, so it has none.
    var formSprite: TeraForm.Sprite? {
        switch self {
        case .wellspringMask: return .init(id: 10273, types: ["grass", "water"])
        case .hearthflameMask: return .init(id: 10274, types: ["grass", "fire"])
        case .cornerstoneMask: return .init(id: 10275, types: ["grass", "rock"])
        case .stellarCrystal: return .init(id: 10277, types: ["normal"], stats: [160, 105, 110, 130, 110, 85])
        default: return nil
        }
    }

    /// PokéAPI name of an evolution item that is held, not used up. The ones with a battle effect are also uploaded.
    var evolutionHeldSlug: String? {
        switch self {
        case .ovalStone: return "oval-stone"
        case .razorClaw: return "razor-claw"
        case .razorFang: return "razor-fang"
        case .strawberrySweet: return "strawberry-sweet"
        case .metalCoat: return "metal-coat"
        case .kingsRock: return "kings-rock"
        case .dragonScale: return "dragon-scale"
        case .upGrade: return "up-grade"
        case .dubiousDisc: return "dubious-disc"
        case .electirizer: return "electirizer"
        case .magmarizer: return "magmarizer"
        case .protector: return "protector"
        case .reaperCloth: return "reaper-cloth"
        case .deepSeaTooth: return "deep-sea-tooth"
        case .deepSeaScale: return "deep-sea-scale"
        case .sachet: return "sachet"
        case .whippedDream: return "whipped-dream"
        case .prismScale: return "prism-scale"
        default: return nil
        }
    }
    var isEvolutionHeld: Bool { evolutionHeldSlug != nil }

    /// The key a trade carries for this item; nil unless it is a trade-evolution item.
    var tradeItemKey: String? { isTradeEvolutionItem ? rawValue : nil }

    /// Held while a trade evolves the Pokémon; the item goes with it to the new trainer.
    var isTradeEvolutionItem: Bool {
        switch self {
        case .metalCoat, .kingsRock, .dragonScale, .upGrade, .dubiousDisc, .electirizer, .magmarizer, .protector,
             .reaperCloth, .deepSeaTooth, .deepSeaScale, .sachet, .whippedDream, .prismScale: return true
        default: return false
        }
    }
    /// Anything a Pokémon can carry: the battle items and the evolution items.
    var isEquippable: Bool { isHeldItem || isEvolutionHeld }

    /// PokéAPI 아이템 이름(`use-item` 진화의 `item`). nil = 진화의 돌 아님.
    var evolutionItemName: String? {
        switch self {
        case .rareCandy, .mint, .shinyCharm, .linkingCord: return nil
        case .abilityCapsule, .abilityPatch, .bottleCap, .goldBottleCap, .revealGlass, .dnaSplicers, .reinsOfUnity, .prisonBottle,
             .gracidea, .rotomCatalog, .meteorite, .redNectar, .yellowNectar, .pinkNectar, .purpleNectar, .nSolarizer,
             .nLunarizer, .zygardeCube, .mirrorHerb: return nil
        case .leftovers, .choiceScarf, .choiceBand, .focusSash, .lifeOrb, .expertBelt, .charcoal, .everstone: return nil
        case .choiceSpecs, .assaultVest, .eviolite, .rockyHelmet, .sitrusBerry, .lumBerry, .whiteHerb, .blackSludge,
             .shellBell, .bigRoot, .muscleBand, .wiseGlasses, .scopeLens, .quickClaw, .brightPowder, .wideLens,
             .weaknessPolicy, .focusBand, .flameOrb, .toxicOrb: return nil
        case .mysticWater, .miracleSeed, .magnet, .neverMeltIce, .blackBelt, .poisonBarb, .softSand, .sharpBeak,
             .twistedSpoon, .silverPowder, .hardStone, .spellTag, .dragonFang, .blackGlasses, .silkScarf, .fairyFeather,
             .heatRock, .dampRock, .smoothRock, .icyRock: return nil
        case .tealMask, .wellspringMask, .hearthflameMask, .cornerstoneMask, .stellarCrystal: return nil
        case .redOrb, .blueOrb, .adamantCrystal, .lustrousGlobe, .griseousCore, .punchingGlove,
             .rustedSword, .rustedShield, .ultranecroziumZ,
             .occaBerry, .passhoBerry, .wacanBerry, .rindoBerry, .yacheBerry, .chopleBerry, .kebiaBerry, .shucaBerry,
             .cobaBerry, .payapaBerry, .tangaBerry, .chartiBerry, .kasibBerry, .habanBerry, .colburBerry, .babiriBerry,
             .chilanBerry, .roseliBerry, .flamePlate, .splashPlate, .zapPlate, .meadowPlate, .iciclePlate, .fistPlate,
             .toxicPlate, .earthPlate, .skyPlate, .mindPlate, .insectPlate, .stonePlate, .spookyPlate, .dracoPlate,
             .dreadPlate, .ironPlate, .pixiePlate: return nil
        case .ovalStone, .razorClaw, .razorFang, .strawberrySweet: return nil
        case .metalCoat, .kingsRock, .dragonScale, .upGrade, .dubiousDisc, .electirizer, .magmarizer, .protector,
             .reaperCloth, .deepSeaTooth, .deepSeaScale, .sachet, .whippedDream, .prismScale: return nil
        case .tartApple: return "tart-apple"
        case .sweetApple: return "sweet-apple"
        case .syrupyApple: return "syrupy-apple"
        case .crackedPot: return "cracked-pot"
        case .chippedPot: return "chipped-pot"
        case .auspiciousArmor: return "auspicious-armor"
        case .maliciousArmor: return "malicious-armor"
        case .galaricaCuff: return "galarica-cuff"
        case .galaricaWreath: return "galarica-wreath"
        case .unremarkableTeacup: return "unremarkable-teacup"
        case .masterpieceTeacup: return "masterpiece-teacup"
        case .metalAlloy: return "metal-alloy"
        case .peatBlock: return "peat-block"
        case .blackAugurite: return "black-augurite"
        case .scrollOfDarkness: return "scroll-of-darkness"
        case .scrollOfWaters: return "scroll-of-waters"
        case .fireStone: return "fire-stone"
        case .waterStone: return "water-stone"
        case .thunderStone: return "thunder-stone"
        case .leafStone: return "leaf-stone"
        case .moonStone: return "moon-stone"
        case .sunStone: return "sun-stone"
        case .shinyStone: return "shiny-stone"
        case .duskStone: return "dusk-stone"
        case .dawnStone: return "dawn-stone"
        case .iceStone: return "ice-stone"
        default: return nil
        }
    }
    var isEvolutionStone: Bool { evolutionItemName != nil }
    /// Evolves a graduated individual as if it had been traded (dex detail), instead of the active companion.
    var isLinkingCord: Bool { self == .linkingCord }

    /// PokéAPI 아이템 스프라이트 파일명(.../sprites/items/{name}.png). nil = 스프라이트 없음(이모지 폴백만).
    var spriteName: String? {
        switch self {
        case .rareCandy: return "rare-candy"
        case .mint: return nil   // PokéAPI 에 민트 스프라이트 없음(8세대 아이템) → 이모지 폴백
        case .shinyCharm: return "shiny-charm"
        case .linkingCord: return "linking-cord"
        case .abilityCapsule, .abilityPatch, .bottleCap, .goldBottleCap, .revealGlass, .dnaSplicers, .reinsOfUnity, .prisonBottle,
             .gracidea, .rotomCatalog, .meteorite, .redNectar, .yellowNectar, .pinkNectar, .purpleNectar, .nSolarizer,
             .nLunarizer, .zygardeCube, .mirrorHerb:
            return trainingSlug
        case .stellarCrystal: return nil   // drawn in the app (`StellarCrystalArt`)
        case .ultranecroziumZ: return loreSlug
        default: return heldItemSlug ?? evolutionHeldSlug ?? evolutionItemName
        }
    }
    /// 스프라이트 로딩 전/미제공/실패 시 폴백 이모지.
    var fallbackEmoji: String {
        switch self {
        case .rareCandy: return "🍬"
        case .mint: return "🌿"
        case .shinyCharm: return "✨"
        case .linkingCord: return "🔗"
        case .abilityCapsule: return "💊"
        case .abilityPatch: return "🩹"
        case .bottleCap, .goldBottleCap: return "🧢"
        case .revealGlass: return "🪞"
        case .dnaSplicers: return "🧬"
        case .reinsOfUnity: return "🪢"
        case .prisonBottle: return "🏺"
        case .gracidea: return "🌸"
        case .rotomCatalog: return "📖"
        case .meteorite: return "☄️"
        case .redNectar, .yellowNectar, .pinkNectar, .purpleNectar: return "🍯"
        case .nSolarizer: return "☀️"
        case .nLunarizer: return "🌙"
        case .zygardeCube: return "🧊"
        case .mirrorHerb: return "🌱"
        case .ovalStone, .razorClaw, .razorFang, .strawberrySweet: return "🎒"
        case _ where isHeldItem || isTradeEvolutionItem: return "🎒"
        default: return "💎"
        }
    }
    /// 상점 판매가(재화 = 사용한 토큰). nil = 상점 미판매.
    var shopPrice: Int? {
        switch self {
        case .rareCandy: return RareCandy.price
        case .mint: return Mint.price
        case .shinyCharm: return ShinyCharm.price
        case .stellarCrystal: return MegaStone.price
        case .abilityCapsule: return AbilityCapsule.price
        case .abilityPatch: return AbilityPatch.price
        case .bottleCap: return BottleCap.price
        case .goldBottleCap: return BottleCap.goldPrice
        case .revealGlass, .dnaSplicers, .reinsOfUnity, .prisonBottle, .gracidea, .rotomCatalog, .meteorite,
             .redNectar, .yellowNectar, .pinkNectar, .purpleNectar, .nSolarizer, .nLunarizer, .zygardeCube:
            return FormTool.price
        case .mirrorHerb: return MirrorHerb.price
        case _ where isHeldItem: return HeldItem.price(of: self)
        default: return EvolutionStone.price
        }
    }
    /// 보유형(패시브) 아이템 — 소비하지 않고 보유하는 동안 상시 효과. 1회 구매(재구매 불가), 가방엔 "적용 중" 표시.
    var isPassive: Bool {
        switch self {
        case .shinyCharm: return true
        default: return false
        }
    }
    /// Bought once and never used up, like `isPassive`, but used by hand on one Pokémon.
    var isKeyItem: Bool { FormTool.species(of: self) != nil }
    var isBoughtOnce: Bool { isPassive || isKeyItem }
    var isBoughtOneAtATime: Bool { isBoughtOnce || isSingleCopy }
}

/// 진화의 돌 밸런스 상수 — 소모품. 쓰면 그 돌로 진화하는 갈래로 바로 진화한다(현재 단계 XP는 그대로 이어진다).
enum EvolutionStone {
    static let price = PokemonBalance.Price.evolutionStone
}

/// 지닌 도구 상수 — 소모되지 않고 배틀 포켓몬에 달았다 뗄 수 있다.
enum HeldItem {
    static let price = PokemonBalance.Price.heldItem
    /// Gems are used up after one boosted move.
    static let gemPrice = PokemonBalance.Price.gem
    /// Items that mostly hold their own holder back, like the power items and the Iron Ball.
    static let burdenPrice = PokemonBalance.Price.burden

    static func price(of kind: ItemKind) -> Int {
        if ItemKind.gems.contains(kind) { return gemPrice }
        return ItemKind.burdens.contains(kind) ? burdenPrice : price
    }
}

/// 상점·가방의 분류 탭. 빈 분류는 화면에서 숨긴다 — 아이템을 추가하는 쪽이 `ItemKind.category` 한 줄만 채운다.
enum ItemCategory: String, CaseIterable, Sendable {
    case growth, egg, scout, ball, evolution, heldItem, megaStone, machine
}

extension ItemKind {
    var category: ItemCategory {
        switch self {
        case .rareCandy, .mint, .shinyCharm: return .growth
        case .abilityCapsule, .abilityPatch, .bottleCap, .goldBottleCap, .revealGlass, .dnaSplicers, .reinsOfUnity, .prisonBottle,
             .gracidea, .rotomCatalog, .meteorite, .redNectar, .yellowNectar, .pinkNectar, .purpleNectar, .nSolarizer,
             .nLunarizer, .zygardeCube, .mirrorHerb:
            return .growth
        case .stellarCrystal: return .megaStone
        case _ where isHeldItem: return .heldItem
        default: return .evolution
        }
    }

    /// The effect group a battle item is listed under in the shop and the bag; nil for anything without `heldItemSlug`.
    var battleGroup: BattleItemGroup? {
        switch self {
        case .rareCandy, .mint, .shinyCharm, .linkingCord: return nil
        case .abilityCapsule, .abilityPatch, .bottleCap, .goldBottleCap, .revealGlass, .dnaSplicers, .reinsOfUnity, .prisonBottle,
             .gracidea, .rotomCatalog, .meteorite, .redNectar, .yellowNectar, .pinkNectar, .purpleNectar, .nSolarizer,
             .nLunarizer, .zygardeCube, .mirrorHerb: return nil
        case .fireStone, .waterStone, .thunderStone, .leafStone, .moonStone,
             .sunStone, .shinyStone, .duskStone, .dawnStone, .iceStone: return nil
        case .tartApple, .sweetApple, .syrupyApple, .crackedPot, .chippedPot, .auspiciousArmor, .maliciousArmor,
             .galaricaCuff, .galaricaWreath, .unremarkableTeacup, .masterpieceTeacup, .metalAlloy, .peatBlock,
             .blackAugurite, .scrollOfDarkness, .scrollOfWaters: return nil
        case .ovalStone, .strawberrySweet: return nil
        case .dragonScale, .upGrade, .dubiousDisc, .electirizer, .magmarizer, .protector,
             .reaperCloth, .sachet, .whippedDream, .prismScale: return nil
        case .kingsRock, .razorFang: return .attack
        case .deepSeaTooth, .deepSeaScale: return .signature
        case .choiceBand, .choiceSpecs, .lifeOrb, .expertBelt, .muscleBand, .wiseGlasses: return .attack
        case .charcoal, .mysticWater, .miracleSeed, .magnet, .neverMeltIce, .blackBelt, .poisonBarb, .softSand,
             .sharpBeak, .twistedSpoon, .silverPowder, .hardStone, .spellTag, .dragonFang, .blackGlasses,
             .silkScarf, .fairyFeather, .metalCoat: return .typeBoost
        case .assaultVest, .eviolite, .leftovers, .blackSludge, .sitrusBerry, .shellBell, .bigRoot,
             .focusSash, .focusBand: return .bulk
        case .choiceScarf, .quickClaw, .scopeLens, .razorClaw, .wideLens, .brightPowder: return .speed
        case .lumBerry, .whiteHerb, .weaknessPolicy, .rockyHelmet, .flameOrb, .toxicOrb: return .status
        case .heatRock, .dampRock, .smoothRock, .icyRock: return .weather
        case .tealMask, .wellspringMask, .hearthflameMask, .cornerstoneMask, .stellarCrystal,
             .redOrb, .blueOrb, .adamantCrystal, .lustrousGlobe, .griseousCore,
             .rustedSword, .rustedShield, .ultranecroziumZ: return .signature
        case .punchingGlove: return .attack
        case .occaBerry, .passhoBerry, .wacanBerry, .rindoBerry, .yacheBerry, .chopleBerry, .kebiaBerry, .shucaBerry,
             .cobaBerry, .payapaBerry, .tangaBerry, .chartiBerry, .kasibBerry, .habanBerry, .colburBerry, .babiriBerry,
             .chilanBerry, .roseliBerry: return .bulk
        case .flamePlate, .splashPlate, .zapPlate, .meadowPlate, .iciclePlate, .fistPlate, .toxicPlate, .earthPlate,
             .skyPlate, .mindPlate, .insectPlate, .stonePlate, .spookyPlate, .dracoPlate, .dreadPlate, .ironPlate,
             .pixiePlate: return .typeBoost
        case .everstone: return .other
        default: return moreBattleGroup
        }
    }
}

/// The section headers inside the held-item tab, in display order.
enum BattleItemGroup: String, CaseIterable, Sendable {
    case attack, typeBoost, bulk, speed, status, weather, signature, other

    /// `kinds` split into non-empty groups, each in `ItemKind.listOrder`.
    static func sections(of kinds: [ItemKind]) -> [BattleItemSection] {
        let ordered = kinds.sorted { $0.listRank < $1.listRank }
        return allCases.compactMap { group in
            let members = ordered.filter { $0.battleGroup == group }
            return members.isEmpty ? nil : BattleItemSection(group: group, kinds: members)
        }
    }
}

struct BattleItemSection: Hashable, Sendable {
    let group: BattleItemGroup
    let kinds: [ItemKind]
}

/// 이상한 사탕 밸런스 상수.
enum RareCandy {
    /// XP one candy adds to the current Pokémon. It can carry a Pokémon through several stages.
    static let xp = PokemonBalance.rareCandyXP
    /// 주간 한도 100% 도달 시 지급 개수(세션급은 1개).
    static let weeklyGrant = 5
    static let price = PokemonBalance.Price.rareCandy
}

/// 민트 밸런스 상수.
enum Mint {
    static let price = PokemonBalance.Price.mint
}

/// 이로치 부적 밸런스 상수 — 보유형(1회 구매·영구, 소비 안 됨).
enum ShinyCharm {
    static let price = PokemonBalance.Price.shinyCharm
    /// 보유 시 이로치 부화 확률 분모 — 1/64 → 1/48 (+33%). 본가 '반짝이 부적'(이로치 확률↑) 오마주.
    /// ×2(1/32)는 과해 절제. 이미 부화한 개체엔 소급 없음(이로치는 부화 순간 확정).
    static let shinyDenominator: UInt64 = 48
}

enum ExpShareRefund {
    static let inventoryKey = "expShare"
    static let prices = PokemonBalance.Price.expShare
    static var maxTokens: Int { prices.reduce(0, +) }

    static func tokens(copies: Int) -> Int { prices.prefix(max(0, copies)).reduce(0, +) }
}

/// 새 알(리롤) 밸런스 상수 — 상점 구매 시 현재 포켓몬을 폐기하고 새 알로 되돌린다.
enum FreshEgg {
    static let price = PokemonBalance.Price.egg

    /// 상점에서 파는 알 — 보증 없음(기본) → 고급 이상 → 희귀 이상. `nil` = 등급 보증 없는 기존 알.
    /// **전설 전용 알은 팔지 않는다**(등급 하한을 capture_rate 로 표현할 수 없고, 최고 등급을 확정
    /// 상품으로 만들지 않는다). 전설은 고급/희귀 알에서 자연 가중대로 섞여 나온다 — 희귀 알 기준 약 10%.
    static let shopTiers: [Rarity?] = [nil, .uncommon, .rare]

    /// 등급 보증 알의 가격 = 기본 알 가격 × 졸업 총량 비율(그 등급 ÷ common).
    static func price(guaranteeing tier: Rarity?) -> Int {
        guard let tier else { return price }
        let multiplier = Double(PokemonBalance.graduationTotal(tier)) / Double(PokemonBalance.graduationTotal(.common))
        return Int((Double(price) * multiplier).rounded())
    }
}

/// 스카우트 티켓이 뽑는 풀 — 지역 하나 또는 전국. 티켓은 `ItemKind` 가 아니라 인벤토리의 `inventoryKey` 로 센다.
enum ScoutPool: Hashable, Sendable {
    case region(PokedexRegion)
    case national
    /// Legendary and Mythical base species; only the tower's BP exchange hands these tickets out.
    case legendary

    /// The pools the token shop sells.
    static var all: [ScoutPool] { PokedexRegion.allCases.map { .region($0) } + [.national] }
    static var every: [ScoutPool] { all + [.legendary] }

    /// 티켓 개수 키(`inventoryKey`)와 후보 목록 키(`CompanionState.scoutDraws`)에 저장되므로 바꾸지 않는다.
    var key: String {
        switch self {
        case .region(let region): return region.rawValue
        case .national: return "national"
        case .legendary: return "legendary"
        }
    }
    var inventoryKey: String { "scout.\(key)" }

    init?(key: String) {
        guard let pool = Self.every.first(where: { $0.key == key }) else { return nil }
        self = pool
    }

    var dexRange: ClosedRange<Int> {
        switch self {
        case .region(let region): return region.dexRange
        case .national, .legendary: return PokedexRegion.nationalRange
        }
    }
}

/// 스카우트 티켓 밸런스 상수.
enum ScoutTicket {
    /// 한 번에 보여 주는 후보 수.
    static let drawSize = 10
    /// 모든 지역·전국 공통 가격.
    static let price = PokemonBalance.Price.scoutTicket
}

/// 상점 표시 한 줄 — 판매 아이템(ItemKind) 또는 알 리롤(즉시 액션이라 ItemKind 가 아님).
/// `egg` 의 연관값은 **보증 등급 하한**(nil = 보증 없는 기존 알).
/// CompanionStore.shopEntries 가 이 둘을 가격 오름차순으로 병합해 뷰가 단일 목록으로 그린다.
enum ShopEntry: Hashable, Sendable {
    case item(ItemKind)
    case egg(Rarity?)
    case megaStone(MegaStone)
    case ball(BallSkin)

    var category: ItemCategory {
        switch self {
        case .item(let kind): return kind.category
        case .egg: return .egg
        case .megaStone: return .megaStone
        case .ball: return .ball
        }
    }

    var price: Int {
        switch self {
        case .item(let kind): return kind.shopPrice ?? 0
        case .egg(let tier): return FreshEgg.price(guaranteeing: tier)
        case .megaStone: return MegaStone.price
        case .ball(let ball): return ball.price
        }
    }
}

/// 사탕 지급 대상 한도 창의 분류 — session=1개·weekly=weeklyGrant.
enum WindowClass: Sendable { case session, weekly }

/// 사탕 지급 판정 입력 — 프로바이더 무관 한도 창 1개. (UsageStore.candyEligibleWindows 가 생성)
struct CandyWindow: Sendable {
    let key: String          // 안정 식별자(tier 추적) — resets_at 등 휘발 필드는 key 에 넣지 않는다
    let name: String         // 표시용(알림 "왜 받는지")
    let kind: WindowClass    // session=1개 · weekly=5개
    let utilization: Double  // 0~100+
    /// 창 epoch (`resets_at` / reset unix). key 는 안정, epoch 가 바뀌면 새 창 → 재무장(#326).
    /// nil 이면 100% 미만 관측으로만 재무장한다(Codex — credits 로 100% 를 넘겨 쓴다).
    let epoch: String?

    init(key: String, name: String, kind: WindowClass, utilization: Double, epoch: String? = nil) {
        self.key = key
        self.name = name
        self.kind = kind
        self.utilization = utilization
        self.epoch = epoch
    }
}

/// 사탕 지급 1건(순수 판정 결과) — 부수효과(인벤토리·알림)와 분리해 테스트 가능하게.
struct CandyGrant: Equatable, Sendable {
    let windowKey: String
    let windowName: String   // 알림 "왜 받는지"
    let count: Int
}

/// Species the app hatches and lists. #1–649 animate with the Gen-V Black/White GIFs, #650+ with the
/// Showdown GIFs from the same PokéAPI sprites repo.
enum PokemonAssets {
    static let supportedSpeciesIDs = 1...1025
    static let blackWhiteAnimatedIDs = 1...649
    /// Gen IX species the PokéAPI Showdown set has no GIF for; they show the static sprite.
    static let missingShowdownIDs: Set<Int> = [990, 991, 992, 993, 994, 995, 1006, 1008, 1010, 1017,
                                               1022, 1023, 1024, 1025]

    static func isSupported(speciesID: Int) -> Bool {
        supportedSpeciesIDs.contains(speciesID)
    }

    static func hasAnimatedSprite(speciesID: Int) -> Bool {
        isSupported(speciesID: speciesID) && !missingShowdownIDs.contains(speciesID)
            || MegaStone.animatedSpriteIDs.contains(speciesID) || speciesID == MegaStone.rayquaza.megaID
            || HeldItemForm.animatedSpriteIDs.contains(speciesID)
            || GenderVariety.species(ofPokemonID: speciesID) != nil
    }

    /// Whether this individual's art animates: its species has GIFs and its form is one upstream animates.
    static func hasAnimatedSprite(speciesID: Int, form: PokemonForm?, female: Bool) -> Bool {
        let art = SpriteStore.art(speciesID: speciesID, form: form, female: female)
        return hasAnimatedSprite(speciesID: art.speciesID) && PokemonForm.hasAnimation(speciesID: art.speciesID, form: art.form)
    }

    /// Species with a `female/` sprite in every still and animated folder (front, back, shiny), minus the gender
    /// varieties, which draw their own variety id.
    static let femaleSpriteIDs: Set<Int> = [
        3, 12, 19, 20, 25, 26, 41, 42, 44, 45, 64, 65, 84, 85, 97, 111, 112, 118, 119, 123, 129, 130, 154, 165,
        166, 178, 185, 186, 190, 194, 195, 198, 202, 203, 207, 208, 212, 214, 215, 217, 221, 224, 229, 232, 255,
        256, 257, 267, 269, 272, 274, 275, 307, 308, 315, 316, 317, 322, 323, 332, 350, 369, 396, 397, 398, 399,
        400, 401, 402, 403, 404, 405, 407, 415, 417, 418, 419, 424, 443, 444, 445, 449, 450, 453, 454, 456, 457,
        459, 460, 461, 464, 465, 473, 521, 592, 593, 668,
    ]

    /// The species' `female/` sprites draw only its default form; another form needs female art of its own.
    static func hasFemaleSprite(speciesID: Int, form: PokemonForm?) -> Bool {
        PokemonForm.isDefault(form, speciesID: speciesID) ? femaleSpriteIDs.contains(speciesID)
            : PokemonForm.hasFemaleArt(speciesID: speciesID, form: form)
    }
}

/// PokéAPI evolution-chain 을 파싱한 트리. 분기(evolves_to 다수)를 children 으로.
struct EvoNode: Codable, Sendable {
    let speciesID: Int
    let children: [EvoNode]
    /// 부모에서 이 노드로 진화하는 방법들(PokéAPI `evolution_details`). 비면 방법 미상 — 기존처럼 XP로 진화한다.
    var methods: [EvoMethod] = []
    /// Set when every PokéAPI evolution method into this species names the same gender
    /// (Froslass ♀, Gallade ♂). Nil when any gender may take the step.
    var requiredGender: PokemonGender? = nil

    /// 진화의 돌(use-item)로 이 노드로 진화하나.
    func evolves(withItem item: String) -> Bool {
        methods.contains { $0.trigger == "use-item" && $0.item == item }
    }

    /// The evolutions an individual of this gender can take. An unknown gender filters nothing.
    func children(for gender: PokemonGender?) -> [EvoNode] {
        guard let gender else { return children }
        return children.filter { $0.requiredGender == nil || $0.requiredGender == gender }
    }

    func finalIDs(for gender: PokemonGender?) -> [Int] {
        let next = children(for: gender)
        return next.isEmpty ? [speciesID] : next.flatMap { $0.finalIDs(for: gender) }
    }

    /// A plain trade evolution: PokéAPI lists only trades with no held item and no required partner species.
    var viaTrade: Bool { !methods.isEmpty && methods.allSatisfy(\.isPlainTrade) }

    /// Every way into this species is a trade: plain, with a held item, or for a partner species.
    var viaAnyTrade: Bool { !methods.isEmpty && methods.allSatisfy { $0.trigger == "trade" } }

    /// Growth never reaches it: the app's rule says trade or cord only, whatever else PokéAPI lists.
    var isTradeOnly: Bool { EvolutionRules.rule(for: speciesID)?.isTradeOnly ?? viaAnyTrade }

    /// The tree growth follows: a trade-only evolution and everything past it are left out, except the species
    /// in `keeping` (an individual that already took the step or planned it keeps it).
    func prunedTradeOnly(keeping: Set<Int> = []) -> EvoNode {
        EvoNode(speciesID: speciesID,
                children: children.filter { !$0.isTradeOnly || keeping.contains($0.speciesID) }
                    .map { $0.prunedTradeOnly(keeping: keeping) },
                methods: methods, requiredGender: requiredGender)
    }

    /// The evolution a trade gives this species in `form`, if any. `heldItem` is what it holds, `partners` the
    /// species it is traded for (or, with a Linking Cord, the species the player has as friends).
    func tradeEvolution(form: PokemonForm?, heldItem: ItemKind? = nil, partners: Set<Int> = []) -> EvoNode? {
        tradeChildren(form: form).first { child in
            switch EvolutionRules.rule(for: child.speciesID)?.trade {
            case .plain: return true
            case .holding(let kind): return heldItem == kind
            case .partner(let id): return partners.contains(id)
            case nil: return child.viaTrade
            }
        }
    }

    /// Whether a trade (or the Linking Cord) could ever evolve this species in `form`.
    func evolvesByTrade(form: PokemonForm?) -> Bool {
        tradeChildren(form: form).contains { EvolutionRules.rule(for: $0.speciesID)?.trade != nil || $0.viaTrade }
    }

    private func tradeChildren(form: PokemonForm?) -> [EvoNode] {
        children.filter { EvolutionRules.admits($0.speciesID, parentID: speciesID, form: form, via: .trade) }
    }

    /// 최장 경로 길이(형태 수). 분기는 보통 같은 깊이라 대표값으로 사용.
    var depth: Int { 1 + (children.map(\.depth).max() ?? 0) }
    func node(withID id: Int) -> EvoNode? {
        if speciesID == id { return self }
        for c in children { if let f = c.node(withID: id) { return f } }
        return nil
    }
    /// 이 노드에서 도달 가능한 모든 최종체 id
    var finalIDs: [Int] {
        children.isEmpty ? [speciesID] : children.flatMap(\.finalIDs)
    }

    /// 지원 범위 안의 종만 남긴 진화 트리. 지원하지 않는 종부터 그 하위 체인도 제외한다.
    func keepingSupportedSpecies() -> EvoNode? {
        guard PokemonAssets.isSupported(speciesID: speciesID) else { return nil }
        return EvoNode(speciesID: speciesID, children: children.compactMap { $0.keepingSupportedSpecies() },
                       methods: methods, requiredGender: requiredGender)
    }

    /// 같은 방법(레벨업 등)으로 갈리는 형제 갈래 중 지금 시간대에 맞는 쪽을 고른다(이브이 → 에이피/블래키).
    /// 계획된 갈래에 시간대 조건이 없거나 이미 맞으면 그대로, 맞는 형제가 없어도 그대로.
    static func resolvingTimeOfDay(_ planned: EvoNode, among siblings: [EvoNode], at period: DayPeriod) -> EvoNode {
        let plannedTimes = planned.methods.filter { !($0.timeOfDay ?? "").isEmpty }
        guard !plannedTimes.isEmpty, !plannedTimes.contains(where: { $0.timeOfDay == period.rawValue }) else {
            return planned
        }
        let triggers = Set(plannedTimes.map(\.trigger))
        return siblings.first { sibling in
            sibling.speciesID != planned.speciesID
                && sibling.methods.contains { $0.timeOfDay == period.rawValue && triggers.contains($0.trigger) }
        } ?? planned
    }
}

/// PokéAPI 진화 조건 중 갈래 선택에 쓰는 것만. 성별·교환·장소 등은 각 기능이 필요할 때 여기에 더한다.
struct EvoMethod: Codable, Equatable, Sendable {
    let trigger: String       // "level-up" · "use-item" · "trade" …
    var item: String?         // use-item 의 아이템 이름("water-stone")
    var timeOfDay: String?    // "day" · "night" (없으면 nil)
    var heldItem: String?     // 교환 진화가 요구하는 지닌 도구
    var tradeSpecies: String? // 교환 진화가 요구하는 상대 종

    var isPlainTrade: Bool { trigger == "trade" && heldItem == nil && tradeSpecies == nil }
}

/// 낮/밤 — 벽시계 10분 간격으로 번갈아 바뀐다(:00–:09 낮, :10–:19 밤, :20–:29 낮 …). 실제 해와는 무관하다.
enum DayPeriod: String, Sendable {
    case day, night

    static let length: TimeInterval = 600

    static func at(_ date: Date, calendar: Calendar = .current) -> DayPeriod {
        (calendar.component(.minute, from: date) / 10) % 2 == 0 ? .day : .night
    }

    var other: DayPeriod { self == .day ? .night : .day }

    static let duskLength: TimeInterval = 120

    /// The last two minutes of each day, just before sunset (:08–:10, :28–:30, :48–:50).
    static func isDusk(_ date: Date, calendar: Calendar = .current) -> Bool {
        at(date, calendar: calendar) == .day && secondsUntilSwitch(from: date, calendar: calendar) <= duskLength
    }

    /// Degrees through the 20-minute day+night cycle: 0 at :00 (sunrise), 90 at :05, 180 at :10 (sunset), 270 at :15.
    static func cycleDegrees(from date: Date, calendar: Calendar = .current) -> Double {
        let parts = calendar.dateComponents([.minute, .second], from: date)
        let seconds = (parts.minute ?? 0) % 20 * 60 + (parts.second ?? 0)
        return Double(seconds) / (2 * length) * 360
    }

    /// Seconds until the period flips, 1...600.
    static func secondsUntilSwitch(from date: Date, calendar: Calendar = .current) -> TimeInterval {
        let parts = calendar.dateComponents([.minute, .second], from: date)
        return length - Double((parts.minute ?? 0) % 10 * 60 + (parts.second ?? 0))
    }
}

enum EvoLineItemContent: Equatable, Sendable {
    case species(Int)
    case mystery
}

enum EvoLineItemState: Equatable, Sendable {
    case done
    case current
    case future
}

struct EvoLineItem: Equatable, Sendable {
    let content: EvoLineItemContent
    let state: EvoLineItemState
    /// The form this step gives, when it is not the line's own (Lycanroc, Toxtricity, Urshifu, Sinistcha).
    var form: PokemonForm?

    init(_ content: EvoLineItemContent, _ state: EvoLineItemState, form: PokemonForm? = nil) {
        self.content = content
        self.state = state
        self.form = form
    }
}

/// 부화 시 확정되는 라인 정보(트리 + 희귀도 + 다국어 이름).
struct EvoLine: Sendable {
    let baseID: Int
    let tree: EvoNode
    let rarity: Rarity
    /// speciesID → (langCode → name)
    let names: [Int: [String: String]]
    /// The base species' PokéAPI `gender_rate`. An individual rolls its gender from it at hatch,
    /// before its evolution is planned. Nil when unknown (no gender filtering).
    let genderRate: Int?
    var totalForms: Int { tree.depth }

    init(baseID: Int, tree: EvoNode, rarity: Rarity, names: [Int: [String: String]], genderRate: Int? = nil) {
        self.genderRate = genderRate
        self.baseID = baseID
        self.tree = tree.keepingSupportedSpecies() ?? EvoNode(speciesID: baseID, children: [])
        self.rarity = rarity
        self.names = names
    }

    /// The line a trade-gated individual follows: its trade evolutions are reached only by a trade.
    func prunedTradeOnly(keeping: Set<Int> = []) -> EvoLine {
        EvoLine(baseID: baseID, tree: tree.prunedTradeOnly(keeping: keeping), rarity: rarity, names: names,
                genderRate: genderRate)
    }

    func localizedName(_ id: Int, _ lang: AppLanguage) -> String {
        lang.resolveName(names[id] ?? [:]) ?? "#\(id)"   // 폴백 순서는 AppLanguage.resolveName 단일 소스
    }
}

/// 성격 — 본가 25종. 부화 시 확정, 능력치 영향 없음(개체 아이덴티티 표시용).
enum PokemonNature: String, Codable, Sendable, CaseIterable {
    case hardy, lonely, brave, adamant, naughty
    case bold, docile, relaxed, impish, lax
    case timid, hasty, serious, jolly, naive
    case modest, mild, quiet, bashful, rash
    case calm, gentle, sassy, careful, quirky

    /// 본가 공식 번역 명칭 (ko/en/ja/es/fr/de).
    /// pt 만 예외 — 본가에 포르투갈어판이 없어 공식 명칭이 없다. "natureza"(여성 명사)에
    /// 맞춘 자체 번역이며 25종이 겹치지 않게 골랐다(`testNatureNamesComplete` 가 중복·공백을 막는다).
    /// ru 도 예외 — 성격 명칭의 공식 러시아어 출처를 찾지 못했다(본가 게임은 러시아어 미지원). 그래서 커뮤니티
    /// 번역(러시아어 Pixelmon 위키의 характеры 표)을 기준으로 "характер"(남성 명사)에 맞춘 남성형이며, 공식 출처가
    /// 확인되면 그쪽으로 바꾼다. 뜻이 어긋난 2종만 고쳤다:
    /// Lax Слабый→Беспечный, Gentle Вежливый→Кроткий.
    func name(_ lang: AppLanguage) -> String {
        let names: (String, String, String, String, String, String, String, String)
        switch self {
        case .hardy:   names = ("노력", "Hardy", "がんばりや", "Fuerte", "Hardi", "Esforçada", "Robust", "Выносливый")
        case .lonely:  names = ("외로움", "Lonely", "さみしがり", "Huraña", "Solo", "Carente", "Solo", "Одинокий")
        case .brave:   names = ("용감", "Brave", "ゆうかん", "Audaz", "Brave", "Corajosa", "Mutig", "Храбрый")
        case .adamant: names = ("고집", "Adamant", "いじっぱり", "Firme", "Rigide", "Teimosa", "Hart", "Непреклонный")
        case .naughty: names = ("개구쟁이", "Naughty", "やんちゃ", "Pícara", "Mauvais", "Levada", "Frech", "Непослушный")
        case .bold:    names = ("대담", "Bold", "ずぶとい", "Osada", "Assuré", "Ousada", "Kühn", "Смелый")
        case .docile:  names = ("온순", "Docile", "すなお", "Dócil", "Docile", "Dócil", "Sanft", "Послушный")
        case .relaxed: names = ("무사태평", "Relaxed", "のんき", "Plácida", "Relax", "Descontraída", "Locker", "Расслабленный")
        case .impish:  names = ("장난꾸러기", "Impish", "わんぱく", "Agitada", "Malin", "Travessa", "Pfiffig", "Проказливый")
        case .lax:     names = ("촐랑", "Lax", "のうてんき", "Floja", "Lâche", "Despreocupada", "Lasch", "Беспечный")
        case .timid:   names = ("겁쟁이", "Timid", "おくびょう", "Miedosa", "Timide", "Medrosa", "Scheu", "Робкий")
        case .hasty:   names = ("성급", "Hasty", "せっかち", "Activa", "Pressé", "Apressada", "Hastig", "Торопливый")
        case .serious: names = ("성실", "Serious", "まじめ", "Seria", "Sérieux", "Séria", "Ernst", "Серьёзный")
        case .jolly:   names = ("명랑", "Jolly", "ようき", "Alegre", "Jovial", "Alegre", "Froh", "Весёлый")
        case .naive:   names = ("천진난만", "Naive", "むじゃき", "Ingenua", "Naïf", "Ingênua", "Naiv", "Наивный")
        case .modest:  names = ("조심", "Modest", "ひかえめ", "Modesta", "Modeste", "Modesta", "Mäßig", "Скромный")
        case .mild:    names = ("의젓", "Mild", "おっとり", "Afable", "Doux", "Meiga", "Mild", "Мягкий")
        case .quiet:   names = ("냉정", "Quiet", "れいせい", "Mansa", "Discret", "Discreta", "Ruhig", "Тихий")
        case .bashful: names = ("수줍음", "Bashful", "てれや", "Tímida", "Pudique", "Tímida", "Zaghaft", "Застенчивый")
        case .rash:    names = ("덜렁", "Rash", "うっかりや", "Alocada", "Foufou", "Impulsiva", "Hitzig", "Опрометчивый")
        case .calm:    names = ("차분", "Calm", "おだやか", "Serena", "Calme", "Calma", "Still", "Спокойный")
        case .gentle:  names = ("얌전", "Gentle", "おとなしい", "Amable", "Gentil", "Gentil", "Zart", "Кроткий")
        case .sassy:   names = ("건방", "Sassy", "なまいき", "Grosera", "Malpoli", "Atrevida", "Forsch", "Нахальный")
        case .careful: names = ("신중", "Careful", "しんちょう", "Cauta", "Prudent", "Cautelosa", "Sacht", "Внимательный")
        case .quirky:  names = ("변덕", "Quirky", "きまぐれ", "Rara", "Bizarre", "Excêntrica", "Kauzig", "Ловкий")
        }
        switch lang { case .ko: return names.0; case .en: return names.1; case .ja: return names.2; case .es: return names.3; case .fr: return names.4; case .pt: return names.5; case .de: return names.6; case .ru: return names.7 }
    }
}

/// 게임 밸런스 — 개체 롤 확률.
enum PokemonOdds {
    /// 색이 다른 포켓몬(shiny) 부화 확률 분모 — 1/64 (본가 1/4096 은 데스크톱 앱 규모에선 평생 못 봄).
    static let shinyDenominator: UInt64 = 64
    /// 메타몽 위장 확률 분모 — common·≥2형태 부화에 한해 1/128 (GO 변장 메타몽 추정 1/50~70보다 귀하게).
    static let dittoDisguiseDenominator: UInt64 = 128
    /// 메타몽 종 id — 위장 리빌 전용(일반 부화 풀에서 제외).
    static let dittoSpeciesID = 132
}

/// Prayers said over an egg, carried onto the individual that hatched from it.
/// Purely cosmetic: no roll (species, rarity, shiny, nature, form, profile) ever reads it.
struct PrayerRecord: Codable, Sendable, Equatable {
    var count: Int
}

/// 현재 키우는 포켓몬.
struct MonState: Codable, Sendable, Equatable {
    var baseID: Int
    var pathIDs: [Int]      // 실제 진화 경로(분기 선택 반영)
    var plannedPathIDs: [Int] // 사전에 선택한 전체 진화 경로
    var stageIndex: Int     // pathIDs 내 현재 위치
    var usedAtStage: Int    // 현재 형태에서 누적 사용량
    var rarity: Rarity
    var totalForms: Int
    var isShiny = false             // 부화 시 확정, 진화해도 유지
    var nature: PokemonNature?      // 부화 시 확정 (구버전 저장은 nil)
    /// Chosen at hatch for the whole line and resolved per species (`PokemonForm.resolved`).
    var form: PokemonForm?
    /// 개체 고유 전투 프로필. 구버전 저장은 nil이며 `CompanionStore`가 한 번만 마이그레이션한다.
    var profile: PokemonProfile?
    var hasGrowthBoost = false
    /// True for a line started after trade evolutions became trade-only: it graduates at the pre-trade form.
    /// Nil for every earlier save, which keeps growing to the final form.
    var tradeGated: Bool?
    // 메타몽 위장 — nil=일반. 값=정체 메타몽, 이 종으로 위장 중(위장 구간엔 baseID 와 동일, 리빌 후에도 원 위장체 보존).
    var dittoDisguise: Int?
    var dittoRevealed = false       // 위장 → 리빌(정체 공개) 전환 여부
    /// Prayers said over the egg this individual hatched from. Nil = none (and every pre-prayer save).
    var prayers: PrayerRecord?
    /// What the individual has done since it reached this form; the special-evolution gates read it.
    var evolution = EvolutionProgress()
    /// 화면에 이로치로 보여도 되는가 — 위장 중 메타몽은 리빌 전까지 숨긴다. 표시 경로는 전부 이것만 쓴다.
    var displaysShiny: Bool { isShiny && (dittoDisguise == nil || dittoRevealed) }
    // pathIDs 가 비면(손상된 상태 파일) baseID 로 폴백 — 렌더마다 읽히므로 out-of-bounds 크래시 방지.
    var currentID: Int { pathIDs.isEmpty ? baseID : pathIDs[min(stageIndex, pathIDs.count - 1)] }
    var reachedIDs: [Int] { Array(pathIDs.prefix(stageIndex + 1)) }
    var phaseThreshold: Int {
        PokemonBalance.phaseThreshold(
            rarity: rarity,
            totalForms: totalForms,
            stageIndex: stageIndex,
            growthMultiplier: hasGrowthBoost ? PokemonBalance.repeatGrowthMultiplier : 1)
    }

    init(baseID: Int, pathIDs: [Int], plannedPathIDs: [Int]? = nil, stageIndex: Int, usedAtStage: Int,
         rarity: Rarity, totalForms: Int, isShiny: Bool = false, nature: PokemonNature? = nil,
         profile: PokemonProfile? = nil, hasGrowthBoost: Bool = false,
         dittoDisguise: Int? = nil, dittoRevealed: Bool = false, form: PokemonForm? = nil,
         prayers: PrayerRecord? = nil, tradeGated: Bool? = nil) {
        self.tradeGated = tradeGated
        self.baseID = baseID
        self.pathIDs = pathIDs
        if let plannedPathIDs, !plannedPathIDs.isEmpty {
            self.plannedPathIDs = plannedPathIDs
        } else {
            self.plannedPathIDs = pathIDs
        }
        self.stageIndex = stageIndex
        self.usedAtStage = usedAtStage
        self.rarity = rarity
        self.totalForms = totalForms
        self.isShiny = isShiny
        self.nature = nature
        self.profile = profile
        self.hasGrowthBoost = hasGrowthBoost
        self.dittoDisguise = dittoDisguise
        self.dittoRevealed = dittoRevealed
        self.prayers = prayers
        self.form = PokemonForm.resolved(baseID: baseID, form: form)
    }

    // 하위호환 디코딩: 구버전 저장에 없는 부화 속성은 기본값.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        baseID = try c.decode(Int.self, forKey: .baseID)
        pathIDs = try c.decode([Int].self, forKey: .pathIDs)
        // 빈 pathIDs 는 손상 상태 → 디코드 실패시켜 전체 CompanionState 가 기본(알)로 폴백되게 한다.
        guard !pathIDs.isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .pathIDs, in: c, debugDescription: "empty pathIDs")
        }
        if let savedPlan = try c.decodeIfPresent([Int].self, forKey: .plannedPathIDs), !savedPlan.isEmpty {
            plannedPathIDs = savedPlan
        } else {
            plannedPathIDs = pathIDs
        }
        let decodedStageIndex = try c.decode(Int.self, forKey: .stageIndex)
        stageIndex = min(max(0, decodedStageIndex), pathIDs.count - 1)
        usedAtStage = try c.decode(Int.self, forKey: .usedAtStage)
        rarity = try c.decode(Rarity.self, forKey: .rarity)
        totalForms = try c.decode(Int.self, forKey: .totalForms)
        isShiny = try c.decodeIfPresent(Bool.self, forKey: .isShiny) ?? false
        nature = try c.decodeIfPresent(PokemonNature.self, forKey: .nature)
        // 손상된 신규 프로필 하나 때문에 기존 성장 상태 전체를 잃지 않는다. nil이면 스토어가 재마이그레이션한다.
        profile = (try? c.decodeIfPresent(PokemonProfile.self, forKey: .profile)) ?? nil
        hasGrowthBoost = try c.decodeIfPresent(Bool.self, forKey: .hasGrowthBoost) ?? false
        tradeGated = try? c.decodeIfPresent(Bool.self, forKey: .tradeGated)
        dittoDisguise = try c.decodeIfPresent(Int.self, forKey: .dittoDisguise)
        dittoRevealed = try c.decodeIfPresent(Bool.self, forKey: .dittoRevealed) ?? false
        prayers = (try? c.decodeIfPresent(PrayerRecord.self, forKey: .prayers)) ?? nil
        evolution = c.lenient(EvolutionProgress.self, forKey: .evolution, default: EvolutionProgress())
        form = PokemonForm.resolved(baseID: baseID, form: PokemonForm.decoded(from: decoder, keys: "form", "unownForm"))
    }
}

/// A line Pokémon waiting in the Box, exactly as it stopped. `spentAtStore` is `CompanionState.spentTokens` then.
struct StoredLine: Codable, Sendable, Equatable {
    var mon: MonState
    var spentAtStore: Int

    init(mon: MonState, spentAtStore: Int) {
        self.mon = mon
        self.spentAtStore = spentAtStore
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mon = try c.decode(MonState.self, forKey: .mon)
        spentAtStore = c.lenient(Int.self, forKey: .spentAtStore, default: 0)
    }
}

/// An egg waiting in a party slot with the egg fields it had as the line egg (`CompanionState.eggUsage` and the rest).
struct StoredEgg: Codable, Sendable, Equatable {
    var usage = 0
    var tier: Rarity?
    var pendingHatchID: Int?
    var pendingForm: PokemonForm?
    var prayers: PrayerRecord?
    var scouted = false
    var shiny = false

    init(usage: Int = 0, tier: Rarity? = nil, pendingHatchID: Int? = nil, pendingForm: PokemonForm? = nil,
         prayers: PrayerRecord? = nil, scouted: Bool = false, shiny: Bool = false) {
        self.usage = usage
        self.tier = tier
        self.pendingHatchID = pendingHatchID
        self.pendingForm = pendingForm
        self.prayers = prayers
        self.scouted = scouted
        self.shiny = shiny
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        usage = c.lenient(Int.self, forKey: .usage, default: 0)
        tier = c.lenientOptional(Rarity.self, forKey: .tier)
        pendingHatchID = c.lenientOptional(Int.self, forKey: .pendingHatchID)
        pendingForm = c.lenientOptional(PokemonForm.self, forKey: .pendingForm)
        prayers = c.lenientOptional(PrayerRecord.self, forKey: .prayers)
        scouted = c.lenient(Bool.self, forKey: .scouted, default: false)
        shiny = c.lenient(Bool.self, forKey: .shiny, default: false)
    }
}

/// One scout ticket's candidates and the form each one shows and hatches as (species id → form).
struct ScoutDraw: Codable, Sendable, Equatable {
    var ids: [Int]
    var forms: [String: PokemonForm] = [:]

    init(ids: [Int], forms: [String: PokemonForm] = [:]) {
        self.ids = ids
        self.forms = forms
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ids = c.lenient([Int].self, forKey: .ids, default: [])
        forms = c.lenient([String: PokemonForm].self, forKey: .forms, default: [:])
    }
}

/// An egg bought, scouted or won while another egg incubates. It waits, unincubated, until it becomes the line egg.
struct QueuedEgg: Codable, Sendable, Equatable, Identifiable {
    var id: String
    var egg: StoredEgg

    init(id: String = UUID().uuidString, egg: StoredEgg) {
        self.id = id
        self.egg = egg
    }

    /// The species it hatches as, when the player chose it (a scout pick or a prize egg). A shop egg rolls at hatch.
    var shownSpeciesID: Int? { egg.scouted || egg.shiny ? egg.pendingHatchID : nil }
}

/// One Pokémon hatched while the popover was closed: the species it hatched as, every form its carry-over grew it
/// into, and where it ended up once the next queued egg took its slot.
struct HatchRecord: Codable, Sendable, Equatable, Identifiable {
    enum Destination: String, Codable, Sendable { case main, party, box, graduated }
    var id: String
    /// Species ids from the one that hatched to the final one, with their names as shown at the hatch.
    var chain: [Int]
    var names: [String]
    /// The final species' form.
    var form: PokemonForm?
    var isShiny: Bool
    var isFemale = false
    var destination: Destination
    var finalID: Int { chain.last ?? 0 }
    static let limit = 50
}

/// The raised Pokémon (by instance ID) whose next step waits on the player, and when the popover last closed on it.
struct StuckWatch: Codable, Equatable, Sendable {
    var id: String
    var since: Date
}

/// 도감 항목 — 라인 전체(초기→최종) 순서 보존.
struct DexEntry: Codable, Sendable, Identifiable, Equatable {
    /// Version 1 preserves every API language; earlier saves retained only app-supported names.
    static let currentNamesVersion = 1
    var id = UUID().uuidString
    var baseID: Int
    var finalID: Int
    var chainOrder: [Int]   // 초기→최종 종 id
    var rarity: Rarity
    var caughtAt: Date?
    var isShiny = false
    var nature: PokemonNature?
    var form: PokemonForm?
    /// The individual profile at graduation/release. Nil only for pre-profile saves until migration.
    var profile: PokemonProfile?
    /// Prayers said over the egg this individual hatched from. Nil = none (and every pre-prayer save).
    var prayers: PrayerRecord?
    /// Names of the chain's species (speciesID → langCode → name) from older saves, imports and new records.
    /// The store moves them into `SpeciesNameBook` and clears them before every save, so saves carry none.
    var names: [Int: [String: String]]?
    var namesVersion: Int?
    /// 놓아준 시각 — 알을 새로 사서 육성을 포기한 기록. nil = 졸업분(구버전 저장분 포함).
    ///
    /// 두 기록을 한 배열에 두는 이유: 도감(`dexSpecies`)은 종이 어떻게 확보됐는지와 무관하게
    /// **보유 종**을 접는다. 놓아준 개체를 여기 넣지 않으면 그 종이 도감에서 사라진다 —
    /// 수집 화면이 "쌓이기만 한다"는 약속을 깨는 유일한 경로였다.
    var releasedAt: Date?
    /// Display name of the trainer who sent this individual; nil for one hatched here.
    var originalTrainer: String?
    /// Display name of who this individual was traded to. A traded-away entry stays as a released record.
    var tradedTo: String?
    /// Set on arrival by trade; cleared once the trade evolution has been resolved (or found not to exist).
    var tradeEvolutionPending: Bool?
    /// `ItemKind.rawValue` of the trade-evolution item it held when it was sent. Travels in the trade pool entry.
    var tradeHeldItem: String?
    /// The species the sender received for it. Kept until the trade evolution has been resolved.
    var tradePartnerID: Int?
    /// 졸업이 아니라 놓아준 기록인가 — 놓아준 개체는 박스에 나오지 않는다.
    var isReleased: Bool { releasedAt != nil }

    init(id: String = UUID().uuidString,
         baseID: Int, finalID: Int, chainOrder: [Int], rarity: Rarity,
         caughtAt: Date?, isShiny: Bool = false, nature: PokemonNature? = nil,
         profile: PokemonProfile? = nil, names: [Int: [String: String]]? = nil, releasedAt: Date? = nil,
         form: PokemonForm? = nil, prayers: PrayerRecord? = nil, originalTrainer: String? = nil) {
        self.originalTrainer = originalTrainer
        self.id = id
        self.baseID = baseID
        self.finalID = finalID
        self.chainOrder = chainOrder
        self.rarity = rarity
        self.caughtAt = caughtAt
        self.isShiny = isShiny
        self.nature = nature
        self.profile = profile
        self.names = names
        self.namesVersion = chainOrder.allSatisfy { names?[$0]?.isEmpty == false }
            ? Self.currentNamesVersion : nil
        self.releasedAt = releasedAt
        self.prayers = prayers
        self.form = PokemonForm.resolved(baseID: baseID, form: form)
    }

    // 하위호환 디코딩 (MonState 와 동일 이유).
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        baseID = try c.decode(Int.self, forKey: .baseID)
        finalID = try c.decode(Int.self, forKey: .finalID)
        chainOrder = try c.decode([Int].self, forKey: .chainOrder)
        rarity = try c.decode(Rarity.self, forKey: .rarity)
        caughtAt = try c.decodeIfPresent(Date.self, forKey: .caughtAt)
        isShiny = try c.decodeIfPresent(Bool.self, forKey: .isShiny) ?? false
        nature = try c.decodeIfPresent(PokemonNature.self, forKey: .nature)
        // 프로필만 손상되면 개체 기록은 보존하고 프로필을 다시 생성한다.
        profile = (try? c.decodeIfPresent(PokemonProfile.self, forKey: .profile)) ?? nil
        prayers = (try? c.decodeIfPresent(PrayerRecord.self, forKey: .prayers)) ?? nil
        // try? — 구버전(최종체 단일 [String:String]) 형식이 남아 있어도 종별 맵 디코딩 실패 시 nil 로
        // 강등(항목 전체 로드는 유지). 뷰가 line 조회로 백필한다.
        names = (try? c.decodeIfPresent([Int: [String: String]].self, forKey: .names)) ?? nil
        namesVersion = try? c.decodeIfPresent(Int.self, forKey: .namesVersion)
        // 이 필드 이전에 저장된 항목은 전부 졸업분이다 — nil 이 곧 "졸업"이라 마이그레이션이 필요 없다.
        releasedAt = try c.decodeIfPresent(Date.self, forKey: .releasedAt)
        originalTrainer = try? c.decodeIfPresent(String.self, forKey: .originalTrainer)
        tradedTo = try? c.decodeIfPresent(String.self, forKey: .tradedTo)
        tradeEvolutionPending = try? c.decodeIfPresent(Bool.self, forKey: .tradeEvolutionPending)
        tradeHeldItem = try? c.decodeIfPresent(String.self, forKey: .tradeHeldItem)
        tradePartnerID = try? c.decodeIfPresent(Int.self, forKey: .tradePartnerID)
        form = PokemonForm.resolved(baseID: baseID, form: PokemonForm.decoded(from: decoder, keys: "form", "unownForm"))
    }
}

/// 배열 항목별 격리 디코딩 래퍼 — 손상된 한 항목이 배열 전체(및 상위 상태) 디코드를 실패시키지 않게.
/// 각 항목을 `try?` 로 감싸므로 실패 항목은 `value == nil` 이 되고 배열 디코드 자체는 성공한다.
private struct Lossy<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws { value = try? decoder.singleValueContainer().decode(T.self) }
}

extension KeyedDecodingContainer {
    /// 관대 디코드 — 키 없음/null/타입 불일치를 모두 기본값으로 흡수한다. 한 필드 손상이 상태 전체
    /// (도감·인벤토리)를 날리지 않게(부분 복원 > 전면 리셋). 최상위가 JSON 객체가 아닌 전면 손상은 여전히 throw.
    func lenient<T: Decodable>(_ type: T.Type, forKey key: Key, default def: T) -> T {
        (try? decode(type, forKey: key)) ?? def
    }
    func lenientOptional<T: Decodable>(_ type: T.Type, forKey key: Key) -> T? {
        try? decode(type, forKey: key)
    }
}

/// 영속 상태(Application Support JSON). 포켓몬 전환 — 이전 커스텀 캐릭터 상태는 폐기(새로 시작).
struct CompanionState: Codable, Sendable, Equatable {
    // 토큰: 설치 이후만 측정
    var installBaselineSet = false
    var usedSinceInstall = 0
    // 상점에서 쓴 토큰 누적(재화 지출 원장). 잔액은 `CompanionStore.availableTokens`.
    // 성장 미터(usedSinceInstall)는 불변 — 구매는 이 값만 올려 잔액을 깎는다(성장 되감김 없음).
    var spentTokens = 0
    // 현재 알이 생긴 뒤 쓴 토큰(부화 인큐베이션). 누적(usedSinceInstall)과 별개 — 졸업 후 새 알마다 0.
    var eggUsage = 0
    /// Growth earned by clicking the pet, in tokens. Applied like token growth but kept out of usage stats and the wallet.
    var clickGrowth = 0
    // 현재 알이 보증하는 등급 하한(프리미엄 알). nil = 보증 없음(무료 알·기본 알).
    // ★영속이어야 한다 — 구매 시점엔 종을 못 정한다(롤에 네트워크가 필요). 보증을 상태에 적어 두고
    // 롤이 그것을 읽어야 오프라인·재시작을 건너서도 산 것을 받는다. 부화·졸업 때 nil 로 소비된다.
    var eggTier: Rarity?
    // 알 상태에서 미리 롤해둔 부화 종(프리패칭) — 부화 순간 네트워크 딜레이 제거. 재시작에도 유지.
    var pendingHatchID: Int?
    /// The form is chosen with the species so prefetch warms the exact sprite that will hatch.
    var pendingForm: PokemonForm?
    /// Prayers said over the current egg (nil until the first one). Egg-scoped like `eggUsage`:
    /// reset by `resetEggPrayers` whenever a new egg starts and copied onto the hatched individual.
    var eggPrayers: PrayerRecord?
    /// 오늘 사용량 적립 기준값 — 프로바이더별로 독립 관리한다.
    ///
    /// `nil`은 aggregate `claimedTodayTokens`만 가지고 있던 구버전 세이브가 아직 첫 유효
    /// snapshot을 기준으로 seed되지 않았다는 뜻이다. 첫 update에서 현재 프로바이더 값을
    /// 기준값으로만 저장하고, 과거 사용량은 소급 지급하지 않는다. 빈 map은 이미 seed된 뒤
    /// 오늘 보고한 프로바이더가 없는 정상 상태와 구분되어야 하므로 `nil`과 별도로 유지한다.
    /// 키는 `UsageProvider.id`를 그대로 사용한다.
    var claimedTodayTokensByProvider: [String: Int]? = nil
    var lastDate = ""
    // 현재 포켓몬(없으면 알)
    var active: MonState?
    // 메뉴바와 플로팅 펫에 고정한 대표 종. nil = 현재 키우는 포켓몬(또는 알)을 그대로 따라간다.
    // 종 단위 선택이라 성격 같은 개체 정보는 들고 있지 않는다. 선택 가능한 범위는 도감과 동일하게
    // 졸업분 + 현재 개체의 도달 단계이며, 그 범위에서 빠지면 reconcileRepresentativeSelection 이 nil 로 복구한다.
    var representativeSpeciesID: Int? = nil
    var representativeForm: PokemonForm? = nil
    /// Party ball slots, slot 1 first, at most `partySize`. Slot 1 is the main (`mainPartyID`). A slot holds an
    /// instance ID (a graduate, a stored line, the line in `active`) or an egg id (`eggID`, a `storedEggs` key).
    var party: [String] = []
    static let partySize = 6
    /// Stable id of the egg in the egg fields while `active` is nil; the hatched Pokémon takes it as its instance ID.
    var eggID: String? = nil
    /// Eggs waiting in a party slot, by egg id. Each keeps its own incubation until it becomes the line egg again.
    var storedEggs: [String: StoredEgg] = [:]
    /// Eggs waiting their turn, first in line first. Not a party slot and not the Box: the head becomes the line egg
    /// whenever a new one is needed.
    var eggQueue: [QueuedEgg] = []
    /// Pokémon hatched since the popover was last opened, oldest first.
    var unseenHatches: [HatchRecord] = []
    /// A save without the field is 0 and builds its party once from the raised Pokémon and its old friends.
    var partyVersion = CompanionState.currentPartyVersion
    static let currentPartyVersion = 2
    var expShareRefund = 0
    /// `DexEntry.id` of the graduate the player raises in place of the line in `active` / the egg fields. While it
    /// is set that line is parked: a Pokémon keeps growing in its party slot and graduates once it is the main
    /// again, an egg waits. Nil is the plain behavior, and every save from before this field.
    var raisedEntryID: String? = nil
    /// `spentTokens` when the line was parked; resuming shifts its spend baseline by what was spent meanwhile.
    var parkedSpentTokens: Int? = nil
    /// `DexEntry.id` → evolution progress of a graduate whose form can still evolve (one graduated by skipping
    /// a blocked step). It grows while that graduate is in the party. Kept off `DexEntry`, which travels in trades.
    var graduateEvolution: [String: EvolutionProgress] = [:]
    /// Instance ID → a line Pokémon sent to the Box before it graduated. Its released `dex` record keeps the species.
    var storedLines: [String: StoredLine] = [:]
    var stuckWatch: StuckWatch? = nil
    /// Instance ID → the species it was when the player chose to keep waiting; void once it evolves.
    var keepWaiting: [String: Int] = [:]
    // 도감
    var dex: [DexEntry] = []
    // 소유한 (base,final) 쌍 — 분기 다양성용
    var collectedFinals: Set<String> = []
    var language: AppLanguage = .systemDefault   // 신규 설치 = 시스템 로케일
    // 인벤토리 (ItemKind.rawValue → 개수)
    var inventory: [String: Int] = [:]
    // 스카우트 티켓으로 뽑아 둔 후보(ScoutPool.key → 종 id). 고르기 전에 닫아도 같은 후보를 다시 보이려고 영속.
    var scoutDraws: [String: [Int]] = [:]
    /// The form each drawn candidate shows and hatches as (ScoutPool.key → species id → form), for lines with forms.
    var scoutDrawForms: [String: [String: PokemonForm]] = [:]
    /// Draws for the pool's second ticket onward, in ticket order. The first ticket's draw is `scoutDraws`.
    var scoutMoreDraws: [String: [ScoutDraw]] = [:]
    // 지금 품은 알이 스카우트로 고른 종인가 — 메타몽 위장 롤을 건너뛰어 고른 종이 그대로 부화하게 한다.
    var scoutedEgg = false
    /// The egg being incubated is a hidden boss prize and hatches shiny.
    var shinyEgg = false
    // 지닌 도구: 개체 instanceID → 인벤토리 키. 단 도구는 인벤토리에서 빠져 있다(뗄 때 돌아온다).
    var heldItems: [String: String] = [:]
    /// Party id (instance ID or egg id) → `BallSkin.rawValue`. Putting it on took one out of the bag for good.
    var ballSkins: [String: String] = [:]
    // 사탕 지급 엣지 상태(창 key → 지급한 tier). ★영속 — notifiedTier(인메모리)와 달리 재시작 무한지급 방지.
    var candyGrantTier: [String: Int] = [:]
    // 창 key → 마지막으로 본 epoch(`resets_at`). util 이 계속 100%여도 epoch 교체로 재무장(#326).
    var candyWindowEpoch: [String: String] = [:]
    // 사탕 지급 첫 실행 시드 완료 — 업데이트 직후 이미 100%였던 창의 소급 지급 차단.
    var candyFeatureSeeded = false
    // 세대(지역) 도감 완성 알림을 이미 보낸 배지 키. 재시작마다 다시 알리지 않게 영속.
    var notifiedDexCompletions: Set<String> = []
    // 완성 추적 첫 실행 시드 완료 — 기능 출시 전 이미 완성한 세대에 알림 폭주를 막는다(candyFeatureSeeded 패턴).
    var dexCompletionsSeeded = false
    // 지역 도감 완성 보상을 이미 받은 지역(PokedexRegion.rawValue). 지역당 1회. 보상은 알림과 별개로 영속한다 —
    // 알림 시드는 업데이트 전 완성분을 "이미 알림"으로 처리하지만 보상은 그 지역도 한 번 받아야 한다.
    var rewardedDexRegions: Set<String> = []
    /// Ids of trades already applied here, newest last (capped); a trade the bot sends again is skipped.
    var appliedTradeIDs: [String] = []
    /// The highest Slack remote op id applied or cancelled here; ops at or below it are never applied again.
    var remoteOpsLastID = 0
    /// Remote op results the bot has not acknowledged yet, oldest first (capped).
    var remoteOpResults: [RemoteOpResult] = []
    /// The bot database `remoteOpsLastID` counts in; nil until a bot names one.
    var remoteOpsEpoch: String? = nil
    /// Which token tables the stored egg/stage credits and profile growth are in. A save without the field is v1.
    var economyVersion = PokemonBalance.economyVersion
    var growthMode = GrowthMode.token
    /// Off: a step that opens by itself waits for the Evolve button. A save without the field evolves on its own.
    var autoEvolve = true
    /// Virtual tokens earned by active time. Part of the wallet, kept out of `usedSinceInstall` and usage stats.
    var timeCredit = 0
    /// When token mode last began, and when real usage last grew. Drive the "no usage" hint.
    var tokenModeSince: Date?
    var lastUsageAt: Date?
    var idleHintDismissed = false
    /// A new save never had the leftovers; one without the field decodes as false.
    var leftoverEvolutionItemsReturned = true
    /// A save from before evolution kept Urshifu's style lacks the field and decodes as false.
    var urshifuStylesRepaired = true
    /// A save from before growth skipped held-item trade steps lacks the field and decodes as false.
    var unearnedTradeStepsReverted = true
    /// Gym badges, Hall of Fame and hideout marks; a save from before gyms has none.
    var gymBadges = GymBadges()
    /// Battle tower BP, entry and records; a save from before the tower has none.
    var tower = TowerProgress()
    /// Coworker ids (`BattleInfo.Coworker.id`) beaten at least once in a ghost battle; a save from before has none.
    var coworkerTrophies: Set<String> = []

    init() {}

    // 하위호환 + 손상 복원 디코딩: 누락 키·타입 불일치·일부 손상 필드를 모두 기본값으로 흡수한다 —
    // 한 필드가 깨져도 상태 전체(도감·인벤토리)를 날리지 않는다(부분 복원). 최상위가 JSON 객체가 아닌
    // 전면 손상만 throw → load() 가 원본을 .corrupt 로 백업하고 fresh 로 시작.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        installBaselineSet = c.lenient(Bool.self, forKey: .installBaselineSet, default: false)
        usedSinceInstall   = c.lenient(Int.self, forKey: .usedSinceInstall, default: 0)
        spentTokens        = c.lenient(Int.self, forKey: .spentTokens, default: 0)
        eggUsage           = c.lenient(Int.self, forKey: .eggUsage, default: 0)
        clickGrowth        = c.lenient(Int.self, forKey: .clickGrowth, default: 0)
        // 모르는 rawValue 는 nil(보증 없음)로 강등 — 관대 디코딩의 안전한 방향(있지도 않은 보증을 만들지 않는다).
        eggTier            = c.lenientOptional(Rarity.self, forKey: .eggTier)
        pendingHatchID     = c.lenientOptional(Int.self, forKey: .pendingHatchID)
        pendingForm        = PokemonForm.resolved(baseID: pendingHatchID ?? 0,
            form: PokemonForm.decoded(from: decoder, keys: "pendingForm", "pendingUnownForm"))
        eggPrayers         = c.lenientOptional(PrayerRecord.self, forKey: .eggPrayers)
        if c.contains(.claimedTodayTokensByProvider) {
            claimedTodayTokensByProvider = c.lenient([String: Int].self,
                                                      forKey: .claimedTodayTokensByProvider,
                                                      default: [:])
        } else {
            // 구버전의 aggregate claimedTodayTokens 키는 의도적으로 읽지 않는다. 프로바이더별
            // 분해가 불가능하므로 다음 CompanionStore.update에서 현재 snapshot을 기준점으로 seed한다.
            claimedTodayTokensByProvider = nil
        }
        lastDate           = c.lenient(String.self, forKey: .lastDate, default: "")
        // active 손상(빈 pathIDs 등) → 알로 폴백하되 도감·인벤토리는 보존.
        active             = c.lenientOptional(MonState.self, forKey: .active)
        representativeSpeciesID = c.lenientOptional(Int.self, forKey: .representativeSpeciesID)
        representativeForm = PokemonForm.storedForm(speciesID: representativeSpeciesID ?? 0,
            form: PokemonForm.decoded(from: decoder, keys: "representativeForm", "representativeUnownForm"))
        party              = c.lenient([String].self, forKey: .party, default: [])
        eggID              = c.lenientOptional(String.self, forKey: .eggID)
        storedEggs         = c.lenient([String: Lossy<StoredEgg>].self, forKey: .storedEggs, default: [:])
            .compactMapValues(\.value)
        eggQueue           = c.lenient([Lossy<QueuedEgg>].self, forKey: .eggQueue, default: []).compactMap(\.value)
        unseenHatches      = c.lenient([Lossy<HatchRecord>].self, forKey: .unseenHatches, default: []).compactMap(\.value)
        partyVersion       = c.lenient(Int.self, forKey: .partyVersion, default: 0)
        raisedEntryID      = c.lenientOptional(String.self, forKey: .raisedEntryID)
        parkedSpentTokens  = c.lenientOptional(Int.self, forKey: .parkedSpentTokens)
        graduateEvolution  = c.lenient([String: EvolutionProgress].self, forKey: .graduateEvolution, default: [:])
        storedLines        = c.lenient([String: Lossy<StoredLine>].self, forKey: .storedLines, default: [:])
            .compactMapValues(\.value)
        expShareRefund     = c.lenient(Int.self, forKey: .expShareRefund, default: 0)
        stuckWatch         = c.lenientOptional(StuckWatch.self, forKey: .stuckWatch)
        keepWaiting        = c.lenient([String: Int].self, forKey: .keepWaiting, default: [:])
        // 도감은 항목별 격리 — 손상 항목 하나가 도감 전체를 날리지 않게.
        dex                = c.lenient([Lossy<DexEntry>].self, forKey: .dex, default: []).compactMap(\.value)
        reconcileRaised()
        let legacy = try? decoder.container(keyedBy: LegacyKeys.self)
        if partyVersion < 1 {
            party = (legacy?.lenient([String].self, forKey: .friendEntryIDs, default: []) ?? []).map(Self.boxID(ofFriendKey:))
        }
        reconcileParty()
        collectedFinals    = c.lenient(Set<String>.self, forKey: .collectedFinals, default: [])
        language           = c.lenient(AppLanguage.self, forKey: .language, default: .systemDefault)
        inventory          = c.lenient([String: Int].self, forKey: .inventory, default: [:])
        if partyVersion < 2 {
            refundExpShares(attached: legacy?.lenient([String].self, forKey: .expShareHolders, default: []).count ?? 0)
        }
        partyVersion = Self.currentPartyVersion
        scoutDraws         = c.lenient([String: [Int]].self, forKey: .scoutDraws, default: [:])
        scoutDrawForms     = c.lenient([String: [String: PokemonForm]].self, forKey: .scoutDrawForms, default: [:])
        scoutMoreDraws     = c.lenient([String: [ScoutDraw]].self, forKey: .scoutMoreDraws, default: [:])
        scoutedEgg         = c.lenient(Bool.self, forKey: .scoutedEgg, default: false)
        shinyEgg           = c.lenient(Bool.self, forKey: .shinyEgg, default: false)
        heldItems          = c.lenient([String: String].self, forKey: .heldItems, default: [:])
        ballSkins          = c.lenient([String: String].self, forKey: .ballSkins, default: [:])
        candyGrantTier     = c.lenient([String: Int].self, forKey: .candyGrantTier, default: [:])
        candyWindowEpoch   = c.lenient([String: String].self, forKey: .candyWindowEpoch, default: [:])
        candyFeatureSeeded = c.lenient(Bool.self, forKey: .candyFeatureSeeded, default: false)
        notifiedDexCompletions = c.lenient(Set<String>.self, forKey: .notifiedDexCompletions, default: [])
        dexCompletionsSeeded = c.lenient(Bool.self, forKey: .dexCompletionsSeeded, default: false)
        rewardedDexRegions = c.lenient(Set<String>.self, forKey: .rewardedDexRegions, default: [])
        appliedTradeIDs    = c.lenient([String].self, forKey: .appliedTradeIDs, default: [])
        remoteOpsLastID    = c.lenient(Int.self, forKey: .remoteOpsLastID, default: 0)
        remoteOpResults    = c.lenient([RemoteOpResult].self, forKey: .remoteOpResults, default: [])
        remoteOpsEpoch     = c.lenientOptional(String.self, forKey: .remoteOpsEpoch)
        economyVersion     = c.lenient(Int.self, forKey: .economyVersion, default: 1)
        growthMode         = c.lenient(GrowthMode.self, forKey: .growthMode, default: .token)
        autoEvolve         = c.lenient(Bool.self, forKey: .autoEvolve, default: true)
        timeCredit         = c.lenient(Int.self, forKey: .timeCredit, default: 0)
        tokenModeSince     = c.lenientOptional(Date.self, forKey: .tokenModeSince)
        lastUsageAt        = c.lenientOptional(Date.self, forKey: .lastUsageAt)
        idleHintDismissed  = c.lenient(Bool.self, forKey: .idleHintDismissed, default: false)
        leftoverEvolutionItemsReturned = c.lenient(Bool.self, forKey: .leftoverEvolutionItemsReturned, default: false)
        urshifuStylesRepaired = c.lenient(Bool.self, forKey: .urshifuStylesRepaired, default: false)
        unearnedTradeStepsReverted = c.lenient(Bool.self, forKey: .unearnedTradeStepsReverted, default: false)
        gymBadges          = c.lenient(GymBadges.self, forKey: .gymBadges, default: GymBadges())
        tower              = c.lenient(TowerProgress.self, forKey: .tower, default: TowerProgress())
        coworkerTrophies   = c.lenient(Set<String>.self, forKey: .coworkerTrophies, default: [])
    }

    /// 지금 가진(놓아주지 않은) 개체의 instanceID — 지닌 도구를 달 수 있는 대상.
    var ownedInstanceIDs: Set<String> {
        var ids = Set(dex.filter { $0.releasedAt == nil }.map(\.id))
        if let id = active?.profile?.instanceID { ids.insert(id) }
        return ids.union(storedLines.keys)
    }

    /// 지금 가진 개체의 종 — 키우는 개체의 현재 종과 도감의 최종 종.
    var ownedSpeciesIDs: Set<Int> {
        var ids = Set(dex.filter { $0.releasedAt == nil }.map(\.finalID))
        if let id = active?.currentID { ids.insert(id) }
        return ids
    }

    func heldItemSlug(of instanceID: String) -> String? {
        guard let key = heldItems[instanceID] else { return nil }
        return ItemKind(rawValue: key)?.heldItemSlug ?? MegaStone.stone(inventoryKey: key)?.slug
    }

    /// 놓아준 개체·알 수 없는 도구에 달린 항목을 가방으로 돌려보낸다(도구가 사라지지 않게).
    mutating func returnOrphanedHeldItems() {
        guard !heldItems.isEmpty else { return }
        let owned = ownedInstanceIDs
        for (instanceID, key) in heldItems {
            let known = ItemKind(rawValue: key) != nil || MegaStone.stone(inventoryKey: key) != nil
            guard !owned.contains(instanceID) || !known else { continue }
            if known { inventory[key, default: 0] += 1 }
            heldItems[instanceID] = nil
        }
    }

    /// Once per save: an evolution item with no battle use, left on a Pokémon past the step that names it and named by
    /// no step out of its species, goes back to the bag.
    mutating func returnLeftoverEvolutionItems() {
        guard !leftoverEvolutionItemsReturned else { return }
        leftoverEvolutionItemsReturned = true
        var chains: [String: [Int]] = [:]
        for entry in dex where entry.releasedAt == nil { chains[entry.id] = entry.chainOrder + [entry.finalID] }
        for (id, line) in storedLines { chains[id] = Array(line.mon.pathIDs.prefix(line.mon.stageIndex + 1)) }
        if let mon = active, let id = mon.profile?.instanceID { chains[id] = Array(mon.pathIDs.prefix(mon.stageIndex + 1)) }
        for (id, key) in heldItems {
            guard let kind = ItemKind(rawValue: key), kind.isEvolutionHeld, kind.heldItemSlug == nil,
                  let chain = chains[id], let species = chain.last else { continue }
            let naming = EvolutionRules.table.filter { $0.heldItemsUsed.contains(kind) }
            guard naming.contains(where: { chain.contains($0.species) }),
                  !naming.contains(where: { $0.from == species }) else { continue }
            heldItems[id] = nil
            inventory[key, default: 0] += 1
        }
    }

    /// Once per save from before evolution kept Urshifu's style. Only a spent Scroll of Waters, no Scroll of Darkness
    /// ever owned and a single Urshifu settle it: that Urshifu is Rapid Strike. Anything else stays as it was.
    mutating func repairUrshifuStyles() {
        guard !urshifuStylesRepaired else { return }
        urshifuStylesRepaired = true
        let urshifu = 892
        guard inventory[ItemKind.scrollOfWaters.rawValue] == 0, inventory[ItemKind.scrollOfDarkness.rawValue] == nil,
              let rapid = EvolutionRules.rule(for: urshifu)?.itemForms[.scrollOfWaters] else { return }
        func reached(_ mon: MonState) -> Bool { mon.pathIDs.prefix(mon.stageIndex + 1).contains(urshifu) }
        var ids = Set(dex.filter { $0.finalID == urshifu }.map(\.id))
        ids.formUnion(storedLines.filter { reached($0.value.mon) }.keys)
        let activeID = active.flatMap { reached($0) ? $0.profile?.instanceID ?? "" : nil }
        if let activeID { ids.insert(activeID) }
        guard ids.count == 1, let id = ids.first else { return }
        if id == activeID { active?.form = rapid }
        storedLines[id]?.mon.form = rapid
        for index in dex.indices where dex[index].id == id && dex[index].finalID == urshifu { dex[index].form = rapid }
    }

    /// Everything that can wear a ball: owned Pokémon and every egg, which hands its id to the Pokémon it hatches.
    var ballSkinHolderIDs: Set<String> {
        ownedInstanceIDs.union(storedEggs.keys).union([eggID].compactMap { $0 })
    }

    func ballSkin(of id: String) -> BallSkin? { ballSkins[id].flatMap(BallSkin.init(rawValue:)) }

    func ownsBall(_ ball: BallSkin) -> Bool { inventory[ball.inventoryKey, default: 0] > 0 }

    /// A skin leaves with its Pokémon or egg. A worn ball is no longer in the Bag, so the Bag count does not matter.
    mutating func dropOrphanedBallSkins() {
        guard !ballSkins.isEmpty else { return }
        let holders = ballSkinHolderIDs
        ballSkins = ballSkins.filter { id, _ in holders.contains(id) && ballSkin(of: id) != nil }
    }

    /// A Keep waiting mark leaves with its Pokémon.
    mutating func dropOrphanedKeepWaiting() {
        guard !keepWaiting.isEmpty else { return }
        let owned = ownedInstanceIDs
        keepWaiting = keepWaiting.filter { owned.contains($0.key) }
    }

    /// 졸업 기록 또는 현재 개체가 실제로 도달한 단계에 이 종이 포함되는가.
    /// 도감 전체 표시 모델을 만들지 않고 대표 종 하나만 확인하는 경량 경로다.
    func ownsSpecies(_ speciesID: Int, form: PokemonForm? = nil) -> Bool {
        let form = PokemonForm.resolved(speciesID: speciesID, form: form)
        if dex.contains(where: {
            $0.chainOrder.contains(speciesID)
                && PokemonForm.resolved(speciesID: speciesID, form: $0.form) == form
        }) { return true }
        guard let active else { return false }
        return active.pathIDs.prefix(active.stageIndex + 1).contains(speciesID)
            && PokemonForm.resolved(speciesID: speciesID, form: active.form) == form
    }

    func hasCollectedFinal(forBaseID baseID: Int) -> Bool {
        collectedFinals.contains { $0.hasPrefix("\(baseID):") }
    }

    /// Match Pokédex ownership, including the active Pokémon and released catch records.
    /// Normal and shiny individuals of the same form contribute once.
    func collectedForms(speciesID: Int) -> Set<PokemonForm> {
        guard PokemonForm.hasForms(speciesID: speciesID) else { return [] }
        var forms = Set(dex.filter { $0.chainOrder.contains(speciesID) }.compactMap {
            PokemonForm.resolved(speciesID: speciesID, form: $0.form)
        })
        if let active, active.pathIDs.prefix(active.stageIndex + 1).contains(speciesID),
           let form = PokemonForm.resolved(speciesID: speciesID, form: active.form) {
            forms.insert(form)
        }
        return forms
    }

    /// Hatch roll weights: a form counts as collected once every species of the line that shows it
    /// is owned in it, so a Sandy Burmy that became Mothim still leaves Sandy Wormadam to find.
    func collectedLineForms(baseID: Int) -> Set<PokemonForm> {
        let owned = PokemonForm.formSpecies(baseID: baseID).map { ($0, collectedForms(speciesID: $0)) }
        return Set(PokemonForm.lineForms(baseID: baseID).filter { form in
            owned.allSatisfy { speciesID, forms in
                !PokemonForm.forms(speciesID: speciesID).contains(form) || forms.contains(form)
            }
        })
    }

    /// 보유한 특정 종의 이로치 여부. 졸업 기록과 현재 도달 단계만 훑으며 이름·정렬·희귀도 등
    /// 도감 표시 모델은 계산하지 않는다. 위장 중인 메타몽의 이로치는 리빌 전까지 숨긴다.
    func ownsShinySpecies(_ speciesID: Int, form: PokemonForm? = nil) -> Bool {
        let form = PokemonForm.resolved(speciesID: speciesID, form: form)
        if dex.contains(where: {
            $0.isShiny && $0.chainOrder.contains(speciesID)
                && PokemonForm.resolved(speciesID: speciesID, form: $0.form) == form
        }) { return true }
        guard let active,
              active.pathIDs.prefix(active.stageIndex + 1).contains(speciesID),
              PokemonForm.resolved(speciesID: speciesID, form: active.form) == form else { return false }
        return active.displaysShiny
    }

    /// Whether the newest individual of this species is female, for the fixed representative's sprite.
    func newestIndividualIsFemale(_ speciesID: Int, form: PokemonForm? = nil) -> Bool {
        let form = PokemonForm.resolved(speciesID: speciesID, form: form)
        if let active,
           active.pathIDs.prefix(active.stageIndex + 1).contains(speciesID),
           PokemonForm.resolved(speciesID: speciesID, form: active.form) == form {
            return active.profile?.gender == .female
        }
        let newest = dex
            .filter { $0.chainOrder.contains(speciesID) && PokemonForm.resolved(speciesID: speciesID, form: $0.form) == form }
            .max { ($0.caughtAt ?? .distantPast) < ($1.caughtAt ?? .distantPast) }
        return newest?.profile?.gender == .female
    }

    /// Forget the prayers of the previous egg. Call on every path that starts a new egg (or consumes this one).
    mutating func resetEggPrayers() { eggPrayers = nil }

    private enum LegacyKeys: String, CodingKey { case friendEntryIDs, expShareHolders }

    mutating func refundExpShares(attached: Int) {
        let inBag = min(max(0, inventory.removeValue(forKey: ExpShareRefund.inventoryKey) ?? 0), ExpShareRefund.prices.count)
        expShareRefund = ExpShareRefund.tokens(copies: inBag + attached)
    }

    /// The Box id a pre-party `friendEntryIDs` key stands for: stored lines carried a prefix.
    static func boxID(ofFriendKey key: String) -> String {
        let prefix = "stored:"
        return key.hasPrefix(prefix) ? String(key.dropFirst(prefix.count)) : key
    }

    /// The line in `active` or the egg in the egg fields. It is the main unless a graduate is raised.
    var linePartyID: String? { active.map { $0.profile?.instanceID } ?? eggID }

    var mainPartyID: String? { raisedEntryID ?? linePartyID }

    /// The line parked under a raised graduate: it waits in a slot until it is raised again.
    var parkedPartyID: String? { raisedEntryID == nil ? nil : linePartyID }

    /// Members that have nowhere else to be: the main, the parked line and waiting eggs. Never sent to the Box.
    var pinnedPartyIDs: [String] {
        [mainPartyID, parkedPartyID].compactMap { $0 } + storedEggs.keys.sorted()
    }

    /// A graduate or stored line: it lives in the Box, so leaving the party loses nothing.
    func isBoxMember(_ id: String) -> Bool {
        storedLines[id] != nil || dex.contains { $0.id == id && !$0.isReleased }
    }

    func isInParty(_ id: String) -> Bool { party.contains(id) }

    var isPartyFull: Bool { party.count >= Self.partySize }

    /// Keeps slot 1 the main, every pinned member in a slot, Box members only while owned, each id once, and the
    /// party at `partySize` by dropping the last Box members to the Box. Call wherever the dex, the Box, the egg
    /// or the raised Pokémon can change.
    mutating func reconcileParty() {
        mintLineEggIfNeeded()
        let pinned = pinnedPartyIDs
        var seen = Set<String>()
        party = party.filter { (pinned.contains($0) || isBoxMember($0)) && seen.insert($0).inserted }
        if let main = mainPartyID {
            party.removeAll { $0 == main }
            party.insert(main, at: 0)
        }
        for id in pinned.reversed() where !party.contains(id) {
            party.insert(id, at: min(1, party.count))
        }
        while party.count > Self.partySize, let last = party.lastIndex(where: { !pinned.contains($0) }) {
            party.remove(at: last)
        }
    }

    /// Puts a new main in slot 1 without moving anyone else. The member it replaces takes the main's old slot, else
    /// the first free one, where a full party sends its last Box member away. With `replacedLeaves` the replaced
    /// member goes to the Box instead.
    mutating func seatMain(replacedLeaves: Bool = false) {
        mintLineEggIfNeeded()
        defer { reconcileParty() }
        guard let main = mainPartyID, let replaced = party.first else { return }
        let freed = party.firstIndex(of: main)
        party[0] = main
        guard !replacedLeaves else { return }
        if let freed { party[freed] = replaced } else { party.append(replaced) }
    }

    /// A new line egg is the head of the queue when one waits, else a fresh egg.
    private mutating func mintLineEggIfNeeded() {
        guard active == nil, eggID == nil else { return }
        if eggQueue.isEmpty {
            eggID = UUID().uuidString
        } else {
            loadLineEgg(eggQueue.removeFirst())
        }
    }

    /// Fills the line egg fields from `queued`. Every egg that becomes the line egg passes through here.
    mutating func loadLineEgg(_ queued: QueuedEgg) {
        let egg = queued.egg
        eggID = queued.id
        eggUsage = egg.usage
        eggTier = egg.tier
        pendingHatchID = egg.pendingHatchID
        pendingForm = egg.pendingForm
        eggPrayers = egg.prayers
        scoutedEgg = egg.scouted
        shinyEgg = egg.shiny
    }

    /// Party members other than the main that stand beside it as Pokémon: graduates and stored lines.
    var partnerBoxIDs: [String] { party.dropFirst().filter(isBoxMember) }

    /// The graduate being raised now; nil when the line in `active` (or its egg) is the one raised.
    var raisedEntry: DexEntry? {
        guard let id = raisedEntryID else { return nil }
        return dex.first { $0.id == id && !$0.isReleased }
    }

    /// The species, shininess and form to show for this save: the raised graduate, else the line Pokémon.
    var currentPokemonPreview: (speciesID: Int?, isShiny: Bool, form: PokemonForm?, isFemale: Bool) {
        if let graduate = raisedEntry {
            return (graduate.finalID, graduate.isShiny, PokemonForm.resolved(speciesID: graduate.finalID, form: graduate.form),
                    graduate.profile?.gender == .female)
        }
        guard let line = active else { return (nil, false, nil, false) }
        return (line.currentID, line.displaysShiny, PokemonForm.resolved(speciesID: line.currentID, form: line.form),
                line.profile?.gender == .female)
    }

    /// The pointer only means something while its entry is an owned graduate. Call wherever the dex can change.
    mutating func reconcileRaised() {
        guard raisedEntryID != nil, raisedEntry == nil else { return }
        resumeParkedLine()
    }

    /// Clears the pointer so the parked line is raised again. Its evolution gate resumes where it stood: spending
    /// and battles that happened while it was parked do not count toward it.
    mutating func resumeParkedLine(now: Date = Date()) {
        raisedEntryID = nil
        defer { parkedSpentTokens = nil }
        guard active != nil, let parked = parkedSpentTokens else { return }
        active!.evolution.spentBaseline += max(0, spentTokens - parked)
        if active!.evolution.battleCursor != nil { active!.evolution.battleCursor = now }
    }

    /// A released or traded-away graduate takes its evolution progress with it.
    mutating func dropOrphanedGraduateEvolution() {
        guard !graduateEvolution.isEmpty else { return }
        let owned = Set(dex.lazy.filter { !$0.isReleased }.map(\.id))
        graduateEvolution = graduateEvolution.filter { owned.contains($0.key) }
    }

    /// 대표 포켓몬은 사용자가 현재 보유한 종만 가리킨다. Fresh Egg·메타몽 리빌·손편집 세이브가
    /// 유령 종을 메뉴바와 플로팅 펫에 영구히 남기지 않게 한다.
    mutating func reconcileRepresentativeSelection() {
        guard let selected = representativeSpeciesID else {
            representativeForm = nil
            return
        }
        representativeForm = PokemonForm.storedForm(speciesID: selected, form: representativeForm)
        if !ownsSpecies(selected, form: representativeForm) {
            representativeSpeciesID = nil
            representativeForm = nil
        }
    }
}

// NOTE: 부화 후보는 더 이상 하드코딩하지 않는다 — CompanionStore.chooseBase() 가
// PokéAPI 전수(지원 범위)를 capture_rate 가중 rejection sampling 으로 선정한다.
