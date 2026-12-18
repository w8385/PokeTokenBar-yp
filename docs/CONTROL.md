# Control from the terminal

PokeTokenBar serves a local control API while it runs. Scripts and agents use it to read the game state and run
in-game actions without clicking. The `ptb` command wraps it.

- Only this Mac, only your user: a Unix socket at `~/Library/Application Support/PokeTokenBar/control.sock`, mode
  `0600`. There is no TCP port and no token. File permissions are the auth.
- The app must be running. The socket appears on launch (a stale file is replaced) and is removed on quit.
- Writes go through the same action table as the YPoke Slack ops. A Slack op and a `ptb` call with the same payload
  leave the same state and give the same reason.

## Install `ptb`

The release app carries the command at `/Applications/PokeTokenBar.app/Contents/Helpers/ptb`. Settings → Advanced →
**Control from the terminal** shows the path and a line to copy:

```sh
ln -s "/Applications/PokeTokenBar.app/Contents/Helpers/ptb" /usr/local/bin/ptb
```

The app never writes that link itself. From a source checkout, `swift build --product ptb` builds it.

## Protocol

HTTP/1.1 over the socket, JSON bodies, one request per connection (`Connection: close`).

| | |
|---|---|
| Host | any; `ptb` sends `Host: ptb` |
| Reads | `GET /v1/<name>`, query parameters in the URL |
| Writes | `POST /v1/actions/<kind>` with a JSON object body (`Content-Length`, no chunked bodies, at most 1 MiB) |
| Version | every response carries `X-PTB-API: 1`. A client that needs a newer API stops with "update PokeTokenBar" |
| Success | `200 {"ok": true, ...}`; a write answers `{"ok": true, "kind": "<kind>", "result": {...}}` |
| Refusal | `{"ok": false, "reason": "<code>", "message": "<English text>"}` |

| Status | When |
|---|---|
| 200 | done |
| 400 | `invalid_json` (the body is not a JSON object), `bad_request` (not HTTP) |
| 404 | `unknown_kind` (the body lists `kinds`), `not_found` (no such read) |
| 405 | `bad_request`: a read with POST or a write with GET |
| 409 | `busy`: another write (or a Slack op) is still running; retry |
| 422 | the action refused; `reason` says why (table below) |

A write runs on the app's main thread, saves the game, and answers when it has finished. Evolutions wait for the
animation's data the same way the Slack path does.

### `ptb` exit codes

| Code | Meaning |
|---|---|
| 0 | done |
| 1 | the app refused (the reason is on stderr; `--json` prints the response body on stdout) |
| 2 | the app is not running, or it is too old for this `ptb` |
| 64 | bad usage |

Global flags: `--json` prints the raw JSON, `--yes` confirms an action that cannot be undone, `--socket PATH` (or
`PTB_SOCKET`) points at another socket. `PTB_STATE_DIR` moves the app's whole state folder, socket included.

## Reads

### status

Wallet, Battle Points, the Pokémon being raised, the egg, the app version.

```sh
curl -s --unix-socket ~/Library/Application\ Support/PokeTokenBar/control.sock http://ptb/v1/status
ptb status
```

```json
{"ok": true, "api": 1, "app_version": "3.2.0", "language": "en", "wallet": 182340, "bp": 12,
 "active": {"id": "…", "pokemon_id": 25, "name": "Pikachu", "level": 18, "shiny": false, "raised": true, …},
 "egg": null}
```

`egg` is `{"id", "progress", "tokens_to_hatch", "tier"}` while an egg is being raised, otherwise `null`.

### party

The party slots and the battle lineup (the members a gym or tower fight uses, with moves and held items).

```sh
curl -s --unix-socket ~/Library/Application\ Support/PokeTokenBar/control.sock http://ptb/v1/party
ptb party
```

### box

Every Pokémon you own, paged. `q` matches a name, an id, or a species or Pokémon number; `id` takes a comma list.
`limit` is 50 by default and at most 500.

