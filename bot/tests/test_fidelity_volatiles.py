import random

import pytest
from status_moves import data_move, pair, resolve
from test_battle import TACKLE, mon

from ypoke import battle
from ypoke.battle import Action, Move, VolatileEnd

ENCORE, DISABLE, DESTINY_BOND, GRUDGE = data_move(227), data_move(50), data_move(194), data_move(288)
FORESIGHT, ODOR_SLEUTH, MIRACLE_EYE, GROWL = data_move(193), data_move(316), data_move(357), data_move(45)
METRONOME, TRANSFORM = data_move(118), data_move(144)
KARATE_CHOP = Move("가라테촙", "fighting", 50, physical=True, accuracy=100, pp=25)
WEAK_HIT = Move("약한기술", "normal", 10, physical=True, accuracy=100, pp=35)
HUGE_HIT = Move("큰기술", "normal", 250, physical=True, accuracy=100, pp=5)
FAST, SLOW = 100, 10


@pytest.mark.parametrize(("user_speed", "lasts"), ((SLOW, 5), (FAST, 4)))
def test_disable_lasts_five_turns_on_a_foe_that_moved_and_four_on_one_that_has_not(user_speed, lasts):
    result = _fight(DISABLE, KARATE_CHOP, user_speed)
    started = _used(result, DISABLE)[0].turn
    assert _ended(result, "disable")[0].turn == started + lasts - 1


def test_disable_fails_when_the_foes_last_move_has_no_pp_left():
    teams, arena = pair((DISABLE,), foe_moves=(TACKLE,))
    user, foe = teams[0].active, teams[1].active
    foe.last_used = 0
    foe.pp[0] = 0
    assert resolve(user, foe, DISABLE, arena).failed and "disable" not in foe.volatiles
    foe.pp[0] = 1
    assert resolve(user, foe, DISABLE, arena).effect == "disable"


@pytest.mark.parametrize(("last", "works"), ((GROWL, True), (ENCORE, False), (METRONOME, False), (TRANSFORM, False)))
def test_encore_fails_on_a_move_showdown_flags_failencore(last, works):
    teams, arena = pair((ENCORE,), foe_moves=(last,))
    user, foe = teams[0].active, teams[1].active
    foe.last_used = 0
    assert ("encore" in foe.volatiles, resolve(user, foe, ENCORE, arena).failed) == (False, not works)
    assert ("encore" in foe.volatiles) is works


@pytest.mark.parametrize(("user_speed", "lasts"), ((SLOW, 4), (FAST, 3)))
def test_encore_lasts_four_turns_on_a_foe_that_moved_and_three_on_one_that_has_not(user_speed, lasts):
    result = _fight(ENCORE, GROWL, user_speed)
    started = _used(result, ENCORE)[0].turn
    assert _ended(result, "encore")[0].turn == started + lasts - 1


def test_encore_before_the_foe_moves_makes_it_repeat_its_last_move_that_same_turn():
    result = _fight(ENCORE, GROWL, FAST)
    second = _used(result, ENCORE)[1]
    foe_move = next(event for event in _actions(result) if event.turn == second.turn and event.side == 1)
    assert foe_move.move == GROWL.name


def test_encore_after_the_foe_moved_leaves_that_turns_move_alone():
    result = _fight(ENCORE, GROWL, SLOW)
    second = _used(result, ENCORE)[1]
    foe_move = next(event for event in _actions(result) if event.turn == second.turn and event.side == 1)
    assert foe_move.move == WEAK_HIT.name


@pytest.mark.parametrize(("pp", "ended"), ((0, True), (1, False)))
def test_encore_ends_at_the_turn_end_its_move_runs_out_of_pp(pp, ended):
    teams, arena = pair((ENCORE,), foe_moves=(GROWL, TACKLE))
    user, foe = teams[0].active, teams[1].active
    foe.last_used = 0
    resolve(user, foe, ENCORE, arena)
    foe.pp[0] = pp
    events = []
    battle._volatile_upkeep(1, (user, foe), events, random.Random(0))
    assert ("encore" not in foe.volatiles) is ended
    assert (VolatileEnd(1, 1, "상대", "encore") in events) is ended


@pytest.mark.parametrize("move", (DESTINY_BOND, GRUDGE), ids=lambda move: move.name)
def test_a_bond_from_a_slower_user_holds_into_the_next_turn_until_it_moves(move):
    user, foe, arena = _bonded(move, foe_acted=True)
    _upkeep(user, foe, 1)
    _use(foe, 0, arena, 2)
    assert user.hp == 0
    assert foe.hp == 0 if move is DESTINY_BOND else foe.pp[0] == 0


