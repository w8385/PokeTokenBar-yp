"""The moves that call or copy another move pick from Showdown's flags and `isNonstandard` at `SHOWDOWN_COMMIT`, and
a called move acts as itself: a called Explosion faints its user, a called U-turn switches it out, and Copycat sees
the called move. The pinned ids and counts come from Showdown's `data/moves.ts`, not from `moves.json`."""

import random

import pytest
from status_moves import choose, data_move, pair, put, resolve
from test_battle import mon

from ypoke import battle, battle_data
from ypoke.battle import _Arena, _Team
from ypoke.effects import callers

METRONOME, MIRROR_MOVE, COPYCAT, SLEEP_TALK = data_move(118), data_move(119), data_move(383), data_move(214)
ASSIST, ME_FIRST, MIMIC, SKETCH = data_move(274), data_move(382), data_move(102), data_move(166)
TACKLE, SURF, SWORDS_DANCE, PROTECT = data_move(33), data_move(57), data_move(14), data_move(182)
EXPLOSION, U_TURN, COUNTER, BELCH = data_move(153), data_move(369), data_move(68), data_move(562)
SOLAR_BEAM, ELECTRO_SHOT, HYPER_BEAM, THIEF = data_move(76), data_move(905), data_move(63), data_move(168)
SHOWDOWN_METRONOME_POOL = 581
# Splash and Happy Hour do nothing in a battle; Mean Look, Block and Fairy Lock only stop a switch by choice; Attract
# needs a gender; Ally Switch, Aromatic Mist, Coaching and Dragon Cheer need an ally; Fling needs per-item power.
METRONOME_INERT = {150, 603, 212, 335, 587, 213, 502, 597, 811, 913, 374}


def fighters(user_moves=(TACKLE,), foe_moves=(TACKLE,)):
    arena = _Arena()
    user = put(mon("사용자", ("normal",), moves=tuple(user_moves)), arena)
    foe = put(mon("상대", ("normal",), moves=tuple(foe_moves)), arena, 1)
    return user, foe, arena


def benched(user_moves, bench_moves=(TACKLE,), foe_moves=(TACKLE,)):
    """A user with one member behind it, against a lone foe."""
    arena = _Arena()
    team = _Team((mon("사용자", ("normal",), moves=tuple(user_moves)), mon("동료", ("water",), moves=tuple(bench_moves))),
                 arena=arena)
    foes = _Team((mon("상대", ("normal",), moves=tuple(foe_moves)),), arena=arena, side=1)
    arena.teams = (team, foes)
    return team, foes, arena


def act(team, foes, arena, side=0, seed=0):
    """One move as the turn loop runs it: the action, and whether it switched its user out."""
    acting_team = (team, foes)[side]
    action, acting = battle._act_with(1, side, (team.active, foes.active), 0, arena.weather, random.Random(seed),
                                      arena)
    return action, bool(action.move) and battle._pivots(acting_team, action, acting)


def test_metronome_pool_is_showdowns_metronome_flag_in_the_current_games():
    pool = {move.id for move in callers.metronome_pool()}
    assert len(pool) == SHOWDOWN_METRONOME_POOL
    assert {369, 153, 150, 100, 46} <= pool
    assert not {68, 173, 796} & pool
    assert not {140, 117} & pool


def test_the_metronome_moves_that_do_nothing_here_are_only_those_with_no_singles_effect_or_fling():
    entries = battle_data.table("moves")
    inert = {move.id for move in callers.metronome_pool() if battle_data.is_inert(entries[str(move.id)])}
    assert inert == METRONOME_INERT


def test_a_called_explosion_faints_its_user_and_a_called_u_turn_switches_it_out():
    team, foes, arena = benched((COPYCAT,))
    arena.last_move = EXPLOSION
    used, pivoted = act(team, foes, arena)
    assert used.move == EXPLOSION.name and used.via == COPYCAT.name and used.attacker_fainted and not pivoted
    team, foes, arena = benched((COPYCAT,))
    arena.last_move = U_TURN
    used, pivoted = act(team, foes, arena)
    assert used.move == U_TURN.name and pivoted and not used.attacker_fainted
    team, foes, arena = benched((COPYCAT,))
    arena.last_move = TACKLE
    used, pivoted = act(team, foes, arena)
    assert used.move == TACKLE.name and not pivoted and not used.attacker_fainted


@pytest.mark.parametrize("seed", range(12))
def test_sleep_talk_skips_charge_moves_but_calls_protect(seed):
    user, foe, arena = fighters(user_moves=(SLEEP_TALK, SOLAR_BEAM, ELECTRO_SHOT, PROTECT))
    user.status, user.sleep_left = "sleep", 3
    used = resolve(user, foe, SLEEP_TALK, arena, seed=seed)
    assert used.move == PROTECT.name and used.via == SLEEP_TALK.name


