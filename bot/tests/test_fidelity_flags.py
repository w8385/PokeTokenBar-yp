"""Showdown's move flags decide what a guard on the target does to a move: `protect` (the Protect family and Quick
Guard), `bypasssub` (Substitute), `reflectable` (Magic Coat and Magic Bounce), `snatch` (Snatch) and `powder` (Grass
types, Overcoat, Safety Goggles). Values are pinned to Showdown at `SHOWDOWN_COMMIT`."""

import pytest
from status_moves import data_move, put, resolve
from test_battle import mon

from ypoke import battle_data
from ypoke.battle import _Arena

PROTECT, MAGIC_COAT, SNATCH, SUBSTITUTE = data_move(182), data_move(277), data_move(289), data_move(164)
QUICK_GUARD, BURNING_BULWARK, BANEFUL_BUNKER = data_move(501), data_move(908), data_move(661)
TACKLE, QUICK_ATTACK, GROWL, SWORDS_DANCE = data_move(33), data_move(98), data_move(45), data_move(14)
CONFIDE, PLAY_NICE, TEARFUL_LOOK, DECORATE = data_move(590), data_move(589), data_move(715), data_move(777)
POWER_SWAP, GUARD_SWAP, HEART_SWAP = data_move(384), data_move(385), data_move(391)
GUARD_SPLIT, POWER_SPLIT, SPEED_SWAP = data_move(470), data_move(471), data_move(683)
ACUPRESSURE, POWER_TRICK, ROTOTILLER, FLOWER_SHIELD = data_move(367), data_move(379), data_move(563), data_move(579)
PAIN_SPLIT, LOCK_ON, MEMENTO, STEALTH_ROCK = data_move(220), data_move(199), data_move(262), data_move(446)
COTTON_SPORE, TAUNT, LIGHT_SCREEN = data_move(178), data_move(269), data_move(113)


def facing(user_types=("normal",), foe_types=("normal",), foe_ability=None, foe_item=None, **user_stats):
    arena = _Arena()
    user = put(mon("사용자", user_types, **user_stats), arena)
    foe = put(mon("상대", foe_types, attack=150, defense=40, special_attack=40, special_defense=150, speed=30),
              arena, 1, item=foe_item, ability=foe_ability)
    return user, foe, arena


def guarded(guard, **kwargs):
    """The user, and a foe that used `guard` this turn before the user moves."""
    user, foe, arena = facing(**kwargs)
    assert not resolve(foe, user, guard, arena).failed
    return user, foe, arena


def test_the_flags_come_from_showdown():
    flags = {int(move_id): set(entry.get("flags", ())) for move_id, entry in battle_data.table("moves").items()}
    assert {"protect", "mirror", "metronome"} <= flags[33] and "bypasssub" not in flags[33]
    assert "protect" not in flags[590] and {"sound", "bypasssub", "reflectable"} <= flags[590]
    assert "protect" not in flags[589] and {"bypasssub", "reflectable"} <= flags[589]
    assert "protect" not in flags[715] and "bypasssub" not in flags[715]
    assert {"protect", "bypasssub"} <= flags[384] and {"protect"} <= flags[470] and "bypasssub" not in flags[470]
    assert "snatch" in flags[379] and not {"snatch"} & (flags[367] | flags[563] | flags[579])
    assert "reflectable" not in flags[220] | flags[199] | flags[262] and "reflectable" in flags[446]
    assert "powder" in flags[178] and "nosleeptalk" in flags[76] and "failmimic" in flags[166]


@pytest.mark.parametrize("move", [CONFIDE, PLAY_NICE, TEARFUL_LOOK])
def test_protect_does_not_stop_the_attack_drops_showdown_leaves_unflagged(move):
    user, foe, arena = guarded(PROTECT)
    action = resolve(user, foe, move, arena)
    assert action.blocked == "" and foe.stages["special_attack" if move is CONFIDE else "attack"] == -1


def test_protect_still_stops_a_flagged_status_move_and_an_attack():
    user, foe, arena = guarded(PROTECT)
    assert resolve(user, foe, GROWL, arena).blocked == "protect" and foe.stages["attack"] == 0
    assert resolve(user, foe, TACKLE, arena).blocked == "protect" and foe.hp == foe.max_hp


def test_protect_leaves_decorate_and_magic_coat_does_not_bounce_it():
    for guard in (PROTECT, MAGIC_COAT):
        user, foe, arena = guarded(guard)
        assert resolve(user, foe, DECORATE, arena).blocked == ""
        assert (foe.stages["attack"], foe.stages["special_attack"], user.stages["attack"]) == (2, 2, 0)


@pytest.mark.parametrize("move", [POWER_SWAP, GUARD_SWAP, HEART_SWAP, GUARD_SPLIT, POWER_SPLIT, SPEED_SWAP])
def test_protect_stops_the_swap_and_split_moves(move):
    user, foe, arena = guarded(PROTECT)
    user.stages.update(attack=2, defense=2)
    before = (dict(user.stages), dict(foe.stages), dict(user.stats), dict(foe.stats))
    assert resolve(user, foe, move, arena).blocked == "protect"
    assert (dict(user.stages), dict(foe.stages), dict(user.stats), dict(foe.stats)) == before


@pytest.mark.parametrize(("move", "stat", "moved"), [
    (POWER_SWAP, "attack", 0), (GUARD_SWAP, "defense", 0), (HEART_SWAP, "attack", 0)])
def test_without_protect_the_swaps_work(move, stat, moved):
    user, foe, arena = facing()
    user.stages.update(attack=2, defense=2)
    assert resolve(user, foe, move, arena).blocked == ""
    assert user.stages[stat] == moved and foe.stages[stat] == 2


