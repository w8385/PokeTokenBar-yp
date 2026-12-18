import SwiftUI

/// 상점 — 지갑(`CompanionStore.availableTokens`)으로 아이템 구매.
/// 인라인 확인(버튼 morph) — .sheet/.alert 금지(BagView 주석과 동일: transient 팝오버가 닫힐 때
/// 고아 시트가 이후 클릭을 먹통내는 결함 회피).
@MainActor
struct ShopView: View {
    let store: CompanionStore
    let nav: PopoverNavigation
    @State private var category: ItemCategory?
    @State private var query: String
    @State private var heldGroup: BattleItemGroup?
    @State private var machineFilter: MachineShopFilter

    init(store: CompanionStore, nav: PopoverNavigation, initialCategory: ItemCategory? = nil, machineQuery: String = "",
         searchQuery: String = "", heldGroup: BattleItemGroup? = nil) {
        self.store = store
        self.nav = nav
        _machineFilter = State(initialValue: MachineShopFilter(query: machineQuery))
        _category = State(initialValue: initialCategory)
        _query = State(initialValue: searchQuery)
        _heldGroup = State(initialValue: heldGroup)
    }

    var body: some View {
        let l = store.l
        let screen = store.shopScreen(category: category, query: query, heldGroup: heldGroup)
        // 고정 높이 — 컬렉션/가방과 동일(팝오버 재오픈 시 fitting size 축소 방지).
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                walletHeader(l)
                DexSearchField(l: l, text: $query, placeholder: l.shopSearchPrompt)
                ItemCategoryChips(categories: store.shopCategories, selection: $category, l: l)
                if !screen.subTabs.isEmpty {
                    BattleGroupChips(groups: screen.subTabs,
                                     selection: Binding(get: { screen.shownSubTab }, set: { heldGroup = $0 }), l: l)
                }
                if screen.showsEmptyLine {
                    Text(l.shopSearchEmpty).font(.caption).foregroundStyle(.secondary)
                }
                if let results = screen.results {
                    searchResults(results, l)
                } else {
                    browseContent(screen, l)
                }
                if screen.showsMachineTab {
                    MachineShopSection(store: store, filter: $machineFilter)
                }
            }
            .reservesScrollerLane()
        }
        .frame(height: 520)
    }

    @ViewBuilder
    private func browseContent(_ screen: ShopScreen, _ l: L) -> some View {
        // shopEntries = 판매 아이템 + 알 3종(보증 없음·고급 이상·희귀 이상)을 가격 오름차순으로
        // 병합한 단일 목록. 알은 항상 포함되고(즉시 액션이라 ItemKind 가 아님), 알 상태에선
        // EggCard 가 구매만 비활성으로 보여준다.
        let entries = store.shopEntries(in: category)
        let heldStart = entries.firstIndex { $0.category == .heldItem } ?? entries.endIndex
        let others = entries.filter { $0.category != .heldItem }
        entryCards(others[..<heldStart])
        if category == nil || category == .heldItem {
            HeldItemSections(sections: screen.heldSections, l: l) { kind in
                ShopItemCard(store: store, kind: kind)
            }
        }
        entryCards(others[heldStart...])
        if category == nil || category == .evolution {
            if category == nil {
                ItemSectionHeader(title: l.shopEvolutionSection)
            }
            ForEach(category == nil ? store.shopAllViewEvolutionItems : store.shopEvolutionItems, id: \.self) { kind in
                ShopItemCard(store: store, kind: kind)
            }
        }
        if category == nil || category == .scout {
            ShopScoutSection(store: store)
        }
    }

    @ViewBuilder
    private func searchResults(_ results: ShopSearchResults, _ l: L) -> some View {
        entryCards(results.entriesBeforeHeld[...])
        HeldItemSections(sections: results.battleSections, l: l) { kind in
            ShopItemCard(store: store, kind: kind)
        }
        entryCards(results.entriesAfterHeld[...])
        if !results.evolutionItems.isEmpty {
            ItemSectionHeader(title: l.shopEvolutionSection)
            ForEach(results.evolutionItems, id: \.self) { kind in
                ShopItemCard(store: store, kind: kind)
            }
        }
        if !results.scoutPools.isEmpty {
            ShopScoutSection(store: store, pools: results.scoutPools)
        }
        if !results.megaStones.isEmpty {
            ItemSectionHeader(title: l.categoryName(.megaStone))
            entryCards(results.megaStones[...])
        }
        if !results.balls.isEmpty {
            ItemSectionHeader(title: l.categoryName(.ball))
            entryCards(results.balls[...])
        }
        if !results.machines.isEmpty {
            ItemSectionHeader(title: l.categoryName(.machine))
            ForEach(results.machines) { MachineShopCard(store: store, move: $0) }
        }
    }

    private func entryCards(_ entries: ArraySlice<ShopEntry>) -> some View {
        ForEach(entries, id: \.self) { entry in
            switch entry {
            case .item(let kind):
                ShopItemCard(store: store, kind: kind)
            case .egg(let tier):
                EggCard(store: store, nav: nav, tier: tier)
            case .megaStone(let stone):
                MegaStoneShopCard(store: store, stone: stone)
            case .ball(let ball):
                BallShopCard(store: store, ball: ball)
            }
        }
    }

    private func walletHeader(_ l: L) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(l.spendableTokens)
                    .font(.caption).foregroundStyle(.secondary)
                TimeModeBadge(store: store)
            }
            Text(TokenFormatter.compact(store.availableTokens))
                .font(.ptb(.display, weight: .bold)).monospacedDigit()
            Text(l.shopHint)
                .font(.caption2).foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.secondary.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: Radius.panel))
    }
}

