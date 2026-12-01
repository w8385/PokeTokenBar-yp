import pytest
from attacks import attack
from status_moves import put, weather
from test_attack_delayed_hit import _upkeep
from test_attack_two_turn import act, armed
from test_battle import TACKLE, mon

from ypoke import battle, battle_data
from ypoke.battle import Action, _Arena

SOLAR_BEAM, SKULL_BASH, FLY, DIG = attack(76), attack(130), attack(19), attack(91)
FUTURE_SIGHT, DOOM_DESIRE, HYPER_BEAM = attack(248), attack(353), attack(63)
EXPLOSION, ROLLOUT, ENDEAVOR = attack(153), attack(205), attack(283)
CHARGED_KEYS = ("charge-turn", "semi-invulnerable")


@pytest.mark.parametrize("move", [SOLAR_BEAM, SKULL_BASH, FLY, DIG], ids=lambda move: move.name)
def test_parental_bond_hits_a_charge_move_once_on_its_release_turn(move):
    user, foe, arena = _parental_bond()
    armed(user, move)
    assert act(user, foe, arena).defender_hp == 100
    released = act(user, foe, arena, turn=2)
    assert released.move == move.name and released.hits == 1 and foe.hp < foe.max_hp


def test_parental_bond_hits_solar_beam_once_when_sun_skips_the_charge():
    user, foe, arena = _parental_bond()
    armed(user, SOLAR_BEAM)
    action = act(user, foe, arena, sky=weather("sun"))
    assert not action.effect and action.hits == 1


def test_parental_bond_hits_solar_beam_once_when_power_herb_skips_the_charge():
    user, foe, arena = _parental_bond(item="power-herb")
    armed(user, SOLAR_BEAM)
    action = act(user, foe, arena)
    assert user.item is None and not action.effect and action.hits == 1


@pytest.mark.parametrize("move", [FUTURE_SIGHT, DOOM_DESIRE], ids=lambda move: move.name)
def test_parental_bond_hits_a_future_move_once_when_it_lands(move):
    user, foe, arena = _parental_bond()
    armed(user, move)
    assert act(user, foe, arena).effect == "delayed-hit"
    assert [_upkeep(user, foe, turn) for turn in (1, 2)] == [[], []]
    landed = [event for event in _upkeep(user, foe, 3) if isinstance(event, Action)]
    assert [(event.move, event.hits) for event in landed] == [(move.name, 1)] and foe.hp < foe.max_hp


def test_parental_bond_still_hits_a_recharge_move_twice():
    user, foe, arena = _parental_bond()
    armed(user, HYPER_BEAM)
    assert act(user, foe, arena).hits == 2


def test_parental_bond_scores_charge_future_and_noparentalbond_moves_at_one_hit_and_others_at_two():
    user, _, _ = _parental_bond()
    one_hit = (SOLAR_BEAM, FLY, FUTURE_SIGHT, EXPLOSION, ROLLOUT, ENDEAVOR)
    assert [battle._expected_hits(move, user, 100) for move in one_hit] == [1] * len(one_hit)
    assert battle._expected_hits(TACKLE, user, 100) == battle._expected_hits(HYPER_BEAM, user, 100) > 1


def test_every_damaging_charge_and_delayed_move_carries_its_showdown_flag():
    for move_id, entry in battle_data.table("moves").items():
        keys = set(battle_data.keys(entry))
        if entry["class"] != "status" and keys & set(CHARGED_KEYS):
            assert "charge" in entry.get("flags", ()), entry["slug"]
        if "delayed-hit" in keys:
            assert "futuremove" in entry.get("flags", ()), entry["slug"]


def _parental_bond(item=None):
    arena = _Arena()
    user = put(mon("사용자", ("normal",)), arena, item=item, ability="parental-bond")
    foe = put(mon("상대", ("normal",), hp=900), arena, 1)
    return user, foe, arena
