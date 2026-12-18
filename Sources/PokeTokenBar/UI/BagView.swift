import SwiftUI

/// 가방(인벤토리) — 소유 아이템 카드 + 사용. 빈 상태는 움직이는 잠만보(컬렉션의 피카츄 패턴).
@MainActor
struct BagView: View {
    let store: CompanionStore
    let nav: PopoverNavigation
    @State private var category: ItemCategory?

    /// The ticket whose scout screen is open, and how many of its tickets it shows; it replaces the list while set.
    @State private var scoutPool: ScoutPool?
    @State private var scoutCount = 1

    init(store: CompanionStore, nav: PopoverNavigation, initialCategory: ItemCategory? = nil) {
        self.store = store
        self.nav = nav
        _category = State(initialValue: initialCategory)
    }

    var body: some View {
        if let pool = scoutPool, scoutCount > 1 {
            ScoutBatchView(store: store, pool: pool, count: scoutCount,
                           onPicked: { scoutPool = nil; nav.tab = .home },
                           onBack: { scoutPool = nil })
                .frame(height: 520)
        } else if let pool = scoutPool {
            ScoutPickerView(store: store, pool: pool,
                            onPicked: { scoutPool = nil; nav.tab = .home },
                            onBack: { scoutPool = nil })
                .frame(height: 520)
        } else if store.bagIsEmpty {
            emptyState
        } else {
            // 고정 높이 — 컬렉션과 동일(팝오버 재오픈 시 fitting size 축소 방지).
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ItemCategoryChips(categories: store.bagCategories, selection: $category, l: store.l)
                    ForEach(store.bagListItems(in: category), id: \.kind) { item in
                        ItemCard(store: store, nav: nav, kind: item.kind, count: item.count)
                    }
                    if category == nil || category == .heldItem {
                        HeldItemSections(sections: store.ownedBattleSections, l: store.l) { kind in
                            ItemCard(store: store, nav: nav, kind: kind, count: store.itemCount(kind))
                        }
                    }
                    if category == nil || category == .egg {
                        ForEach(store.ownedPrizeEggs, id: \.speciesID) { egg in
                            PrizeEggCard(store: store, speciesID: egg.speciesID, count: egg.count) { nav.tab = .home }
                        }
                    }
                    if category == nil || category == .scout {
                        ForEach(store.ownedScoutTickets, id: \.pool) { ticket in
                            ScoutTicketCard(store: store, pool: ticket.pool, count: ticket.count,
                                            onOpen: { scoutCount = 1; scoutPool = ticket.pool },
                                            onOpenAll: { scoutCount = $0; scoutPool = ticket.pool })
                        }
                    }
                    ForEach(store.ownedMegaStones(in: category), id: \.stone) { item in
                        MegaStoneCard(l: store.l, stone: item.stone, count: item.count)
                    }
                    ForEach(store.baggedBalls(in: category), id: \.self) { ball in
                        BallBagCard(store: store, ball: ball)
                    }
                }
                .reservesScrollerLane()
            }
            .frame(height: 520)
        }
    }

    /// 빈 가방 — 움직이는 잠만보(143) + 안내(특정 아이템명 미언급, 확장 대비).
    private var emptyState: some View {
        VStack(spacing: 10) {
            SpriteView(speciesID: 143, size: 96, animated: true)   // 잠만보(움직임)
            Text(store.l.bagEmptyTitle)
                .font(.callout.weight(.semibold))
            Button(store.l.shop) { nav.tab = .shop }
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
    }
}

/// A hidden boss prize egg; incubating it sends the current Pokémon to the Box, like a scout pick.
@MainActor
struct PrizeEggCard: View {
    let store: CompanionStore
    let speciesID: Int
    let count: Int
    let onIncubated: () -> Void

