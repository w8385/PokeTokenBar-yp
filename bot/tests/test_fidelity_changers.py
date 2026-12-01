"""Type and ability changers against Pokémon Showdown at `SHOWDOWN_COMMIT`. Each expected outcome was read from a
Showdown run of the same move at seed [1, 2, 3, 4]."""

import random
from dataclasses import replace

import pytest
from status_moves import choose, data_move, pair, put, resolve
from test_battle import TACKLE, mon

from ypoke import battle
from ypoke.battle import Move, _Arena

CONVERSION, CONVERSION_2, CAMOUFLAGE, REFLECT_TYPE = data_move(160), data_move(176), data_move(293), data_move(513)
SOAK, MAGIC_POWDER = data_move(487), data_move(750)
ROLE_PLAY, SKILL_SWAP, ENTRAINMENT, SIMPLE_BEAM = data_move(272), data_move(285), data_move(494), data_move(493)
WORRY_SEED, GASTRO_ACID, DOODLE = data_move(388), data_move(380), data_move(867)
EMBER = Move("불꽃세례", "fire", 40, physical=False, accuracy=100)
WATER_GUN = Move("물대포", "water", 40, physical=False, accuracy=100)
GUST = Move("바람일으키기", "flying", 40, physical=False, accuracy=100)
ARCEUS, SILVALLY, SNORLAX = 493, 773, 143
EMBER_RESISTERS = {("fire",), ("water",), ("rock",), ("dragon",)}


def fighters(user_ability=None, foe_ability=None, user_types=("normal",), foe_types=("normal",), user_id=SNORLAX,
             foe_id=SNORLAX, foe_moves=(TACKLE,)):
    arena = _Arena()
    user = put(replace(mon("사용자", user_types), pokemon_id=user_id), arena, ability=user_ability)
    foe = put(replace(mon("상대", foe_types, moves=foe_moves), pokemon_id=foe_id), arena, 1, ability=foe_ability)
    return user, foe, arena


def second_slot(user, foe, first, move, arena, seed=0):
    """Uses `move` from the user's second slot, so `first` stays the move Conversion reads."""
    user.combatant = replace(user.combatant, moves=(first, move))
    user.pp = [first.pp, move.pp]
    return battle._resolve(1, 0, (user, foe), 1, arena.weather, random.Random(seed), arena)


@pytest.mark.parametrize("ability", ["forecast", "flower-gift", "gulp-missile", "imposter", "power-of-alchemy",
                                     "receiver", "trace", "blaze"])
def test_skill_swap_swaps_every_ability_showdown_does_not_flag_and_an_equal_one(ability):
    user, foe, arena = fighters("blaze", ability)
    assert resolve(user, foe, SKILL_SWAP, arena).effect == "skill-swap"
    assert (user.ability, foe.ability) == (ability, "blaze")


@pytest.mark.parametrize("mine, theirs", [("blaze", "wonder-guard"), ("wonder-guard", "blaze"),
                                          ("blaze", "embody-aspect")])
def test_skill_swap_fails_on_a_failskillswap_ability_on_either_side(mine, theirs):
    user, foe, arena = fighters(mine, theirs)
    assert resolve(user, foe, SKILL_SWAP, arena).failed and (user.ability, foe.ability) == (mine, theirs)


@pytest.mark.parametrize("ability", ["wonder-guard", "trace", "neutralizing-gas"])
def test_worry_seed_and_simple_beam_replace_abilities_only_the_superset_used_to_keep(ability):
    user, foe, arena = fighters("blaze", ability)
    resolve(user, foe, WORRY_SEED, arena)
    assert foe.ability == "insomnia"
    user, foe, arena = fighters("blaze", ability)
    resolve(user, foe, SIMPLE_BEAM, arena)
    assert foe.ability == "simple"


@pytest.mark.parametrize("move", [WORRY_SEED, SIMPLE_BEAM, ENTRAINMENT])
def test_truant_cannot_be_replaced(move):
    user, foe, arena = fighters("blaze", "truant")
    assert resolve(user, foe, move, arena).failed and foe.ability == "truant"


def test_simple_beam_fails_on_simple_and_on_a_cantsuppress_ability():
    for ability in ("simple", "disguise"):
        user, foe, arena = fighters("blaze", ability)
        assert resolve(user, foe, SIMPLE_BEAM, arena).failed and foe.ability == ability


@pytest.mark.parametrize("ability", ["trace", "wonder-guard", "forecast"])
def test_entrainment_hands_its_ability_to_a_target_only_cantsuppress_protects(ability):
    user, foe, arena = fighters("blaze", ability)
    assert resolve(user, foe, ENTRAINMENT, arena).effect == "entrainment" and foe.ability == "blaze"


@pytest.mark.parametrize("mine, theirs", [("trace", "levitate"), ("embody-aspect", "levitate"),
                                          ("blaze", "disguise")])
def test_entrainment_fails_from_a_noentrain_user_or_on_a_cantsuppress_target(mine, theirs):
    user, foe, arena = fighters(mine, theirs)
    assert resolve(user, foe, ENTRAINMENT, arena).failed and foe.ability == theirs


