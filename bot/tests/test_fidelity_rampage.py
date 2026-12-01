import random

import pytest
from attacks import attack, draws, duel
from status_moves import pair, resolve
from test_attack_two_turn import armed
from test_battle import TACKLE

from ypoke import battle
from ypoke.battle import Change, VolatileEnd

OUTRAGE, PETAL_DANCE, THRASH, RAGING_FURY = attack(200), attack(80), attack(37), attack(833)
RAMPAGES = (OUTRAGE, PETAL_DANCE, THRASH, RAGING_FURY)
UPROAR, BIDE, RAGE, REST, YAWN = attack(253), attack(117), attack(99), attack(156), attack(281)


@pytest.mark.parametrize("uses", (2, 3))
@pytest.mark.parametrize(("move", "immune"), ((OUTRAGE, "fairy"), (THRASH, "ghost")))
def test_a_rampage_that_hits_an_immune_foe_on_its_last_turn_still_tires_its_user(move, immune, uses):
    user, foe, arena = _raging(move, uses)
    for turn in range(2, uses):
        _turn(user, foe, arena, turn)
    foe.combatant = battle.replace(foe.combatant, types=(immune,))
    last, events = _turn(user, foe, arena, uses)
    assert last.multiplier == 0 and "rampage" not in user.volatiles and user.confusion_left > 0
    assert events == [VolatileEnd(uses, 0, user.combatant.name, "rampage")]


@pytest.mark.parametrize(("move", "immune"), ((OUTRAGE, "fairy"), (THRASH, "ghost")))
def test_a_rampage_that_hits_an_immune_foe_before_its_last_turn_ends_untired(move, immune):
    user, foe, arena = _raging(move, 3)
    foe.combatant = battle.replace(foe.combatant, types=(immune,))
    immune_hit, events = _turn(user, foe, arena, 2)
    assert immune_hit.multiplier == 0 and events == []
    assert "rampage" not in user.volatiles and user.confusion_left == 0


@pytest.mark.parametrize("uses", (2, 3))
@pytest.mark.parametrize("move", RAMPAGES)
def test_a_rampage_user_fully_paralyzed_on_its_last_turn_is_still_tired(move, uses):
    user, foe, arena = _raging(move, uses)
    for turn in range(2, uses):
        _turn(user, foe, arena, turn)
    user.status = "paralysis"
    blocked, events = _turn(user, foe, arena, uses, rng=draws(0.0))
    assert blocked.blocked == "paralysis" and user.confusion_left > 0
    assert events == [VolatileEnd(uses, 0, user.combatant.name, "rampage")]


@pytest.mark.parametrize("move", RAMPAGES)
def test_a_rampage_user_fully_paralyzed_before_its_last_turn_stops_untired(move):
    user, foe, arena = _raging(move, 3)
    user.status = "paralysis"
    blocked, events = _turn(user, foe, arena, 2, rng=draws(0.0))
    assert blocked.blocked == "paralysis" and events == []
    assert "rampage" not in user.volatiles and user.confusion_left == 0


@pytest.mark.parametrize(("uses", "tired"), ((2, True), (3, False)))
def test_a_rampage_that_misses_tires_its_user_only_on_its_last_turn(uses, tired):
    user, foe, arena = _raging(OUTRAGE, uses)
    user.stages["accuracy"] = -6
    missed, events = _turn(user, foe, arena, 2, rng=draws(0.99))
    assert missed.missed and "rampage" not in user.volatiles and (user.confusion_left > 0) is tired
    assert events == ([VolatileEnd(2, 0, user.combatant.name, "rampage")] if tired else [])


@pytest.mark.parametrize("move", RAMPAGES)
def test_a_rampage_user_put_to_sleep_calms_down_untired(move):
    user, foe, arena = _raging(move, 3, asleep=True)
    assert "rampage" not in user.volatiles and user.confusion_left == 0
    user, foe, arena = _raging(move, 2)
    user.status, user.sleep_left = "sleep", 2
    asleep, events = _turn(user, foe, arena, 2)
    assert asleep.blocked == "sleep" and events == []
    assert "rampage" not in user.volatiles and user.confusion_left == 0