    var body: some View {
        let l = store.l
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                SpriteView(speciesID: speciesID, size: 30, animated: false, shiny: true)
                    .frame(width: 30, height: 30)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(l.prizeEggName(speciesID)).font(.callout.weight(.semibold))
                        Text("×\(count)").font(.caption.weight(.bold))
                            .foregroundStyle(.secondary).monospacedDigit()
                    }
                    Text(l.prizeEggDescription)
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if !store.canHatchPrizeEgg {
                        Text(l.parkedLockedHint)
                            .font(.caption2).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if !store.hasActive {
                        Text(l.eggQueueNote)
                            .font(.caption2).foregroundStyle(.tertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if store.newEggSendsActiveToBox {
                        Text(l.partyFullEggSendsActiveToBox)
                            .font(.caption2).foregroundStyle(.tertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            HStack {
                Spacer()
                Button(l.prizeEggIncubate) {
                    if store.hatchPrizeEgg(speciesID: speciesID) { onIncubated() }
                }
                .buttonStyle(.bordered).controlSize(.small)
                .disabled(!store.canHatchPrizeEgg)
            }
        }
        .padding(10)
        .background(Color.secondary.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: Radius.panel))
    }
}

/// 메가스톤 1장 — 쓰는 곳은 박스라 가방에서는 설명만 보인다.
@MainActor
private struct MegaStoneCard: View {
    let l: L
    let stone: MegaStone
    let count: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                ItemIconView(stone: stone, size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(l.megaStoneName(stone)).font(.callout.weight(.semibold))
                        Text("×\(count)").font(.caption.weight(.bold)).foregroundStyle(.secondary).monospacedDigit()
                        Spacer(minLength: 4)
                    }
                    Text(l.megaStoneDescription(stone))
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(l.megaStoneAppNote(stone))
                        .font(.caption2).foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Text(l.heldItemBagHint).font(.caption2).foregroundStyle(.tertiary)
        }
        .padding(10)
        .background(Color.secondary.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: Radius.panel))
    }
}

/// 아이템 1장 — 아이콘·이름·개수·설명 + 인라인 확인 사용.
/// 확인은 인라인(버튼 morph) — .sheet/.alert 금지: transient 팝오버가 닫힐 때 고아 시트가
/// 이후 클릭을 먹통내는 기존 결함(PopoverView 주석) 회피.
@MainActor
private struct ItemCard: View {
    let store: CompanionStore
    let nav: PopoverNavigation
    let kind: ItemKind
    let count: Int
    @State private var confirming = false
    @State private var candyCount = 1
    @State private var stoneRejected = false
    @State private var stoneNotReady = false
    @State private var stoneBlocked = false

    private var selectedCandyCount: Int { min(candyCount, max(1, store.maxRareCandyUseCount)) }