/// 상점 아이템 1장 — 아이콘·이름·설명(사탕 XP / 민트 "성격 랜덤 변경")·보유수 + 가격/구매(한 번 눌러 바로 구매, 5초 되돌리기).
/// kind 별 store.canBuy(kind)/buy(kind:count:) 로 일반화 — 판매 목록은 store.purchasableItems.
/// 소모품은 수량 Stepper(가방의 사탕 일괄 사용과 같은 패턴)로 잔액 한도까지 한 번에 산다.
@MainActor
struct ShopItemCard: View {
    let store: CompanionStore
    let kind: ItemKind
    @State private var quantity = 1

    private var price: Int { store.price(of: kind) ?? 0 }
    private var maxQuantity: Int { max(1, store.maxBuyCount(kind)) }
    /// 잔액이 줄어 한도가 내려가도 선택값이 한도를 넘지 않게 클램프.
    private var selectedQuantity: Int { min(quantity, maxQuantity) }
    /// 보유형은 1회 구매라 수량 선택이 없다. 2개 이상 살 수 있을 때만 Stepper 노출.
    private var showsQuantity: Bool { !kind.isBoughtOnce && store.maxBuyCount(kind) > 1 }

    var body: some View {
        let l = store.l
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                ItemIconView(kind: kind, size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(l.itemName(kind)).font(.callout.weight(.semibold))
                        let owned = store.itemCount(kind)
                        if owned > 0 && !kind.isBoughtOnce && !kind.isSingleCopy {
                            Text(l.ownedCount(owned)).font(.caption2.weight(.bold))
                                .foregroundStyle(.secondary).monospacedDigit()
                        }
                        Spacer(minLength: 4)
                        if showsQuantity {
                            Stepper(value: $quantity, in: 1...maxQuantity) {
                                Text("×\(selectedQuantity)").font(.callout.weight(.semibold)).monospacedDigit()
                            }
                            .fixedSize()
                            .accessibilityLabel(l.itemName(kind))
                            .accessibilityValue("\(selectedQuantity)")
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
                // 바깥 Spacer 없음 — 이름 줄의 Spacer 가 남는 폭을 전부 받아 Stepper 를 카드 오른쪽 끝에
                // 붙인다(가방 ItemCard 와 같은 구조). 둘 다 두면 남는 폭을 나눠 가져 Stepper 가 가운데에 뜬다.
            }
            buyControls(l)
            PurchaseUndoLine(store: store, inventoryKey: kind.rawValue)
        }
        .padding(10)
        .background(Color.secondary.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: Radius.panel))
        .onChange(of: store.maxBuyCount(kind)) { _, _ in
            quantity = selectedQuantity
        }
    }

    @ViewBuilder
    private func buyControls(_ l: L) -> some View {
        if store.isSoldOut(kind) {
            // 보유형(이로치 부적 등)·단품 — 1회 구매라 소유 후엔 "보유 중" 표시(재구매 버튼 없음).
            HStack(spacing: 5) {
                Image(systemName: "checkmark.seal.fill").font(.caption2).foregroundStyle(.green)
                Text(l.ownedAlready).font(.caption2.weight(.semibold)).foregroundStyle(.green)
                Spacer()
            }
        } else {
            HStack {
                // 가격은 선택 수량의 합계 — 사기 전에 총 지출을 보여준다.
                Text("\(l.shopPriceLabel) \(TokenFormatter.compact(price * selectedQuantity))")
                    .font(.caption2).foregroundStyle(.tertiary).monospacedDigit()
                Spacer()
                if store.canBuy(kind) {
                    Button(selectedQuantity > 1 ? "\(l.buy) ×\(selectedQuantity)" : l.buy) { buyNow() }
                        .buttonStyle(.bordered).controlSize(.small)
                } else {
                    Text(l.notEnoughTokens)
                        .font(.caption2).foregroundStyle(.tertiary)
                }
            }
        }
    }

    private func buyNow() {
        if store.buy(kind, count: selectedQuantity) { quantity = 1 }
    }
}

