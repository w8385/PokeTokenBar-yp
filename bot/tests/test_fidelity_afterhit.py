"""After-hit effects checked against Pokémon Showdown's move data at the pinned commit (`SHOWDOWN_COMMIT`)."""

import random
from dataclasses import replace

import pytest
from attacks import attack, duel, first_seed, hit
from status_moves import data_move, resolve
from test_battle import mon

from ypoke import battle
from ypoke.battle import _Arena, _Team

THROAT_CHOP, PSYCHIC_NOISE, SALT_CURE, SYRUP_BOMB = attack(675), attack(917), attack(864), attack(903)
EERIE_SPELL, SPARKLING_ARIA, BURNING_JEALOUSY, ALLURING_VOICE = attack(826), attack(664), attack(807), attack(914)
SMELLING_SALTS, WAKE_UP_SLAP, INCINERATE, SMACK_DOWN = attack(265), attack(358), attack(510), attack(479)
THOUSAND_ARROWS, SPECTRAL_THIEF = attack(614), attack(712)
MAGNET_RISE = data_move(393)


def _primed_eerie(foe):
    foe.last_used, foe.pp[0] = 0, 10


def _raised(foe):
    foe.turn_stages = dict(foe.stages)
    foe.stages["attack"] = 1


def _burnt(foe):
    foe.status = "burn"


SECONDARIES = {
    "throat-chop": (THROAT_CHOP, None, lambda foe: "throat-chop" in foe.volatiles),
    "psychic-noise": (PSYCHIC_NOISE, None, lambda foe: "heal-block" in foe.volatiles),
    "salt-cure": (SALT_CURE, None, lambda foe: "salt-cure" in foe.volatiles),
    "syrup-bomb": (SYRUP_BOMB, None, lambda foe: "syrup-bomb" in foe.volatiles),
    "eerie-spell": (EERIE_SPELL, _primed_eerie, lambda foe: foe.pp[0] == 7),
    "sparkling-aria": (SPARKLING_ARIA, _burnt, lambda foe: foe.status is None),
    "burning-jealousy": (BURNING_JEALOUSY, _raised, lambda foe: foe.status == "burn"),
    "alluring-voice": (ALLURING_VOICE, _raised, lambda foe: foe.confusion_left > 0),
}


@pytest.mark.parametrize("name", sorted(SECONDARIES))
@pytest.mark.parametrize("guard", [None, "shield-dust", "covert-cloak"])
def test_shield_dust_and_covert_cloak_keep_a_showdown_secondary_off(name, guard):
    move, prime, landed = SECONDARIES[name]
    user, foe, arena = duel()
    if guard == "shield-dust":
        foe.combatant = replace(foe.combatant, ability="shield-dust")
    elif guard == "covert-cloak":
        foe.item = "covert-cloak"
    if prime is not None:
        prime(foe)
    hit(user, foe, move, arena)
    assert landed(foe) is (guard is None)


@pytest.mark.parametrize("move, status", [(SMELLING_SALTS, "paralysis"), (WAKE_UP_SLAP, "sleep")])
def test_smelling_salts_and_wake_up_slap_cure_through_shield_dust(move, status):
    user, foe, arena = duel()
    foe.combatant = replace(foe.combatant, ability="shield-dust")
    foe.status, foe.sleep_left = status, 2
    hit(user, foe, move, arena)
    assert foe.status is None


def test_incinerate_and_smack_down_reach_a_covert_cloak_holder():
    user, foe, arena = duel()
    foe.item = "covert-cloak"
    foe.combatant = replace(foe.combatant, ability="shield-dust", types=("flying",))
    hit(user, foe, SMACK_DOWN, arena)
    assert "smack-down" in foe.volatiles
    foe.item = "sitrus-berry"
    hit(user, foe, INCINERATE, arena)
    assert foe.item is None


@pytest.mark.parametrize("move", [SMACK_DOWN, THOUSAND_ARROWS])
def test_smack_down_leaves_no_state_on_a_grounded_target_so_magnet_rise_still_works(move):
    user, foe, arena = duel()
    action = hit(user, foe, move, arena)
    assert "smack-down" not in foe.volatiles and action.changes == ()
    assert not resolve(foe, user, MAGNET_RISE, arena).failed and "magnet-rise" in foe.volatiles


