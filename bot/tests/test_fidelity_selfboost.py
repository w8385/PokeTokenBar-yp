from dataclasses import replace

import pytest
from attacks import duel
from status_moves import act, data_move, resolve

from ypoke import battle, battle_data, move_power, narration
from ypoke.battle import Change

STOMP, TACKLE, ROLLOUT, ICE_BALL = data_move(23), data_move(33), data_move(205), data_move(301)
MINIMIZE, DEFENSE_CURL, AUTOTOMIZE, GEOMANCY = data_move(107), data_move(111), data_move(475), data_move(601)
HEAVY_SLAM, LOW_KICK, PSYCH_UP, FOCUS_ENERGY = data_move(484), data_move(67), data_move(244), data_move(116)
STOCKPILE, SPIT_UP, SWALLOW, PROTECT = data_move(254), data_move(255), data_move(256), data_move(182)
CLANGOROUS_SOUL, BELLY_DRUM, FILLET_AWAY = data_move(775), data_move(187), data_move(868)
TAKE_HEART, SWORDS_DANCE, COURT_CHANGE, DOODLE = data_move(850), data_move(14), data_move(756), data_move(867)
SHOWDOWN_MINIMIZE = {"body-slam", "dragon-rush", "flying-press", "heat-crash", "heavy-slam", "malicious-moonsault",
                     "steamroller", "stomp", "supercell-slam"}


def test_the_minimize_flag_is_on_showdowns_nine_moves():
    flagged = {entry["slug"] for entry in battle_data.table("moves").values() if "minimize" in entry.get("flags", ())}
    assert flagged == SHOWDOWN_MINIMIZE


def test_a_minimized_target_takes_double_from_stomp_which_never_misses_it():
    user, foe, arena = duel()
    plain = battle._unrolled_damage(user, foe, STOMP, 1.0, None)
    assert not resolve(foe, user, MINIMIZE, arena).failed and "minimize" in foe.volatiles
    assert foe.stages["evasion"] == 2
    assert battle._unrolled_damage(user, foe, STOMP, 1.0, None) == 2 * plain
    assert not battle._aim(user, foe, STOMP, arena.weather).checks


def test_a_minimized_target_takes_the_usual_from_a_move_without_the_flag_which_can_miss_it():
    user, foe, arena = duel()
    plain = battle._unrolled_damage(user, foe, TACKLE, 1.0, None)
    resolve(foe, user, MINIMIZE, arena)
    assert battle._unrolled_damage(user, foe, TACKLE, 1.0, None) == plain
    assert battle._aim(user, foe, TACKLE, arena.weather).checks


def test_a_minimized_target_hidden_by_fly_still_dodges_stomp():
    user, foe, arena = duel()
    resolve(foe, user, MINIMIZE, arena)
    foe.volatiles["semi-invulnerable"] = data_move(19)
    assert resolve(user, foe, STOMP, arena).missed and foe.hp == foe.max_hp


def test_minimize_at_plus_six_evasion_still_minimizes_once():
    user, foe, arena = duel()
    user.stages["evasion"] = 6
    assert not resolve(user, foe, MINIMIZE, arena).failed and "minimize" in user.volatiles
    assert resolve(user, foe, MINIMIZE, arena).failed


@pytest.mark.parametrize("move", (ROLLOUT, ICE_BALL), ids=lambda move: move.name)
def test_defense_curl_doubles_rollout_and_ice_ball(move):
    user, foe, arena = duel()
    plain = move_power.power(move, user, foe, None, 1.0, 0)
    assert not resolve(user, foe, DEFENSE_CURL, arena).failed and "defense-curl" in user.volatiles
    assert move_power.power(move, user, foe, None, 1.0, 0) == 2 * plain == 60
    assert move_power.power(move, user, foe, None, 1.0, None) == 60


def test_without_defense_curl_rollout_keeps_its_power_and_leaving_drops_the_curl():
    user, foe, arena = duel()
    assert move_power.power(ROLLOUT, user, foe, None, 1.0, 0) == 30
    resolve(user, foe, DEFENSE_CURL, arena)
    user.leave()
    assert move_power.power(ROLLOUT, user, foe, None, 1.0, 0) == 30


def test_defense_curl_at_plus_six_defense_still_curls_once():
    user, foe, arena = duel()
    user.stages["defense"] = 6
    assert not resolve(user, foe, DEFENSE_CURL, arena).failed and "defense-curl" in user.volatiles
    assert resolve(user, foe, DEFENSE_CURL, arena).failed