```sh
curl -s --unix-socket ~/Library/Application\ Support/PokeTokenBar/control.sock 'http://ptb/v1/box?q=pikachu&limit=10'
ptb box pikachu --limit 10
ptb box --id 3F2A…,9C01…
```

Each line: `id, pokemon_id, species_id, name, level, shiny, nature, ability, item_key, raised, in_party,
in_lineup, trade_locked`. `total`, `offset` and `limit` page the list.

### bag

```sh
curl -s --unix-socket ~/Library/Application\ Support/PokeTokenBar/control.sock http://ptb/v1/bag
ptb bag
```

### shop

What the shop sells now and at what price. `ptb shop QUERY` filters by key, name or category.

```sh
curl -s --unix-socket ~/Library/Application\ Support/PokeTokenBar/control.sock http://ptb/v1/shop
ptb shop candy
```

### pokemon

One Pokémon by id: its box line plus `role` (`raised`, `line`, `parked`, `stored`, `graduate`), `ball`, `moves`
(`chosen` and `machine` move ids; empty `chosen` means the YPoke server's defaults), `evolution` (`waiting`,
`auto_evolve`, `towers`, `cord`, `stones`), `candy_max`, and what each box action would answer now: `actions`,
`equip` (per Bag item) and `balls` (per ball skin) hold `ok` or the reason code. `{"pokemon": null}` when the id is
not yours.

```sh
curl -s --unix-socket ~/Library/Application\ Support/PokeTokenBar/control.sock 'http://ptb/v1/pokemon?id=3F2A…'
ptb pokemon 3F2A…
```

### kinds

The write actions this app runs, with `destructive` (needs `--yes`) and `slack` (Slack can queue it too).

```sh
curl -s --unix-socket ~/Library/Application\ Support/PokeTokenBar/control.sock http://ptb/v1/kinds
ptb kinds
```

## Writes

Every `ptb` write reads `/v1/kinds` first, so it names the kinds an older app runs instead of failing blindly.

### buy

Buys from the shop. `price` is the unit price you saw; the app refuses with `price_changed` when it moved.

```sh
curl -s --unix-socket ~/Library/Application\ Support/PokeTokenBar/control.sock \
  -d '{"key":"rare-candy","count":3,"price":300}' http://ptb/v1/actions/buy
ptb buy rare-candy 3
```

Result: `{"key", "count", "wallet"}`. `ptb buy` reads the price from `/v1/shop` for you.

### lineup

Sets the battle lineup in order. Each member is `{"id", "pokemon_id", "moves", "machine", "item"}`; `item` is a bag
key or `null`.

```sh
curl -s --unix-socket ~/Library/Application\ Support/PokeTokenBar/control.sock \
  -d '{"members":[{"id":"3F2A…","pokemon_id":6,"moves":[],"machine":[],"item":"leftovers"}]}' \
  http://ptb/v1/actions/lineup
ptb lineup                       # show it
ptb lineup set 3F2A… 9C01…@choice-scarf 77B0…@none
```

`ID@ITEM` gives that member an item, `ID@none` takes it away, a bare `ID` keeps what it holds. `ptb` keeps each
member's chosen moves while its species is unchanged. Result: `{"lineup": [ids]}`.

### train

One training step on one Pokémon. `action` is one of `nature`, `herb`, `capsule`, `patch`, `cap`, `gold_cap`,
`form`, `moves`, `evolve`. Fields per action are those of the YPoke `/트레이닝` op:

| Action | Fields |
|---|---|
| `nature` | `nature` |
| `herb` | none |
| `capsule`, `patch` | `ability`: `{"name", "slot", "hidden"}` |
| `cap` | `stat` (`hp`, `attack`, `defense`, `special-attack`, `special-defense`, `speed`) |
| `gold_cap` | none |
| `form` | `form`, `to_pokemon_id` |
| `moves` | `moves`, optional `machine` and `egg` (move ids) |
| `evolve` | `item` (`linkingCord`), `to_pokemon_id` |

