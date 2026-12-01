"""Every move a battle can field, checked against its Showdown entry in `data/battle/showdown-moves.json`: the generic
data the engine reads equals Showdown's, and each special Showdown field is covered by a bot key that can run it."""

import json
from copy import deepcopy

from tools import generate_battle_data

from ypoke import battle_data, move_effects, pokeapi

SHOWDOWN = json.loads((battle_data.DATA_DIR / "showdown-moves.json").read_text())

BY_DESIGN_CLASSES = ("doubles", "voluntary-switch", "tera")
# Moves whose special Showdown fields only act in a format this one is not, by id: (class, reason).
BY_DESIGN = {
    "228": ("voluntary-switch", "Pursuit: doubled power and the hit before a switch need a voluntary switch"),
    "481": ("doubles", "Flame Burst: the splash hits the target's allies"),
    "496": ("doubles", "Round: an ally's Round doubles the power and moves it up"),
    "518": ("doubles", "Water Pledge: the combination needs an ally's Pledge"),
    "519": ("doubles", "Fire Pledge: the combination needs an ally's Pledge"),
    "520": ("doubles", "Grass Pledge: the combination needs an ally's Pledge"),
    "615": ("voluntary-switch", "Thousand Waves: the trap only stops a voluntary switch"),
    "662": ("voluntary-switch", "Spirit Shackle: the trap only stops a voluntary switch"),
    "676": ("doubles", "Pollen Puff: the heal is for an ally target"),
    "677": ("voluntary-switch", "Anchor Shot: the trap only stops a voluntary switch"),
    "746": ("voluntary-switch", "Jaw Lock: the trap only stops a voluntary switch"),
    "851": ("tera", "Tera Blast: the type and category change need Terastallization"),
    "856": ("doubles", "Order Up: the boost comes from a Dondozo ally's Commander"),
}
# Moves still wrong, by id: (fix slice, reason). This list may only shrink.
LGPE_ONLY = "LGPE-only partner move no species here learns; its gen 9 Showdown effect is not built"
KNOWN_GAPS = {
    "729": ("LGPE moves", f"Zippy Zap: no +1 evasion. {LGPE_ONLY}"),
    "733": ("LGPE moves", f"Bouncy Bubble: drains 100% instead of 50%. {LGPE_ONLY}"),
    "736": ("LGPE moves", f"Glitzy Glow: sets no Light Screen. {LGPE_ONLY}"),
    "737": ("LGPE moves", f"Baddy Bad: sets no Reflect. {LGPE_ONLY}"),
    "739": ("LGPE moves", f"Freezy Frost: no Haze. {LGPE_ONLY}"),
    "740": ("LGPE moves", f"Sparkly Swirl: cures no party status. {LGPE_ONLY}"),
}
# Generic data a key sets in place of the move's data, by key.
SET_BY_KEY = {
    "beat-up": {"hits"}, "secret-power": {"ailment"}, "mortal-spin": {"ailment"}, "never-miss": {"accuracy"},
    "burning-bulwark": {"accuracy"},
}

# Showdown fields that are not an effect: text, data checked in `generic_problems`, or doubles targeting.
NOT_SPECIAL = frozenset({
    "id", "name", "accuracy", "basePower", "category", "pp", "priority", "flags", "target", "type", "isNonstandard",
    "secondary", "secondaries", "drain", "recoil", "critRatio", "multihit", "self", "selfBoost", "noPPBoosts",
    "hasSheerForceBoost", "onDamagePriority", "willCrit", "tags", "tracksTarget", "smartTarget",
})
# A field that names a state: the key with that name (hyphens dropped) runs it, or one of the keys listed here.
STATE_FIELDS = ("weather", "terrain", "pseudoWeather", "sideCondition", "slotCondition", "volatileStatus", "status",
                "self.volatileStatus", "self.sideCondition", "secondary.volatileStatus")
