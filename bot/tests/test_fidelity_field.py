import random
from dataclasses import replace

import pytest
from attacks import attack
from test_battle import mon
from test_field_states import put, resolve, wall

from ypoke import battle
from ypoke.battle import Action, Change, FieldEnd, VolatileEnd, _Arena, simulate

REFLECT = attack(115)
PROTECT = attack(182)
FLY = attack(19)
DIG = attack(91)
GRAVITY = attack(356)
MAGNET_RISE = attack(393)
THUNDER_WAVE = attack(86)
SWORDS_DANCE = attack(14)
STEALTH_ROCK = attack(446)
TIDY_UP = attack(882)
SUBSTITUTE = attack(164)
MORTAL_SPIN = attack(866)
TACKLE = attack(33)
SCREEN_BREAKERS = [(attack(280), ("ghost",)), (attack(706), ("dark",)), (attack(873), ("ghost",))]


@pytest.mark.parametrize(("breaker", "immune_types"), SCREEN_BREAKERS)
def test_a_screen_breaker_breaks_the_screens_of_a_target_its_type_cannot_touch(breaker, immune_types):
    result = simulate(((fighter("공격", (breaker,), speed=40),), (fighter("벽", (REFLECT,), immune_types),)), seed=1)
    strike = next(event for event in actions(result) if event.turn == 1 and event.side == 0)
    assert (strike.move_id, strike.multiplier, strike.defender_hp) == (breaker.id, 0, 100)
    assert FieldEnd(1, "reflect", 1, breaker.name) in result.events


@pytest.mark.parametrize(("breaker", "immune_types"), SCREEN_BREAKERS)
def test_a_screen_breaker_leaves_the_screens_behind_protect_or_fly(breaker, immune_types):
    for guard, kept in (("protect", True), ("semi-invulnerable", FLY)):
        arena = _Arena(sides=[{}, {"reflect": 5, "light-screen": 5}])
        target = put(wall("벽", immune_types), arena, 1)
        target.volatiles[guard] = kept
        action = resolve(put(mon("공격", ("normal",)), arena), target, breaker, arena)
        assert action.blocked == "protect" or action.missed
        assert arena.sides[1] == {"reflect": 5, "light-screen": 5}


def test_psychic_terrain_stops_a_prankster_status_move_on_a_grounded_foe():
    result = simulate(((fighter("장난", (THUNDER_WAVE,), speed=40, ability="prankster"),),
                       (fighter("과녁", (TACKLE,), speed=120, ability="psychic-surge"),)), seed=1)
    wave = next(event for event in actions(result) if event.move_id == THUNDER_WAVE.id)
    assert (wave.turn, wave.failed, wave.blocked, wave.changes) == (1, True, "psychic-terrain", ())
    terrain_end = next(event.turn for event in result.events
                       if isinstance(event, FieldEnd) and event.kind == "psychic-terrain")
    assert all(event.blocked == "psychic-terrain" for event in actions(result)
               if event.move_id == THUNDER_WAVE.id and event.turn <= terrain_end)


def test_psychic_terrain_lets_through_self_and_side_moves_unboosted_moves_and_moves_on_a_flier():
    arena = _Arena(terrain="psychic-terrain", terrain_turns=5)
    prankster = put(mon("장난", ("normal",)), arena, ability="prankster")
    grounded = put(wall("과녁"), arena, 1)
    for move in (SWORDS_DANCE, PROTECT, STEALTH_ROCK):
        action = resolve(prankster, grounded, move, arena)
        assert (action.failed, action.blocked) == (False, ""), move.name
    assert resolve(prankster, put(wall("새", ("flying",)), arena, 1), THUNDER_WAVE, arena).blocked == ""
    plain = put(mon("보통", ("normal",)), arena)
    assert resolve(plain, put(wall("과녁"), arena, 1), THUNDER_WAVE, arena).blocked == ""


def test_gravity_brings_down_a_foe_that_flew_up_this_turn():
    result = simulate(((fighter("중력", (GRAVITY,), ("psychic",), speed=40),),
                       (fighter("새", (FLY,), ("flying",), speed=120),)), seed=1)
    turn_one = [event for event in actions(result) if event.turn == 1]
    assert [event.move_id for event in turn_one] == [FLY.id, GRAVITY.id]
    assert turn_one[1].changes == (Change(1, "새", "grounded"),)
    assert [event.defender_hp for event in actions(result) if event.turn == 2 and event.side == 1] == [100]


def test_gravity_ends_magnet_rise_and_telekinesis():
    result = simulate(((fighter("중력", (GRAVITY, TACKLE), ("psychic",), speed=40),),
                       (fighter("자석", (MAGNET_RISE, TACKLE), ("electric",), speed=120),)), seed=1)
    gravity = next(event for event in actions(result) if event.move_id == GRAVITY.id)
    assert gravity.changes == (Change(1, "자석", "grounded"),)
    arena = _Arena()
    floater = put(wall("부유"), arena, 1)
    floater.volatiles["telekinesis"] = 3
    resolve(put(mon("중력", ("psychic",)), arena), floater, GRAVITY, arena)
    assert "telekinesis" not in floater.volatiles