@pytest.mark.parametrize("move", [SMACK_DOWN, THOUSAND_ARROWS])
@pytest.mark.parametrize("setup, grounded", [
    ("flying", True), ("levitate", True), ("magnet-rise", True), ("iron-ball-magnet-rise", True),
    ("iron-ball-flying", False), ("ingrain-flying", False), ("gravity-flying", False), ("air-balloon", False),
])
def test_smack_down_grounds_only_what_showdown_counts_as_airborne(move, setup, grounded):
    user, foe, arena = duel(foe_types=("flying",) if "flying" in setup else ("normal",))
    if setup == "levitate":
        foe.combatant = replace(foe.combatant, ability="levitate")
    if "magnet-rise" in setup:
        foe.volatiles["magnet-rise"] = 5
    if "iron-ball" in setup:
        foe.item = "iron-ball"
    if "ingrain" in setup:
        foe.volatiles["ingrain"] = True
    if "gravity" in setup:
        arena.gravity = 5
    if setup == "air-balloon":
        foe.item = "air-balloon"
    action = hit(user, foe, move, arena)
    assert ("smack-down" in foe.volatiles) is grounded
    assert ([change.kind for change in action.changes] == ["grounded"]) is grounded
    assert "magnet-rise" not in foe.volatiles or not grounded


def test_incinerate_burns_a_gem_as_well_as_a_berry():
    for item, burnt in (("fire-gem", True), ("normal-gem", True), ("sitrus-berry", True), ("leftovers", False)):
        user, foe, arena = duel()
        foe.item = item
        hit(user, foe, INCINERATE, arena)
        assert (foe.item is None) is burnt


def test_spectral_thief_steals_only_once_it_lands():
    shaky = replace(SPECTRAL_THIEF, accuracy=50)
    for lands in (False, True):
        user, foe, arena = duel(foe_types=("psychic",))
        foe.stages["attack"] = 2
        seed = first_seed(lambda seed: random.Random(seed).random() * 100 >= 50 if not lands else
                          random.Random(seed).random() * 100 < 50)
        action = hit(user, foe, shaky, arena, seed=seed)
        assert action.missed is not lands
        assert (user.stages["attack"], foe.stages["attack"]) == ((2, 0) if lands else (0, 2))


def test_syrup_bomb_drops_speed_three_times_while_its_user_stays_in():
    teams, _, foe = _syrup_duel()
    _upkeep(teams, 5)
    assert foe.stages["speed"] == -3 and "syrup-bomb" not in foe.volatiles


@pytest.mark.parametrize("leaves", ["switches-out", "faints"])
def test_syrup_bomb_ends_once_its_user_leaves(leaves):
    teams, user, foe = _syrup_duel()
    _upkeep(teams, 1)
    if leaves == "faints":
        user.hp = 0
    else:
        teams[0].bench_active()
        teams[0].send_next()
    _upkeep(teams, 3)
    assert foe.stages["speed"] == -1 and "syrup-bomb" not in foe.volatiles


def test_syrup_bomb_drop_counts_as_the_users_so_clear_body_stops_it():
    teams, _, foe = _syrup_duel(foe_ability="clear-body")
    _upkeep(teams, 3)
    assert foe.stages["speed"] == 0


def test_syrup_bomb_drop_counts_as_a_foes_so_mist_stops_it():
    teams, _, foe = _syrup_duel()
    foe.arena.sides[1]["mist"] = 5
    _upkeep(teams, 3)
    assert foe.stages["speed"] == 0


def _syrup_duel(foe_ability=None):
    arena = _Arena()
    teams = (_Team((mon("사용자", ("normal",)), mon("교대", ("normal",))), arena=arena),
             _Team((replace(mon("상대", ("normal",)), ability=foe_ability),), arena=arena, side=1))
    arena.teams = teams
    user, foe = teams[0].active, teams[1].active
    hit(user, foe, SYRUP_BOMB, arena)
    assert "syrup-bomb" in foe.volatiles
    return teams, user, foe


def _upkeep(teams, turns):
    for turn in range(1, turns + 1):
        battle._volatile_upkeep(turn, (teams[0].active, teams[1].active), [], random.Random(0))
