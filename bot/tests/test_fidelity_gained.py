"""A gained ability starts at once, and an inert Trace keeps looking, against Pokémon Showdown at `SHOWDOWN_COMMIT`.
Each expected outcome was read from a Showdown run of the same case at seed [1, 2, 3, 4]."""

import random
from dataclasses import replace

import pytest
from status_moves import data_move, resolve
from test_ability_contact import MISSES, struck
from test_battle import mon
from test_fidelity_changers import CONTACT, DOODLE, ENTRAINMENT, ROLE_PLAY, SKILL_SWAP, fighters

from ypoke import battle
from ypoke.battle import AbilityEntry, _Arena, _Team, _Weather

TRANSFORM = data_move(144)
FILLER = "run-away"


@pytest.mark.parametrize("move, mine, theirs, lowered", [
    (SKILL_SWAP, "intimidate", FILLER, (-1, 0)), (SKILL_SWAP, FILLER, "intimidate", (0, -1)),
    (SKILL_SWAP, "intimidate", "intimidate", (-1, -1)), (ROLE_PLAY, FILLER, "intimidate", (0, -1)),
    (DOODLE, FILLER, "intimidate", (0, -1)), (ENTRAINMENT, "intimidate", FILLER, (-1, 0)),
    (TRANSFORM, FILLER, "intimidate", (0, -1)), (TRANSFORM, "intimidate", "intimidate", (0, 0)),
])
def test_a_gained_intimidate_lowers_the_other_side_at_once(move, mine, theirs, lowered):
    user, foe, arena = fighters(mine, theirs)
    assert not resolve(user, foe, move, arena).failed
    assert (user.stages["attack"], foe.stages["attack"]) == lowered


def test_wandering_spirit_starts_the_intimidate_it_takes_and_logs_the_swap_first():
    _, user, foe = struck(CONTACT, "wandering-spirit", "intimidate", MISSES)
    assert (user.combatant.ability, foe.combatant.ability) == ("wandering-spirit", "intimidate")
    assert (user.stages["attack"], foe.stages["attack"]) == (-1, 0)
    assert [(event.ability, getattr(event, "effect", None)) for event in user.arena.log] == [
        ("wandering-spirit", "swap"), ("intimidate", None)]


@pytest.mark.parametrize("mine, theirs, weather", [("drought", "drizzle", "rain"), ("drizzle", "drought", "sun")])
def test_skill_swap_starts_the_targets_new_ability_before_the_users(mine, theirs, weather):
    user, foe, arena = fighters(mine, theirs)
    resolve(user, foe, SKILL_SWAP, arena)
    assert arena.weather.current == weather


@pytest.mark.parametrize("defense, raised", [(50, "attack"), (100, "special_attack")])
def test_a_gained_download_raises_the_stat_the_foes_weaker_defense_answers(defense, raised):
    user, foe, arena = fighters("download", FILLER)
    user.stats["defense"], user.stats["special_defense"] = defense, 100
    resolve(user, foe, ENTRAINMENT, arena)
    assert {stat: stage for stat, stage in foe.stages.items() if stage} == {raised: 1}


@pytest.mark.parametrize("ability", ["mummy", "lingering-aroma"])
def test_mummy_and_lingering_aroma_start_nothing(ability):
    _, user, foe = struck(CONTACT, ability, "intimidate", MISSES)
    assert user.combatant.ability == ability
    assert (user.stages["attack"], foe.stages["attack"]) == (0, 0)


def test_skill_swap_logs_a_gained_intimidate_before_the_item_that_answers_it():
    user, foe, arena = fighters("intimidate", FILLER)
    user.item = "adrenaline-orb"
    resolve(user, foe, SKILL_SWAP, arena)
    logged = [(getattr(event, "ability", None), getattr(event, "item", None)) for event in arena.log]
    assert logged.index(("intimidate", None)) < next(i for i, (_, item) in enumerate(logged) if item)
    assert user.stages["speed"] == 1


def test_a_gained_drought_starts_the_sun():
    user, foe, arena = fighters("drought", FILLER)
    resolve(user, foe, SKILL_SWAP, arena)
    assert arena.weather.current == "sun"


def test_a_gained_electric_surge_starts_its_terrain():
    user, foe, arena = fighters(FILLER, "electric-surge")
    resolve(user, foe, ROLE_PLAY, arena)
    assert arena.terrain == "electric-terrain"


@pytest.mark.parametrize("used, raised", [(False, 1), (True, 0)])
def test_a_gained_intrepid_sword_raises_attack_once_a_battle(used, raised):
    user, foe, arena = fighters("intrepid-sword", FILLER)
    if used:
        foe.once.add("intrepid-sword")
    resolve(user, foe, SKILL_SWAP, arena)
    assert foe.stages["attack"] == raised