def test_uproar_keeps_going_through_a_miss_for_three_turns_from_its_first_hit():
    user, foe, arena = duel()
    armed(user, UPROAR, TACKLE)
    _turn(user, foe, arena, 1)
    user.stages["accuracy"] = -6
    missed, _ = _turn(user, foe, arena, 2, index=1, rng=draws(0.99))
    assert missed.move == UPROAR.name and missed.missed and "uproar" in user.volatiles
    user.stages["accuracy"] = 0
    assert _turn(user, foe, arena, 3, index=1)[0].move == UPROAR.name
    assert _turn(user, foe, arena, 4, index=1)[0].move == TACKLE.name and "uproar" not in user.volatiles


def test_uproar_that_misses_its_first_turn_never_starts():
    user, foe, arena = duel()
    armed(user, UPROAR, TACKLE)
    user.stages["accuracy"] = -6
    assert _turn(user, foe, arena, 1, rng=draws(0.99))[0].missed and "uproar" not in user.volatiles


def test_uproar_keeps_every_pokemon_out_awake_and_the_foe_cannot_rest():
    teams, arena = pair([UPROAR, TACKLE], foe_moves=[REST])
    user, foe = (team.active for team in teams)
    assert battle._open_to("sleep", foe)
    _turn(user, foe, arena, 1)
    assert not battle._open_to("sleep", user) and not battle._open_to("sleep", foe)
    foe.hp = foe.max_hp // 2
    assert resolve(foe, user, REST, arena, turn=1).failed and foe.status is None
    for turn in (2, 3, 4):
        _turn(user, foe, arena, turn, index=1)
    foe.hp = foe.max_hp // 2
    assert not resolve(foe, user, REST, arena, turn=4).failed and foe.status == "sleep"


@pytest.mark.parametrize(("drowsy_at", "asleep"), ((3, False), (4, True)))
def test_yawn_lands_during_an_uproar_but_its_sleep_waits_for_the_uproar_to_end(drowsy_at, asleep):
    teams, arena = pair([UPROAR, TACKLE], foe_moves=[YAWN])
    user, foe = (team.active for team in teams)
    _turn(user, foe, arena, 1)
    assert resolve(foe, user, YAWN, arena, turn=2).effect == "yawn"
    user.drowsy_at = drowsy_at
    for turn in range(2, drowsy_at + 1):
        _turn(user, foe, arena, turn, index=1)
        battle._yawn_upkeep(turn, (user, foe), [], random.Random(0))
    assert (user.status == "sleep") is asleep


@pytest.mark.parametrize(("fainted", "asleep"), ((True, True), (False, False)))
def test_a_fainted_uproar_user_no_longer_keeps_the_foe_awake(fainted, asleep):
    teams, arena = pair([UPROAR], foe_moves=[YAWN])
    user, foe = (team.active for team in teams)
    _turn(user, foe, arena, 1)
    user.hp = 0 if fainted else user.hp
    foe.drowsy_at = 1
    battle._yawn_upkeep(1, (user, foe), [], random.Random(0))
    assert (foe.status == "sleep") is asleep


@pytest.mark.parametrize(("ghost", "missed", "woke"), ((False, False, True), (False, True, False), (True, False, False)))
def test_uproar_wakes_a_sleeping_target_only_when_it_hits(ghost, missed, woke):
    user, foe, arena = duel(foe_types=("ghost",) if ghost else ("normal",))
    armed(user, UPROAR)
    foe.status, foe.sleep_left = "sleep", 3
    user.stages["accuracy"] = -6 if missed else 0
    action, _ = _turn(user, foe, arena, 1, rng=draws(0.99 if missed else 0.0))
    assert (foe.status is None) is woke
    assert (action.changes[:1] == (Change(1, foe.combatant.name, "woke"),)) is woke


def test_throat_chop_ends_an_uproar_at_that_turn_end():
    user, foe, arena = duel()
    armed(user, UPROAR, TACKLE)
    _turn(user, foe, arena, 1)
    user.volatiles["throat-chop"] = 2
    _turn(user, foe, arena, 2, index=1)
    assert _turn(user, foe, arena, 3, index=1)[0].move == TACKLE.name