/// 메가스톤 카드 — 포켓몬마다 한 개씩, 한 번에 하나만 산다.
@MainActor
private struct MegaStoneShopCard: View {
    let store: CompanionStore
    let stone: MegaStone

    var body: some View {
        let l = store.l
        let price = store.price(of: .megaStone(stone))
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                ItemIconView(stone: stone, size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(l.megaStoneName(stone)).font(.callout.weight(.semibold))
                        if store.state.ownedSpeciesIDs.contains(stone.speciesID) {
                            Badge(l.megaStoneYours, tint: .accent)
                        }
                        let owned = store.megaStoneCount(stone)
                        if owned > 0 {
                            Text(l.ownedCount(owned)).font(.caption2.weight(.bold))
                                .foregroundStyle(.secondary).monospacedDigit()
                        }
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
            HStack {
                Text("\(l.shopPriceLabel) \(TokenFormatter.compact(price))")
                    .font(.caption2).foregroundStyle(.tertiary).monospacedDigit()
                Spacer()
                if store.canBuy(stone) {
                    Button(l.buy) { store.buy(stone) }
                        .buttonStyle(.bordered).controlSize(.small)
                } else {
                    Text(store.megaStoneOwnedTotal(stone) > 0 ? l.ownedAlready : l.notEnoughTokens)
                        .font(.caption2).foregroundStyle(.tertiary)
                }
            }
            PurchaseUndoLine(store: store, inventoryKey: stone.inventoryKey)
        }
        .padding(10)
        .background(Color.secondary.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: Radius.panel))
    }
}

/// 알 카드 — `tier` 는 보증 등급 하한(nil = 보증 없는 기본 알). 한 번에 여러 개를 살 수 있고, 첫 알은 키우던
/// 포켓몬 자리에, 나머지(알을 품는 중이면 전부)는 대기열에 선다. 성공하면 Home 으로 전환해 새 알을 보여준다.
/// 키우는 졸업생이 라인을 붙잡고 있으면 카드는 노출하되 구매 버튼만 비활성 + 사유 한 줄(parkedLockedHint).
///
/// 등급 알의 시각 구분은 **카드의 등급 배지**로만 한다 — 알 스프라이트는 한 장뿐이고, 메뉴바·플로팅 펫은
/// 기존 알 그대로 둔다(새 에셋 없이 구분이 서는 최소 범위).
@MainActor
struct EggCard: View {
    let store: CompanionStore
    let nav: PopoverNavigation
    let tier: Rarity?
    @State private var stage: Stage = .idle
    @State private var count: Int
    private enum Stage { case idle, confirm }