def test_a_gained_supersweet_syrup_lowers_the_foes_evasion():
    user, foe, arena = fighters(FILLER, "supersweet-syrup")
    foe.once.add("supersweet-syrup")
    resolve(user, foe, ROLE_PLAY, arena)
    assert foe.stages["evasion"] == -1


@pytest.mark.parametrize("mine, theirs", [("imposter", FILLER), (FILLER, "imposter")])
def test_a_gained_imposter_does_not_transform(mine, theirs):
    user, foe, arena = fighters(mine, theirs)
    resolve(user, foe, SKILL_SWAP, arena)
    assert "transform" not in user.volatiles and "transform" not in foe.volatiles


@pytest.mark.parametrize("ability, announced", [("air-lock", False), ("cloud-nine", False), ("mold-breaker", True)])
def test_a_gained_air_lock_says_nothing_and_a_gained_mold_breaker_announces_itself(ability, announced):
    user, foe, arena = fighters(ability, FILLER)
    resolve(user, foe, SKILL_SWAP, arena)
    assert any(isinstance(event, AbilityEntry) and event.ability == ability for event in arena.log) == announced


@pytest.mark.parametrize("swapped", [True, False])
def test_slow_start_counts_its_turns_from_when_it_was_gained(swapped):
    user, foe, arena = fighters("slow-start", FILLER)
    arena.turn = 10
    speed = foe.stat("speed")
    if swapped:
        resolve(user, foe, SKILL_SWAP, arena, turn=10)
    assert foe.stat("speed") == (speed / 2 if swapped else speed)


@pytest.mark.parametrize("item, doubled", [("leftovers", True), (None, False)])
def test_a_gained_unburden_doubles_speed_once_the_item_it_was_gained_with_is_gone(item, doubled):
    user, foe, arena = fighters("unburden", FILLER)
    foe.item = item
    speed = foe.stat("speed")
    resolve(user, foe, SKILL_SWAP, arena)
    foe.item = None
    assert foe.stat("speed") == (speed * 2 if doubled else speed)


@pytest.mark.parametrize("acted, turns", [(True, [True, False]), (False, [False, True])])
def test_a_truant_gained_after_acting_loafs_the_next_turn(acted, turns):
    user, foe, arena = fighters("truant", FILLER)
    foe.acted = acted
    resolve(user, foe, ENTRAINMENT, arena)
    assert [battle.hooks.ability(foe, "skips_turn", foe) for _ in turns] == turns


@pytest.mark.parametrize("item, newcomer, traced", [
    (None, "intimidate", "intimidate"), (None, FILLER, FILLER), (None, "forecast", "trace"),
    ("ability-shield", "intimidate", "trace"),
])
def test_a_trace_that_found_nothing_copies_the_next_foe_that_comes_in(item, newcomer, traced):
    teams, arena = trace_mirror(newcomer)
    tracer = teams[0].active
    tracer.item = item
    battle._enter_battle((tracer, teams[1].active), arena.weather, random.Random(0))
    assert tracer.combatant.ability == "trace"
    teams[1].active.hp = 0
    battle._replace_fainted(teams, 1, arena, arena.weather, random.Random(0), [])
    assert tracer.combatant.ability == traced
    assert teams[1].active.stages["attack"] == (-1 if traced == "intimidate" else 0)
    assert tracer.stages["attack"] == (-1 if newcomer == "intimidate" else 0)


def test_a_traced_ability_is_logged_after_the_trace_that_copied_it():
    teams, arena = trace_mirror("intimidate")
    battle._enter_battle((teams[0].active, teams[1].active), arena.weather, random.Random(0))
    teams[1].active.hp = 0
    events = []
    battle._replace_fainted(teams, 1, arena, arena.weather, random.Random(0), events)
    started = [(event.side, event.ability) for event in events if getattr(event, "ability", None)]
    assert started == [(1, "intimidate"), (0, "trace"), (0, "intimidate")]


def trace_mirror(newcomer: str):
    """Trace against Trace, with `newcomer` next in the foe's team."""
    arena = _Arena()
    teams = (_Team((member("트레이스", "trace"),), arena=arena),
             _Team((member("트레이스", "trace"), member("다음", newcomer)), arena=arena, side=1))
    arena.teams, arena.weather = teams, _Weather()
    return teams, arena


def member(name: str, ability: str):
    return replace(mon(name, ("normal",)), ability=ability)
