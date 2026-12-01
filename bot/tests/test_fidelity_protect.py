"""A guard broken by a move ends the target's guard streak, Quick Guard adds to the streak without drawing against
it, Substitute frees its user from a binding move, Shed Tail pays half the max HP rounded up and fails with a
Substitute up, and only Darkrai can use Dark Void. Values are pinned to Showdown at `SHOWDOWN_COMMIT`."""

import random
from dataclasses import replace

import pytest
from attacks import attack, first_seed
from status_moves import data_move, put, resolve
from test_battle import mon

from ypoke import battle
from ypoke.battle import _Arena, _Team
from ypoke.effects import REGISTRY
from ypoke.effects.callers import transform

PROTECT, QUICK_GUARD, CRAFTY_SHIELD, ENDURE = data_move(182), data_move(501), data_move(578), data_move(203)
SUBSTITUTE, SHED_TAIL, DARK_VOID, COPYCAT = data_move(164), data_move(880), data_move(464), data_move(383)
TACKLE, WRAP, FEINT = attack(33), attack(35), attack(364)
PHANTOM_FORCE, SHADOW_FORCE = attack(566), attack(467)
HYPERSPACE_HOLE, HYPERSPACE_FURY = attack(593), attack(621)
LIFTERS = (FEINT, PHANTOM_FORCE, SHADOW_FORCE, HYPERSPACE_HOLE, HYPERSPACE_FURY)
CHARGED = (PHANTOM_FORCE, SHADOW_FORCE)
DARKRAI, HOOPA_UNBOUND = 491, 10086
AURA_WHEEL = attack(783)
MORPEKO, MORPEKO_HANGRY, PIKACHU, DITTO = 877, 10187, 25, 132


def facing(user_id=None, foe_types=("psychic",), foe_ability=None):
    arena = _Arena()
    user = put(replace(mon("사용자", ("normal",)), pokemon_id=user_id), arena)
    foe = put(mon("상대", foe_types), arena, 1, ability=foe_ability)
    return user, foe, arena


def guard_again(move, seed, foe_types=("psychic",)):
    """The foe guards on turn 2 against `move`, then guards again on turn 3 with `seed`."""
    user, foe, arena = facing(HOOPA_UNBOUND, foe_types)
    if move in CHARGED:
        assert resolve(user, foe, move, arena, turn=1).effect == "vanished"
    assert resolve(foe, user, PROTECT, arena, turn=2).effect == "protect"
    struck = resolve(user, foe, move, arena, turn=2)
    foe.volatiles.pop("protect", None)
    return struck, resolve(foe, user, PROTECT, arena, seed=seed, turn=3), foe


def repeat_fails(seed) -> bool:
    return guard_again(TACKLE, seed)[1].failed


@pytest.mark.parametrize("move", LIFTERS, ids=lambda move: str(move.id))
def test_a_guard_broken_by_a_move_ends_the_streak_so_the_next_guard_always_works(move):
    seed = first_seed(repeat_fails)
    struck, again, foe = guard_again(move, seed)
    assert ("guard-lifted" in [change.kind for change in struck.changes], foe.hp < foe.max_hp) == (True, True)
    assert again.effect == "protect" and foe.memory["guard"] == (3, 1)


def test_a_guard_the_move_does_not_break_keeps_the_streak():
    seed = first_seed(repeat_fails)
    struck, again, foe = guard_again(TACKLE, seed)
    assert struck.blocked == "protect" and again.failed and foe.memory["guard"] == (3, 0)


@pytest.mark.parametrize(("move", "foe_types"), [(FEINT, ("ghost",)), (PHANTOM_FORCE, ("normal",))])
def test_a_breaker_the_target_is_immune_to_leaves_the_guard_and_the_streak(move, foe_types):
    seed = first_seed(lambda seed: guard_again(TACKLE, seed, foe_types)[1].failed)
    struck, again, foe = guard_again(move, seed, foe_types)
    assert struck.changes == () and foe.hp == foe.max_hp and again.failed


def guard_pair(first, second, seed):
    user, foe, arena = facing()
    assert resolve(user, foe, first, arena, turn=1).effect
    user.volatiles.clear()
    return resolve(user, foe, second, arena, seed=seed, turn=2), user


@pytest.mark.parametrize(("first", "lands"), [(QUICK_GUARD, False), (CRAFTY_SHIELD, True)])
def test_quick_guard_adds_to_the_streak_a_protect_next_turn_draws_against(first, lands):
    seed = first_seed(lambda seed: guard_pair(PROTECT, PROTECT, seed)[0].failed)
    again, _ = guard_pair(first, PROTECT, seed)
    assert again.failed is not lands


@pytest.mark.parametrize(("second", "lands", "streak"), [(QUICK_GUARD, True, 2), (ENDURE, False, 0)])
def test_quick_guard_never_draws_against_the_streak(second, lands, streak):
    seed = first_seed(lambda seed: guard_pair(PROTECT, PROTECT, seed)[0].failed)
    again, user = guard_pair(PROTECT, second, seed)
    assert (again.failed is not lands, user.memory["guard"]) == (True, (2, streak))


@pytest.mark.parametrize(("hp_share", "freed"), [(1, True), (4, False)])
def test_making_a_substitute_frees_the_user_from_a_binding_move(hp_share, freed):
    seed = first_seed(lambda seed: "binding" in wrapped(seed)[0].volatiles)
    user, foe, arena = wrapped(seed)
    user.hp = user.max_hp // hp_share
    made = resolve(user, foe, SUBSTITUTE, arena)
    assert (made.effect == "substitute", "binding" in user.volatiles) == (freed, not freed)


def wrapped(seed):
    user, foe, arena = facing(foe_types=("normal",))
    resolve(foe, user, WRAP, arena, seed=seed)
    return user, foe, arena


