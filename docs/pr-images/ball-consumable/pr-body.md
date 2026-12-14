### Balls are consumables

**Summary**
- Buying a ball adds one to the Bag, and the same ball can be bought again (`canBuy` no longer refuses a ball you have). The Shop card and the Bag card show the count (`Owned ×N`). Prices are unchanged.
- Putting a Pokémon or egg in a ball uses one from the Bag (`setBallSkin`). The ball stays on that Pokémon for good. Switching to another ball uses one of the new ball, and the old one is not returned. Going back to the Poké Ball returns nothing. Picking the ball it already wears spends nothing.
- The picker (party ball right-click, party member menu, Box detail) lists the Poké Ball, every ball with a spare in the Bag, and every ball someone wears. A ball with none left is disabled and reads "Not in the Bag · buy in the Shop". A last line says "Picking a ball uses 1 from the Bag. The old ball is not returned." (8 languages). The picker is now made of menu `Toggle`s instead of an inline `Picker`, so rows can be disabled.
- The Bag lists only balls with a spare (`baggedBalls`). Its **Put on** menu now only puts a ball on: the wearers are checked and disabled, and unchecking no longer takes a ball off.
- Saves: no migration. A bought ball was already an inventory count of 1, so it becomes one spare, and every worn ball stays on. `dropOrphanedBallSkins` now keeps a skin while its holder exists, whatever the Bag count, so a worn ball with 0 spares survives save, load and import. Undoing a purchase is refused once the ball is worn.
- Remote ops and the bot never list, sell or set balls, so nothing changes there.

**Tests**
- `BallConsumableTests` (new): buy twice stacks; wear spends one; same ball spends nothing; switch spends the new ball and does not refund the old; take off refunds nothing; 0 left blocks the pick; a worn ball can't be undone; the last worn ball survives save, reload and sanitize; an old save keeps its worn balls and one spare each; the Bag lists only spares; picker row titles; picker copy in 8 languages.
- `BallSkinTests` updated to the new rule (tests that asserted "bought once, never used up" now assert spending).
- Fault injection: each guard was broken on purpose and its test failed (count guard, canPick, same-ball no-op, re-buy, keep worn skin on save, bag-empty count, Bag ball tab, refund on switch/take-off, spend on wear).
- Downgrade: an older build opening a save from this one drops worn balls that have 0 spares (its orphan rule wants the ball in the Bag).
- `./scripts/invariant-tests.sh` (includes `OffscreenRenderGuardTests`) and the party-balls filter + `DefaultBallTests|DefaultBallShotTests|BallConsumableTests|BallConsumableShotTests` are green.

**UI changes** (OffscreenRender, synthetic save: Great, Master and Quick Ball owned, Eevee wears the Master Ball, then Bulbasaur is put in the Quick Ball; Pikachu's picker, the Great and Quick Shop cards, the Great Ball Bag card)

| | ko | en | ja |
|---|---|---|---|
| Before | docs/pr-images/ball-consumable/before-ko.png | before-en.png | before-ja.png |
| After | after-ko.png | after-en.png | after-ja.png |

The ball choices are drawn as an inline list here. In the app they are menu rows in the party ball's right-click menu, the party member menu and Box detail's Ball menu. The live menu (disabled row, checkmark with icon, the spend line as a disabled item) was not checked in the running app. Tests cover `canPick` and the strings, not the menu wiring.

**README**: apply `docs/pr-images/ball-consumable/readme.patch` after `default-poke-ball/readme.patch`. It replaces "bought once and never used up" in en/ko/ja. The asset gate will flag `screenshot-ball-shop` and `screenshot-ball-skins` (BallSkinViews.swift), plus `screenshot-bag` and `screenshot-held-items` (BagView.swift, a one-line rename with no visible change).
