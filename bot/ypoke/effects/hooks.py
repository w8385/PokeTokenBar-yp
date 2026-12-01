"""The hook points of a battle in the order a turn reaches them, and the calls that run an entry's handler at one.

A Pokémon's ability and held item are read at call time: a berry, a Focus Sash or Knock Off can take the item away
mid-turn. One entry runs at most one handler per hook (`effects.problems` checks it), so a hook returns that handler's
answer, or `default` when the entry runs none. The end of a turn runs `battle.END_OF_TURN` in order.
"""

from functools import cache

from ypoke import battle_data
from ypoke.effects import hook_names, loaded

HOOKS = {
    "hazard": "state: an entry hazard acts on a Pokémon entering its side, in the order the hazards were set",
    "ignores_hazards": "item: the hazards that hurt, poison or slow do nothing to its holder",
    "on_entry_form": "item: a held-item form takes hold as its holder enters, after the hazards and Primal Reversion",
    "on_entry": "ability: acts as its holder enters, the faster entering Pokémon first, and as it Mega Evolves",
    "state_turns": "item: how long a field or side state its holder sets lasts",
    "on_update": "ability, then item: reacts to its holder's state or the field after an entry, an action or the end "
                 "of a turn (Forecast, a one-use item)",
    "forces_move": "state: the move index its holder must pick (Encore)",
    "readied": "state: the move its holder charged last turn, used now with no PP whatever it picked (Solar Beam)",
    "wanted": "move: whether the move chooser picks this effect move now",
    "score_share": "move: the share of its damage the move chooser counts for a turn (half for a move that takes two, "
                   "unless the user's item skips the charge)",
    "wasted": "move: the move chooser expects the move to fail this turn (Focus Punch against a foe that attacks)",
    "hp_paid": "move: the HP the move chooser expects its user to pay for it beyond recoil (Steel Beam, a crash on a "
               "miss)",
    "craves":"item: eating the berry now would help its holder",
    "burdens": "item: the item only hurts or hinders the given holder, so a move chooser hands it over",
    "bars_status_moves": "item: its holder only picks damaging moves",
    "modify_type": "move: the move as the weather on its user, the terrain or the user changes its type",
    "retypes": "ability: the type its holder's move takes after `modify_type` (Pixilate), None to keep it",
    "modify_priority": "ability, move: added to the move's priority",
    "moves_last": "ability, then item: its holder moves last in its priority bracket with this move (Stall, Lagging Tail)",
    "moves_first": "item, then ability: a draw or a berry that puts its holder first in its priority bracket (holders "
                   "only draw)",
    "swaps_stat": "state: the stat whose raw value stands in for another (Wonder Room)",
    "suppresses_items": "state: the held items of the Pokémon it covers do nothing (Magic Room, Embargo)",
    "modify_stat": "item, then ability: multiplies a stat after its stage (paralysis halves Speed in between)",
    "modify_foe_stat": "ability: multiplies a stat of the foe facing its holder, last (Sword of Ruin)",
    "modify_weight": "ability, then item: multiplies its holder's weight (Heavy Metal, Float Stone)",
    "lightens": "state: the hectograms its holder's weight loses before `modify_weight` (Autotomize)",
    "field_stat": "ability: multiplies a stat in a weather or terrain, after `modify_stat`",
    "side_stat": "state: multiplies a stat of the Pokémon on its side, last",
    "stage_factor": "ability: multiplies every stat stage change on its holder before the guards (Contrary's -1, Simple's 2)",
    "wakes_early": "ability: the extra sleep turns that pass each time its holder tries to act asleep (Early Bird)",
    "acts_asleep": "move: its user uses it while asleep (Sleep Talk); the sleep still counts down",
    "bans_move": "state: a move that cannot be used at all, after sleep and freeze and before confusion and PP",
    "bans_foe_move": "state: a move the foe facing its holder cannot use (Imprison), with `bans_move`",
    "after_banned": "ability: acts once a state kept its holder from moving (Steadfast after a flinch); returns an "
                    "event",
    "skips_turn": "ability: its holder loafs around instead of acting this turn (Truant)",
    "pp_cost": "ability: the extra PP a foe's move aimed at its holder costs (Pressure)",
    "locks_move": "item, ability: its holder repeats the move it used",
    "breaks_abilities": "ability: its holder's move leaves the target's breakable ability out (Mold Breaker)",
    "suppresses_abilities": "ability: the foe's abilities do nothing while its holder is out (Neutralizing Gas)",
    "clears_weather": "ability: the weather does nothing while its holder is out (Air Lock)",
    "own_weather": "ability: the weather its holder's own moves act in, in place of the field's (Mega Sol)",
    "calls": "move: the move used in its place, after PP (Metronome); None when the call fails",
    "boosts_call": "move: the called move as the caller strikes with it (Me First's power); the plain called move "
                   "is the one the user used",
    "charges": "move: its user charges (Solar Beam) or hides (Fly) this turn and hits on the next; returns the "
                "`effect` it shows (\"\" to hit now) and the changes, or None to hit now",
    "retypes_move": "state: the type its holder's move takes, after the weather or terrain (Electrify)",
    "backfires": "state: a used move fails on its own user, after PP (Powder)",
    "fails": "move: the move fails once used, after PP and before the target's states (Burn Up from a non-Fire user)",
    "hits_later": "move: the hit lands on a later turn (Future Sight), so the user's Protean skips it",
    "before_move": "ability: acts as its holder uses a move that did not fail (Protean); returns an event",
    "targets_foe":"move: a status move aimed at the foe, which Protect stops",
    "never_misses": "move: a status move skips its accuracy draw for this user and reaches a hidden foe (Toxic from "
                    "a Poison type)",
    "breaks_guard": "move, then the user's ability: the target's Protect or Quick Guard does not stop it (Feint, "
                    "Unseen Fist)",
    "stops_move": "state, then ability: a used move fails on a target on its side or on its holder, after PP",
    "fails_against": "ability: its holder's move fails on this target (Prankster on a Dark type)",
    "punishes": "state: acts on the user of a move it stopped (Spiky Shield)",
    "hides": "state: a move's power multiplier on its hiding holder (Earthquake on Dig), 0 when it cannot reach it",
    "reaches": "move: its power multiplier on a target hiding in the given place, 0 when it cannot reach it",
    "use": "move: a status or weather move acts instead of dealing damage; an attack fails or waits instead of its "
           "hit (Focus Punch, Bide), or returns None to deal it",
    "eaten": "item: a berry eaten on a move's order (Teatime, Stuff Cheeks) acts whatever its trigger and is used up",
    "heals": "move: a healing move, which Heal Block bans",
    "passes_substitute": "move: it passes a Substitute and hits the Pokémon behind it (Hyperspace Hole)",
    "shields": "state: a foe's status move fails on its holder (Substitute)",
    "reflects": "state, then ability: the state or ability that bounces a foe's status move back to its user (Magic "
                "Coat, Magic Bounce)",
    "snatches": "state: the state that makes the foe's self-targeting status move act for its holder (Snatch)",
    "weather_turns": "item: how long a weather its holder starts lasts",
    "ignores_ability": "move: the target's ability does nothing while the move acts, until its contact ability "
                       "(Sunsteel Strike)",
    "before_hit": "move: acts before the accuracy draw and the target's immunity",
    "crashes": "move: its user loses HP when the move meets Protect, misses or hits an immune target (High Jump Kick); "
               "returns the change",
    "own_accuracy": "move: its accuracy against this target, in place of the data's and unmoved by stages and items "
                    "(OHKO moves)",
    "skips_accuracy":"move: hits without an accuracy draw in the weather on its target",
    "weather_accuracy": "move: its accuracy in the weather on its target, in place of the data's and still moved by "
                        "stages and items (Thunder's 50 in sun); None keeps the data's",
    "ignores_stages": "move: the target's Defense, Special Defense and evasion stages do nothing to it (Sacred Sword)",
    "hit_count": "move, then ability, then item: how many times it hits this time, in place of the data's hit range "
                 "(Beat Up, Skill Link, Loaded Dice)",
    "expected_hits": "ability, then item: the hits the move chooser counts on for its holder's move (Parental Bond, "
                     "Loaded Dice)",
    "extra_hit_power": "ability: multiplies the power of the extra hits it gives a single-hit move (Parental Bond)",
    "skips_hit_rolls": "ability, item: its holder's later hits draw no accuracy (Skill Link, Loaded Dice)",
    "rolls_each_hit": "move: each hit after the first draws for accuracy and a miss ends the move (Triple Kick)",
    "accuracy_as_user": "item, ability: multiplies the user's accuracy, before the target's",
    "accuracy_as_target": "item, ability: multiplies the accuracy of a move used on its holder",
    "primed_accuracy": "item: multiplies the accuracy of the next move of the Pokémon that ate it (Micle Berry)",
    "spent_on": "item: used up as its holder's move is about to hit (a gem); returns the item, None when it stays",
    "primed_power": "item: multiplies the power of the move it was spent on (a gem)",
    "floats": "item: its holder floats over Ground moves and is not grounded (Air Balloon)",
    "on_miss": "item: acts once its holder's move missed on the accuracy draw (Blunder Policy); returns an event",
    "after_use": "item: acts once its holder used a move, told whether it worked, hit or status (Throat Spray, "
                 "Metronome); returns an event",
    "streak_boost": "item: multiplies the damage of its holder's move by how often it worked in a row (Metronome)",
    "bind_turns": "item: how many turns its holder's binding move holds the target (Grip Claw)",
    "bind_share": "item: the 1/n of the bound target's max HP its holder's binding move takes each turn (Binding "
                  "Band)",
    "drops_immunities": "item: the moves that hit its holder ignore the type immunities of its types (Ring Target)",
    "skips_charge": "item: its holder's two-turn move hits at once, which uses the item up (Power Herb)",
    "energizes": "item: sets off its holder's Protosynthesis or Quark Drive without the field, used up (Booster "
                 "Energy)",
    "shelters": "item: sun and rain do not act on its holder (Utility Umbrella)",
    "powder_proof": "item: powder moves and Effect Spore do not act on its holder (Safety Goggles)",
    "keeps_stats": "item: a foe cannot lower its holder's stats (Clear Amulet)",
    "shields_ability": "item: its holder's ability cannot be changed, lost, suppressed or ignored (Ability Shield)",
    "modify_accuracy": "state: multiplies the accuracy of every move, after the items",
    "ignores_evasion": "ability: the target's evasion stage does nothing to its holder's moves (Keen Eye)",
    "ignores_foe_stages": "ability: the foe's stat stages do nothing against its holder (Unaware)",
    "sure_hits": "ability: every move its holder uses or is aimed at hits without an accuracy draw (No Guard)",
    "exposes": "state, then the foe's ability: the type of its holder whose immunity a move type ignores, and its "
               "raised evasion (Foresight, Scrappy)",
    "type_multiplier": "move: multiplies how well it hits these types, after the type chart (Freeze-Dry on Water, "
                       "Flying Press's added Flying)",
    "weakens": "state: multiplies how well a move type hits its holder (Tar Shot)",
    "caps_effectiveness": "ability: how well a move that can hit its holder does, in place of the type chart's "
                          "(Tera Shell)",
    "sure_hit": "state: the moves of the given user hit its holder without an accuracy draw (Lock-On)",
    "sure_hit_by": "state: this move hits its holder without an accuracy draw, though not while it hides (Minimize "
                   "on Stomp)",
    "grounds": "state, or item for its holder only: grounds every Pokémon, so Ground moves hit Flying types and Levitate",
    "hits_airborne": "move: a Ground move that hits a Flying type or a floating Pokémon (Thousand Arrows)",
    "lifts":"state: its holder floats over Ground moves and is not grounded (Magnet Rise)",
    "airborne": "ability: its holder is not grounded",
    "immune_to": "ability: a move that does nothing to its holder",
    "absorbs": "ability: acts on its holder when its `stops_move` stopped a foe's move (Volt Absorb); returns the "
               "changes",
    "crit_stage": "move, then item, then state, then ability: the move's critical-hit stage, then added to it",
    "always_crits": "ability: its holder's moves land a critical hit on this target (Merciless)",
    "guards_crit": "state, ability: no critical hit lands on its side or holder (the draw still happens)",
    "ignores_burn": "ability, move: a burn does not halve the user's Attack",
    "base_power": "move: the move's power in this battle state",
    "draws": "move: draws what its hits use once it lands, before `fixed_damage` and the hits (Magnitude)",
    "contact": "move: it touches the target this use although its data has no contact flag (Shell Side Arm when "
               "physical)",
    "category": "move: True or False makes this use physical or special, whatever its data says (Shell Side Arm, "
                "Photon Geyser; Showdown's onModifyMove); drawn once as its user tries it",
    "fixed_damage": "move: the damage each hit deals, with no roll, critical hit or modifier (Seismic Toss); the "
                    "mean when the rng is None",
    "stat_source": "move: the Pokémon whose attack stat it uses and the stats, in place of the user's and its class's "
                   "(Psyshock, Foul Play, Body Press)",
    "modify_power": "ability: multiplies the user's base power",
    "modify_foe_power": "ability: multiplies the base power of a foe's move on its holder (Dry Skin)",
    "breaks_aura": "ability: Dark Aura and Fairy Aura weaken their moves instead while its holder is out (Aura Break)",
    "field_power": "state: multiplies the base power, after the ability",
    "modify_stab": "ability: replaces the same-type bonus",
    "retypes_for": "ability: its holder turns into the move's type as it uses it, so the AI expects the same-type "
                   "bonus (Protean)",
    "modify_weather_boost": "move: replaces the weather's multiplier",
    "modify_damage_taken": "ability: multiplies damage its holder takes from a foe, after the weather",
    "lessens_hit": "ability: it is about to lessen a foe's hit on its holder, so the hit's log names it (Tera Shell, "
                   "Multiscale)",
    "modify_damage_dealt": "ability: multiplies damage its holder deals a foe, with the target's ability",
    "modify_damage": "item: multiplies damage its holder deals, last",
    "screen": "state: multiplies damage to its side; the lowest one counts, and a critical hit passes it",
    "takes_more": "state: multiplies the damage a foe's move deals its holder, last (Glaive Rush, Minimize on Stomp)",
    "infiltrates": "ability: its holder's moves pass screens, Safeguard and Mist",
    "resists": "item: halves the first hit and is used up",
    "takes_hit": "state, then ability: takes a hit's damage in its holder's place (Substitute, Disguise); a state "
                 "returns the damage it took, None when the hit passes it",
    "spares": "move: a hit that would knock its target out leaves it 1 HP (False Swipe)",
    "blocks_ohko": "ability: an OHKO move fails on its holder (Sturdy)",
    "endures":"state, then ability, then item: a hit that would knock its holder out leaves it 1 HP",
    "on_knocked_out": "state: acts as a foe's move knocks its holder out (Destiny Bond, Grudge)",
    "on_fainted_by": "ability: acts as a foe's hit knocks its holder out, before the states (Aftermath); `lost` is the "
                     "HP that hit took; returns an event",
    "damps": "ability: nothing explodes while its holder is out, Aftermath included (Damp)",
    "on_contact_hit": "item, ability: the HP each contact hit on its holder takes from the user, a Disguise hit too "
                      "(Rocky Helmet, Rough Skin)",
    "drops_contact": "ability, item: its holder's moves do not make contact (Long Reach, Punching Glove on punches, "
                     "Protective Pads)",
    "between_hits": "item: acts between the hits of a multi-hit move",
    "guards_ailment": "state: an ailment a Pokémon on its side cannot get, from anyone or only from a foe",
    "guards_field_ailment": "state: an ailment no Pokémon out can get while its holder keeps it up (Uproar)",
    "struck": "state: answers each hit of a foe's damaging move that reached its holder and left it standing, "
              "before the move's added effects, told by a `battle.Hit` (Rage, Bide); may return changes",
    "blocks_ailment": "ability: an ailment its holder cannot get now",
    "poisons_any_type": "ability: its holder's moves poison Poison and Steel types too (Corrosion)",
    "passes_ailment": "ability: an ailment a foe gave its holder goes to that foe too (Synchronize)",
    "after_inflicting": "ability: acts once its holder gave the foe an ailment (Poison Puppeteer); returns the event",
    "status_as": "ability: the status its holder counts as having while it has none (Comatose)",
    "welcomes_ailment": "ability: the move chooser leaves this ailment off its holder, which it helps (Poison Heal)",
    "guards_stats": "state: a foe cannot lower the stats of a Pokémon on its side",
    "guards_stat": "ability: a foe cannot lower this stat of its holder (Clear Body, Hyper Cutter)",
    "reflects_drop": "ability: a foe's stat drop lands on the foe instead (Mirror Armor)",
    "on_stat_lowered": "ability: answers a foe lowering its holder's stat (Defiant); returns an event",
    "on_foe_raised": "ability, then item: answers a stage raise that landed on the foe facing its holder "
                     "(Opportunist); the ability returns an event, the item keeps it for its `on_update` (Mirror Herb)",
    "answers_intimidate": "ability: acts in place of Intimidate's drop (Guard Dog); returns an event",
    "after_intimidate": "ability, then item: acts once Intimidate lowered its holder's Attack (Rattled, Adrenaline "
                        "Orb); returns an event",
    "blocks_secondary": "ability, then item: a foe's move's added effects do not land on its holder (Shield Dust, "
                        "Covert Cloak)",
    "secondary_chance": "ability: multiplies the chance of its holder's move's added effects (Serene Grace)",
    "secondary": "move: acts on a target each hit leaves standing, after the ailment and stat changes, unless a "
                 "Substitute took the hit (flinch); returns the changes",
    "on_contact": "ability: may hit back at the user of each contact hit its holder survives, unless a Substitute "
                  "took it",
    "modify_drain": "item: the HP a draining move gives back",
    "inverts_drain": "ability: a draining move on its holder hurts its user by what it would heal (Liquid Ooze)",
    "blocks_recoil": "ability: its holder takes no recoil (Rock Head)",
    "blocks_indirect": "ability: only moves' hits hurt its holder: no status, weather, hazard, recoil or item chip "
                       "(Magic Guard)",
    "damaging_hit": "ability, then item: answers each hit of a damaging move that landed on its holder, a Disguise "
                    "hit too, told by a `battle.Hit` (Showdown's onDamagingHit: Stamina, Weakness Policy); the "
                    "ability returns an event, the item whether it acted",
    "after_move_secondary": "ability, then item: answers a damaging move that hit its holder once all its hits and "
                            "their effects are over, told by its last hit (Showdown's onAfterMoveSecondary: Color "
                            "Change, Kee Berry)",
    "source_damaging_hit": "ability: acts on the target of its holder's damaging hit (Showdown's "
                           "onSourceDamagingHit: Poison Touch); returns an event",
    "adds_secondary": "ability, then item: adds a flinch chance to each hit of its holder's damaging move (Stench, "
                      "King's Rock)",
    "source_after_faint": "ability: acts once its holder's move knocked the target out (Moxie); returns an event",
    "after_move_secondary_self": "move, item, ability: acts on its user once its damaging move landed, also on a "
                                 "Substitute or Disguise, told by a `battle.MoveResult` (Showdown's "
                                 "onAfterMoveSecondarySelf: Fell Stinger, Life Orb, Magician)",
    "after_hit": "move: acts on the target of a hit, told by a `battle.HitResult` (Showdown's onAfterHit: Knock "
                 "Off); returns the changes",
    "after_move": "move: acts once the move is over, told by a `battle.MoveResult` (Rollout); may return more "
                  "changes",
    "after_own_move": "state: acts once its holder tried a move, whether it worked, failed or could not be used "
                      "(Showdown's onAfterMove and onMoveAborted: Charge ends)",
    "after_sub_damage": "move, item: acts when a hit landed on the target's Substitute (Showdown's onAfterSubDamage: "
                        "Rapid Spin, Air Balloon)",
    "contact_taken": "move: the move its holder picked this turn answers each contact hit on the holder itself, before "
                     "the hit's added effects (Beak Blast); returns the changes",
    "tries": "move: acts as its user tries it, after PP and before it can fail or miss (Showdown's onTryMove: "
             "Echoed Voice)",
    "pays_hp": "move: its user pays HP once the move is used, hit or miss (Steel Beam); returns the change",
    "once_used": "move: acts on its user once the move is used, hit, miss, blocked or failed, but not when the user "
                 "could not act (Showdown's onAfterMove: Spit Up); returns the changes",
    "faints_user":"move: its user faints once it is used",
    "prevents_self_ko": "ability: a foe's self-KO move fails on its holder and does not faint its user (Damp)",
    "copies_dance": "ability: its holder repeats a dance the foe facing it just used (Dancer)",
    "switches_user_out": "move: its user switches out after a hit",
    "anchors": "ability: a foe's phazing move (Roar, Dragon Tail) does not drag its holder out (Suction Cups)",
    "forces_switch": "move: once its hits are over, before the target's answers, marks the target to be dragged out "
                     "(Dragon Tail)",
    "after_drop": "item: one of its holder's stat stages fell (Eject Pack)",
    "switch_point": "item: acts once an action, the battle's start, a Mega Evolution or the end of a turn is over, "
                    "before anyone switches out (Eject Pack); returns an event",
    "drops_below_half": "ability: its holder fell from `before` HP, by a hit, its own recoil or item, a hazard or the "
                        "end of a turn (Showdown's onEmergencyExit: Emergency Exit); returns an event",
    "remember": "move: the team notes an effect move that worked, so it is not picked again",
    "blocks_weather_chip": "ability, then item, then state: weather does not chip its holder (Overcoat, Safety "
                           "Goggles, Dig)",
    "cures_status": "ability: may cure its holder's status at the end of a turn, before the status hurts (Shed Skin); "
                    "returns the event",
    "end_of_turn": "state, then item, then ability: heals, hurts or inflicts at the end of a turn, after weather",
    "volatile_end": "state: a Pokémon's own state acts or counts down at the end of a turn, after the items",
    "tick_due": "state: the HP a Pokémon's own state takes from it at the next end of turn",
    "keeps_weather": "ability: the weather lasts only while a holder is out",
    "modify_status_damage": "ability: the poison or burn damage its holder takes at the end of a turn (Heatproof)",
    "status_damage": "ability: replaces its holder's poison or burn damage at the end of a turn (Poison Heal); returns "
                     "the events, () when none shows",
    "on_switch_out": "ability: acts as its holder leaves the field alive, by its own move or dragged out (Regenerator, "
                     "Neutralizing Gas); returns an event",
    "on_foe_fainted": "ability: acts as the foe facing its holder faints, before its side sends the next one "
                      "(Soul-Heart); returns an event",
    "on_faint": "ability: acts once its holder fainted, after the action or end-of-turn step that knocked it out "
                "(Neutralizing Gas)",
    "on_side_state": "ability: acts as its holder's move sets a state on its side (Wind Rider on Tailwind); returns "
                     "an event",
    "idles_item": "ability: its holder's item (the argument) does nothing (Klutz)",
    "keeps_item": "ability: no other Pokémon can take, eat or destroy its holder's item (Sticky Hold)",
    "berry_factor": "ability: multiplies what its holder's berries heal or resist (Ripen)",
    "pinch_fraction": "ability: its holder eats the berries meant for a quarter of its HP at this share instead "
                      "(Gluttony at a half: 2)",
    "on_berry_eaten": "ability: acts as its holder uses up a berry (Cheek Pouch, Cud Chew); returns an event",
    "unnerves": "ability: the foe facing its holder cannot eat berries (Unnerve)",
}