def shedder():
    arena = _Arena()
    team = _Team((mon("사용자", ("normal",), moves=(SHED_TAIL,)), mon("후속", ("normal",))), arena=arena)
    foe_team = _Team((mon("상대", ("normal",)),), arena=arena, side=1)
    arena.teams = (team, foe_team)
    return team, foe_team, arena


def shed(team, foe_team, arena):
    return battle._act(1, 0, (team.active, foe_team.active), 0, battle._Weather(), random.Random(0), arena)


@pytest.mark.parametrize(("hp_over", "works"), [(None, True), (1, True), (0, False)])
def test_shed_tail_pays_half_the_max_hp_rounded_up_and_needs_more_hp_than_that(hp_over, works):
    team, foe_team, arena = shedder()
    user = team.active
    assert user.max_hp == 147
    if hp_over is not None:
        user.hp = 74 + hp_over
    before = user.hp
    used = shed(team, foe_team, arena)
    assert (used.effect == "shed-tail", before - user.hp) == (works, 74 if works else 0)


def test_shed_tail_fails_and_costs_nothing_with_a_substitute_up():
    team, foe_team, arena = shedder()
    user = team.active
    user.volatiles["substitute"] = 10
    used = shed(team, foe_team, arena)
    assert used.failed and user.hp == user.max_hp and "shed-tail" not in arena.hazards[0]


@pytest.mark.parametrize(("hp", "volatiles", "wanted"), [
    (75, {}, True), (74, {}, False), (147, {"substitute": 10}, False)])
def test_the_chooser_picks_shed_tail_only_when_it_would_work(hp, volatiles, wanted):
    team, foe_team, arena = shedder()
    team.active.hp = hp
    team.active.volatiles.update(volatiles)
    picked = REGISTRY["moves"]["shed-tail"].wanted(SHED_TAIL, team, foe_team, 0, arena, battle._Weather())
    assert picked is wanted


def dark_void(user_id, seed, foe_ability=None):
    user, foe, arena = facing(user_id, ("normal",), foe_ability)
    return resolve(user, foe, DARK_VOID, arena, seed=seed), user, foe


@pytest.mark.parametrize(("user_id", "slept"), [(DARKRAI, True), (None, False)])
def test_only_darkrai_can_use_dark_void(user_id, slept):
    seed = first_seed(lambda seed: not dark_void(DARKRAI, seed)[0].missed)
    used, _, foe = dark_void(user_id, seed)
    assert (foe.status == "sleep", used.failed) == (slept, not slept)


@pytest.mark.parametrize(("user_id", "wanted"), [(DARKRAI, True), (None, False)])
def test_the_chooser_picks_dark_void_only_for_darkrai(user_id, wanted):
    user, foe, arena = facing(user_id, ("normal",))
    teams = (_Team((user.combatant,), arena=arena), _Team((foe.combatant,), arena=arena, side=1))
    teams[0].fighters[0], teams[1].fighters[0] = user, foe
    picked = REGISTRY["moves"]["inflict"].wanted(DARK_VOID, teams[0], teams[1], 0, arena, None)
    assert picked is wanted


def test_dark_void_from_another_pokemon_fails_before_the_accuracy_draw():
    seed = first_seed(lambda seed: dark_void(DARKRAI, seed)[0].missed)
    used, _, _ = dark_void(None, seed)
    assert used.failed and not used.missed


def test_a_bounced_dark_void_puts_darkrai_to_sleep():
    seed = first_seed(lambda seed: not dark_void(DARKRAI, seed)[0].missed)
    used, user, foe = dark_void(DARKRAI, seed, "magic-bounce")
    assert used.blocked == "magic-bounce" and user.status == "sleep" and foe.status is None


@pytest.mark.parametrize(("user_id", "slept"), [(DARKRAI, True), (None, False)])
def test_a_called_dark_void_fails_from_another_pokemon(user_id, slept):
    seed = first_seed(lambda seed: not dark_void(DARKRAI, seed)[0].missed)
    user, foe, arena = facing(user_id, ("normal",))
    arena.last_move = DARK_VOID
    used = resolve(user, foe, COPYCAT, arena, seed=seed)
    assert (used.via, foe.status == "sleep") == (COPYCAT.name, slept)


@pytest.mark.parametrize(("user_id", "fails"), [(MORPEKO, False), (MORPEKO_HANGRY, False), (PIKACHU, True), (None, True)])
def test_only_morpeko_can_use_aura_wheel(user_id, fails):
    user, foe, arena = facing(user_id, ("normal",))
    used = resolve(user, foe, AURA_WHEEL, arena)
    assert (used.failed, foe.hp < foe.max_hp) == (fails, not fails)


@pytest.mark.parametrize(("user_id", "copied_id", "move", "works"), [
    (DITTO, DARKRAI, DARK_VOID, True), (DARKRAI, PIKACHU, DARK_VOID, False),
    (DITTO, HOOPA_UNBOUND, HYPERSPACE_FURY, True), (HOOPA_UNBOUND, PIKACHU, HYPERSPACE_FURY, False),
    (DITTO, MORPEKO, AURA_WHEEL, True), (MORPEKO, PIKACHU, AURA_WHEEL, False),
])
def test_a_signature_move_goes_by_the_species_a_transformed_user_copied(user_id, copied_id, move, works):
    user, foe, arena = facing(user_id, ("normal",))
    copied = put(replace(mon("복사", ("normal",)), pokemon_id=copied_id), arena, 1)
    transform(user, copied)
    seed = first_seed(lambda seed: not dark_void(DARKRAI, seed)[0].missed)
    assert resolve(user, foe, move, arena, seed=seed).failed is not works
