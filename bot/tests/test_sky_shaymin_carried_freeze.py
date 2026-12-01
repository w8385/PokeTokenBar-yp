import pytest

from ypoke import battle
from ypoke.battle import Action, BaseStats, Carry, Combatant, FormShift, Move, _stats_of

SKY, LAND = 10006, 492
SKY_BASE = BaseStats(100, 103, 75, 120, 75, 127)
LAND_BASE = BaseStats(100, 100, 100, 100, 100, 100)
IVS = BaseStats(15, 15, 15, 15, 15, 15)
TACKLE = Move("몸통박치기", "normal", 40, True, accuracy=100)


def test_a_sky_shaymin_carried_in_frozen_enters_as_land_forme_with_natural_cure():
    team, events = entered(shaymin(), Carry(80, "freeze"))
    fighter = team.active
    assert fighter.status == "freeze"
    assert fighter.combatant.types == ("grass",) and fighter.combatant.base == LAND_BASE
    assert fighter.combatant.ability == "natural-cure"
    assert fighter.stats == _stats_of(fighter.combatant)[1]
    assert [(event.turn, event.kind, event.form_id) for event in events] == [(1, "land", LAND)]


@pytest.mark.parametrize("carry", [None, Carry(80, None), Carry(80, "burn"), Carry(80, "sleep")])
def test_a_sky_shaymin_carried_in_unfrozen_stays_sky(carry):
    team, events = entered(shaymin(), carry)
    assert team.active.combatant.types == ("grass", "flying") and events == []


def test_a_land_shaymin_carried_in_frozen_has_nothing_to_turn_back_from():
    _, events = entered(shaymin(LAND), Carry(80, "freeze"))
    assert events == []


def test_freezing_it_after_it_came_in_frozen_shows_no_second_change():
    team, _ = entered(shaymin(), Carry(80, "freeze"))
    team.active.status = None
    battle._inflict("freeze", team.active, 0, None)
    assert [event for event in team.arena.log if isinstance(event, FormShift)] == []


def test_the_next_battle_of_a_run_shows_the_land_forme_before_anyone_moves():
    result = battle.simulate((shaymin(), foe()), seed=1, carried=(Carry(80, "freeze"),))
    shifts = [event for event in result.events if isinstance(event, FormShift) and event.side == 0]
    assert [(shift.turn, shift.kind, shift.form_id) for shift in shifts[:1]] == [(1, "land", LAND)]
    first_move = next(index for index, event in enumerate(result.events) if isinstance(event, Action))
    assert result.events.index(shifts[0]) < first_move


def entered(combatant, carry):
    team = battle._Team((combatant,), carried=(carry,), arena=battle._Arena())
    events = []
    battle._enter_forms(team, 0, 1, events)
    return team, events


def shaymin(pokemon_id=SKY):
    sky = pokemon_id == SKY
    return Combatant("쉐이미", 50, ("grass", "flying") if sky else ("grass",), SKY_BASE if sky else LAND_BASE, IVS,
                     moves=(TACKLE,), ability="serene-grace" if sky else "natural-cure", pokemon_id=pokemon_id)


def foe():
    return Combatant("잠만보", 50, ("normal",), BaseStats(160, 110, 65, 65, 110, 30), IVS, moves=(TACKLE,),
                     pokemon_id=143)