def ability(fighter, hook: str, *args, default=None):
    return call("abilities", fighter.ability, hook, *args, default=default)


def item(fighter, hook: str, *args, default=None):
    """A state that suppresses held items (Magic Room, Embargo) or the holder's ability (Klutz) leaves the holder's
    item idle, and a foe's ability can keep it from eating a berry (Unnerve)."""
    from ypoke import battle

    acting = held(fighter)
    if acting is not None and battle._unnerved(fighter, acting):
        acting = None
    return call("items", acting, hook, *args, default=default)


def held(fighter) -> str | None:
    """The fighter's held item, or None while Magic Room, Embargo or Klutz idles it."""
    from ypoke import battle

    if fighter.item is None or any(battle._field(fighter, "suppresses_items")) or call(
            "abilities", fighter.ability, "idles_item", fighter.item, default=False):
        return None
    return fighter.item


def call(kind: str, name: str | None, hook: str, *args, default=None):
    handler = _handler(kind, name, hook)
    return default if handler is None else getattr(handler, hook)(name, *args)


def has(kind: str, name: str | None, hook: str) -> bool:
    return _handler(kind, name, hook) is not None


def move(used, hook: str, *args, default=None):
    """`used` is a `battle.Move`: its `effect`, `weather` and `always_hits_in` fields name its keys, and so does its
    id for the `by_id` keys, so a hand-built move with id 0 still runs its field keys."""
    handler = _move_handler(used.effect, bool(used.weather), bool(used.always_hits_in), used.id, hook)
    return default if handler is None else getattr(handler, hook)(used, *args)


