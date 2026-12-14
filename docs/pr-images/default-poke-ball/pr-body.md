### Default ball is the Poké Ball

**Summary**
- A Pokémon or egg without a ball skin now sits in a Poké Ball: Home's party row shows the Poké Ball badge on every member, and Box detail always shows the ball line with its icon (the change menu still appears only when another ball is owned).
- The picker's no-skin choice is now "Poké Ball" in all 8 languages (`ballName(.poke)`), with the ball art in the menu row. The old "Default ball" string is gone.
- The Shop no longer sells the Poké Ball (`BallSkin.forSale`), and `canBuy`/`buy` refuse it. Saves that already own or wear it load unchanged: a worn `"poke"` looks the same as no skin, an owned `ball.poke` stays in the inventory but is hidden from the Bag and picker so it is not listed twice. No refund.
- Picking the Poké Ball stores no skin, so this build never writes `"poke"` into `ballSkins`; the save format is unchanged and older builds read it as before.

**Tests**
- `DefaultBallTests` (new): no-skin falls back to the Poké Ball; picker label in 8 languages; picking it stores nothing; Shop, search and buy exclude it; old saves that own/wear it; pixel checks with a pinned synthetic sprite for the party ball, Box detail row and menu art. Each guard was fault-injected and failed.
- `BallSkinTests` updated to use the Great Ball as the bought ball and `forSale` for the Shop tab.
- `./scripts/invariant-tests.sh` (includes `OffscreenRenderGuardTests`) and the party-balls filter + `DefaultBallTests` are green.

**UI changes** (OffscreenRender, synthetic save: 4 Box friends + egg, Eevee wears a Master Ball, Master and Quick owned)

| | ko | en | ja |
|---|---|---|---|
| Before | docs/pr-images/default-poke-ball/before-ko.png | before-en.png | before-ja.png |
| After | after-ko.png | after-en.png | after-ja.png |

The ball choices are rendered as an inline list; in the app they show in the party ball's right-click menu and Box detail's Ball menu.