`nature` and `herb` take an optional `price`: the token price you saw, when the mint or herb is not in the bag and
should be bought first.

```sh
curl -s --unix-socket ~/Library/Application\ Support/PokeTokenBar/control.sock \
  -d '{"action":"nature","id":"3F2A…","pokemon_id":25,"nature":"timid"}' http://ptb/v1/actions/train
ptb train nature 3F2A… nature=timid
ptb train moves 3F2A… 'moves=[85,247]'
```

`ptb train` fills `pokemon_id` from the box. Values are read as JSON when they parse (`3`, `[1,2]`, `true`), as
text otherwise. Result: `{"id", "action"}`.

### eggs

A read: `GET /v1/eggs`. The egg being raised, the eggs waiting in the queue, the Pokémon hatched since the popover
last opened, the shop's egg prices, the scout tickets with their drawn rows, prize eggs, and what Home is waiting on.
Reading leaves the hatched card alone; `hatched_dismiss` clears it.

```sh
curl -s --unix-socket ~/Library/Application\ Support/PokeTokenBar/control.sock http://ptb/v1/eggs
ptb eggs
ptb hatched
```

```json
{"ok": true,
 "egg": {"id": "…", "tier": "rare", "progress": 0.42, "tokens_to_hatch": 81200, "species_id": null,
         "scouted": false, "shiny": false, "prayers": 3},
 "queue": [{"id": "…", "tier": "plain", "species_id": 25, "scouted": true, "shiny": false}],
 "hatched": [{"id": "…", "chain": [1, 2], "names": ["Bulbasaur", "Ivysaur"], "final_id": 2, "shiny": false,
              "destination": "party"}],
 "shop": [{"tier": "plain", "price": 30000, "most": 6}, {"tier": "uncommon", …}, {"tier": "rare", …}],
 "scout": [{"ticket": "kanto", "count": 2,
            "rows": [{"row": 1, "default": 4, "offers": [{"species_id": 4, "name": "Charmander"}, …]}]}],
 "prize_eggs": [{"key": "shiny-egg:150", "species_id": 150, "count": 1}],
 "can_add_eggs": true, "gestures": [], "stuck": false, "idle_hint": false}
```

`egg` is `null` while a Pokémon is raised. `species_id` shows only for an egg whose species was chosen (a scout pick
or a prize egg). A row's `default` is the pick Scout starts with, or `null` until the app has loaded the species
index. `most` is how many eggs of that tier one purchase can take now.

### egg_buy

Buys 1 to 10 eggs of one tier: `plain`, `uncommon` or `rare`. `price` is the unit price you saw and is optional.
While an egg incubates, the new eggs wait in the queue; while a Pokémon is raised, the first one takes its slot.

```sh
ptb egg buy rare 3
ptb call egg_buy '{"tier":"plain","count":1,"price":30000}'
```

Refusals: `not_sold`, `price_changed`, `no_tokens`, `line_parked`, `invalid`. Result: `{"tier", "count", "wallet",
"queued"}`.

### scout_draw

Draws the offers for the next `count` tickets of a pool (`kanto` … `paldea`, `national`, `legendary`). Rows drawn
before stay as they are and use no ticket; picking uses the ticket.

```sh
ptb scout draw kanto 2
ptb call scout_draw '{"ticket":"kanto","count":2}'
```

Refusals: `no_ticket` (fewer tickets than `count`), `no_data` (no species index; the ticket stays), `invalid`.
Result: `{"ticket", "rows"}`, each row as in `/v1/eggs`.

### scout_pick

One species per drawn row, first row first: `picks[0]` is row 1's. All or nothing.

```sh
ptb scout pick kanto 1=4 2=133      # rows left out take their default
ptb call scout_pick '{"ticket":"kanto","picks":[4,133]}'
```