def test_sleep_talk_fails_with_only_charge_moves_or_awake():
    user, foe, arena = fighters(user_moves=(SLEEP_TALK, ELECTRO_SHOT, SOLAR_BEAM))
    user.status, user.sleep_left = "sleep", 3
    assert resolve(user, foe, SLEEP_TALK, arena).failed
    user, foe, arena = fighters(user_moves=(SLEEP_TALK, PROTECT))
    assert resolve(user, foe, SLEEP_TALK, arena).failed


def test_copycat_fails_on_failcopycat_and_copies_the_called_move_not_its_caller():
    user, foe, arena = fighters()
    arena.last_move = THIEF
    assert resolve(user, foe, COPYCAT, arena).failed and foe.hp == foe.max_hp
    arena.last_move = SURF
    assert resolve(user, foe, COPYCAT, arena).move == SURF.name
    team, foes, arena = benched((COPYCAT,), foe_moves=(SLEEP_TALK, SURF))
    foes.active.status, foes.active.sleep_left = "sleep", 3
    foe_used, _ = act(team, foes, arena, side=1)
    assert foe_used.via == SLEEP_TALK.name and arena.last_move == SURF
    used, _ = act(team, foes, arena)
    assert used.move == SURF.name and used.via == COPYCAT.name


def test_mirror_move_copies_only_a_move_flagged_mirror():
    user, foe, arena = fighters(foe_moves=(SWORDS_DANCE, SURF))
    foe.last_used = 0
    assert resolve(user, foe, MIRROR_MOVE, arena).failed and user.stages["attack"] == 0
    foe.last_used = 1
    assert resolve(user, foe, MIRROR_MOVE, arena).move == SURF.name


def test_assist_skips_noassist_moves_and_calls_u_turn_through_to_the_switch():
    team, foes, arena = benched((ASSIST,), bench_moves=(COUNTER, PROTECT))
    used, _ = act(team, foes, arena)
    assert used.failed
    team, foes, arena = benched((ASSIST,), bench_moves=(COUNTER, U_TURN))
    used, pivoted = act(team, foes, arena)
    assert used.move == U_TURN.name and used.via == ASSIST.name and pivoted


def test_me_first_fails_on_failmefirst_and_against_a_recharging_foe():
    user, foe, arena = fighters(foe_moves=(THIEF, SURF))
    foe.choice = 0
    assert resolve(user, foe, ME_FIRST, arena).failed and foe.hp == foe.max_hp
    foe.choice = 1
    assert resolve(user, foe, ME_FIRST, arena).move == SURF.name
    teams, arena = pair((ME_FIRST,), (HYPER_BEAM,))
    user, foe = teams[0].active, teams[1].active
    foe.choice = choose(teams, arena, side=1)
    assert foe.choice == 0 and resolve(user, foe, ME_FIRST, arena).move == HYPER_BEAM.name
    teams, arena = pair((ME_FIRST,), (HYPER_BEAM,))
    user, foe = teams[0].active, teams[1].active
    battle._act(1, 1, (user, foe), 0, arena.weather, random.Random(0), arena)
    battle._volatile_upkeep(1, (user, foe), [], random.Random(0))
    foe.choice = choose(teams, arena, side=1)
    assert foe.choice == 0 and "recharge" in foe.volatiles
    assert resolve(user, foe, ME_FIRST, arena, turn=2).failed


def test_me_first_hits_harder_but_leaves_copycat_the_plain_move():
    team, foes, arena = benched((ME_FIRST,), foe_moves=(SURF,))
    foes.active.choice = 0
    boosted, _ = act(team, foes, arena)
    assert boosted.via == ME_FIRST.name and arena.last_move == SURF
    team, foes, arena = benched((COPYCAT,))
    arena.last_move = SURF
    plain, _ = act(team, foes, arena)
    assert plain.move == SURF.name and boosted.defender_hp < plain.defender_hp


def test_mimic_fails_while_transformed_or_on_failmimic_and_copies_u_turn():
    user, foe, arena = fighters(user_moves=(MIMIC, TACKLE), foe_moves=(U_TURN, BELCH))
    foe.last_used = 1
    assert resolve(user, foe, MIMIC, arena).failed
    foe.last_used = 0
    user.volatiles["transform"] = True
    assert resolve(user, foe, MIMIC, arena).failed
    del user.volatiles["transform"]
    assert resolve(user, foe, MIMIC, arena).effect == "mimic" and user.combatant.moves[0] == U_TURN


def test_sketch_fails_while_transformed_or_on_nosketch_and_copies_protect():
    user, foe, arena = fighters(user_moves=(SKETCH, TACKLE), foe_moves=(PROTECT, data_move(906)))
    foe.last_used = 1
    assert resolve(user, foe, SKETCH, arena).failed
    foe.last_used = 0
    user.volatiles["transform"] = True
    assert resolve(user, foe, SKETCH, arena).failed
    del user.volatiles["transform"]
    assert resolve(user, foe, SKETCH, arena).effect == "sketch" and user.combatant.moves[0] == PROTECT
