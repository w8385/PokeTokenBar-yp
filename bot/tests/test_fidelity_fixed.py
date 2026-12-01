import random

import pytest
from attacks import attack, duel, first_seed
from status_moves import put, resolve
from test_battle import mon

from ypoke import battle, items, move_effects, moves, narration, pokeapi
from ypoke.battle import _Arena

NIGHT_SHADE, SEISMIC_TOSS, DRAGON_RAGE, SUPER_FANG = attack(101), attack(69), attack(82), attack(162)
RUINATION, NATURES_MADNESS, ENDEAVOR, FINAL_GAMBIT = attack(877), attack(717), attack(283), attack(515)
GUILLOTINE, HORN_DRILL, FISSURE, SHEER_COLD = attack(12), attack(32), attack(90), attack(329)
COUNTER, MIRROR_COAT, METAL_BURST, COMEUPPANCE = attack(68), attack(243), attack(368), attack(894)
TACKLE, SWIFT, SHADOW_BALL, DOUBLE_KICK, WATER_SHURIKEN = attack(33), attack(129), attack(247), attack(24), attack(594)
LANDS_AT_30 = first_seed(lambda seed: random.Random(seed).random() * 100 < 30)

SET_DAMAGE_OFF_NEUTRAL = [
    (NIGHT_SHADE, ("psychic",), None),
    (SEISMIC_TOSS, ("normal",), None),
    (DRAGON_RAGE, ("dragon",), None),
    (SUPER_FANG, ("rock",), None),
    (RUINATION, ("psychic",), None),
    (NATURES_MADNESS, ("dragon",), None),
    (ENDEAVOR, ("rock",), None),
    (FINAL_GAMBIT, ("normal",), None),
    (GUILLOTINE, ("rock",), None),
    (HORN_DRILL, ("steel",), None),
    (FISSURE, ("fire",), None),
    (SHEER_COLD, ("dragon",), None),
    (COUNTER, ("normal",), TACKLE),
    (MIRROR_COAT, ("fighting",), SWIFT),
    (METAL_BURST, ("rock",), TACKLE),
    (COMEUPPANCE, ("psychic",), TACKLE),
]


@pytest.mark.parametrize(("move", "foe_types", "taken"), SET_DAMAGE_OFF_NEUTRAL,
                         ids=lambda value: getattr(value, "name", None))
def test_a_set_damage_hit_logs_no_effectiveness_even_off_neutral(move, foe_types, taken):
    user, foe, arena = duel(foe_types=foe_types)
    assert battle._multiplier(move, foe) != 1
    if move is ENDEAVOR:
        user.hp = 10
    if taken is not None:
        resolve(foe, user, taken, arena, seed=1)
    action = resolve(user, foe, move, arena, seed=LANDS_AT_30)
    line = narration._action_line(action, "🔵")
    assert foe.hp < foe.max_hp and action.multiplier == 1
    assert "효과 굉장" not in line and "효과 별로" not in line


def test_an_attack_with_power_still_logs_its_effectiveness():
    user, foe, arena = duel(foe_types=("psychic",))
    assert resolve(user, foe, SHADOW_BALL, arena).multiplier == 2
    user, foe, arena = duel(foe_types=("normal",))
    assert resolve(user, foe, NIGHT_SHADE, arena).multiplier == 0


@pytest.mark.parametrize("item", [items.WEAKNESS_POLICY, "enigma-berry"])
def test_weakness_policy_and_enigma_berry_ignore_a_super_effective_set_damage_hit(item):
    user, foe, arena = _psychic_holding(item)
    resolve(user, foe, NIGHT_SHADE, arena)
    assert foe.item == item and foe.max_hp - foe.hp == 50 and not any(foe.stages.values())


def test_weakness_policy_and_enigma_berry_still_answer_a_super_effective_attack_with_power():
    user, foe, arena = _psychic_holding(items.WEAKNESS_POLICY)
    resolve(user, foe, SHADOW_BALL, arena)
    assert foe.item is None and foe.stages["attack"] == 2 and foe.stages["special_attack"] == 2
    user, foe, arena = _psychic_holding("enigma-berry")
    resolve(user, foe, SHADOW_BALL, arena)
    assert foe.item is None