STATE_KEYS = {
    "weather": {"weather", "chilly-reception"},
    "status:brn": {"inflict"}, "status:par": {"inflict", "thunder-wave", "toxic-thread"},
    "status:psn": {"inflict", "toxic-thread"}, "status:slp": {"inflict"}, "status:tox": {"badly-poisons"},
    "volatileStatus:confusion": {"inflict", "swagger"},
    "volatileStatus:partiallytrapped": {"binding"},
    "volatileStatus:smackdown": {"smack-down", "hits-airborne", "reaches-hidden"},
    "volatileStatus:powershift": {"stat-swap"}, "volatileStatus:powertrick": {"stat-swap"},
    "volatileStatus:substitute": {"substitute", "shed-tail"},
    "volatileStatus:foresight": {"foresight"},
    "pseudoWeather:iondeluge": {"ion-deluge", "plasma-fists"},
    "slotCondition:lunardance": {"healing-wish"},
    "self.volatileStatus:mustrecharge": {"recharge"}, "self.volatileStatus:lockedmove": {"rampage"},
    "secondary.volatileStatus:sparklingaria": {"wakes-target"},
    "secondary.volatileStatus:healblock": {"psychic-noise"},
}
# A field whose value is data: the keys that run it.
FIELD_KEYS = {
    "forceSwitch": {"force-switch", "drag-out"},
    "selfSwitch": {"pivot", "teleport", "baton-pass", "parting-shot", "shed-tail", "chilly-reception",
                   "revival-blessing"},
    "selfdestruct": {"self-ko", "memento", "healing-wish", "final-gambit", "misty-explosion"},
    "ohko": {"ohko"},
    "damage": {"fixed-hp", "level-damage"},
    "damageCallback": {"retaliate", "psywave", "half-hp", "endeavor", "final-gambit"},
    "flags.charge": {"charge-turn", "semi-invulnerable", "sky-drop"},
    "flags.recharge": {"recharge"},
    "flags.futuremove": {"delayed-hit"},
    "hasCrashDamage": {"crash"},
    "mindBlownRecoil": {"hp-cost"},
    "chloroblastRecoil": {"hp-cost-on-hit"},
    "struggleRecoil": {"struggle"},
    "heal": {"heal", "roost"},
    "ignoreDefensive": {"ignores-stages"},
    "ignoreEvasion": {"ignores-stages"},
    "ignoreAbility": {"ignores-ability"},
    "breaksProtect": {"breaks-guard"},
    "stealsBoosts": {"spectral-thief"},
    "thawsTarget": {"thaw", "hydro-steam"},
    "multiaccuracy": {"power-by-hit", "rolls-each-hit"},
    "overrideOffensiveStat": {"stat-source"},
    "overrideOffensivePokemon": {"stat-source"},
    "overrideDefensiveStat": {"stat-source"},
    "sleepUsable": {"user-asleep", "sleep-talk"},
    "callsMove": {"metronome", "mirror-move", "sleep-talk", "nature-power", "assist", "me-first", "copycat"},
    "stallingMove": {"protect", "endure", "mat-block", "kings-shield", "spiky-shield", "baneful-bunker", "obstruct",
                     "silk-trap", "burning-bulwark"},
    "beforeMoveCallback": {"bide", "focus-punch"},
    "priorityChargeCallback": {"focus-punch", "beak-blast", "shell-trap", "chilly-reception"},
    "onModifyPriority": {"grassy-glide"},
    "onModifyType": {"hidden-power", "weather-ball", "judgment", "item-type", "user-type", "form-type",
                     "terrain-pulse", "screen-breaker", "ivy-cudgel", "tera-starstorm", "plasma-fists"},
}
# Callbacks and a status move's own boosts: any key other than "damage" may run them, so only a key is checked.
COARSE = frozenset({
    "basePowerCallback", "beforeTurnCallback", "condition", "onAfterHit", "onAfterMove", "onAfterMoveSecondarySelf",
    "onAfterSubDamage", "onBasePower", "onDamage", "onDisableMove", "onEffectiveness", "onHit", "onHitField",
    "onHitSide", "onModifyMove", "onModifyTarget", "onMoveFail", "onPrepareHit", "onTry", "onTryHit",
    "onTryImmunity", "onTryMove", "onUseMoveMessage", "ignoreImmunity", "secondary.onHit", "self.onHit",
    "self.pseudoWeather", "secondary.self.onHit", "boosts",
})
STATUS = {"brn": "burn", "par": "paralysis", "psn": "poison", "tox": "toxic", "slp": "sleep", "frz": "freeze"}
STAT = {"atk": "attack", "def": "defense", "spa": "special_attack", "spd": "special_defense", "spe": "speed",
        "accuracy": "accuracy", "evasion": "evasion"}
SURE_CRIT = 3


def test_the_showdown_moves_come_from_the_pinned_commit():
    assert SHOWDOWN["commit"] == generate_battle_data.SHOWDOWN_COMMIT


def test_every_fieldable_move_has_a_showdown_entry():
    assert [move_id for move_id in fieldable() if move_id not in SHOWDOWN["moves"]] == []


def test_every_fieldable_moves_generic_data_equals_showdown():
    assert _unexcused(generic_problems(fieldable(), SHOWDOWN["moves"])) == []