Refusals: `no_ticket`, `not_drawn` (more picks than drawn rows), `not_offered` (a species not in its row),
`line_parked`, `invalid`. Result: `{"ticket", "picked", "tickets_left", "queued"}`.

### scout_auto

Draws the next `count` rows and takes each row's default pick, in one command: buy a ticket with `ptb buy`, then
`ptb scout auto` queues the egg.

```sh
ptb scout auto kanto 3
```

Refusals: those of `scout_draw` and `scout_pick`. Result: `{"ticket", "picked", "tickets_left", "queued"}`.

### prize_hatch

Hatches a hidden boss prize egg from the bag: a shiny egg of that species joins the queue.

```sh
ptb prize hatch shiny-egg:150
ptb call prize_hatch '{"species_id":150}'
```

Refusals: `no_item`, `line_parked`, `invalid`. Result: `{"species_id", "queued"}`.

### pet

`count` clicks on the Home sprite, 1 to 100 (default 1). Each grows the egg or the Pokémon like a click and counts
toward a pet evolution. The save waits for the click save, as it does for clicks.

```sh
ptb pet 20
```

Refusals: `invalid`. Result: `{"clicks", "xp", "egg"}`.

### pray

Prays over the egg once. Only counts; it does not change what hatches.

```sh
ptb pray
```

Refusals: `not_applicable` (no egg). Result: `{"prayers"}`.

### turn

The gesture a waiting evolution asks for: `flip` or `spin`. `/v1/eggs` lists the ones it asks for in `gestures`.

```sh
ptb turn flip
```

Refusals: `not_applicable` (the evolution does not ask for it now), `invalid`. Result: `{"gestures"}` still asked.

### keep_waiting

Keeps a stuck Pokémon raised instead of moving on (`stuck` in `/v1/eggs`).

```sh
ptb keep waiting
```

Refusals: `not_applicable`.

### hint_dismiss

Dismisses the idle token hint (`idle_hint` in `/v1/eggs`).

```sh
ptb hint dismiss
```

Refusals: `unchanged` (the hint is not showing).

### hatched_dismiss

Dismisses the card of Pokémon hatched while the popover was closed.

```sh
ptb hatched --dismiss
```

Refusals: `unchanged` (nothing hatched).

### call

Any kind with a raw JSON payload, or `-` to read it from stdin.

```sh
ptb call buy '{"key":"mint","count":1,"price":2000}'
echo '{"members":[]}' | ptb call lineup -
```

### settings

Every setting in Settings, with the same values the screen offers. `GET /v1/settings` lists them as
`{"settings": [{"key", "value", "allowed", "summary", "writable"}]}`; `allowed` is empty for free text.