@pytest.mark.parametrize(("move", "foe_move", "share"), [
    (COUNTER, DOUBLE_KICK, 200), (MIRROR_COAT, WATER_SHURIKEN, 200),
    (METAL_BURST, DOUBLE_KICK, 150), (COMEUPPANCE, DOUBLE_KICK, 150),
], ids=lambda value: getattr(value, "name", None))
def test_retaliation_answers_the_last_hit_of_a_multi_hit_attack_not_their_sum(move, foe_move, share, monkeypatch):
    landed = []
    lands = battle._lands
    monkeypatch.setattr(battle, "_lands", lambda *args: landed.append(lands(*args)) or landed[-1])
    user, foe, arena = duel(user_types=("water",), foe_types=("water",), hp=250)
    seed = first_seed(lambda seed: _hit_damages(foe, user, foe_move, arena, seed, landed) is not None)
    user.hp = user.max_hp
    damages = _hit_damages(foe, user, foe_move, arena, seed, landed)
    foe.hp = foe.max_hp
    resolve(user, foe, move, arena)
    assert foe.max_hp - foe.hp == damages[-1] * share // 100 != sum(damages) * share // 100


def test_retaliation_after_a_single_hit_returns_its_share_of_that_hit():
    user, foe, arena = duel()
    resolve(foe, user, TACKLE, arena, seed=1)
    taken = user.max_hp - user.hp
    resolve(user, foe, COUNTER, arena)
    assert foe.max_hp - foe.hp == 2 * taken


def test_parental_bond_halves_ruination_again_on_its_second_hit():
    user, foe, arena = _parental_bond()
    foe.hp = 100
    action = resolve(user, foe, RUINATION, arena, seed=LANDS_AT_30)
    assert action.hits == 2 and foe.hp == 25


def test_parental_bond_repeats_a_set_amount_on_both_hits():
    for move, dealt in ((SEISMIC_TOSS, 100), (DRAGON_RAGE, 80)):
        user, foe, arena = _parental_bond()
        action = resolve(user, foe, move, arena)
        assert action.hits == 2 and foe.max_hp - foe.hp == dealt, move.name


def test_parental_bond_leaves_endeavor_and_final_gambit_at_one_hit():
    user, foe, arena = _parental_bond()
    user.hp = 7
    action = resolve(user, foe, ENDEAVOR, arena)
    assert action.hits == 1 and foe.hp == 7
    user, foe, arena = _parental_bond()
    user.hp = 40
    action = resolve(user, foe, FINAL_GAMBIT, arena)
    assert action.hits == 1 and foe.max_hp - foe.hp == 40 and user.hp == 0


@pytest.mark.parametrize("move_id", [153, 120, 802, 205, 301])
def test_parental_bond_leaves_self_ko_and_rollout_moves_at_one_hit(move_id):
    user, foe, arena = _parental_bond(foe_hp=900)
    action = resolve(user, foe, attack(move_id), arena)
    assert action.hits == 1 and foe.hp > 0


def test_parental_bond_still_hits_an_ordinary_attack_twice():
    user, foe, arena = _parental_bond(foe_hp=900)
    assert resolve(user, foe, TACKLE, arena).hits == 2


@pytest.mark.parametrize("move_id", [877, 894])
def test_ruination_and_comeuppance_show_no_power_and_are_still_offered_as_attacks(move_id):
    assert pokeapi.data_move(move_id)["power"] == 0
    assert pokeapi.move_from(_pokeapi_body(move_id, power=1))["power"] == 0
    assert move_effects.attacks(move_id, 0, "special")
    assert moves._move(pokeapi.data_move(move_id)).damaging


def test_an_attack_with_power_keeps_the_power_pokeapi_gives():
    assert pokeapi.move_from(_pokeapi_body(247, power=80))["power"] == 80


def _pokeapi_body(move_id, power):
    entry = pokeapi.battle_data.table("moves")[str(move_id)]
    return {
        "id": move_id, "name": entry["slug"], "names": [{"language": {"name": "en"}, "name": entry["names"]["en"]}],
        "type": {"name": entry["type"]}, "damage_class": {"name": entry["class"]}, "power": power,
        "accuracy": entry["accuracy"], "priority": entry["priority"], "pp": entry["pp"], "meta": None,
        "stat_changes": [],
    }


def _psychic_holding(item):
    arena = _Arena()
    user = put(mon("사용자", ("ghost",)), arena)
    foe = put(mon("상대", ("psychic",), hp=250), arena, 1, item=item)
    return user, foe, arena


def _parental_bond(foe_hp=200):
    arena = _Arena()
    user = put(mon("사용자", ("normal",)), arena, ability="parental-bond")
    foe = put(mon("상대", ("normal",), hp=foe_hp), arena, 1)
    return user, foe, arena


def _hit_damages(attacker, target, move, arena, seed, landed):
    """The damage of each hit when `move` lands two or more different hits on `target`, else None."""
    target.hp = target.max_hp
    landed.clear()
    resolve(attacker, target, move, arena, seed=seed)
    damages = [hit.damage for hit in landed]
    return damages if len(damages) >= 2 and len(set(damages)) > 1 else None