def test_every_special_showdown_field_of_a_fieldable_move_is_covered_by_a_key_that_runs_it():
    assert _unexcused(special_problems(battle_data.table("moves"), fieldable(), SHOWDOWN["moves"])) == []


def test_every_by_design_and_known_gap_entry_is_still_needed():
    found = {**generic_problems(fieldable(), SHOWDOWN["moves"]),
             **special_problems(battle_data.table("moves"), fieldable(), SHOWDOWN["moves"])}
    assert [move_id for move_id in {**BY_DESIGN, **KNOWN_GAPS} if not found.get(move_id)] == []


def test_by_design_names_only_doubles_voluntary_switch_and_tera_moves_and_never_a_known_gap():
    assert [move_id for move_id, (kind, _) in BY_DESIGN.items() if kind not in BY_DESIGN_CLASSES] == []
    assert set(BY_DESIGN) & set(KNOWN_GAPS) == set()


def test_a_damage_move_given_an_unhandled_showdown_callback_fails_the_special_check():
    moves = battle_data.table("moves")
    plain = next(move_id for move_id in fieldable() if battle_data.keys(moves[move_id]) == ("damage",)
                 and not special_problems(moves, [move_id], SHOWDOWN["moves"]).get(move_id))
    showdown = {**SHOWDOWN["moves"], plain: {**SHOWDOWN["moves"][plain], "onHit": "<fn>"}}
    assert special_problems(moves, [plain], showdown)[plain] == ["onHit has no key other than damage"]


def test_a_key_that_covers_only_another_part_of_the_effect_fails_the_special_check():
    moves = battle_data.table("moves")
    roar = SHOWDOWN["moves"]["46"]
    showdown = {**SHOWDOWN["moves"], "46": {**roar, "forceSwitch": True, "weather": "sunnyday"}}
    assert special_problems(moves, ["46"], showdown)["46"] == ["weather:sunnyday needs one of ['chilly-reception', 'weather']"]


def test_a_flipped_secondary_chance_fails_the_generic_check(monkeypatch):
    moves = deepcopy(battle_data.table("moves"))
    moves["7"]["meta"]["ailment_chance"] = 30
    monkeypatch.setattr(battle_data, "table", lambda kind: moves if kind == "moves" else battle_data.read(kind))
    assert generic_problems(["7"], SHOWDOWN["moves"])["7"] == ["ailment ('burn', 30) != showdown ('burn', 10)"]


def fieldable():
    """The moves a battle can field: not inert, and an attack, a weather move or a status move with a key."""
    return [move_id for move_id, entry in battle_data.table("moves").items() if not battle_data.is_inert(entry) and (
        move_effects.attacks(int(move_id), entry["power"], entry["class"])
        or int(move_id) in pokeapi.WEATHER_MOVES or int(move_id) in move_effects.STATUS_MOVES)]


def generic_problems(move_ids, showdown) -> dict[str, list[str]]:
    found = {}
    for move_id in move_ids:
        problems = _generic(move_id, showdown[move_id])
        if problems:
            found[move_id] = problems
    return found


def special_problems(moves, move_ids, showdown) -> dict[str, list[str]]:
    found = {}
    for move_id in move_ids:
        keys = set(battle_data.keys(moves[move_id]))
        problems = [problem for field in _special_fields(showdown[move_id]) if (problem := _uncovered(field, keys))]
        if problems:
            found[move_id] = problems
    return found


def _unexcused(found):
    return sorted((move_id, problems) for move_id, problems in found.items()
                  if move_id not in BY_DESIGN and move_id not in KNOWN_GAPS)


def _generic(move_id, entry) -> list[str]:
    bot = pokeapi.data_move(int(move_id))
    keys = battle_data.keys(battle_data.table("moves")[move_id])
    want = _showdown_generic(entry)
    have = {
        "type": bot["type"], "class": bot["damage_class"], "accuracy": bot["accuracy"], "priority": bot["priority"],
        "power": bot["power"], "crit": bot["crit_rate"], "drain": bot["drain"],
        "hits": (bot["min_hits"], bot["max_hits"]),
    }
    if "power" not in want:
        del have["power"]
    if want.pop("sure_crit"):
        want["crit"], have["crit"] = True, bot["crit_rate"] >= SURE_CRIT or "always-crit" in keys
    if bot["damage_class"] != "status":
        flinch = pokeapi.merged_meta(battle_data.table("moves")[move_id]).get("flinch_chance") or 0
        have |= {"ailment": (bot["ailment"], bot["ailment_chance"]) if bot["ailment"] else None,
                 "flinch": flinch if "flinch" in keys else 0,
                 "stats": sorted((change["stat"], change["change"], bot["stat_target"], bot["stat_chance"])
                                 for change in bot["stat_changes"])}
    else:
        for field in ("ailment", "flinch", "stats"):
            want.pop(field)
    by_key = {field for key in keys for field in SET_BY_KEY.get(key, ())}
    return [f"{field} {have[field]!r} != showdown {value!r}" for field, value in want.items()
            if have[field] != value and field not in by_key]