    init(store: CompanionStore, nav: PopoverNavigation, tier: Rarity?, initialCount: Int = 1) {
        self.store = store
        self.nav = nav
        self.tier = tier
        _count = State(initialValue: initialCount)
    }

    private var price: Int { store.price(of: .egg(tier)) }
    private var total: String { TokenFormatter.compact(store.eggsPrice(tier, count: count)) }

    var body: some View {
        let l = store.l
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                // 크롭+정사각 보정한 알. 레이아웃은 30(다른 아이템 아이콘과 정렬 일치)으로 두되 알 자체는 26으로
                // 살짝 작게 — 프레임에 여백이 생겨 꽉 찬 "뚱뚱" 느낌이 줄고 크기도 약간 작아진다.
                SpriteView(speciesID: nil, size: 26)
                    .frame(width: 30, height: 30)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(l.eggName(tier)).font(.callout.weight(.semibold))
                        if let tier {
                            // 도감 칩과 같은 라벨·색 — 상점의 등급 표기가 도감과 한 말로 맞물리게.
                            Badge(l.rarityLabel(tier).uppercased(), tint: .rarity(tier))
                        }
                    }
                    if store.hasActive || !store.canAddEggs {
                        Text(l.eggDescription(tier))
                            .font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if let tier {
                        Text(l.eggGuaranteeHint(tier)).font(.caption).foregroundStyle(.secondary)
                    }
                    if store.hasActive {
                        Text(l.eggBoxNote)
                            .font(.caption2).foregroundStyle(.tertiary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(store.newEggSendsActiveToBox ? l.partyFullEggSendsActiveToBox : l.friendJoinsWithEggSwap)
                            .font(.caption2).foregroundStyle(.tertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if store.canAddEggs {
                        Text(l.eggQueueNote)
                            .font(.caption2).foregroundStyle(.tertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer()
            }
            controls(l)
        }
        .padding(10)
        .background(Color.secondary.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: Radius.panel))
    }

    @ViewBuilder
    private func controls(_ l: L) -> some View {
        switch stage {
        case .idle:
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(count > 1 ? l.eggsTotal(count, total) : "\(l.shopPriceLabel) \(TokenFormatter.compact(price))")
                        .font(.caption2).foregroundStyle(.tertiary).monospacedDigit()
                    Spacer()
                    if !store.canAddEggs {
                        // 키우는 졸업생이 라인을 붙잡고 있다 — 항목을 숨기는 대신 비활성 버튼으로
                        // "상점에 있긴 하다"를 보이고, 사유는 아래 한 줄로.
                        Button(l.buy) {}
                            .buttonStyle(.bordered).controlSize(.small).disabled(true)
                    } else if store.canBuyEggs(tier, count: count) {
                        if store.affordableEggCount(tier) > 1 {
                            Stepper("×\(count)", value: $count, in: 1...store.affordableEggCount(tier))
                                .font(.caption2).monospacedDigit().controlSize(.small).fixedSize()
                        }
                        Button(l.buy) { stage = .confirm }
                            .buttonStyle(.bordered).controlSize(.small)
                    } else {
                        Text(l.notEnoughTokens).font(.caption2).foregroundStyle(.tertiary)
                    }
                }
                if !store.canAddEggs {
                    Text(l.parkedLockedHint)
                        .font(.caption2).foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .onChange(of: store.affordableEggCount(tier)) { _, most in count = min(count, max(1, most)) }
        case .confirm:
            HStack(spacing: 8) {
                Text(count == 1 && store.hasActive ? l.eggConfirm(store.displayName, l.eggName(tier))
                                                   : l.eggsConfirm(count, l.eggName(tier), total))
                    .font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                Spacer()
                Button(l.buy) { commit() }
                    .buttonStyle(.borderedProminent).controlSize(.small)
                Button(l.cancel) { stage = .idle }
                    .buttonStyle(.borderless).controlSize(.small)
            }
        }
    }

    /// 구매 → 새 알과 대기열을 볼 수 있게 Home 으로 전환(가방 사용과 동일 패턴).
    private func commit() {
        stage = .idle
        if store.buyEggs(tier, count: count) {
            count = 1
            nav.tab = .home
        }
    }
}