def key(kind: str, name: str, hook: str, *args, default=None):
    """Runs the handler of effect key `name` itself, if it has the hook."""
    handler = _key_handler(kind, name, hook)
    return default if handler is None else getattr(handler, hook)(name, *args)


@cache
def _key_handler(kind: str, name: str, hook: str):
    return _only((name,), kind, hook)


@cache
def _handler(kind: str, name: str | None, hook: str):
    entry = battle_data.table(kind).get(name) if name is not None else None
    return _only(battle_data.keys(entry) if entry else (), kind, hook)


@cache
def _move_handler(effect: str | None, weather: bool, always_hits: bool, move_id: int, hook: str):
    entry = battle_data.table("moves").get(str(move_id))
    handlers = loaded()["moves"]
    by_id = [key for key in battle_data.keys(entry) if key in handlers and handlers[key].by_id] if entry else []
    fields = [effect] * bool(effect) + ["weather"] * weather + ["always-hits-in"] * always_hits
    fields = [key for key in fields if key in handlers and not handlers[key].by_id]
    return _only((*fields, *by_id), "moves", hook)


def _only(keys, kind: str, hook: str):
    registry = loaded()[kind]
    found = [registry[key] for key in dict.fromkeys(keys) if key in registry]
    found = [handler for handler in found if hook in hook_names(handler)]
    if len(found) > 1:
        raise ValueError(f"{kind} keys {[handler.key for handler in found]} all run {hook}")
    return found[0] if found else None