def _showdown_generic(entry) -> dict:
    callback_power = any(field in entry for field in ("basePowerCallback", "damageCallback", "damage", "ohko"))
    want = {
        "type": entry["type"].lower(), "class": entry["category"].lower(),
        "accuracy": None if entry["accuracy"] is True else entry["accuracy"], "priority": entry["priority"],
        "crit": (entry.get("critRatio") or 1) - 1, "sure_crit": bool(entry.get("willCrit")),
        "drain": _percent(entry.get("drain")) - _percent(entry.get("recoil")),
        "hits": _hits(entry.get("multihit")), "ailment": None, "flinch": 0, "stats": [],
    }
    if not callback_power:
        want["power"] = entry["basePower"]
    stats = []
    for secondary in entry.get("secondaries") or ([entry["secondary"]] if entry.get("secondary") else []):
        chance = secondary.get("chance", 100)
        if secondary.get("status"):
            want["ailment"] = (STATUS[secondary["status"]], chance)
        if secondary.get("volatileStatus") == "confusion":
            want["ailment"] = ("confusion", chance)
        if secondary.get("volatileStatus") == "flinch":
            want["flinch"] = chance
        stats += _stats(secondary.get("boosts"), "target", chance)
        stats += _stats((secondary.get("self") or {}).get("boosts"), "user", chance)
    stats += _stats((entry.get("self") or {}).get("boosts"), "user", (entry.get("self") or {}).get("chance", 100))
    stats += _stats((entry.get("selfBoost") or {}).get("boosts"), "user", 100)
    want["stats"] = sorted(stats)
    return want


def _special_fields(entry) -> list[str]:
    fields = [field for field in entry if field not in NOT_SPECIAL]
    fields += [f"self.{field}" for field in entry.get("self") or {} if field not in ("boosts", "chance")]
    for secondary in entry.get("secondaries") or ([entry["secondary"]] if entry.get("secondary") else []):
        fields += [f"secondary.{field}" for field in secondary if field not in ("chance", "status", "boosts", "self")
                   and not (field == "volatileStatus" and secondary[field] in ("flinch", "confusion"))]
        fields += [f"secondary.self.{field}" for field in secondary.get("self") or {} if field != "boosts"]
    fields += [f"flags.{flag}" for flag in ("charge", "recharge", "futuremove") if entry["flags"].get(flag)]
    return [f"{field}:{_value(entry, field)}" if field in STATE_FIELDS else field for field in sorted(set(fields))]


def _uncovered(field, keys) -> str | None:
    if not keys - {"damage"}:
        return f"{field} has no key other than damage"
    allowed = _allowed(field)
    if allowed is None:
        return None
    return None if keys & allowed else f"{field} needs one of {sorted(allowed)}"


def _allowed(field) -> set | None:
    name = field.split(":", 1)[0]
    if name in STATE_FIELDS:
        value = field.split(":", 1)[1]
        return STATE_KEYS.get(field, STATE_KEYS.get(name, {key for key in battle_data_keys()
                                                             if key.replace("-", "") == value.lower()}))
    if name in FIELD_KEYS:
        return FIELD_KEYS[name]
    if name in COARSE:
        return None
    return {f"unclassified Showdown field {name}"}


def battle_data_keys() -> set[str]:
    return {key for entry in battle_data.table("moves").values() for key in battle_data.keys(entry)}


def _value(entry, field):
    node = entry
    for part in field.split("."):
        node = node[part] if part != "secondary" else next(
            secondary for secondary in entry.get("secondaries") or [entry["secondary"]] if "volatileStatus" in secondary)
    return node


def _percent(fraction) -> int:
    return round(100 * fraction[0] / fraction[1]) if fraction else 0


def _hits(multihit) -> tuple[int, int]:
    if not multihit:
        return 1, 1
    return tuple(multihit) if isinstance(multihit, list) else (multihit, multihit)


def _stats(boosts, side, chance) -> list:
    return [(STAT[stat], change, side, chance) for stat, change in (boosts or {}).items()]