@pytest.mark.parametrize(("move", "blocked"), [(GUARD_SPLIT, "substitute"), (POWER_SPLIT, "substitute"),
                                                (GUARD_SWAP, ""), (SPEED_SWAP, ""), (PLAY_NICE, ""),
                                                (TEARFUL_LOOK, "substitute"), (TAUNT, ""), (GROWL, "")])
def test_a_substitute_stops_a_move_unless_showdown_flags_it_bypasssub(move, blocked):
    user, foe, arena = guarded(SUBSTITUTE)
    foe.stages["defense"] = 2
    assert resolve(user, foe, move, arena).blocked == blocked


def test_guard_split_averages_the_defenses_without_a_substitute():
    user, foe, arena = facing(defense=100, special_defense=60)
    defense, special_defense = user.stat("defense"), user.stat("special_defense")
    foe_defense, foe_special_defense = foe.stat("defense"), foe.stat("special_defense")
    assert resolve(user, foe, GUARD_SPLIT, arena).blocked == ""
    assert user.stat("defense") == foe.stat("defense") == (defense + foe_defense) // 2
    assert user.stat("special_defense") == foe.stat("special_defense") == (special_defense + foe_special_defense) // 2


@pytest.mark.parametrize("move", [ACUPRESSURE, ROTOTILLER, FLOWER_SHIELD])
def test_snatch_does_not_take_a_move_showdown_leaves_unflagged(move):
    user, foe, arena = guarded(SNATCH, user_types=("grass",), foe_types=("grass",))
    assert resolve(user, foe, move, arena).blocked == ""


@pytest.mark.parametrize("move", [POWER_TRICK, SWORDS_DANCE, LIGHT_SCREEN])
def test_snatch_takes_a_snatch_flagged_move(move):
    user, foe, arena = guarded(SNATCH)
    action = resolve(user, foe, move, arena)
    assert action.blocked == "snatch" and not action.failed


def test_a_snatched_power_trick_swaps_the_snatchers_stats():
    user, foe, arena = guarded(SNATCH)
    attack, defense = foe.stat("attack"), foe.stat("defense")
    resolve(user, foe, POWER_TRICK, arena)
    assert (foe.stat("attack"), foe.stat("defense")) == (defense, attack)


@pytest.mark.parametrize("move", [PAIN_SPLIT, LOCK_ON, MEMENTO])
def test_magic_coat_does_not_bounce_a_move_showdown_leaves_unreflectable(move):
    user, foe, arena = guarded(MAGIC_COAT)
    user.hp = user.max_hp // 4
    assert resolve(user, foe, move, arena).blocked == ""


def test_pain_split_through_magic_coat_shares_the_hp():
    user, foe, arena = guarded(MAGIC_COAT)
    user.hp = 50
    total = user.hp + foe.hp
    resolve(user, foe, PAIN_SPLIT, arena)
    assert user.hp == min(user.max_hp, total // 2) and foe.hp == min(foe.max_hp, total // 2)


@pytest.mark.parametrize(("guard", "ability", "by"), [(MAGIC_COAT, None, "magic-coat"),
                                                      (None, "magic-bounce", "magic-bounce")])
def test_magic_coat_and_magic_bounce_bounce_stealth_rock_and_growl(guard, ability, by):
    user, foe, arena = guarded(guard) if guard else facing(foe_ability=ability)
    assert resolve(user, foe, STEALTH_ROCK, arena).blocked == by
    assert "stealth-rock" in arena.hazards[0] and "stealth-rock" not in arena.hazards[1]
    assert resolve(user, foe, GROWL, arena).blocked == by and user.stages["attack"] == -1


@pytest.mark.parametrize(("foe_types", "foe_ability", "foe_item", "blocked"), [
    (("grass",), None, None, ""), (("normal",), "overcoat", None, "overcoat"),
    (("normal",), None, "safety-goggles", "safety-goggles")])
def test_cotton_spore_is_a_powder(foe_types, foe_ability, foe_item, blocked):
    user, foe, arena = facing(foe_types=foe_types, foe_ability=foe_ability, foe_item=foe_item)
    action = resolve(user, foe, COTTON_SPORE, arena)
    assert action.failed and action.blocked == blocked and foe.stages["speed"] == 0


def test_cotton_spore_drops_a_non_grass_foe_two_speed_stages():
    user, foe, arena = facing()
    assert not resolve(user, foe, COTTON_SPORE, arena).failed and foe.stages["speed"] == -2


def test_burning_bulwark_never_misses_though_pokeapi_gives_it_accuracy_0():
    assert BURNING_BULWARK.accuracy == 0
    for seed in range(20):
        user, foe, arena = facing()
        assert resolve(foe, user, BURNING_BULWARK, arena, seed=seed).effect == "burning-bulwark"


def test_burning_bulwark_stops_attacks_only():
    user, foe, arena = guarded(BURNING_BULWARK)
    assert resolve(user, foe, GROWL, arena).blocked == "" and foe.stages["attack"] == -1
    assert resolve(user, foe, TACKLE, arena).blocked == "burning-bulwark" and foe.hp == foe.max_hp
    assert user.status == "burn"


def test_baneful_bunker_still_stops_status_moves():
    user, foe, arena = guarded(BANEFUL_BUNKER)
    assert resolve(user, foe, GROWL, arena).blocked == "baneful-bunker" and foe.stages["attack"] == 0


def test_quick_guard_stops_a_protect_flagged_priority_move():
    user, foe, arena = guarded(QUICK_GUARD)
    assert resolve(user, foe, QUICK_ATTACK, arena).blocked == "quick-guard"
    assert resolve(user, foe, TACKLE, arena).blocked == ""
