"""Type and ability changers against Pokémon Showdown at `SHOWDOWN_COMMIT`. Each expected outcome was read from a
Showdown run of the same move at seed [1, 2, 3, 4]."""

import random
from dataclasses import replace

import pytest
from attacks import attack, duel, hit
from status_moves import choose, data_move, pair, put, resolve, weather
from test_ability_contact import MISSES, struck
from test_ability_damage import facing
from test_battle import TACKLE, mon

from ypoke import battle, move_power
from ypoke.battle import Move, _Arena
from ypoke.type_chart import effectiveness

CONVERSION, CONVERSION_2, CAMOUFLAGE, REFLECT_TYPE = data_move(160), data_move(176), data_move(293), data_move(513)
SOAK, MAGIC_POWDER = data_move(487), data_move(750)
ROLE_PLAY, SKILL_SWAP, ENTRAINMENT, SIMPLE_BEAM = data_move(272), data_move(285), data_move(494), data_move(493)
WORRY_SEED, GASTRO_ACID, DOODLE = data_move(388), data_move(380), data_move(867)
EMBER = Move("불꽃세례", "fire", 40, physical=False, accuracy=100)
WATER_GUN = Move("물대포", "water", 40, physical=False, accuracy=100)
GUST = Move("바람일으키기", "flying", 40, physical=False, accuracy=100)
TECHNO_BLAST, MULTI_ATTACK, CORE_ENFORCER, CONTACT = attack(546), attack(718), attack(687), attack(33)
ITEM_MOVES = [(TECHNO_BLAST, "burn-drive"), (MULTI_ATTACK, "fire-memory"), (attack(449), "flame-plate")]
ARCEUS, SILVALLY, SNORLAX, STELLAR_TERAPAGOS = 493, 773, 143, 10277
TERA_STARSTORM, WEATHER_BALL = attack(906), attack(311)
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
                                     "receiver", "blaze"])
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


@pytest.mark.parametrize("move", [ROLE_PLAY, DOODLE])
@pytest.mark.parametrize("suppressor", [GASTRO_ACID, CORE_ENFORCER])
def test_role_play_and_doodle_copy_an_ability_gastro_acid_or_core_enforcer_took_away(move, suppressor):
    user, foe, arena = fighters("own-tempo", "intimidate")
    foe.acted = True
    resolve(user, foe, suppressor, arena)
    assert not resolve(user, foe, move, arena).failed
    assert (user.ability, foe.ability, foe.stages["attack"]) == ("intimidate", None, -1)


@pytest.mark.parametrize("move", [ROLE_PLAY, DOODLE])
@pytest.mark.parametrize("mine, theirs", [("own-tempo", "wonder-guard"), ("intimidate", "intimidate")])
def test_role_play_and_doodle_judge_the_ability_gastro_acid_took_away(move, mine, theirs):
    user, foe, arena = fighters(mine, theirs)
    resolve(user, foe, GASTRO_ACID, arena)
    assert resolve(user, foe, move, arena).failed and user.ability == mine


@pytest.mark.parametrize("move", [ROLE_PLAY, DOODLE])
def test_a_neutralizing_gas_user_copies_the_ability_its_gas_keeps_quiet(move):
    user, foe, arena = facing("neutralizing-gas", "intimidate")
    assert not resolve(user, foe, move, arena).failed
    assert (user.ability, foe.ability, user.stages["attack"], foe.stages["attack"]) == (
        "intimidate", "intimidate", -1, -1)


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


@pytest.mark.parametrize(("form_id", "works"), [(STELLAR_TERAPAGOS, False), (None, True)])
def test_conversion_2_finds_no_type_that_resists_a_stellar_move(form_id, works):
    user, foe, arena = fighters(foe_moves=(TERA_STARSTORM,))
    foe.form_id, foe.last_used = form_id, 0
    assert resolve(user, foe, CONVERSION_2, arena).failed is not works


