import SwiftUI

/// Battle tab rows for picking up to six battle Pokémon and their order; moves and item are set in the Box.
@MainActor
struct BattleEntrySection: View {
    @Environment(CompanionStore.self) private var companion
    @Environment(PopoverNavigation.self) private var navigation: PopoverNavigation?
    let entry: BattleEntryStore
    let uploader: PartyUploader
    let openPicker: (BattlePickerTarget) -> Void

    private var l: L { companion.l }

    var body: some View {
        let lineup = BattleEntry.lineup(state: companion.state, slots: entry.slots)
        let duplicates = BattleEntry.duplicateItemHolders(state: companion.state, slots: entry.slots)
        let sameSpecies = BattleEntry.duplicateSpecies(state: companion.state, slots: entry.slots)
        let megaHolder = BattleStatPreview.megaSlotHolder(in: lineup, benched: sameSpecies, store: companion)
        if lineup.isEmpty {
            rentalRow
        } else {
            ForEach(Array(lineup.enumerated()), id: \.element.id) { index, fighter in
                entryRow(fighter: fighter, index: index, count: lineup.count, megaHolder: megaHolder,
                         benched: sameSpecies.contains(fighter.id))
                if sameSpecies.contains(fighter.id) {
                    Text(l.battleSpeciesDuplicateWarning).font(.caption2).foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 12).padding(.bottom, 4)
                } else if duplicates.contains(fighter.id) {
                    Text(l.battleItemDuplicateWarning).font(.caption2).foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 12).padding(.bottom, 4)
                }
            }
            if lineup.count < BattleEntry.maxSlots {
                Button { openPicker(.add) } label: {
                    Label(l.battleAddMember, systemImage: "plus.circle")
                }
                .buttonStyle(.borderless)
                .padding(.horizontal, 12).padding(.vertical, 4)
            }
            VStack(alignment: .leading, spacing: 2) {
                if companion.state.isPartyFull, lineup.contains(where: offersPartyJoin) {
                    Text(l.friendAddPartyFull(CompanionState.partySize)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .lineupMark(.partyFullReason)
                }
                if entry.slots.isEmpty {
                    Text(l.battleEntryAutoPick).foregroundStyle(Color.accentColor)
                }
                Text(l.battleEntryHint).foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(l.battleEntryGrowthHint).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineupMark(.growthHint)
            }
            .font(.caption2)
            .padding(.horizontal, 12).padding(.bottom, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var rentalRow: some View {
        row {
            VStack(alignment: .leading, spacing: 1) {
                Text(l.battleRentalLabel)
                Text(l.battleRentalHint).font(.caption2).foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Picker(l.battleRentalLabel, selection: Binding(
                get: { entry.rentalSpeciesID },
                set: { id in change { entry.chooseRental(id) } })) {
                ForEach(BattleEntry.rentalSpeciesIDs, id: \.self) { id in
                    Text(l.rentalStarterName(id)).tag(id)
                }
            }
            .labelsHidden()
            .fixedSize()
        }
    }

    private func speciesID(of fighter: BattleCandidate) -> Int {
        BattleStatPreview.speciesID(of: fighter, in: companion)
    }

    private func entryRow(fighter: BattleCandidate, index: Int, count: Int, megaHolder: String?,
                          benched: Bool) -> some View {
        let dexEntry = companion.dexEntry(for: fighter)
        let speciesID = speciesID(of: fighter)
        let level = fighter.member.level
        let slotTaken = megaHolder != nil && megaHolder != fighter.id
        let forms = BattleStatPreview.forms(for: fighter, speciesID: speciesID, megaSlotTaken: slotTaken, in: companion)
        let mega = forms.mega
        let tera = forms.tera
        let megaSprite = mega?.megaID ?? tera?.id ?? forms.held?.spriteID
        let name = fighterName(fighter)
        let statLines = BattleStatPreview.lines(for: fighter, speciesID: speciesID, forms: forms, in: companion)
        let changesForm = mega != nil || tera?.stats != nil || forms.held?.takesMegaSlot == true
        let losesMega = slotTaken && !benched && BattleStatPreview.takesMegaSlot(fighter, in: companion)
        let grows = BattleEntry.grows(fighter, in: companion.state)
        return VStack(alignment: .leading, spacing: 4) {
            row {
                SpriteView(speciesID: megaSprite ?? speciesID, size: 56, animated: true, shiny: fighter.member.shiny,
                           form: megaSprite == nil ? forms.held?.form ?? dexEntry?.form : nil,
                           female: megaSprite == nil && dexEntry?.profile?.gender == .female)
                    .frame(width: 56, height: 56)
                    .opacity(benched ? 0.4 : 1)
                    .overlay(alignment: .bottomTrailing) {
                        if let held = companion.heldItemRef(of: fighter.id) { HeldItemBadge(ref: held, size: 22) }
                    }
                VStack(alignment: .leading, spacing: 3) {
                    Text(count > 1 ? "\(index + 1) · \(l.battleEntryLabel)" : l.battleEntryLabel)
                        .font(.caption2).foregroundStyle(.secondary)
                    Text("\(mega.map { l.megaFormName(name, variant: $0.variantSuffix) } ?? name)\(fighter.member.shiny ? " ✨" : "")")
                        .font(.headline).lineLimit(1)
                    HStack(spacing: 6) {
                        Text("Lv\(level)").font(.callout).monospacedDigit()
                        if BattleEntry.isLevelCapped(level) {
                            Text(l.battleLevelCap(BattleEntry.battleLevel))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        if fighter.isRaised {
                            Text(l.battleEntryRaising).font(.caption2).foregroundStyle(Color.accentColor)
                        }
                    }
                    if let types = BattleStatPreview.types(for: fighter, speciesID: speciesID, forms: forms, in: companion) {
                        TypeBadges(types: types, language: companion.language)
                    }
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 4) {
                    Button(l.battleChange) { openPicker(.slot(fighter.id)) }
                        .controlSize(.small)
                    if count > 1 {
                        HStack(spacing: 2) {
                            iconButton("chevron.up", l.battleMoveEarlier, disabled: index == 0) {
                                change { entry.move(fighter.id, by: -1) }
                            }
                            iconButton("chevron.down", l.battleMoveLater, disabled: index == count - 1) {
                                change { entry.move(fighter.id, by: 1) }
                            }
                            iconButton("xmark", l.battleRemoveMember, disabled: false) {
                                change { entry.remove(fighter.id) }
                            }
                        }
                    }
                    Button { navigation?.openBoxDetail(id: fighter.id) } label: {
                        Label(l.battleTraining, systemImage: "figure.strengthtraining.traditional")
                    }
                    .buttonStyle(.borderless).font(.caption)
                    .help(l.battleTraining)
                }
            }
            WrappingHStack(spacing: Spacing.sm, lineSpacing: Spacing.xs) {
                LineupGrowthBadge(l: l, grows: grows)
                    .lineupMark(grows ? .growing : .notGrowing, id: fighter.id)
                if offersPartyJoin(fighter) { partyJoinButton(fighter) }
            }
            .padding(.horizontal, 12)
            if !statLines.isEmpty || changesForm || losesMega {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(statLines, id: \.form) { line in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            if changesForm {
                                Text(l.battleStatFormLabel(line.form)).fontWeight(.semibold)
                            }
                            statText(line).monospacedDigit()
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if let ability = mega?.abilityName(in: companion.language) {
                        Text("\(l.megaAbilityLabel): \(ability)")
                    } else if forms.held?.takesMegaSlot == true,
                              let ability = forms.held?.battleData?.abilities.first?.name {
                        HStack(spacing: 0) {
                            Text("\(l.megaAbilityLabel): ")
                            PokemonNameLabel(.ability, ability, language: companion.language)
                        }
                    }
                    if losesMega {
                        Text(l.megaOncePerBattle).foregroundStyle(.orange)
                    }
                }
                .font(.caption2).foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .task(id: speciesID) { await companion.loadPokemonDetails(speciesID: speciesID) }
    }

    /// A Box member outside the party; joining the party makes it grow.
    private func offersPartyJoin(_ fighter: BattleCandidate) -> Bool {
        !BattleEntry.grows(fighter, in: companion.state) && companion.state.isBoxMember(fighter.id)
    }

    private func partyJoinButton(_ fighter: BattleCandidate) -> some View {
        let full = companion.state.isPartyFull
        return Button { companion.addToParty(entryID: fighter.id) } label: {
            Label(l.friendAdd, systemImage: "circle.circle")
        }
        .buttonStyle(.bordered).controlSize(.mini).fixedSize()
        .disabled(full)
        .lineupMark(full ? .partyJoinBlocked : .partyJoin, id: fighter.id)
    }

    private func statText(_ line: BattleStatLine) -> Text {
        line.stats.enumerated().reduce(Text(verbatim: "")) { text, item in
            let (index, stat) = item
            let mark = line.mark(of: stat.name)
            var piece = Text(verbatim: "\(l.battleStatName(stat.name))\u{00A0}\(stat.value)\(mark?.rawValue ?? "")")
            if mark == .raised { piece = piece.foregroundStyle(Color.accentColor) }
            return text + Text(verbatim: index == 0 ? "" : "\u{00A0}· ") + piece
        }
    }

    private func iconButton(_ symbol: String, _ label: String, disabled: Bool,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).frame(width: 18, height: 18) }
            .buttonStyle(.borderless)
            .help(label)
            .accessibilityLabel(label)
            .disabled(disabled)
    }

    private func fighterName(_ fighter: BattleCandidate) -> String {
        companion.dexEntry(for: fighter).map(companion.dexEntryName) ?? companion.displayName
    }

    private func change(_ edit: () -> Void) {
        entry.prune(owned: Set(BattleEntry.candidates(in: companion.state).map(\.id)))
        edit()
        Task { await uploader.tick() }
    }

    private func row<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 10) { content() }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .frame(minHeight: 38)
    }
}
