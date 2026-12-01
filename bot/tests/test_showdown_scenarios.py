"""One move in the bot against Pokémon Showdown's recording of the same move (`tests/showdown/*.json`, written by
`tools/showdown/record.mjs`): same Pokémon, items, abilities and field, every random chance forced the same way.
The state the move leaves is compared; HP only as the sign of its change."""

import json
import random
from pathlib import Path

import pytest
from attacks import attack
from tools import generate_battle_data

from ypoke import abilities, battle, battle_data
from ypoke.battle import BaseStats, Combatant, MegaForm, _Arena, _Team
from ypoke.effects import ability_forms

RECORDS = [json.loads(path.read_text()) for path in sorted((Path(__file__).parent / "showdown").glob("*.json"))]
OPEN_DEFECTS = {}
LEVEL = 50
PERFECT_IVS = BaseStats(31, 31, 31, 31, 31, 31)
DOLL_HP = {"intact": 10_000, "fragile": 1}
FIELD_TURNS = 5
WATCHED_VOLATILES = ("leech-seed", "substitute")
MOVE_IDS = {entry["slug"]: int(move_id) for move_id, entry in battle_data.table("moves").items()}


class ForcedChance(random.Random):
    """Every `random() < chance` lands (`lands`) or none does, while a certain one stays certain."""

    def __init__(self, lands: bool):
        super().__init__(0)
        self.draw = 0.0 if lands else 1 - 1e-9

    def random(self) -> float:
        return self.draw


@pytest.mark.parametrize("record", [
    pytest.param(record, id=name, marks=pytest.mark.xfail(
        strict=True, raises=AssertionError, reason=f"defect {OPEN_DEFECTS[name]}") if name in OPEN_DEFECTS else ())
    for record, name in ((record, record["scenario"]["name"]) for record in RECORDS)
])
def test_one_move_leaves_what_showdown_leaves(record):
    assert _bot_outcome(record) == _flat(record["end"])


def test_every_open_defect_names_a_recorded_scenario():
    assert set(OPEN_DEFECTS) <= {record["scenario"]["name"] for record in RECORDS}


def test_every_scenario_is_recorded_at_the_showdown_commit_the_battle_data_comes_from():
    assert {record["scenario"]["name"]: record["showdown"] for record in RECORDS} == {
        record["scenario"]["name"]: generate_battle_data.SHOWDOWN_COMMIT for record in RECORDS}


def _bot_outcome(record: dict) -> dict:
    scenario = record["scenario"]
    specs = (scenario["attacker"], scenario["defender"])
    rng = ForcedChance(scenario.get("chance", True))
    arena = _Arena(rng=rng, turn=1)
    teams = tuple(_Team((_combatant(spec, entry, side),), arena=arena, side=side)
                  for side, (spec, entry) in enumerate(zip(specs, record["pokemon"])))
    arena.teams = arena.weather.teams = teams
    fighters = (teams[0].active, teams[1].active)
    battle._enter_battle(fighters, arena.weather, rng)
    battle._item_triggers(1, fighters, [])
    for spec, fighter in zip(specs, fighters):
        _set_up(spec, fighter)
    fighters[1].acted = True
    for side, laid in enumerate(scenario.get("hazards", ({}, {}))):
        arena.hazards[side].update(laid)
    if "terrain" in scenario:
        arena.terrain, arena.terrain_turns = scenario["terrain"], FIELD_TURNS
    if "weather" in scenario:
        arena.weather.current, arena.weather.turns_left = scenario["weather"], FIELD_TURNS
        battle._item_triggers(1, fighters, [])
    before = tuple(fighter.hp for fighter in fighters)
    battle._act(1, 0, fighters, 0, arena.weather, rng, arena)
    battle._item_triggers(1, fighters, [])
    if scenario.get("residual"):
        battle._end_of_turn(1, teams, arena.weather, arena, rng, [])
        battle._item_triggers(1, fighters, [])
    return _flat({"sides": [_state(fighter, hp) for fighter, hp in zip(fighters, before)],
                  "hazards": [dict(laid) for laid in arena.hazards], "terrain": arena.terrain})


def _combatant(spec: dict, entry: dict, side: int) -> Combatant:
    return Combatant(
        name=f"side{side}", level=LEVEL, types=tuple(entry["types"]), base=BaseStats(*entry["base"]),
        ivs=PERFECT_IVS, moves=(attack(MOVE_IDS[spec.get("move", "splash")]),), ability=spec.get("ability"),
        weight=entry["weight"], pokemon_id=spec.get("id"), forms=_forms(spec, entry),
    )


def _forms(spec: dict, entry: dict) -> tuple[MegaForm, ...]:
    """The recorded forms, or for a Pokémon given by `id` the ones the bot's own table names, with recorded stats."""
    recorded = {form["kind"]: form for form in entry["forms"]}
    form_ids = abilities.FORMS.get(spec.get("ability"), {}).get(spec["id"]) if "id" in spec else None
    kinds = recorded if form_ids is None else form_ids
    return tuple(MegaForm(tuple(recorded[kind]["types"]), BaseStats(*recorded[kind]["base"]),
                          form_id=None if form_ids is None else form_ids[kind], kind=kind) for kind in kinds)


def _set_up(spec: dict, fighter) -> None:
    fighter.item, fighter.fresh = spec.get("item"), False
    fighter.form_id = spec.get("form_id")
    hp = spec.get("hp", "full")
    if hp != "full":
        fighter.hp = fighter.max_hp // 2 if hp == "half" else hp
    if "substitute" in spec:
        fighter.volatiles["substitute"] = DOLL_HP[spec["substitute"]]
    if spec.get("seeded"):
        fighter.volatiles["leech-seed"] = True


def _state(fighter, hp_before: int) -> dict:
    return {
        "hp": (fighter.hp > hp_before) - (fighter.hp < hp_before), "fainted": fighter.hp == 0, "item": fighter.item,
        "status": fighter.status, "boosts": {key: stages for key, stages in fighter.stages.items() if stages},
        "volatiles": [key for key in WATCHED_VOLATILES if key in fighter.volatiles],
        "ability": fighter.combatant.ability, "types": list(fighter.combatant.types),
        "form": _form_kind(fighter),
    }


def _form_kind(fighter) -> str:
    """The form an ability left the fighter in: one it switches to and back (`_kind`), or a lasting one, worn when the
    fighter has that form's stats (Ice Face) or once the ability is spent (Disguise)."""
    kind = ability_forms._kind(fighter)
    if kind != ability_forms.BASE:
        return kind
    if "disguise" in fighter.once:
        return "busted"
    noice = ability_forms._form(fighter, "noice")
    return "noice" if noice is not None and ability_forms._wearing(fighter, noice) else kind


def _flat(end: dict) -> dict:
    """`end` keyed by `attacker.item`, `defender.boosts`, …, so a failure names the facts that differ."""
    sides = {f"{who}.{fact}": value for who, state in zip(("attacker", "defender"), end["sides"])
             for fact, value in state.items()}
    return {**sides, "hazards": end["hazards"], "terrain": end["terrain"]}
