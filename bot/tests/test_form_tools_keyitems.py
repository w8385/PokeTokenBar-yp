import random

import pytest
from status_moves import put
from test_pokeapi import learned

from ypoke import battle, narration, remote_train, training_editor
from ypoke.battle import BaseStats, Combatant, FormShift, _Arena
from ypoke.effects.callers import transform
from ypoke.moves import default_move_ids
from ypoke.pokeapi import learnset_from

SKY, LAND = 10006, 492
SKY_BASE = BaseStats(100, 103, 75, 120, 75, 127)
IVS = BaseStats(15, 15, 15, 15, 15, 15)
ROTOM, ROTOM_HEAT = 479, 10008
THUNDER_SHOCK, OVERHEAT, DISCHARGE = 84, 315, 435


def shaymin(pokemon_id=SKY, ability="serene-grace"):
    arena = _Arena()
    types = ("grass", "flying") if pokemon_id == SKY else ("grass",)
    base = SKY_BASE if pokemon_id == SKY else BaseStats(100, 100, 100, 100, 100, 100)
    fighter = put(Combatant("쉐이미", 50, types, base, IVS, ability=ability, pokemon_id=pokemon_id), arena)
    return fighter, arena


def shifts(arena):
    return [event for event in arena.log if isinstance(event, FormShift)]


def test_a_frozen_sky_shaymin_turns_to_land_forme_with_natural_cure_for_good():
    fighter, arena = shaymin()
    battle._inflict("freeze", fighter, 0, random.Random(0))
    assert fighter.status == "freeze"
    assert fighter.combatant.types == ("grass",)
    assert fighter.combatant.base == BaseStats(100, 100, 100, 100, 100, 100)
    assert fighter.combatant.ability == "natural-cure"
    assert [(shift.kind, shift.form_id) for shift in shifts(arena)] == [("land", LAND)]
    assert narration._form_line(shifts(arena)[0]).endswith("랜드폼이 되었다!")


def test_another_status_leaves_sky_shaymin_as_it_is():
    fighter, arena = shaymin()
    battle._inflict("burn", fighter, 0, random.Random(0))
    assert fighter.combatant.types == ("grass", "flying") and fighter.combatant.ability == "serene-grace"
    assert shifts(arena) == []


def test_a_frozen_land_shaymin_has_nothing_to_turn_back_from():
    fighter, arena = shaymin(LAND, ability="natural-cure")
    battle._inflict("freeze", fighter, 0, random.Random(0))
    assert shifts(arena) == []


def test_freezing_it_again_after_the_turn_shows_no_second_change():
    fighter, arena = shaymin()
    battle._inflict("freeze", fighter, 0, random.Random(0))
    fighter.status = None
    battle._inflict("freeze", fighter, 0, random.Random(0))
    assert len(shifts(arena)) == 1


def test_a_sky_shaymin_transformed_into_another_pokemon_stays_that_pokemon():
    fighter, arena = shaymin()
    other = put(Combatant("피카츄", 50, ("electric",), BaseStats(35, 55, 40, 50, 50, 90), IVS, pokemon_id=25), arena, 1)
    transform(fighter, other)
    battle._inflict("freeze", fighter, 0, random.Random(0))
    assert fighter.combatant.types == ("electric",) and shifts(arena) == []


def test_a_form_change_move_counts_as_learned_at_level_1_and_comes_last_as_the_newest():
    assert learnset_from(rotom_heat_body()) == [
        {"move_id": THUNDER_SHOCK, "level": 5, "source": "level"},
        {"move_id": DISCHARGE, "level": 50, "source": "level"},
        {"move_id": OVERHEAT, "level": 1, "source": "level", "form": True},
    ]


def rotom_heat_body():
    return {"moves": [
        learned(THUNDER_SHOCK, ("scarlet-violet", "level-up", 5), ("scarlet-violet", "form-change", 0)),
        learned(OVERHEAT, ("scarlet-violet", "form-change", 0), ("sword-shield", "form-change", 0)),
        learned(DISCHARGE, ("scarlet-violet", "level-up", 50)),
    ]}


def test_a_form_change_move_it_also_learns_by_level_up_keeps_that_level_and_is_no_form_move():
    body = {"moves": [learned(THUNDER_SHOCK, ("scarlet-violet", "level-up", 5), ("scarlet-violet", "form-change", 0))]}
    assert learnset_from(body) == [{"move_id": THUNDER_SHOCK, "level": 5, "source": "level"}]


def test_the_form_move_is_always_among_the_defaults_however_many_moves_come_after_its_level():
    rows = [{"move_id": 1000 + level, "level": level, "source": "level"} for level in range(10, 60, 10)]
    body = {"moves": [learned(row["move_id"], ("scarlet-violet", "level-up", row["level"])) for row in rows]
            + [learned(OVERHEAT, ("scarlet-violet", "form-change", 0))]}
    learnable = [{"id": row["move_id"], "weather": False, "damage_class": "special", "source": row["source"]}
                 for row in learnset_from(body)]
    assert default_move_ids(learnable) == [1030, 1040, 1050, OVERHEAT]


@pytest.mark.parametrize("form", ["land", "sky", "heat", "wash", "frost", "fan", "mow", "attack", "defense",
                                  "speed", "confined", "unbound"])
def test_every_new_form_has_a_korean_name_in_training(form):
    assert form in training_editor.FORM_NAMES


def test_a_sky_forme_refused_at_night_has_its_own_reason():
    assert remote_train.NIGHT == "night" and remote_train.NIGHT in remote_train.REASONS
