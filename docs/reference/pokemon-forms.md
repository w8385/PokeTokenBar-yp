---
summary: "Collectible alternate forms (Unown letters, Rotom, Arceus…): catalog, draw, Pokédex, save keys and sprite names."
read_when:
  - adding or removing a species' forms, or touching form sprites and their cache keys
  - changing how an individual's form is drawn, saved, imported or displayed
---

# Pokémon forms

Species with alternate forms are collectible when PokéAPI has a static sprite
for every form. A form with no animated GIF upstream is drawn with its static
sprite (`Entry.animation == .none`). The catalog lives in `PokemonForm.catalog`,
default form first:

| Species | Forms |
| --- | --- |
| Unown #201 | A–Z, ! and ? |
| Castform #351 | normal, sunny, rainy, snowy |
| Deoxys #386 | normal, attack, defense, speed |
| Burmy #412, Wormadam #413 | plant, sandy, trash |
| Cherrim #421 | overcast, sunshine |
| Shellos #422, Gastrodon #423 | west, east |
| Rotom #479 | normal, heat, wash, frost, fan, mow |
| Giratina #487 | altered, origin |
| Shaymin #492 | land, sky |
| Arceus #493 | the 18 types |
| Basculin #550 | red-striped, blue-striped, white-striped; only white-striped grows into Basculegion #902 |
| Darumaka #554, Darmanitan #555 | standard, galar; Zen Mode (and Galarian Zen) is battle-only, and a saved Zen Darmanitan loads as Standard |
| Deerling #585, Sawsbuck #586 | spring, summer, autumn, winter |
| Tornadus #641, Thundurus #642, Landorus #645 | incarnate, therian |
| Kyurem #646 | normal, black, white |
| Keldeo #647 | ordinary, resolute |
| Meloetta #648 | aria, pirouette |
| Genesect #649 | normal, douse, shock, burn, chill |
| Vivillon #666 | the 20 wing patterns (Icy Snow has no GIF) |
| Flabébé #669, Floette #670, Florges #671 | red, yellow, orange, blue, white |
| Furfrou #676 | natural and the 9 trims |
| Pumpkaboo #710, Gourgeist #711 | average, small, large, super (own stats) |
| Zygarde #718 | fifty, ten, ten-power-construct, fifty-power-construct; the Zygarde Cube switches them. Complete and Mega are battle-only |
| Hoopa #720 | confined, unbound |
| Oricorio #741 | baile, pom-pom, pau, sensu; each Nectar gives its style |
| Rockruff #744 | normal, own-tempo (1 in 4) |
| Lycanroc #745 | midday, midnight, dusk; picked at evolution (below) |
| Minior #774 | the 7 cores (Meteor is battle-only) |
| Necrozma #800 | normal, dusk, dawn; N-Solarizer fuses Dusk Mane with an owned Solgaleo #791, N-Lunarizer Dawn Wings with an owned Lunala #792, and the same item splits it. Ultra is battle-only |
| Magearna #801 | normal, original |
| Sinistea #854, Polteageist #855 | phony, antique; only the pot that fits the form evolves it (Cracked Pot for phony, Chipped Pot for antique) |
| Toxtricity #849 | amped, low-key; picked at evolution by nature |
| Alcremie #869 | 9 creams × 7 sweets |
| Urshifu #892 | single-strike, rapid-strike |
| Zarude #893 | normal, dada |
| Calyrex #898 | normal, ice, shadow |
| Enamorus #905 | incarnate, therian |
| Maushold #925 | family-of-four, family-of-three (1 in 100) |
| Squawkabilly #931 | green, blue, yellow, white plumage |
| Tatsugiri #978 | curly, droopy, stretchy |
| Dudunsparce #982 | two-segment, three-segment (1 in 100) |
| Gimmighoul #999 | chest, roaming |
| Poltchageist #1012 | counterfeit, artisan; Unremarkable Teacup evolves counterfeit, Masterpiece Teacup evolves artisan |
| Sinistcha #1013 | unremarkable, masterpiece; set by the teacup at evolution |
| Regional formes (54 species) | normal plus alola, galar, hisui or paldea (below) |

Regional formes: every Alolan, Galarian, Hisuian and Paldean forme, 57 in 54
species, including the three Paldean Tauros breeds. The usual look is `normal`
(`standard` for Darumaka and Darmanitan); it has no name of its own on screen.
A regional forme uploads and fights as its own PokéAPI variety (types, stats,
ability, moves), and a species' plain Mega Stone fits only its usual look.
Species 1–649 have no Gen V GIF for these formes, so they animate with the
Showdown GIF (`Entry.Animation.showdown`). Only Hisuian Sneasel has female art.
PokéAPI lacks some names (Hisui in ko and es, Paldea in ko, es and de, and the
three Tauros breeds share one ja name); `PokemonForm.localFormNames` fills them
from the official local names.

