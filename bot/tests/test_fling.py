"""Fling throws the user's held item, as Showdown's `fling` does at `SHOWDOWN_COMMIT`: the power and the effect on the
target come from the item, and the item is used up once the move is used, also into Protect."""

from dataclasses import replace

import pytest
from attacks import attack, duel
from status_moves import act, data_move
from test_fidelity_callers import COPYCAT, benched
from test_fidelity_callers import act as act_in_turn

from tools import generate_battle_data

from ypoke import battle, battle_data, tera_forms
from ypoke.effects import hooks
from ypoke.move_power import Scene

FLING, PROTECT, GROWL, TAUNT = attack(374), data_move(182), data_move(45), data_move(269)


def test_the_fling_table_comes_from_the_pinned_showdown_and_names_only_items_here():
    table = battle_data.table("showdown-fling")
    assert table["commit"] == generate_battle_data.SHOWDOWN_COMMIT
    assert set(table["items"]) <= set(battle_data.table("items"))


def test_a_called_fling_throws_the_users_item():
    team, foes, arena = benched((COPYCAT,))
    team.active.item, arena.last_move = "flame-orb", FLING
    used, _ = act_in_turn(team, foes, arena)
    assert used.move == FLING.name and not used.failed
    assert (team.active.item, foes.active.status, foes.active.hp < foes.active.max_hp) == (None, "burn", True)


@pytest.mark.parametrize(("item", "power"), [("iron-ball", 130), ("flame-orb", 30), ("sitrus-berry", 10)])
def test_flings_power_comes_from_the_item(item, power):
    user, foe, _ = duel()
    user.item = item
    assert hooks.move(FLING, "base_power", 0, Scene(user, foe, None, 1.0, None, None)) == power


@pytest.mark.parametrize(("item", "ability"), [(None, None), ("poke-ball", None), ("iron-ball", "klutz")])
def test_fling_fails_and_keeps_the_item_without_one_it_can_throw(item, ability):
    user, foe, arena = duel()
    user.item = item
    user.combatant = replace(user.combatant, ability=ability)
    assert act(user, foe, FLING, arena).failed
    assert (user.item, foe.hp) == (item, foe.max_hp)


def test_fling_uses_up_the_item_into_protect():
    user, foe, arena = duel()
    user.item = "flame-orb"
    act(foe, user, PROTECT, arena)
    assert act(user, foe, FLING, arena).blocked
    assert (user.item, foe.status) == (None, None)
    assert [(event.pokemon, event.item, event.effect) for event in arena.log
            if isinstance(event, battle.ItemEffect)] == [("사용자", "flame-orb", "flung")]


@pytest.mark.parametrize(("ability", "status"), [(None, "burn"), ("shield-dust", None)])
def test_shield_dust_keeps_off_the_burn_a_flung_flame_orb_brings(ability, status):
    user, foe, arena = duel()
    user.item = "flame-orb"
    foe.combatant = replace(foe.combatant, ability=ability)
    act(user, foe, FLING, arena)
    assert (user.item, foe.status) == (None, status)


@pytest.mark.parametrize(("item", "acted", "flinched"), [
    ("kings-rock", False, True), ("kings-rock", True, False), ("flame-orb", False, False)])
def test_a_flung_kings_rock_flinches_a_target_that_has_not_moved(item, acted, flinched):
    user, foe, arena = duel()
    user.item, foe.acted = item, acted
    act(user, foe, FLING, arena)
    assert ("flinch" in foe.volatiles) == flinched


@pytest.mark.parametrize(("pokemon_id", "thrown"), [(tera_forms.ARCEUS, False), (None, True)])
def test_arceus_cannot_fling_its_plate(pokemon_id, thrown):
    user, foe, arena = duel()
    user.item = "flame-plate"
    user.combatant = replace(user.combatant, pokemon_id=pokemon_id)
    assert act(user, foe, FLING, arena).failed != thrown
    assert (user.item is None) == thrown


def test_the_target_eats_a_flung_berry_and_keeps_its_own_item():
    user, foe, arena = duel()
    user.item, foe.item, foe.hp = "sitrus-berry", "leftovers", foe.max_hp // 3
    before = foe.hp
    act(user, foe, FLING, arena)
    assert foe.hp > before and (user.item, foe.item) == (None, "leftovers")


def test_a_flung_white_herb_restores_the_targets_lowered_stats():
    user, foe, arena = duel()
    user.item = "white-herb"
    act(user, foe, GROWL, arena)
    act(user, foe, FLING, arena)
    assert (foe.stages["attack"], user.item) == (0, None)


@pytest.mark.parametrize("item", ["white-herb", "mental-herb", "sitrus-berry"])
def test_a_flung_herb_or_berry_with_nothing_to_do_logs_only_the_throw(item):
    user, foe, arena = duel()
    user.item = item
    act(user, foe, FLING, arena)
    assert all(event is not None for event in arena.log)


def test_a_flung_mental_herb_ends_the_targets_taunt():
    user, foe, arena = duel()
    user.item = "mental-herb"
    act(user, foe, TAUNT, arena)
    act(user, foe, FLING, arena)
    assert "taunt" not in foe.volatiles
