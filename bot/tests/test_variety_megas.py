from dataclasses import replace

import pytest
from test_champion_items import FakePokeAPI, mon, sides

from ypoke import battle, foe_items, move_power, pokeapi
from ypoke.battle import BaseStats, FormShift, MegaEvolution, _Arena, _Fighter, _Team, simulate
from ypoke.combatants import combatant
from ypoke.effects import hooks
from ypoke.mega_stones import HOLDERS, MEGA_STONES, bound, mega_form_id

PLAIN = {"hp": 80, "attack": 80, "defense": 80, "special_attack": 80, "special_defense": 80, "speed": 80}
COMPLETE = {"hp": 216, "attack": 100, "defense": 121, "special_attack": 91, "special_defense": 95, "speed": 85}
MEGA = {"hp": 216, "attack": 70, "defense": 91, "special_attack": 216, "special_defense": 85, "speed": 100}
FORMS = {
    718: ("지가르데", ["dragon", "ground"], PLAIN, None),
    10120: ("지가르데", ["dragon", "ground"], COMPLETE, None),
    10301: ("지가르데", ["dragon", "ground"], MEGA, "aura-break"),
    10155: ("네크로즈마", ["psychic", "steel"], PLAIN, None),
    10156: ("네크로즈마", ["psychic", "ghost"], PLAIN, None),
    10157: ("네크로즈마", ["psychic", "dragon"], MEGA, "neuroforce"),
    678: ("냐오닉스", ["psychic"], PLAIN, None),
    10025: ("냐오닉스", ["psychic"], PLAIN, None),
    10314: ("냐오닉스", ["psychic"], MEGA, "trace"),
    10326: ("냐오닉스", ["psychic"], MEGA, "trace"),
}
# Showdown gen9 items.ts `megaStone` / `canUltraBurst`, as PokéAPI `/pokemon` ids.
SHOWDOWN_HOLDERS = {
    "meowsticite": {678: 10314, 10025: 10326},
    "tatsugirinite": {978: 10322, 10258: 10323, 10259: 10324},
    "magearnite": {801: 10317, 10147: 10318},
    "floettite": {10061: 10296},
    "zygardite": {10120: 10301},
    "ultranecrozium-z": {10155: 10157, 10156: 10157},
}


@pytest.mark.parametrize(("item", "holders"), SHOWDOWN_HOLDERS.items())
def test_each_variety_megas_into_its_own_showdown_form(item, holders):
    assert HOLDERS[item] == holders
    for holder, form in holders.items():
        assert mega_form_id(item, holder) == form


@pytest.mark.parametrize(("item", "pokemon_id"), [
    ("floettite", 670), ("zygardite", 718), ("zygardite", 10118), ("zygardite", 10119), ("zygardite", 10181),
    ("ultranecrozium-z", 800), ("meowsticite", 10326), ("meowsticite", 801), ("tatsugirinite", 10025),
])
def test_a_variety_showdown_does_not_list_cannot_use_the_stone(item, pokemon_id):
    assert mega_form_id(item, pokemon_id) is None


def test_every_other_stone_still_megas_its_own_species_only():
    plain = {item: entry for item, entry in MEGA_STONES.items() if item not in SHOWDOWN_HOLDERS}
    assert len(plain) == 87
    for item, (species, form) in plain.items():
        assert HOLDERS[item] == {species: form}


@pytest.mark.parametrize(("pokemon_id", "kind"), [(10155, "ultra"), (10156, "ultra"), (800, None)])
def test_only_dusk_mane_and_dawn_wings_ultra_burst(pokemon_id, kind):
    mega = member(pokemon_id, "ultranecrozium-z").mega
    assert (mega.kind if mega else None) == kind
    assert foe_items.fires("ultranecrozium-z", foe_items.Holder(pokemon_id, ("psychic",), PLAIN, (), False)) == bool(kind)


