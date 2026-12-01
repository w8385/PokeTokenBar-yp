"""Which moves thaw a frozen user or target, against Pokémon Showdown at `SHOWDOWN_COMMIT`. Each expected outcome was
read from a Showdown run of the same move at seed [1, 2, 3, 4] with the 1-in-5 thaw roll forced off."""

import random

import pytest
from attacks import attack, draws, duel, first_seed
from status_moves import resolve

from ypoke import battle

EMBER, FLAMETHROWER, FLAME_WHEEL, FLARE_BLITZ, SACRED_FIRE = attack(52), attack(53), attack(172), attack(394), attack(221)
FUSION_FLARE, PYRO_BALL, BURN_UP, SIZZLY_SLIDE, HYDRO_STEAM = attack(558), attack(780), attack(682), attack(735), attack(876)
SCALD, STEAM_ERUPTION, SCORCHING_SANDS, MATCHA_GOTCHA = attack(503), attack(592), attack(815), attack(902)
SURF, TACKLE = attack(57), attack(33)
NO_THAW_ROLL = first_seed(lambda seed: random.Random(seed).random() >= battle.FREEZE_THAW_CHANCE)


@pytest.mark.parametrize("move, user_types, thawed", [
    (EMBER, ("fire",), False), (FLAMETHROWER, ("fire",), False), (TACKLE, ("normal",), False),
    (FLAME_WHEEL, ("fire",), True), (FLARE_BLITZ, ("fire",), True), (SACRED_FIRE, ("fire",), True),
    (FUSION_FLARE, ("normal",), True), (PYRO_BALL, ("normal",), True), (SIZZLY_SLIDE, ("normal",), True),
    (HYDRO_STEAM, ("normal",), True), (SCALD, ("normal",), True), (STEAM_ERUPTION, ("normal",), True),
    (SCORCHING_SANDS, ("normal",), True), (MATCHA_GOTCHA, ("normal",), True),
    (BURN_UP, ("fire",), True), (BURN_UP, ("normal",), False),
])
def test_only_a_defrost_move_thaws_its_frozen_user_and_burn_up_only_for_a_fire_user(move, user_types, thawed):
    user, foe, arena = duel(user_types)
    user.status = "freeze"
    action = resolve(user, foe, move, arena, seed=NO_THAW_ROLL)
    assert (user.status is None, action.blocked == "freeze") == (thawed, not thawed)


@pytest.mark.parametrize("move, thawed", [(HYDRO_STEAM, True), (SCALD, True), (EMBER, True), (FLAME_WHEEL, True),
                                          (SURF, False), (TACKLE, False)])
def test_a_thawstarget_move_or_a_fire_hit_thaws_a_frozen_target(move, thawed):
    user, foe, arena = duel()
    foe.status = "freeze"
    battle._secondary_effects(0, move, user, foe, draws(), True)
    assert (foe.status is None) == thawed