def test_autotomize_cuts_a_hundred_kilograms_each_use_down_to_the_lightest():
    user, foe, arena = duel()
    user.combatant = replace(user.combatant, weight=2500)
    assert move_power.power(LOW_KICK, foe, user, None, 1.0, 0) == 120
    action = resolve(user, foe, AUTOTOMIZE, arena)
    assert battle.base_weight(user) == 1500 and Change(0, user.combatant.name, "autotomize") in action.changes
    assert move_power.power(LOW_KICK, foe, user, None, 1.0, 0) == 100
    resolve(user, foe, AUTOTOMIZE, arena)
    assert battle.base_weight(user) == 500
    action = resolve(user, foe, AUTOTOMIZE, arena)
    assert battle.base_weight(user) == battle.MIN_WEIGHT and not action.failed
    action = resolve(user, foe, AUTOTOMIZE, arena)
    assert battle.base_weight(user) == battle.MIN_WEIGHT and user.stages["speed"] == 6
    assert not any(change.kind == "autotomize" for change in action.changes)


def test_autotomize_is_narrated():
    assert narration._change_tag(Change(0, "P", "autotomize"), 0) == "자신 🪶몸이 가벼워졌다"


def test_autotomize_fails_at_plus_six_speed_and_keeps_the_weight_and_leaving_restores_it():
    user, foe, arena = duel()
    user.combatant = replace(user.combatant, weight=2500)
    resolve(user, foe, AUTOTOMIZE, arena)
    user.leave()
    assert battle.base_weight(user) == 2500
    user.stages["speed"] = 6
    assert resolve(user, foe, AUTOTOMIZE, arena).failed and battle.base_weight(user) == 2500


def test_autotomize_lightens_heavy_slams_user():
    user, foe, arena = duel()
    user.combatant = replace(user.combatant, weight=2000)
    foe.combatant = replace(foe.combatant, weight=500)
    assert move_power.power(HEAVY_SLAM, user, foe, None, 1.0, 0) == 100
    resolve(user, foe, AUTOTOMIZE, arena)
    assert move_power.power(HEAVY_SLAM, user, foe, None, 1.0, 0) == 60


def test_geomancy_charges_a_turn_then_raises_its_three_stats():
    user, foe, arena = duel()
    charging = act(user, foe, GEOMANCY, arena)
    assert charging.effect == "charge-turn" and not charging.changes
    assert (user.stages["special_attack"], user.stages["special_defense"], user.stages["speed"]) == (0, 0, 0)
    act(user, foe, GEOMANCY, arena, turn=2)
    assert (user.stages["special_attack"], user.stages["special_defense"], user.stages["speed"]) == (2, 2, 2)


def test_geomancy_with_a_power_herb_raises_at_once():
    user, foe, arena = duel()
    user.item = "power-herb"
    act(user, foe, GEOMANCY, arena)
    assert (user.stages["special_attack"], user.stages["special_defense"], user.stages["speed"]) == (2, 2, 2)
    assert user.item is None and "charge-turn" not in user.volatiles


def test_psych_up_copies_the_foes_focus_energy_and_stages_and_works_on_equal_stages():
    user, foe, arena = duel()
    assert not resolve(user, foe, PSYCH_UP, arena).failed
    resolve(foe, user, FOCUS_ENERGY, arena)
    foe.stages["attack"] = 2
    assert not resolve(user, foe, PSYCH_UP, arena).failed
    assert "focus-energy" in user.volatiles and user.stages["attack"] == 2


def test_psych_up_drops_the_users_own_focus_energy_when_the_foe_has_none():
    user, foe, arena = duel()
    resolve(user, foe, FOCUS_ENERGY, arena)
    assert "focus-energy" in user.volatiles
    assert not resolve(user, foe, PSYCH_UP, arena).failed
    assert "focus-energy" not in user.volatiles


def test_stockpile_at_plus_six_defense_still_stacks_and_gives_back_only_what_it_raised():
    user, foe, arena = duel()
    user.stages["defense"] = 6
    assert not resolve(user, foe, STOCKPILE, arena).failed
    assert user.memory["stockpile"] == 1 and user.stages["special_defense"] == 1
    user.hp -= 50
    used = resolve(user, foe, SWALLOW, arena)
    assert (user.stages["defense"], user.stages["special_defense"]) == (6, 0)
    assert [(change.kind, change.stages) for change in used.changes] == [("special_defense", -1)]


def test_stockpile_at_plus_six_on_both_defenses_still_stacks_to_three_then_fails():
    user, foe, arena = duel()
    user.stages["defense"] = user.stages["special_defense"] = 6
    for _ in range(3):
        assert not resolve(user, foe, STOCKPILE, arena).failed
    assert resolve(user, foe, STOCKPILE, arena).failed and user.memory["stockpile"] == 3
    used = resolve(user, foe, SWALLOW, arena)
    assert (user.stages["defense"], user.stages["special_defense"]) == (6, 6) and not used.changes