| Key | Values | Settings screen |
|---|---|---|
| `growth_mode` | `token`, `time` | Growth mode |
| `language` | `ko`, `en`, `ja`, `es`, `fr`, `pt`, `de`, `ru` | Language |
| `floating_pet` | `on`, `off` | Floating pet (off is the pet's Hide) |
| `pet_faces_back` | `on`, `off` | Always show the back view |
| `agent_activity` | `on`, `off` | Show agent activity |
| `provider.ID` | `on`, `off` | Tracked providers, one key per provider |
| `menu_bar.tokens`, `.cost`, `.growth`, `.limit` | `on`, `off` | Menu bar display |
| `menu_bar.limit_color` | `gauge`, `attention`, `off` | Menu bar limit color |
| `ypoke_server` | a `http(s)://` address, or empty to clear | YPoke server |
| `ypoke_token` | read only: `set` or `not set` | YPoke token |

```sh
curl -s --unix-socket ~/Library/Application\ Support/PokeTokenBar/control.sock http://ptb/v1/settings
curl -s --unix-socket ~/Library/Application\ Support/PokeTokenBar/control.sock \
  -d '{"key":"language","value":"ko"}' http://ptb/v1/actions/settings
ptb settings
ptb settings get language
ptb settings set menu_bar.cost on
```

A value outside `allowed` refuses with `invalid`, and `ptb` prints the allowed values. Setting the value a key
already has succeeds. `ptb` reads `on` and `off` as `true` and `false` too. Result: `{"key", "value"}`.

### token_set

Stores the YPoke token where Settings stores it. The token goes in the request body only; `ptb token set` reads it
from stdin, never from an argument, and nothing ever answers with it. Settings reads show only `set` or `not set`.

```sh
pbpaste | ptb token set
curl -s --unix-socket ~/Library/Application\ Support/PokeTokenBar/control.sock \
  -d "{\"token\":\"$TOKEN\"}" http://ptb/v1/actions/token_set
```

A token the Settings screen would refuse (empty, spaces, over 512 characters) refuses with `invalid`.
Result: `{"token": "set"}`.

### token_clear

```sh
ptb token clear
```

Result: `{"token": "not set"}`.

### save_export

Writes the save to a file, the same file Settings → Export writes. `path` must be absolute (`ptb` makes it so);
the app writes it with your own rights. A file already there refuses with `exists` unless the payload has
`"overwrite": true` (`--overwrite`).

```sh
ptb save export ~/Desktop/ptb-save.json
```

Result: `{"path"}`.

### save_import

Replaces the save with a file Settings → Import would accept. The current save is backed up first, as Import does.
It cannot be undone by a command, so `ptb` asks for `--yes`.

```sh
ptb save import ~/Desktop/ptb-save.json --yes
```

Result: `{"dex_count", "lifetime_tokens"}` of the new save. A file that is not a save refuses with `invalid_save`, one
that cannot be read with `file_error`.

### snapshot_take

Takes a snapshot of the save, like Settings → Create snapshot. `GET /v1/snapshots` and `ptb snapshot list` list
them, newest first, as `{"items": [{"id", "date", "dex_count", "lifetime_tokens"}]}`.

```sh
ptb snapshot take
ptb snapshot list
```

Result: `{"id"}`.

### snapshot_restore

Restores a snapshot by `id`. The current save is snapshotted first, as Settings does. `ptb` asks for `--yes`. An id
that is not listed refuses with `no_snapshot`.

```sh
ptb snapshot restore companion-snapshot-2026-12-18-101500.json --yes
```

Result: `{"dex_count", "lifetime_tokens"}` of the restored save.

The kinds below run only here; Slack does not queue them. Each refuses where the app disables or hides the control,
and `ptb pokemon ID` shows those answers before you send. Instance payloads take an optional `pokemon_id`: when the
Pokémon changed species since you looked, the answer is `evolved`.

### undo

Undo a purchase made on the shop screen while its receipt is open (5 seconds). `ptb buy` closes its receipt at
once, so only in-app purchases can be undone. Destructive. Payload `{"key"}`; result `{"key", "wallet"}`.

```sh
ptb undo mint --yes
```

### receipt

Close the shop screen's open receipt for an item. Payload `{"key"}`.

```sh
ptb receipt dismiss mint
```

### candy

Rare Candies on the line Pokémon being raised (not a graduate). Payload `{"id", "count"}`; more than `candy_max` is
`too_many`. Result `{"id", "left", "pokemon_id"}`.

```sh
ptb candy 3F2A… 3
```

### stone

An evolution stone from the Bag on the line Pokémon being raised. Payload `{"id", "key"}`; a stone its step does not
take is `wrong_target`.

```sh
ptb stone 3F2A… fireStone
```

### raise

Raise a Box Pokémon; the line moves aside (parked) until you raise it again. The parked line's id takes it back.
Payload `{"id"}`.

```sh
ptb raise 9C01…
```

### representative

The Pokémon the menu bar shows. `toggle` pins or unpins one Pokémon, `set` picks a species (and form) from the
Pokédex, `clear` follows the raised Pokémon again. Payload `{"action", "id"}` or `{"action", "species_id", "form"}`.

```sh
ptb representative toggle 9C01…
ptb representative set 25
ptb representative clear
```

### party

Edit the party slots. Slot 1 is the main Pokémon. `add` and `remove` move a Pokémon between the Box and the party,
`main` makes one the main (raised) Pokémon, `move` shifts a member one slot (`by` -1 or 1). The main Pokémon, a
parked line and eggs keep their slots (`pinned`). Payload `{"action", "id", "by"}`; result `{"party": [ids]}`.

```sh
ptb party add 9C01…
ptb party remove 9C01…
ptb party main 9C01…
ptb party move 9C01… left
```

### item

Equip a held item from the Bag, or unequip one. A Mega Stone is equipped the same way; the Pokémon mega evolves in
battle when it holds its own stone. Two lineup members cannot hold the same item (`item_clause`). Payload
`{"action", "id", "key"}`; result `{"id", "item_key"}`.

```sh
ptb item equip 9C01… leftovers
ptb item unequip 9C01…
```

### evolve

Evolve a Pokémon that waits at an open step (auto-evolve off), or pick the tower its step asks for. Payload
`{"id"}` or `{"action": "tower", "id", "tower"}`; `ptb pokemon` lists `towers`.

```sh
ptb evolve 3F2A…
ptb evolve 3F2A… --tower darkness
```

### graduate

Skip the waiting evolution: the line Pokémon graduates in its current form and a new egg starts. Destructive.
Payload `{"id"}`.

```sh
ptb graduate 3F2A… --yes
```

### moves

Edit a Pokémon's chosen moves one slot at a time. A Pokémon on the server's default moves has no list to edit
(`no_moves`): set four with `ptb moves set`, which sends `train` `moves`. `tm:ID` marks a TM move. Payload
`{"action": "choose", "id", "slot", "move", "machine"}` or `{"action": "swap", "id", "slot", "with"}`; slots count
from 1. Result `{"id", "moves"}`.

```sh
ptb moves 3F2A…
ptb moves set 3F2A… 85 98 tm:247 86
ptb moves choose 3F2A… 2 tm:85
ptb moves swap 3F2A… 1 4
```

### forget

Forget one chosen move, or all of them (back to the server's defaults). A Pokémon keeps at least one move.
Destructive. Payload `{"id", "slot"}` or `{"id", "all": true}`.

```sh
ptb forget 3F2A… 3 --yes
ptb forget 3F2A… --all --yes
```

### ball

Buy a ball skin, or put a Pokémon or egg in one you own. `BALL` is the skin name (`great`, `ultra`, …) or its Bag
key; `standard` is the plain ball. `buy` takes an optional `price`. Payload `{"action", "ball", "id", "price"}`;
result `{"ball", "bag", "wallet"}`.

```sh
ptb ball buy great
ptb ball set 9C01… great
```

## Reason codes

| Reason | Meaning |
|---|---|
| `unknown_kind` | no action of that kind; `kinds` lists them |
| `not_found` | no such endpoint |
| `invalid_json` | the body is not a JSON object |
| `bad_request` | the request could not be read, or the wrong method |
| `busy` | another action is still running |
| `unsupported` | this app does not run that action |
| `invalid` | a field is missing or out of range |
| `not_sold` | the shop does not sell that now |
| `price_changed` | the price moved since you looked |
| `no_tokens` | not enough tokens |
| `gone` | that Pokémon is no longer in the Box |
| `evolved` | that Pokémon changed species |
| `trade_locked` | that Pokémon is listed in a trade |
| `no_item` | the bag lacks the item this needs |
| `no_machine` | a move needs a TM the bag lacks |
| `species_clause` | two lineup members are the same species |
| `item_clause` | two lineup members hold the same item |
| `unchanged` | nothing would change |
| `line_parked` | a raised graduate holds the line; resume the line before adding eggs |
| `no_ticket` | the bag lacks that many scout tickets of that kind |
| `not_drawn` | those scout rows are not drawn yet |
| `not_offered` | that species is not an offer in its scout row |
| `not_applicable` | that does not apply to this Pokémon |
| `no_herb` | egg moves need a Mirror Herb first |
| `no_data` | the app has not loaded this Pokémon's data yet |
| `wrong_target` | that item does not work on this Pokémon |
| `not_ready` | it cannot evolve that way yet |
| `everstone` | it holds an Everstone |
| `night` | only works during the day |
| `exists` | a file is already at that path; add `--overwrite` |
| `file_error` | the app could not read or write that file |
| `invalid_save` | that file is not a PokeTokenBar save |
| `no_snapshot` | no snapshot has that id |
| `no_receipt` | no shop-screen purchase of that item can be undone now |
| `party_full` | the party has no free slot |
| `pinned` | the main Pokémon, a parked line and eggs keep their party slots |
| `hatching` | an egg is hatching or a Ditto is changing; retry in a moment |
| `too_many` | more Rare Candies than it can use now (`candy_max` in `ptb pokemon`) |
| `auto_evolve` | auto-evolve is on, so the app evolves it by itself |
| `not_owned` | the Pokédex does not have that species or form |
| `no_moves` | it uses the server's default moves; set its moves first |
| `last_move` | a Pokémon keeps at least one move |

## Coverage

Every action a player can take in the app, and the command that runs it. Later slices replace the "not yet" rows.
`ControlDocsTests` fails when an action kind the app runs is missing here or the count below is off.

Coverage: 30 of 87 actions.

| Action | In the app | Command |
|---|---|---|
| Buy an item | Shop | `ptb buy KEY [N]` |
| Buy a Mega Stone | Shop | `ptb buy KEY` |
| Buy a TM | Shop | `ptb buy tm:N` |
| Buy a scout ticket | Shop | `ptb buy scout.KEY` |
| Set the battle lineup | Battle → lineup | `ptb lineup set ID...` |
| Give or take a lineup member's item | Battle → lineup | `ptb lineup set ID@ITEM` |
| Choose a lineup member's moves | Battle → lineup | `ptb call lineup JSON` |
| Change nature with a Mint | Box → Pokémon | `ptb train nature ID nature=N` |
| Use a Mirror Herb | Box → Pokémon | `ptb train herb ID` |
| Use an Ability Capsule | Box → Pokémon | `ptb train capsule ID ability={...}` |
| Use an Ability Patch | Box → Pokémon | `ptb train patch ID ability={...}` |
| Use a Bottle Cap | Box → Pokémon | `ptb train cap ID stat=S` |
| Use a Gold Bottle Cap | Box → Pokémon | `ptb train gold_cap ID` |
| Change form | Box → Pokémon | `ptb train form ID form=F to_pokemon_id=N` |
| Learn moves | Box → Pokémon | `ptb train moves ID moves=[...]` |
| Evolve with a Linking Cord | Box → Pokémon | `ptb train evolve ID item=linkingCord to_pokemon_id=N` |
| Pet the Pokémon | Home | `ptb pet [N]` |
| Pray | Home | `ptb pray` |
| Flip or spin the egg | Home | `ptb turn GESTURE` |
| Keep waiting on a stuck Pokémon | Home | `ptb keep waiting` |
| Dismiss the idle token hint | Home | `ptb hint dismiss` |
| Hatch a prize egg | Home | `ptb prize hatch KEY` |
| Buy an egg | Shop | `ptb egg buy [TIER] [N]` |
| Draw a scout | Scout | `ptb scout draw [TICKET] [N]` |
| Pick a scout offer | Scout | `ptb scout pick ROW=SPECIES...` |
| Pick offers for several scout tickets at once | Bag | `ptb scout auto [TICKET] [N]` |
| Dismiss the hatched-while-away card | Home | `ptb hatched dismiss` |
| Undo a purchase | Shop | `ptb undo KEY --yes` |
| Dismiss the receipt | Shop | `ptb receipt dismiss KEY` |
| Use a Rare Candy | Bag | `ptb candy ID [N]` |
| Use an evolution stone from the bag | Bag | `ptb stone ID KEY` |
| Raise a Pokémon | Box | `ptb raise ID` |
| Toggle the representative | Box | `ptb representative toggle ID` |
| Send to the Box | Party | `ptb party remove ID` |
| Add to the party | Box | `ptb party add ID` |
| Set the main Pokémon | Party | `ptb party main ID` |
| Move a party member | Party | `ptb party move ID SIDE` |
| Equip a held item | Box → Pokémon | `ptb item equip ID KEY` |
| Unequip a held item | Box → Pokémon | `ptb item unequip ID` |
| Set the representative species | Box | `ptb representative set SPECIES [FORM]` |
| Evolve on request | Box → Pokémon | `ptb evolve ID` |
| Choose the tower path on evolution | Evolution | `ptb evolve ID --tower NAME` |
| Skip evolution and graduate | Evolution | `ptb graduate ID --yes` |
| Mega evolve through a held stone | Box → Pokémon | `ptb item equip ID STONE` |
| Choose a move | Moves | `ptb moves choose ID SLOT MOVE` |
| Forget a move | Moves | `ptb forget ID SLOT --yes` |
| Swap two moves | Moves | `ptb moves swap ID SLOT SLOT` |
| Reset moves | Moves | `ptb forget ID --all --yes` |
| Buy a ball skin | Shop | `ptb ball buy BALL` |
| Set the ball skin | Box → Pokémon | `ptb ball set ID BALL` |
| Join the lineup | Battle → lineup | `ptb lineup set ID...` |
| Leave the lineup | Battle → lineup | `ptb lineup set ID...` |
| Place a lineup member | Battle → lineup | `ptb lineup set ID...` |
| Choose a rental | Battle → lineup | not yet (S4) |
| Set the tower entry | Tower | not yet (S4) |
| Challenge the tower | Tower | not yet (S4) |
| Turn tower auto mode on | Tower | not yet (S4) |
| Stop tower auto mode | Tower | not yet (S4) |
| Quit the tower run | Tower | not yet (S4) |
| Pick a tower rental | Tower | not yet (S4) |
| Swap a tower rental | Tower | not yet (S4) |
| Dismiss the tower result | Tower | not yet (S4) |
| Set the tower boast | Tower | not yet (S4) |
| Exchange Battle Points | Tower | not yet (S4) |
| Fight a gym | Gyms | not yet (S4) |
| Fight a gym run | Gyms | not yet (S4) |
| Fight a coworker | Coworkers | not yet (S4) |
| Claim a coworker trophy | Coworkers | not yet (S4) |
| Propose a trade | Trades | not yet (S4) |
| Dismiss a trade arrival | Trades | not yet (S4) |
| Post a miracle trade | Trades | not yet (S4) |
| Cancel a miracle trade | Trades | not yet (S4) |
| Set the growth mode | Settings | `ptb settings set growth_mode time` |
| Set the language | Settings | `ptb settings set language ko` |
| Show the floating pet | Settings | `ptb settings set floating_pet on` |
| Hide the pet | Settings | `ptb settings set floating_pet off` |
| Pet always faces back | Settings | `ptb settings set pet_faces_back on` |
| Show agent activity | Settings | `ptb settings set agent_activity on` |
| Save the YPoke token | Settings | `ptb token set` |
| Clear the YPoke token | Settings | `ptb token clear` |
| Set the YPoke server | Settings | `ptb settings set ypoke_server URL` |
| Export the save | Settings | `ptb save export PATH` |
| Import a save | Settings | `ptb save import PATH` |
| Take a snapshot | Settings | `ptb snapshot take` |
| Restore a snapshot | Settings | `ptb snapshot restore ID` |
| Toggle a tracked provider | Settings | `ptb settings set provider.ID on` |
| Set the menu bar display | Settings | `ptb settings set menu_bar.tokens on` |