    var body: some View {
        let l = store.l
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                ItemIconView(kind: kind, size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(l.itemName(kind)).font(.callout.weight(.semibold))
                        if !kind.isBoughtOnce {   // 보유형은 개수 개념이 없음(1회 구매·영구)
                            Text("×\(count)").font(.caption.weight(.bold))
                                .foregroundStyle(.secondary).monospacedDigit()
                        }
                        Spacer(minLength: 4)
                        if kind == .rareCandy, store.canUseRareCandy {
                            Stepper(value: $candyCount, in: 1...max(1, store.maxRareCandyUseCount)) {
                                Text("×\(selectedCandyCount)").font(.callout.weight(.semibold)).monospacedDigit()
                            }
                            .fixedSize()
                            .accessibilityLabel(l.itemName(.rareCandy))
                            .accessibilityValue("\(selectedCandyCount)")
                        }
                    }
                    Text(l.itemDescription(kind))
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if !l.itemAppNote(kind).isEmpty {
                        Text(l.itemAppNote(kind))
                            .font(.caption2).foregroundStyle(.tertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            if kind == .rareCandy, let preview = store.planRareCandyUse(count: selectedCandyCount) {
                if preview.graduates {
                    Text(l.candyGraduates).font(.caption2).foregroundStyle(.secondary)
                }
                if preview.discardedXP > 0 {
                    Text(l.candyDiscardedXP(TokenFormatter.compact(preview.discardedXP)))
                        .font(.caption2).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                } else if preview.evolves && !preview.graduates {
                    Text(l.candyCarryoverXP(TokenFormatter.compact(preview.carryoverXP)))
                        .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            useControls(l)
            if stoneRejected {
                Text(stoneBlocked ? l.heldItemEffect(.everstone)
                     : stoneNotReady ? l.stoneNotReadyHint(store.displayName)
                     : l.stoneWrongHint(store.displayName, l.itemName(kind)))
                    .font(.caption2).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(10)
        .background(Color.secondary.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: Radius.panel))
        .onChange(of: store.maxRareCandyUseCount) { _, _ in
            candyCount = selectedCandyCount
        }
    }

    /// 이 아이템을 지금 쓸 수 있나 (kind 별 — 사탕은 라인 로딩 필요, 민트는 활성 포켓몬만).
    private var canUse: Bool {
        switch kind {
        case .rareCandy: return store.canUseRareCandy
        case .shinyCharm: return false
        default:         return store.canUseStone(kind)
        }
    }
    /// 사용 컨트롤 효과 힌트 ("+XP" / "성격 랜덤 변경").
    private func effectHint(_ l: L) -> String {
        switch kind {
        case .rareCandy: return "+\(TokenFormatter.compact(selectedCandyCount * RareCandy.xp)) XP"
        case .shinyCharm: return l.shinyCharmEffectHint
        default:         return l.stoneEffectHint
        }
    }
    /// 사용했는데 효과가 없으면(맞지 않는 돌) false — 가방에 남아 안내를 보인다.
    private func performUse() -> Bool {
        switch kind {
        case .rareCandy: _ = store.useRareCandy(count: selectedCandyCount)
        case .shinyCharm: break
        default:
            let result = store.useEvolutionStone(kind)
            stoneNotReady = result == .notReady
            stoneBlocked = result == .everstone
            return result != .wrongStone && result != .notReady && result != .everstone
        }
        return true
    }

    @ViewBuilder
    private func useControls(_ l: L) -> some View {
        if kind.isPassive {
            // 보유형(이로치 부적) — 사용 버튼 대신 상시 효과 표시.
            HStack(spacing: 6) {
                Image(systemName: "checkmark.seal.fill").font(.caption2).foregroundStyle(.green)
                Text(l.shinyCharmEffectHint).font(.caption2.weight(.semibold)).foregroundStyle(.green)
                Spacer()
            }
        } else if kind.isTrainingItem {
            TrainingTargetPicker(store: store, nav: nav, kind: kind)
        } else if kind.isLinkingCord {
            Text(l.linkingCordBagHint).font(.caption2).foregroundStyle(.tertiary)
        } else if kind.isHeldItem {
            Text(l.heldItemBagHint).font(.caption2).foregroundStyle(.tertiary)
        } else if kind.isEvolutionHeld {
            Text(l.evolutionHeldBagHint).font(.caption2).foregroundStyle(.tertiary)
        } else if canUse {
            if confirming {
                HStack(spacing: 8) {
                    Text(l.useOnCurrent(store.displayName))
                        .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    Spacer()
                    Button(kind == .rareCandy ? "\(l.use) ×\(selectedCandyCount)" : l.use) { useNow() }
                        .buttonStyle(.borderedProminent).controlSize(.small)
                    Button(l.cancel) { confirming = false }
                        .buttonStyle(.borderless).controlSize(.small)
                }
            } else {
                HStack {
                    Text(effectHint(l))
                        .font(.caption2).foregroundStyle(.tertiary).monospacedDigit()
                    Spacer()
                    Button(l.useItem) { confirming = true }
                        .buttonStyle(.bordered).controlSize(.small)
                }
            }
        } else {
            // 알(부화 전)/활성 없음/(사탕만)라인 미로딩 — 비활성 + 사유
            Text(store.isLineParked ? l.parkedLockedHint : store.isEgg ? l.useAfterHatch : l.useNeedsPokemon)
                .font(.caption2).foregroundStyle(.tertiary)
        }
    }

    /// 사용 → 항상 Home 탭으로 전환(진화/졸업 연출·"+XP"·성격 변경 토스트는 Home 의 CompanionHeader 에서 재생).
    private func useNow() {
        confirming = false
        stoneRejected = false
        guard performUse() else { stoneRejected = true; return }
        nav.tab = .home
    }
}

/// A training item's use from the Bag: pick the Pokémon, then its Box page does the rest (a Mint opens the
/// nature picker there).
@MainActor
struct TrainingTargetPicker: View {
    let store: CompanionStore
    let nav: PopoverNavigation
    let kind: ItemKind
    @State private var open = false
    /// A Mirror Herb is used here, after one confirm; other items open the Box page.
    @State private var pendingHerb: BoxIndividual?

    init(store: CompanionStore, nav: PopoverNavigation, kind: ItemKind, initiallyOpen: Bool = false) {
        self.store = store
        self.nav = nav
        self.kind = kind
        _open = State(initialValue: initiallyOpen)
    }

    var body: some View {
        let l = store.l
        let targets = store.trainingTargets(for: kind)
        if let target = pendingHerb {
            herbConfirm(target)
        } else if targets.isEmpty {
            Text(l.trainingNoTarget).font(.caption2).foregroundStyle(.tertiary)
        } else if open {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack {
                    Text(l.trainingPickTarget).font(.caption2).foregroundStyle(.secondary)
                    Spacer()
                    Button(l.cancel) { open = false }.buttonStyle(.borderless).controlSize(.small)
                }
                ScrollView {
                    VStack(spacing: Spacing.xxs) {
                        ForEach(targets) { target in row(target) }
                    }
                    .reservesScrollerLane()
                }
                .frame(maxHeight: 156)
            }
        } else {
            HStack {
                Text(kind == .mirrorHerb ? l.mirrorHerbBagHint : l.trainingBagHint(kind))
                    .font(.caption2).foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button(l.useItem) { open = true }.buttonStyle(.bordered).controlSize(.small)
            }
        }
    }

    static func use(_ kind: ItemKind, on target: BoxIndividual, nav: PopoverNavigation) {
        nav.openBoxDetail(id: target.id, naturePicker: kind == .mint)
    }

    private func herbConfirm(_ target: BoxIndividual) -> some View {
        let l = store.l
        return VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(l.mirrorHerbConfirmLine(store.dexEntryName(target.entry))).font(.caption).fontWeight(.semibold)
            Text(l.mirrorHerbPaymentLine(store.mirrorHerbPayment)).font(.caption2).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button(l.cancel) { pendingHerb = nil }.buttonStyle(.borderless).controlSize(.small)
                Button(l.useItem) {
                    pendingHerb = nil
                    if store.useMirrorHerb(on: target.id) == .changed { Self.use(kind, on: target, nav: nav) }
                }
                .buttonStyle(.borderedProminent).controlSize(.small)
            }
        }
    }

    private func row(_ target: BoxIndividual) -> some View {
        Button {
            open = false
            if kind == .mirrorHerb { pendingHerb = target } else { Self.use(kind, on: target, nav: nav) }
        } label: {
            HStack(spacing: Spacing.sm) {
                let sprite = store.drawnSprite(instanceID: target.id, speciesID: target.speciesID,
                                               form: target.entry.form, female: target.entry.profile?.gender == .female)
                SpriteView(speciesID: sprite.speciesID, size: 26, animated: false, shiny: target.entry.isShiny,
                           form: sprite.form, female: sprite.female)
                    .frame(width: 26, height: 26)
                Text(store.dexEntryName(target.entry)).font(.callout).lineLimit(1)
                if kind == .mint, let nature = target.entry.nature {
                    Text(nature.name(store.language)).font(.caption2).foregroundStyle(.secondary)
                }
                Spacer()
                Text("Lv\(target.level)").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, Spacing.sm).padding(.vertical, Spacing.xxs)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(store.dexEntryName(target.entry))
    }
}