def test_the_ai_keeps_stockpiling_until_three_layers():
    user, foe, arena = duel()
    for _ in range(2):
        resolve(user, foe, STOCKPILE, arena)
        assert not user.danced
    resolve(user, foe, STOCKPILE, arena)
    assert user.danced


@pytest.mark.parametrize("blocked", ("protect", "ghost"))
def test_spit_up_spends_the_stockpile_when_it_is_blocked_or_the_target_is_immune(blocked):
    user, foe, arena = duel(foe_types=("ghost",) if blocked == "ghost" else ("normal",))
    for _ in range(2):
        resolve(user, foe, STOCKPILE, arena)
    if blocked == "protect":
        act(foe, user, PROTECT, arena)
    act(user, foe, SPIT_UP, arena)
    assert "stockpile" not in user.memory and foe.hp == foe.max_hp
    assert (user.stages["defense"], user.stages["special_defense"]) == (0, 0)


def test_spit_up_keeps_the_stockpile_when_its_user_cannot_act():
    user, foe, arena = duel()
    resolve(user, foe, STOCKPILE, arena)
    user.status, user.sleep_left = "sleep", 2
    assert act(user, foe, SPIT_UP, arena).blocked == "sleep"
    assert user.memory["stockpile"] == 1 and user.stages["defense"] == 1


@pytest.mark.parametrize(("move", "max_hp", "paid"), (
        (CLANGOROUS_SOUL, 150, 49), (CLANGOROUS_SOUL, 300, 99), (CLANGOROUS_SOUL, 167, 55),
        (BELLY_DRUM, 150, 75), (BELLY_DRUM, 151, 75), (FILLET_AWAY, 151, 75)))
def test_an_hp_cost_boost_pays_its_share_of_max_hp_rounded_down(move, max_hp, paid):
    used, user = _priced(move, max_hp, max_hp)
    assert not used.failed and user.hp == max_hp - paid


@pytest.mark.parametrize(("move", "max_hp", "fails_at"), (
        (CLANGOROUS_SOUL, 150, 49), (CLANGOROUS_SOUL, 300, 99), (BELLY_DRUM, 150, 75), (FILLET_AWAY, 151, 75)))
def test_an_hp_cost_boost_fails_at_or_below_its_share_and_works_just_above(move, max_hp, fails_at):
    assert _priced(move, max_hp, fails_at)[0].failed
    used, user = _priced(move, max_hp, fails_at + 1)
    assert not used.failed and user.hp < fails_at + 1


def test_clangorous_soul_never_misses_even_at_minus_six_accuracy():
    for seed in range(40):
        user, foe, arena = duel()
        user.stages["accuracy"] = -6
        assert not resolve(user, foe, CLANGOROUS_SOUL, arena, seed=seed).missed, seed


@pytest.mark.parametrize("move", (CLANGOROUS_SOUL, COURT_CHANGE), ids=lambda move: move.name)
def test_a_move_on_the_user_or_the_field_never_misses_a_foe_at_plus_six_evasion(move):
    for seed in range(40):
        user, foe, arena = duel()
        foe.stages["evasion"] = 6
        assert not resolve(user, foe, move, arena, seed=seed).missed, seed


def test_doodle_still_misses_a_foe_at_plus_six_evasion():
    misses = 0
    for seed in range(40):
        user, foe, arena = duel()
        foe.stages["evasion"] = 6
        misses += resolve(user, foe, DOODLE, arena, seed=seed).missed
    assert misses


def test_clangorous_soul_fails_without_paying_when_every_stat_is_at_plus_six():
    user, foe, arena = duel()
    for stat in ("attack", "defense", "special_attack", "special_defense", "speed"):
        user.stages[stat] = 6
    assert resolve(user, foe, CLANGOROUS_SOUL, arena).failed and user.hp == user.max_hp


def test_take_heart_at_plus_six_still_cures_its_users_status():
    user, foe, arena = duel()
    user.stages["special_attack"] = user.stages["special_defense"] = 6
    user.status = "burn"
    assert not resolve(user, foe, TAKE_HEART, arena).failed and user.status is None


def test_take_heart_at_plus_six_with_no_status_fails():
    user, foe, arena = duel()
    user.stages["special_attack"] = user.stages["special_defense"] = 6
    assert resolve(user, foe, TAKE_HEART, arena).failed


def test_swords_dance_still_fails_at_plus_six():
    user, foe, arena = duel()
    user.stages["attack"] = 6
    assert resolve(user, foe, SWORDS_DANCE, arena).failed


def _priced(move, max_hp, hp):
    user, foe, arena = duel()
    user.max_hp, user.hp = max_hp, hp
    return resolve(user, foe, move, arena), user