def test_conversion_2_reads_the_type_the_foes_last_move_took():
    for seed in range(12):
        user, foe, arena = fighters(foe_moves=(WEATHER_BALL,))
        arena.weather, foe.last_used = weather("rain"), 0
        resolve(user, foe, CONVERSION_2, arena, seed=seed)
        assert effectiveness("water", user.combatant.types) < 1


def test_the_chooser_takes_conversion_2_only_when_every_type_it_may_pick_helps():
    teams, arena = pair((CONVERSION_2, TACKLE), foe_moves=(EMBER,))
    teams[1].active.last_used = 0
    assert choose(teams, arena) == 0
    teams, arena = pair((CONVERSION_2, TACKLE), foe_moves=(EMBER, WATER_GUN))
    teams[1].active.last_used = 0
    assert choose(teams, arena) == 1


@pytest.mark.parametrize("move, item", ITEM_MOVES)
def test_techno_blast_and_multi_attack_take_the_type_of_the_item_held_at_each_use(move, item):
    user, _, _ = fighters()
    user.item = item
    assert move_power.typed(move, None, user).type == "fire"
    user.item = None
    assert move_power.typed(move, None, user).type == "normal"


@pytest.mark.parametrize("idle", ["magic-room", "embargo", "klutz"])
@pytest.mark.parametrize("move, item", ITEM_MOVES)
def test_techno_blast_and_multi_attack_are_normal_while_the_held_item_is_idle(move, item, idle):
    user, _, arena = fighters("klutz" if idle == "klutz" else None)
    user.item = item
    if idle == "magic-room":
        arena.rooms[idle] = 3
    if idle == "embargo":
        user.volatiles[idle] = 5
    assert move_power.typed(move, None, user).type == "normal"


@pytest.mark.parametrize("holder", ["mummy", "lingering-aroma"])
@pytest.mark.parametrize("ability, after", [("wonder-guard", None), ("trace", None), ("blaze", None),
                                            ("disguise", "disguise")])
def test_mummy_and_lingering_aroma_spread_to_every_ability_but_cantsuppress_ones(holder, ability, after):
    _, user, _ = struck(CONTACT, holder, ability, MISSES)
    assert user.combatant.ability == (after or holder)


@pytest.mark.parametrize("ability, swapped", [("forecast", True), ("power-of-alchemy", True), ("blaze", True),
                                              ("wonder-guard", False), ("embody-aspect", False)])
def test_wandering_spirit_swaps_unless_the_attacker_has_a_failskillswap_ability(ability, swapped):
    _, user, foe = struck(CONTACT, "wandering-spirit", ability, MISSES)
    expected = ("wandering-spirit", ability) if swapped else (ability, "wandering-spirit")
    assert (user.combatant.ability, foe.combatant.ability) == expected


@pytest.mark.parametrize("ability, lost", [("trace", True), ("forecast", True), ("disguise", False)])
def test_core_enforcer_takes_every_ability_but_cantsuppress_ones(ability, lost):
    user, foe, arena = duel()
    foe.combatant = replace(foe.combatant, ability=ability)
    foe.acted = True
    hit(user, foe, CORE_ENFORCER, arena)
    assert foe.ability == (None if lost else ability)


@pytest.mark.parametrize("ability, copied", [("wonder-guard", True), ("levitate", True), ("embody-aspect", False),
                                             ("gulp-missile", False), ("neutralizing-gas", False)])
def test_trace_copies_every_ability_but_notrace_and_cantsuppress_ones(ability, copied):
    tracer, foe, arena = facing("trace", ability)
    battle._enter_battle((tracer, foe), arena.weather, random.Random(0), entering=(0,))
    assert tracer.combatant.ability == (ability if copied else "trace")


def test_trace_copies_nothing_while_its_holder_has_an_ability_shield():
    for item, copied in ((None, "levitate"), ("ability-shield", "trace")):
        tracer, foe, arena = facing("trace", "levitate")
        tracer.item = item
        battle._enter_battle((tracer, foe), arena.weather, random.Random(0), entering=(0,))
        assert tracer.combatant.ability == copied