@pytest.mark.parametrize("ability", ["wonder-guard", "neutralizing-gas", "protosynthesis", "trace"])
def test_gastro_acid_suppresses_every_ability_but_cantsuppress_ones(ability):
    user, foe, arena = fighters("blaze", ability)
    assert resolve(user, foe, GASTRO_ACID, arena).effect == "gastro-acid" and foe.ability is None


def test_gastro_acid_fails_on_a_cantsuppress_ability():
    user, foe, arena = fighters("blaze", "disguise")
    assert resolve(user, foe, GASTRO_ACID, arena).failed and foe.ability == "disguise"


@pytest.mark.parametrize("move", [ROLE_PLAY, DOODLE])
@pytest.mark.parametrize("mine", ["trace", "wonder-guard"])
def test_role_play_and_doodle_overwrite_a_users_ability_unless_it_is_cantsuppress(move, mine):
    user, foe, arena = fighters(mine, "levitate")
    assert not resolve(user, foe, move, arena).failed and user.ability == "levitate"
    user, foe, arena = fighters("disguise", "levitate")
    assert resolve(user, foe, move, arena).failed and user.ability == "disguise"


@pytest.mark.parametrize("move", [ROLE_PLAY, DOODLE])
@pytest.mark.parametrize("theirs", ["trace", "wonder-guard", "gulp-missile", "embody-aspect"])
def test_role_play_and_doodle_fail_on_a_failroleplay_or_cantsuppress_ability(move, theirs):
    user, foe, arena = fighters("blaze", theirs)
    assert resolve(user, foe, move, arena).failed and user.ability == "blaze"


@pytest.mark.parametrize("species", [ARCEUS, SILVALLY])
@pytest.mark.parametrize("move", [SOAK, MAGIC_POWDER])
def test_soak_and_magic_powder_leave_arceus_and_silvally_alone(species, move):
    user, foe, arena = fighters(foe_id=species)
    assert resolve(user, foe, move, arena).failed and foe.combatant.types == ("normal",)
    user, foe, arena = fighters()
    assert not resolve(user, foe, move, arena).failed and foe.combatant.types != ("normal",)


@pytest.mark.parametrize("species", [ARCEUS, SILVALLY])
def test_arceus_and_silvally_cannot_change_their_own_type(species):
    user, foe, arena = fighters(user_id=species, user_types=("fire",), foe_types=("water",), foe_moves=(EMBER,))
    foe.last_used = 0
    for move in (REFLECT_TYPE, CAMOUFLAGE, CONVERSION_2):
        assert resolve(user, foe, move, arena).failed and user.combatant.types == ("fire",)
    assert second_slot(user, foe, WATER_GUN, CONVERSION, arena).failed and user.combatant.types == ("fire",)


def test_reflect_type_succeeds_when_the_types_already_match():
    user, foe, arena = fighters(user_types=("water",), foe_types=("water",))
    assert resolve(user, foe, REFLECT_TYPE, arena).effect == "reflect-type" and user.combatant.types == ("water",)


def test_camouflage_still_fails_when_the_user_is_already_its_type():
    user, foe, arena = fighters()
    assert resolve(user, foe, CAMOUFLAGE, arena).failed
    user, foe, arena = fighters(user_types=("fire",))
    assert resolve(user, foe, CAMOUFLAGE, arena).effect == "camouflage" and user.combatant.types == ("normal",)


@pytest.mark.parametrize("types, first", [(("normal", "flying"), TACKLE), (("fire", "flying"), GUST)])
def test_conversion_fails_when_the_user_has_the_first_moves_type_among_its_types(types, first):
    user, foe, arena = fighters(user_types=types)
    assert second_slot(user, foe, first, CONVERSION, arena).failed and user.combatant.types == types


def test_conversion_takes_the_first_moves_type_the_user_lacks():
    user, foe, arena = fighters(user_types=("fire",))
    assert second_slot(user, foe, TACKLE, CONVERSION, arena).effect == "conversion"
    assert user.combatant.types == ("normal",)


def test_conversion_2_picks_at_random_among_the_types_that_resist_the_foes_last_move():
    picks = set()
    for seed in range(12):
        user, foe, arena = fighters(foe_moves=(EMBER,))
        foe.last_used = 0
        assert resolve(user, foe, CONVERSION_2, arena, seed=seed).effect == "conversion-2"
        picks.add(user.combatant.types)
    assert picks <= EMBER_RESISTERS and len(picks) > 1


def test_conversion_2_never_picks_a_type_the_user_already_has():
    for seed in range(12):
        user, foe, arena = fighters(user_types=("water",), foe_moves=(EMBER,))
        foe.last_used = 0
        resolve(user, foe, CONVERSION_2, arena, seed=seed)
        assert user.combatant.types in EMBER_RESISTERS - {("water",)}


def test_the_chooser_takes_conversion_2_only_when_every_type_it_may_pick_helps():
    teams, arena = pair((CONVERSION_2, TACKLE), foe_moves=(EMBER,))
    teams[1].active.last_used = 0
    assert choose(teams, arena) == 0
    teams, arena = pair((CONVERSION_2, TACKLE), foe_moves=(EMBER, WATER_GUN))
    teams[1].active.last_used = 0
    assert choose(teams, arena) == 1