def test_bide_strikes_back_for_twice_the_hp_moves_took_not_chip_or_heals():
    user, foe, arena = duel(hp=255)
    armed(user, BIDE)
    _turn(user, foe, arena, 1)
    resolve(foe, user, TACKLE, arena, turn=1)
    taken = user.max_hp - user.hp
    user.hp = user.max_hp - 10
    _turn(user, foe, arena, 2)
    strike, _ = _turn(user, foe, arena, 3, heal=False)
    assert taken > 0 and not strike.failed and foe.max_hp - foe.hp == 2 * taken


def test_bide_with_only_chip_taken_fails():
    user, foe, arena = duel(hp=255)
    armed(user, BIDE)
    _turn(user, foe, arena, 1)
    user.hp -= 20
    _turn(user, foe, arena, 2)
    assert _turn(user, foe, arena, 3)[0].failed


@pytest.mark.parametrize("paralyzed", (True, False))
def test_bide_ends_when_its_user_cannot_move(paralyzed):
    user, foe, arena = duel(hp=255)
    armed(user, BIDE, TACKLE)
    _turn(user, foe, arena, 1)
    user.status = "paralysis" if paralyzed else None
    _turn(user, foe, arena, 2, rng=draws(0.0) if paralyzed else None)
    assert ("bide" in user.volatiles) is not paralyzed
    user.status = None
    assert _turn(user, foe, arena, 3, index=1)[0].move == (TACKLE.name if paralyzed else BIDE.name)


def test_rage_raises_attack_on_each_hit_at_once():
    user, foe, arena = duel(hp=255)
    armed(user, RAGE, TACKLE)
    _turn(user, foe, arena, 1)
    for stage in (1, 2):
        tackle = resolve(foe, user, TACKLE, arena, turn=1)
        assert Change(0, user.combatant.name, "attack", 1) in tackle.changes and user.stages["attack"] == stage


@pytest.mark.parametrize("missed", (True, False))
def test_rage_ends_with_the_next_move_and_keeps_its_raises(missed):
    user, foe, arena = duel(hp=255)
    armed(user, RAGE, TACKLE)
    _turn(user, foe, arena, 1)
    resolve(foe, user, TACKLE, arena, turn=1)
    user.stages["accuracy"] = -6 if missed else 0
    _turn(user, foe, arena, 2, index=0 if missed else 1, rng=draws(0.99) if missed else None)
    resolve(foe, user, TACKLE, arena, turn=2)
    assert "rage" not in user.volatiles and user.stages["attack"] == 1


def test_a_rage_that_misses_never_starts():
    user, foe, arena = duel(hp=255)
    armed(user, RAGE)
    user.stages["accuracy"] = -6
    assert _turn(user, foe, arena, 1, rng=draws(0.99))[0].missed
    resolve(foe, user, TACKLE, arena, turn=1)
    assert user.stages["attack"] == 0


def _raging(move, uses, asleep=False):
    """A user whose `move` landed on turn 1 and locked it in for `uses` turns in all."""
    for seed in range(200):
        user, foe, arena = duel(hp=255)
        armed(user, move)
        _turn(user, foe, arena, 1, rng=random.Random(seed), asleep=asleep)
        if asleep or user.volatiles.get("rampage") == uses - 1:
            return user, foe, arena
    raise AssertionError(f"no seed locks {move.name} for {uses} turns")


def _turn(user, foe, arena, turn, index=0, rng=None, asleep=False, heal=True):
    """One turn of `user`'s action and the end-of-turn volatiles step: the action and that step's events. `heal`
    puts the foe back to full HP afterwards."""
    arena.turn = turn
    fighters = (user, foe)
    action = battle._act(turn, 0, fighters, index, arena.weather, rng or random.Random(turn), arena)
    if asleep:
        user.status, user.sleep_left = "sleep", 2
    events = []
    battle._volatile_upkeep(turn, fighters, events, random.Random(turn))
    if heal:
        foe.hp = foe.max_hp
    return action, events