Battle, held-item and move formes (Castform's weather, Arceus plates…) are drawn
but never hatched or kept (`Entry.Kind`). Fused formes (Black/White Kyurem, Ice/Shadow Rider Calyrex, Dusk
Mane/Dawn Wings Necrozma) are kept but never hatched (`Entry.hatches`): only their form tool makes them.

Left out on purpose: Arceus `unknown`, spiky-eared Pichu and cap Pikachu (they
cannot evolve, which the line's evolution does not model), gender differences
such as female Frillish (not forms), Mothim's cloaks and Scatterbug/Spewpa
patterns (same sprite), Mega and Gigantamax. Eternal Flower Floette (10061) is
out too: it is one story Pokémon that no game hatches or catches, and the form is
rolled at Flabébé's hatch for the whole line while Flabébé and Florges have no
Eternal form. So no individual can hold Floettite to Mega Evolve, and its Box
caption says only Eternal Flower Floette can.

Some forms are picked when the Pokémon evolves, never drawn from an egg
(`PokemonForm.pickedAtEvolution`, `EvolutionRule.formPick`, `itemForms`):
Lycanroc takes Midday by day and Midnight by night; an Own Tempo Rockruff waits
for dusk, the last 2 minutes of each day (`DayPeriod.isDusk`), and becomes Dusk.
Toxtricity is Low Key for the 12 natures the games list and Amped for the rest.
Sinistcha takes the teacup's form; a teacup that does not fit the Poltchageist
is refused and stays in the Bag. The picked form is saved on the individual, so a
Lycanroc, Toxtricity or Basculegion caught before this kept its own form.

Hatch odds are even across a line's forms except where the games roll otherwise
(`Entry.weight`): Family of Three Maushold and Three-Segment Dudunsparce are 1 in
100 (PokéAPI `condition_expression`). In a regional line the regional formes
together take 1 in 4 eggs before the collection adjustment below: the usual look
weighs 3 per regional forme, each regional forme 1 (Rattata: 25% Alolan; Meowth:
12.5% Alolan, 12.5% Galarian; Tauros: about 8.3% per breed).

## Drawing a form

The form belongs to the individual and is drawn once for the whole line, when
the egg's species is prepared (so the exact normal and shiny sprites can be
cached before hatching) or at hatch time without preparation. Cherubi, Darumaka
and Burmy eggs therefore already know which Cherrim, Darmanitan or Wormadam
they will become. Each species of the line shows the form when it has it and
its default otherwise: a sandy Burmy that evolves into Mothim keeps `sandy` on
record but looks like Mothim. Likewise a Cubone of an Alolan line grows into
Alolan Marowak. Evolution paths are unchanged, except that a child only some
forms can grow into is planned only for those forms (`EvolutionRules.fromForms`,
keyed by the child; Sinistcha's teacups use `.form` path requirements):

| Child | Grows only from |
| --- | --- |
| Perrserker #863 | Galarian Meowth |
| Persian #53 | Kantonian or Alolan Meowth |
| Sirfetch'd #865, Mr. Rime #866, Cursola #864, Obstagoon #862, Runerigus #867 | the Galarian forme |
| Cofagrigus #563 | Unovan Yamask |
| Clodsire #980 / Quagsire #195 | Paldean / Johtonian Wooper |
| Overqwil #904 | Hisuian Qwilfish |
| Sneasler #903 / Weavile #461 | Hisuian / Johtonian Sneasel |
| Basculegion #902 | White-Striped Basculin |

Kleavor, Wyrdeer and Ursaluna have no regional pre-evolution forme, so they stay
open to every Scyther, Stantler and Ursaring. A Pokémon that already took a step
the table now closes stays as it is; a saved plan through a closed step is
replanned when the line loads.

Some steps open to every forme but each way in only to one
(`EvolutionRules.wayForms`, keyed by the child; ways are growth, trade and one
bag item). Growth covers levels and the stones, which also grow by XP. Every
forme still grows into its own look: an Alolan Vulpix becomes Alolan Ninetales.

| Child | Way | Only from |
| --- | --- | --- |
| Slowbro #80 | Galarica Cuff | Galarian Slowpoke (it can't level into Slowbro) |
| Slowbro #80 | level 37 (growth) | Kantonian Slowpoke |
| Slowking #199 | Galarica Wreath | Galarian Slowpoke |
| Slowking #199 | King's Rock trade or Linking Cord | Kantonian Slowpoke |
| Ninetales #38 | Fire Stone / Ice Stone | Kantonian / Alolan Vulpix |
| Sandslash #28, Darmanitan #555 | Ice Stone | Alolan Sandshrew, Galarian Darumaka |
| Electrode #101 | Leaf Stone | Hisuian Voltorb |

A Galarian Slowpoke has no growth step, like Applin. It graduates at its
threshold unless a Galarica item evolves it first. A wrong forme's item is
refused as a wrong item and stays in the Bag. A Galarian Slowpoke using the
Wreath keeps its held King's Rock, because the King's Rock trade is not its way
in. `RegionalWayGateRuleTests` checks the table against every fixture step whose
ways differ by forme.

The Box evolution cards of an individual list only the ways its forme takes
(`EvolutionRule.shown(to:)`): a Kantonian Slowpoke sees the King's Rock trade, a
Galarian Slowking the Wreath. A step its forme reaches only by an item
(`EvolutionRules.itemSteps`) gets its own card with a note that the item must be
used before graduating, so a Galarian Slowpoke shows the Cuff and the Wreath.
The Pokédex species page still lists every way.

The draw reuses the species selector's collected-weight adjustment: each
uncollected form has twice its base weight and each collected form its base weight. Ownership
includes active and recorded Pokémon, regardless of shiny color. In lines where
several species show the form, it counts as collected only once every one of
them is owned in it. There is no duplicate streak counter or guaranteed new
form, and the draw does not change species weights or shiny odds.

## Pokédex

The main Pokédex shows one cell per species with a form count (`3/4`). The
detail page lists every form, with uncollected ones dimmed and disabled.
Selecting a collected form lists only its individuals and allows that form to
be chosen as the representative, which then keeps its form in the menu bar and
floating pet. Shiny ownership is tracked per form; normal and shiny variants do
not increase completion.

Labels come from PokéAPI `pokemon-form` `form_names` (30-day cache), with the
identifier shown until they load. Unown shows its letter. Castform, Rotom,
Kyurem and Genesect have no official name for their usual look, so it is shown
as the app's localized "Normal Form". The companion's title, the form picker
and the hatch, evolution and graduation messages add a `[form]` suffix to
non-default forms. Labels one thumbnail wide (capture log, recap chips) only
keep Unown's letter; their sprite already shows the form. Names are loaded with
the egg's sprites, when the raised Pokémon's line loads, and by the views that
show them.

Forms change appearance, names and collection slots. A form with its own
`FormBattleData` (regional formes, Rotom's appliances…) shows its own types,
stats and abilities; height and weight stay the species'. Any other form uses
the species' default-form data, and Home and the Pokédex show a localized "Data
uses the default form" note beside the type badges. Selecting a form does not
reroll the individual's profile.

## Saves

Saves use `form` on active Pokémon and Pokédex entries, `pendingForm` on
prepared eggs, and `representativeForm` for the selected representative. Values
are PokeAPI form identifiers (`sky`, `blue-striped`, `exclamation`…). The former
Unown keys `unownForm`, `pendingUnownForm` and `representativeUnownForm` are
still read. A form that does not belong to the line falls back to its default,
so older Unown records without a letter keep their A appearance.

Downgrading loses forms: older versions only read the former Unown keys, so
their Unown individuals fall back to A and other forms are dropped when they
save.

## Sprites

Animated GIFs and cache keys use `<id>-<form>` (`492-sky.gif`,
`201-question.gif`), and the default form keeps the plain `<id>` names. Static
PNGs use the PokeAPI Pokémon ID for forms that are separate Pokémon
(`10006.png` for Sky Shaymin) and `<id>-<form>` for cosmetic forms
(`412-sandy.png`).

Species from #650 animate with Showdown GIFs, named like the static PNG unless
the entry says otherwise: `.named` for a file under another name
(`666-highplains`, `925-four`, Alcremie without `-sweet`) and `.none` when there
is no GIF; that form then never requests one and shows its static sprite. A
default whose upstream plain file shows something else (Minior's `774` is
Meteor, Maushold's `925.gif` is Family of Three) uses `<id>-<form>` cache names.

A variety that only changes the sprite (`fightsAsSpecies`: Minior's cores,
Family of Three, Three-Segment, Dada Zarude) uploads the species id; the others
upload their variety id with their own `FormBattleData`.