def test_gravity_leaves_a_dig_and_a_grounded_foe_alone():
    arena = _Arena()
    digger = put(wall("두더지", ("ground",)), arena, 1)
    digger.volatiles["semi-invulnerable"] = DIG
    action = resolve(put(mon("중력", ("psychic",)), arena), digger, GRAVITY, arena)
    assert (action.effect, action.changes, digger.volatiles["semi-invulnerable"]) == ("gravity", (), DIG)


def test_gravity_on_the_strike_turn_stops_the_fly_without_a_hit_or_pp():
    arena = _Arena()
    user, flier = put(mon("중력", ("psychic",)), arena), put(wall("새", ("flying",)), arena, 1)
    flier.combatant = replace(flier.combatant, moves=(FLY,))
    flier.pp = [FLY.pp - 1]
    flier.volatiles["semi-invulnerable"] = FLY
    resolve(user, flier, GRAVITY, arena)
    strike = battle._resolve(1, 1, (user, flier), 0, battle._Weather(), random.Random(0), arena)
    assert (strike.move, strike.blocked, flier.pp, user.hp) == ("", "gravity", [FLY.pp - 1], user.max_hp)


def test_tidy_up_removes_the_foes_substitute():
    result = simulate(((fighter("청소", (TIDY_UP,), speed=40),), (fighter("인형", (SUBSTITUTE,), speed=120),)), seed=1)
    tidy = next(event for event in actions(result) if event.move_id == TIDY_UP.id)
    assert (tidy.turn, tidy.effect) == (1, "tidy-up")
    assert VolatileEnd(1, 1, "인형", "substitute") in result.events


def test_tidy_up_removes_both_substitutes_and_succeeds_on_them_alone_at_max_stages():
    arena = _Arena()
    user, foe = put(mon("청소", ("normal",)), arena), put(wall("인형"), arena, 1)
    user.volatiles["substitute"] = foe.volatiles["substitute"] = 20
    user.stages.update(attack=battle.MAX_STAGE, speed=battle.MAX_STAGE)
    action = resolve(user, foe, TIDY_UP, arena)
    assert (action.effect, action.changes) == ("tidy-up", ())
    assert "substitute" not in user.volatiles and "substitute" not in foe.volatiles
    assert resolve(user, foe, TIDY_UP, arena).failed


def test_tidy_up_with_no_substitute_logs_no_substitute_end():
    arena = _Arena()
    user, foe = put(mon("청소", ("normal",)), arena), put(wall("과녁"), arena, 1)
    assert resolve(user, foe, TIDY_UP, arena).effect == "tidy-up"
    assert not any(isinstance(event, VolatileEnd) for event in arena.log)


@pytest.mark.parametrize("guard", [{"ability": "shield-dust"}, {"item": "covert-cloak"}])
def test_mortal_spin_poison_is_an_added_effect_shield_dust_and_covert_cloak_block(guard):
    result = simulate(((fighter("팽이", (MORTAL_SPIN,), speed=120),),
                       (fighter("과녁", (TACKLE,), speed=40, **guard),)), seed=1)
    spin = next(event for event in actions(result) if event.move_id == MORTAL_SPIN.id)
    assert spin.defender_hp < 100 and spin.changes == ()
    assert result.statuses[1] == (None,)


def test_mortal_spin_poisons_a_plain_target_and_clears_hazards_past_shield_dust():
    result = simulate(((fighter("팽이", (MORTAL_SPIN,), speed=120),), (fighter("과녁", (TACKLE,), speed=40),)), seed=1)
    spin = next(event for event in actions(result) if event.move_id == MORTAL_SPIN.id)
    assert spin.changes == (Change(1, "과녁", "poison"),)
    arena = _Arena(hazards=[{"spikes": 1}, {}])
    spinner, dusty = put(mon("팽이", ("normal",)), arena), put(wall("과녁"), arena, 1, ability="shield-dust")
    action = resolve(spinner, dusty, MORTAL_SPIN, arena)
    assert (action.changes, arena.hazards, dusty.status) == ((), [{}, {}], None)


def test_mortal_spin_under_sheer_force_neither_poisons_nor_clears_hazards():
    arena = _Arena(hazards=[{"spikes": 1}, {}])
    spinner = put(mon("팽이", ("normal",)), arena, ability="sheer-force")
    target = put(wall("과녁"), arena, 1)
    resolve(spinner, target, MORTAL_SPIN, arena)
    assert (target.status, arena.hazards) == (None, [{"spikes": 1}, {}])


def fighter(name, moves, types=("normal",), speed=80, ability=None, item=None):
    combatant = mon(name, types, moves=moves, hp=250, attack=60, defense=250, special_defense=250, speed=speed)
    return replace(combatant, ability=ability, item=item) if ability or item else combatant


def actions(result):
    return [event for event in result.events if isinstance(event, Action)]