@pytest.mark.parametrize(("pokemon_id", "form_id"), [(10025, 10326), (678, 10314)])
def test_female_meowstic_megas_into_the_female_mega(pokemon_id, form_id):
    assert member(pokemon_id, "meowsticite").mega.form_id == form_id


@pytest.mark.parametrize(("item", "pokemon_id", "kept"), [
    ("zygardite", 718, True), ("zygardite", 10120, True), ("zygardite", 10301, True), ("zygardite", 25, False),
    ("meowsticite", 10025, True), ("floettite", 670, True), ("ultranecrozium-z", 800, True),
    ("ultranecrozium-z", 25, True), ("red-orb", 383, True), ("red-orb", 25, False), ("leftovers", 718, False),
])
def test_knock_off_leaves_a_stone_on_every_forme_of_its_species(item, pokemon_id, kept):
    assert bound(item, pokemon_id) == kept
    fighter = _Fighter.enter(replace(mon("보유자", item=item), pokemon_id=pokemon_id))
    assert move_power.holds_removable_item(fighter) == (not kept)


@pytest.mark.parametrize(("ability", "item", "megas"), [
    ("power-construct", "zygardite", True), ("power-construct", "leftovers", False), ("aura-break", "zygardite", False),
])
def test_zygarde_megas_only_once_power_construct_made_it_complete(ability, item, megas):
    team = team_of(member(718, item, ability=ability))
    assert not battle._mega_ready(team, at_entry=False)
    team.active.hp = team.active.max_hp // 2
    hooks.ability(team.active, "end_of_turn", team.active, 0, 1, None)
    assert battle._mega_ready(team, at_entry=False) == megas
    team.active.leave()
    assert battle._mega_ready(team, at_entry=False) == megas


def test_complete_zygarde_megas_at_the_start_of_the_next_turn():
    holder = replace(member(718, "zygardite", ability="power-construct"), moves=mon("x").moves)
    foe = replace(mon("상대", speed=200), base=BaseStats(255, 255, 255, 255, 255, 200))
    for seed in range(20):
        events = simulate(sides((holder,), (foe,), 0), seed=seed).events
        shifts = [event.turn for event in events if isinstance(event, FormShift) and event.kind == "complete"]
        if shifts:
            megas = [(event.turn, event.form_id) for event in events if isinstance(event, MegaEvolution)]
            assert megas == [(shifts[0] + 1, 10301)]
            return
    pytest.fail("no seed brought Zygarde to half HP")


def test_a_base_zygarde_with_zygardite_does_not_mega_at_the_start():
    events = simulate(sides((member(718, "zygardite", ability="aura-break"),), (mon("상대"),), 0), seed=1).events
    assert not any(isinstance(event, MegaEvolution) for event in events)


@pytest.mark.parametrize(("ability", "fetched"), [("power-construct", True), ("aura-break", False)])
def test_the_complete_forms_mega_is_fetched_ahead(ability, fetched):
    upload = {"pokemon_id": 718, "held_item": "zygardite", "ability": ability}
    assert (("mega", 10301) in pokeapi._forms_of(upload)) == fetched


def member(pokemon_id, item, **extra):
    upload = {"pokemon_id": pokemon_id, "level": 50, "ivs": {}, "shiny": False, "moves": [], "held_item": item, **extra}
    return combatant(FormsAPI(), upload)


def team_of(holder):
    arena = _Arena()
    teams = (_Team((holder,), arena=arena), _Team((mon("상대"),), arena=arena, side=1))
    arena.teams = teams
    return teams[0]


class FormsAPI(FakePokeAPI):
    def mega_form(self, pokemon_id):
        ability = FORMS[pokemon_id][3]
        return {**self.pokemon(pokemon_id), "ability": ability, "ability_id": ability}

    def pokemon(self, pokemon_id):
        if pokemon_id not in FORMS:
            return super().pokemon(pokemon_id)
        name, types, base, _ = FORMS[pokemon_id]
        return {"name_ko": name, "types": types, "base": base}