@pytest.mark.parametrize("move", (DESTINY_BOND, GRUDGE), ids=lambda move: move.name)
def test_a_bond_ends_once_its_user_tries_another_move(move):
    user, foe, arena = _bonded(move, foe_acted=False)
    _upkeep(user, foe, 1)
    _use(user, 1, arena, 2)
    assert _key(move) not in user.volatiles
    _use(foe, 0, arena, 2)
    assert user.hp == 0 and foe.hp > 0 and foe.pp[0] == HUGE_HIT.pp - 1


@pytest.mark.parametrize("move", (DESTINY_BOND, GRUDGE), ids=lambda move: move.name)
def test_a_bond_ends_when_its_user_cannot_move(move):
    user, foe, arena = _bonded(move, foe_acted=False)
    _upkeep(user, foe, 1)
    user.status, user.sleep_left = "sleep", 3
    _use(user, 1, arena, 2)
    assert _key(move) not in user.volatiles


def test_destiny_bond_used_again_while_it_holds_fails_and_ends_it():
    user, foe, arena = _bonded(DESTINY_BOND, foe_acted=False)
    _upkeep(user, foe, 1)
    assert _use(user, 0, arena, 2).failed and "destiny-bond" not in user.volatiles
    _upkeep(user, foe, 2)
    assert _use(user, 0, arena, 3).effect == "destiny-bond" and "destiny-bond" in user.volatiles


def test_grudge_used_again_while_it_holds_works_and_holds_on():
    user, foe, arena = _bonded(GRUDGE, foe_acted=False)
    _upkeep(user, foe, 1)
    assert _use(user, 0, arena, 2).effect == "grudge" and "grudge" in user.volatiles
    _upkeep(user, foe, 2)
    _use(foe, 0, arena, 3)
    assert user.hp == 0 and foe.pp[0] == 0


@pytest.mark.parametrize("move", (FORESIGHT, ODOR_SLEUTH), ids=lambda move: move.name)
@pytest.mark.parametrize(("eyed", "failed"), ((True, True), (False, False)))
def test_foresight_and_odor_sleuth_fail_on_a_foe_under_miracle_eye(move, eyed, failed):
    teams, arena = pair((move,), foe_types=("ghost",))
    user, foe = teams[0].active, teams[1].active
    if eyed:
        foe.volatiles["miracle-eye"] = True
    assert resolve(user, foe, move, arena).failed is failed
    assert ("foresight" in foe.volatiles) is not failed


@pytest.mark.parametrize(("seen", "failed"), ((True, True), (False, False)))
def test_miracle_eye_fails_on_a_foe_under_foresight(seen, failed):
    teams, arena = pair((MIRACLE_EYE,), foe_types=("dark",))
    user, foe = teams[0].active, teams[1].active
    if seen:
        foe.volatiles["foresight"] = True
    assert resolve(user, foe, MIRACLE_EYE, arena).failed is failed


def _fight(move, foe_move, user_speed, seed=1):
    """A seeded battle where the user brings `move` and a weak hit, and a sturdy foe `foe_move` and the same hit."""
    return battle.simulate((mon("사용자", ("normal",), moves=(move, WEAK_HIT), speed=user_speed, hp=200),
                            mon("상대", ("normal",), moves=(foe_move, WEAK_HIT), speed=FAST + SLOW - user_speed,
                                hp=200)), seed)


def _actions(result):
    return [event for event in result.events if isinstance(event, Action)]


def _used(result, move):
    return [event for event in _actions(result) if event.side == 0 and event.move == move.name and event.effect]


def _ended(result, kind):
    return [event for event in result.events if isinstance(event, VolatileEnd) and event.kind == kind]


def _bonded(move, foe_acted):
    """A user that set `move`'s bond on turn 1 after the foe moved (`foe_acted`) or before."""
    teams, arena = pair((move, TACKLE), foe_moves=(HUGE_HIT,))
    user, foe = teams[0].active, teams[1].active
    foe.acted = foe_acted
    assert _use(user, 0, arena, 1).effect == _key(move)
    assert _key(move) in user.volatiles
    user.hp = 1
    return user, foe, arena


def _use(fighter, index, arena, turn):
    """`fighter` acts with its move at `index` on `turn`, as the turn loop has it act."""
    arena.turn = turn
    fighters = (fighter, arena.foe_of(fighter)) if fighter.side == 0 else (arena.foe_of(fighter), fighter)
    return battle._act(turn, fighter.side, fighters, index, arena.weather, random.Random(turn), arena)


def _upkeep(user, foe, turn):
    battle._volatile_upkeep(turn, (user, foe), [], random.Random(turn))


def _key(move):
    return "destiny-bond" if move is DESTINY_BOND else "grudge"
