"""A Trace gained mid-battle and Klutz's spared items against Pokémon Showdown at `SHOWDOWN_COMMIT`. Each expected
outcome was read from a Showdown run of the same case at seed [1, 2, 3, 4]."""

import pytest
from status_moves import resolve
from test_ability_contact import MISSES, struck
from test_fidelity_changers import CONTACT, GASTRO_ACID, SKILL_SWAP, fighters

POWER_ITEMS = ["macho-brace", "power-anklet", "power-band", "power-belt", "power-bracer", "power-lens", "power-weight"]


@pytest.mark.parametrize("mine, theirs", [("blaze", "trace"), ("trace", "blaze")])
def test_skill_swap_starts_the_trace_it_hands_over_which_copies_the_ability_it_gave(mine, theirs):
    user, foe, arena = fighters(mine, theirs)
    assert resolve(user, foe, SKILL_SWAP, arena).effect == "skill-swap"
    assert (user.ability, foe.ability) == ("blaze", "blaze")


def test_a_trace_gained_by_skill_swap_copies_nothing_from_an_untraceable_ability():
    user, foe, arena = fighters("forecast", "trace")
    resolve(user, foe, SKILL_SWAP, arena)
    assert (user.ability, foe.ability) == ("trace", "forecast")


def test_wandering_spirit_starts_the_trace_it_takes_which_copies_wandering_spirit_back():
    _, user, foe = struck(CONTACT, "wandering-spirit", "trace", MISSES)
    assert (user.combatant.ability, foe.combatant.ability) == ("wandering-spirit", "wandering-spirit")


@pytest.mark.parametrize("move", [SKILL_SWAP, GASTRO_ACID])
def test_an_ability_shield_keeps_a_klutz_holders_ability(move):
    user, foe, arena = fighters("blaze", "klutz")
    foe.item = "ability-shield"
    assert resolve(user, foe, move, arena).failed
    assert (user.ability, foe.ability) == ("blaze", "klutz")


def speed(ability, item, idle=None):
    user, _, arena = fighters(ability)
    user.item = item
    if idle == "magic-room":
        arena.rooms[idle] = 3
    if idle == "embargo":
        user.volatiles[idle] = 5
    return user.stat("speed")


@pytest.mark.parametrize("item", POWER_ITEMS)
def test_klutz_leaves_the_power_items_halving_speed(item):
    assert speed("klutz", item) == speed("klutz", None) / 2


def test_klutz_idles_an_iron_ball():
    assert speed("klutz", "iron-ball") == speed("klutz", None)


@pytest.mark.parametrize("idle", ["magic-room", "embargo"])
def test_magic_room_and_embargo_still_idle_a_klutz_holders_power_item(idle):
    assert speed("klutz", "power-weight", idle) == speed("klutz", None)
