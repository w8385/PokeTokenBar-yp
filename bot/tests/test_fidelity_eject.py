from dataclasses import replace

import pytest
from attacks import attack
from status_moves import data_move
from test_battle import TACKLE, mon
from test_fidelity_forceswitch import BENCH, DRAGON_TAIL, INGRAIN, STEALTH_ROCK, SUBSTITUTE, fight, foes, of, user
from test_tera_items import MEGA
from test_tera_items import mon as mega_mon

from ypoke import battle, narration
from ypoke.battle_events import AbilityAct, Action, ItemEffect, ItemHeal, MegaEvolution, SendOut, VolatileTick
from ypoke.effects import switching

U_TURN, ROCK_SLIDE, BODY_SLAM, DOUBLE_EDGE = attack(369), attack(157), attack(34), attack(38)
CLOSE_COMBAT, DRACO_METEOR, JUMP_KICK, STEEL_BEAM = attack(370), attack(434), attack(26), attack(796)
GROWL, PARTING_SHOT, LEECH_SEED = data_move(45), data_move(575), data_move(73)
HEAVY = {"hp": 255, "defense": 255, "special_defense": 255}


def holder(name="선봉", item=None, ability=None, moves=(TACKLE,), **stats):
    return battle.replace(mon(name, ("normal",), moves=moves, **stats), item=item, ability=ability)


def bench(*names):
    return tuple(mon(name, ("normal",)) for name in names)


def seek(monkeypatch, wanted, *args, **kwargs):
    """The first seed's run that `wanted` accepts."""
    for seed in range(80):
        result = fight(monkeypatch, *args, seed=seed, **kwargs)
        if wanted(result):
            return result
    raise AssertionError("no seed gave the wanted run")


def hit(result, side=0, turn=1):
    used = of(result, Action, turn=turn, side=side)
    return bool(used) and not used[0].missed and not used[0].failed


def exits(result, side, turn=1):
    return [act for act in of(result, AbilityAct, turn=turn, side=side) if act.effect == switching.EXITS]


def packs(result, side, turn=1):
    return [effect for effect in of(result, ItemEffect, turn=turn, side=side) if effect.item == "eject-pack"]


def lines(result):
    return [text for _, texts in narration.battle_turns(result) for text in texts]


# Red Card


def test_red_card_drags_the_attacker_out_and_is_used_up(monkeypatch):
    result = fight(monkeypatch, (user(TACKLE, speed=200), *bench(*BENCH)), (holder(item="red-card", **HEAVY),),
                   turns=2)
    used = of(result, Action, side=0)[0]
    sent = of(result, SendOut, side=0)
    assert used.defender_item == "red-card"
    assert [event.member for event in sent] in ([1], [2]) and result.events.index(sent[0]) > result.events.index(used)
    assert [event.attacker for event in of(result, Action, side=1)] == ["선봉"]
    assert of(result, Action, turn=2, side=0)[0].defender_item == ""
    assert not of(result, SendOut, turn=2)


@pytest.mark.parametrize(("move", "dragged"), [(ROCK_SLIDE, False), (TACKLE, True)],
                         ids=("rock-slide", "tackle"))
def test_sheer_force_keeps_red_card_off_only_for_a_move_it_powers_up(monkeypatch, move, dragged):
    result = seek(monkeypatch, hit, (user(move, ability="sheer-force", speed=200), *bench("둘째")),
                  (holder(item="red-card", **HEAVY),))
    assert bool(of(result, SendOut, side=0)) == dragged
    assert of(result, Action, side=0)[0].defender_item == ("red-card" if dragged else "")


@pytest.mark.parametrize("team", [(user(GROWL, speed=200), *bench("둘째")), (user(TACKLE, speed=200),)],
                         ids=("status-move", "no-member-waiting"))
def test_red_card_waits_through_a_status_move_and_with_nobody_to_drag_in(monkeypatch, team):
    result = fight(monkeypatch, team, (holder(item="red-card"),))
    assert not of(result, SendOut, side=0)
    assert of(result, Action, side=0)[0].defender_item == ""


def test_red_card_does_nothing_once_its_holder_faints(monkeypatch):
    result = fight(monkeypatch, (user(TACKLE, speed=200, attack=255), *bench("둘째")),
                   (battle.replace(mon("선봉", ("normal",), level=1), item="red-card"), *bench("둘째")))
    assert of(result, Action, side=0)[0].knockout
    assert not of(result, SendOut, side=0)


def test_red_card_behind_a_substitute_stays(monkeypatch):
    result = fight(monkeypatch, (user(TACKLE), *bench("둘째")),
                   (holder(item="red-card", moves=(SUBSTITUTE,), speed=200, **HEAVY),))
    assert of(result, Action, side=1)[0].effect == "substitute"
    assert not of(result, SendOut, side=0)


def test_red_card_drags_a_u_turn_user_out_in_place_of_its_switch(monkeypatch):
    result = fight(monkeypatch, (user(U_TURN, speed=200), *bench(*BENCH)), (holder(item="red-card"),))
    used = of(result, Action, side=0)[0]
    assert used.defender_item == "red-card" and not used.pivoted
    assert len(of(result, SendOut, side=0)) == 1


def test_dragon_tail_drags_a_red_card_holder_and_leaves_the_card(monkeypatch):
    result = seek(monkeypatch, hit, (user(DRAGON_TAIL, speed=200), *bench("둘째")),
                  (holder(item="red-card"), *bench("둘째")))
    assert of(result, Action, side=0)[0].defender_item == ""
    assert [event.side for event in of(result, SendOut)] == [1]


def test_dragon_tail_into_a_suction_cups_red_card_holder_drags_its_user(monkeypatch):
    result = seek(monkeypatch, hit, (user(DRAGON_TAIL, speed=200), *bench("둘째")),
                  (holder(item="red-card", ability="suction-cups"), *bench("둘째")))
    assert [act.effect for act in of(result, AbilityAct, side=1)] == [switching.ANCHORED]
    assert [event.side for event in of(result, SendOut)] == [0]


def test_red_card_against_suction_cups_is_used_up_and_says_it_held(monkeypatch):
    result = fight(monkeypatch, (user(TACKLE, ability="suction-cups", speed=200), *bench("둘째")),
                   (holder(item="red-card"),))
    assert of(result, Action, side=0)[0].defender_item == "red-card"
    assert [act.effect for act in of(result, AbilityAct, side=0)] == [switching.ANCHORED]
    assert not of(result, SendOut, side=0)


def test_red_card_against_ingrain_is_used_up_and_ingrain_holds(monkeypatch):
    result = fight(monkeypatch, (user(INGRAIN, TACKLE, speed=200), *bench("둘째")), (holder(item="red-card"),),
                   turns=2, picks={(0, 2): 1})
    assert of(result, Action, turn=2, side=0)[0].defender_item == "red-card"
    held = [tick for tick in of(result, VolatileTick, turn=2, side=0) if tick.effect == switching.ANCHORED]
    assert [tick.kind for tick in held] == ["ingrain"]
    assert not of(result, SendOut, side=0, turn=2)


# Eject Button


def test_eject_button_switches_its_holder_out_before_it_acts(monkeypatch):
    result = fight(monkeypatch, (user(TACKLE, speed=200),), (holder(item="eject-button"), *bench(*BENCH)))
    assert of(result, Action, side=0)[0].defender_item == "eject-button"
    assert [event.member for event in of(result, SendOut, side=1)] == [1]
    assert not of(result, Action, side=1)


def test_eject_button_takes_the_switch_from_a_u_turn(monkeypatch):
    result = fight(monkeypatch, (user(U_TURN, speed=200), *bench("둘째")), (holder(item="eject-button"), *bench("둘째")))
    assert not of(result, Action, side=0)[0].pivoted
    assert [event.side for event in of(result, SendOut)] == [1]


def test_eject_button_behind_a_substitute_stays(monkeypatch):
    result = fight(monkeypatch, (user(TACKLE),), (holder(item="eject-button", moves=(SUBSTITUTE,), speed=200, **HEAVY),
                                                   *bench("둘째")))
    assert of(result, Action, side=1)[0].effect == "substitute"
    assert of(result, Action, side=0)[0].defender_item == ""
    assert not of(result, SendOut, side=1)


def test_an_attackers_emergency_exit_takes_the_switch_from_an_eject_button(monkeypatch):
    result = fight(monkeypatch, (holder("사용자", item="life-orb", ability="emergency-exit", speed=200), *bench("둘째")),
                   (holder(item="eject-button", **HEAVY), *bench("둘째")), carried=(battle.Carry(55),))
    assert of(result, Action, side=0)[0].defender_item == "eject-button"
    assert len(exits(result, 0)) == 1
    assert [event.side for event in of(result, SendOut)] == [0]
    assert len(of(result, Action, side=1)) == 1


def test_a_u_turn_user_whose_switch_an_eject_button_took_may_still_exit_on_life_orb(monkeypatch):
    result = fight(monkeypatch, (holder("사용자", item="life-orb", ability="emergency-exit", moves=(U_TURN,), speed=200),
                                 *bench("둘째")), (holder(item="eject-button", **HEAVY), *bench("둘째")),
                   carried=(battle.Carry(55),))
    used = of(result, Action, side=0)[0]
    assert used.defender_item == "eject-button" and not used.pivoted
    assert len(exits(result, 0)) == 1
    assert [event.side for event in of(result, SendOut)] == [0]


def test_dragon_tail_drags_an_eject_button_holder_and_leaves_the_button(monkeypatch):
    result = seek(monkeypatch, hit, (user(DRAGON_TAIL, speed=200),), (holder(item="eject-button"), *bench(*BENCH)))
    assert of(result, Action, side=0)[0].defender_item == ""
    assert len(of(result, SendOut, side=1)) == 1


@pytest.mark.parametrize(("team", "foe_team"), [
    ((user(ROCK_SLIDE, ability="sheer-force", speed=200),), (holder(item="eject-button", **HEAVY), *bench("둘째"))),
    ((user(TACKLE, speed=200),), (holder(item="eject-button"),)),
], ids=("sheer-force", "no-member-waiting"))
def test_eject_button_stays_against_sheer_force_and_with_nobody_waiting(monkeypatch, team, foe_team):
    result = seek(monkeypatch, hit, team, foe_team)
    assert of(result, Action, side=0)[0].defender_item == ""
    assert not of(result, SendOut, side=1)


# Emergency Exit and Wimp Out


@pytest.mark.parametrize("ability", ("emergency-exit", "wimp-out"))
def test_a_hit_to_half_hp_or_less_switches_the_holder_out_before_it_acts(monkeypatch, ability):
    result = fight(monkeypatch, (user(TACKLE, ability=ability), *bench("둘째")),
                   (holder(speed=200, attack=255),), carried=(battle.Carry(55),))
    assert 0 < of(result, Action, side=1)[0].defender_hp <= 50
    assert [act.ability for act in exits(result, 0)] == [ability]
    assert [event.member for event in of(result, SendOut, side=0)] == [1]
    assert not of(result, Action, side=0)


def test_emergency_exit_waits_while_hp_stays_over_half_or_nobody_waits(monkeypatch):
    over = fight(monkeypatch, (user(TACKLE, ability="emergency-exit", **HEAVY), *bench("둘째")), (holder(speed=200),))
    alone = fight(monkeypatch, (user(TACKLE, ability="emergency-exit"),), (holder(speed=200, attack=255),),
                  carried=(battle.Carry(55),))
    assert not exits(over, 0) and not exits(alone, 0)
    assert of(over, Action, side=1)[0].defender_hp > 50 and 0 < of(alone, Action, side=1)[0].defender_hp <= 50


def test_sheer_force_keeps_emergency_exit_off_for_a_move_it_powers_up(monkeypatch):
    def fell(result):
        return hit(result, side=1) and 0 < of(result, Action, side=1)[0].defender_hp <= 50

    result = seek(monkeypatch, fell, (user(TACKLE, ability="emergency-exit"), *bench("둘째")),
                  (holder(ability="sheer-force", moves=(ROCK_SLIDE,), speed=200),),
                  carried=(battle.Carry(55),))
    assert not exits(result, 0)
    assert not of(result, SendOut, side=0)


def test_dragon_tail_drags_an_emergency_exit_holder_instead(monkeypatch):
    def fell(result):
        return hit(result, side=1) and 0 < of(result, Action, side=1)[0].defender_hp <= 50

    result = seek(monkeypatch, fell, (user(TACKLE, ability="emergency-exit"), *bench(*BENCH)),
                  (holder(moves=(DRAGON_TAIL,), speed=200, attack=255),), carried=(battle.Carry(55),))
    assert not exits(result, 0)
    assert len(of(result, SendOut, side=0)) == 1


def test_mold_breaker_does_not_keep_emergency_exit_off(monkeypatch):
    result = fight(monkeypatch, (user(TACKLE, ability="emergency-exit"), *bench("둘째")),
                   (holder(ability="mold-breaker", speed=200, attack=255),), carried=(battle.Carry(55),))
    assert len(exits(result, 0)) == 1


def test_emergency_exit_with_red_card_drags_the_attacker_and_switches_the_holder(monkeypatch):
    result = fight(monkeypatch, (user(TACKLE, speed=200, attack=255), *bench("둘째")),
                   (holder(item="red-card", ability="emergency-exit"), *bench("둘째")))
    assert 0 < of(result, Action, side=0)[0].defender_hp <= 50
    assert len(exits(result, 1)) == 1
    assert [event.side for event in of(result, SendOut)] == [0, 1]


def test_eject_button_goes_first_and_emergency_exit_stays_quiet(monkeypatch):
    result = fight(monkeypatch, (user(TACKLE, speed=200, attack=255),),
                   (holder(item="eject-button", ability="emergency-exit"), *bench("둘째")))
    assert of(result, Action, side=0)[0].defender_item == "eject-button"
    assert not exits(result, 1)
    assert len(of(result, SendOut, side=1)) == 1


@pytest.mark.parametrize(("item", "move", "share"), [("life-orb", TACKLE, 55), (None, DOUBLE_EDGE, 52)],
                         ids=("life-orb", "recoil"))
def test_the_holders_own_recoil_to_half_switches_it_out(monkeypatch, item, move, share):
    result = fight(monkeypatch, (holder("사용자", item=item, ability="emergency-exit", moves=(move,), speed=200),
                                 *bench("둘째")), (holder(moves=(INGRAIN,), **HEAVY),), carried=(battle.Carry(share),))
    used = of(result, Action, side=0)[0]
    assert 0 < used.attacker_hp <= 50
    assert len(exits(result, 0)) == 1 and len(of(result, SendOut, side=0)) == 1
    assert result.events.index(exits(result, 0)[0]) > result.events.index(used)


def test_rocky_helmet_to_half_switches_the_attacker_out(monkeypatch):
    result = seek(monkeypatch, hit, (holder("사용자", ability="emergency-exit", moves=(BODY_SLAM,), speed=200),
                                     *bench("둘째")), (holder(item="rocky-helmet", moves=(INGRAIN,), **HEAVY),),
                  carried=(battle.Carry(55),))
    assert 0 < of(result, Action, side=0)[0].attacker_hp <= 50
    assert len(exits(result, 0)) == 1


def test_steel_beams_hp_cost_to_half_switches_the_user_out(monkeypatch):
    result = fight(monkeypatch, (holder("사용자", ability="emergency-exit", moves=(STEEL_BEAM,), speed=200),
                                 *bench("둘째")), (holder(moves=(INGRAIN,), **HEAVY),), carried=(battle.Carry(80),))
    assert 0 < of(result, Action, side=0)[0].attacker_hp <= 50
    assert len(exits(result, 0)) == 1


def test_a_crash_to_half_switches_the_holder_out(monkeypatch):
    result = fight(monkeypatch, (holder("사용자", ability="emergency-exit", moves=(JUMP_KICK,), speed=200),
                                 *bench("둘째")), foes(lead_types=("ghost",)), carried=(battle.Carry(80),))
    assert 0 < of(result, Action, side=0)[0].attacker_hp <= 50
    assert len(exits(result, 0)) == 1


def test_a_u_turn_user_dropped_to_half_by_rocky_helmet_just_pivots(monkeypatch):
    result = fight(monkeypatch, (holder("사용자", ability="emergency-exit", moves=(U_TURN,), speed=200),
                                 *bench("둘째")), (holder(item="rocky-helmet", **HEAVY),), carried=(battle.Carry(55),))
    used = of(result, Action, side=0)[0]
    assert 0 < used.attacker_hp <= 50 and used.pivoted
    assert not exits(result, 0)
    assert len(of(result, SendOut, side=0)) == 1


@pytest.mark.parametrize(("foe", "kind"), [
    (holder(ability="sand-stream", moves=(GROWL,)), None),
    (holder(moves=(LEECH_SEED,), speed=200), "leech-seed"),
], ids=("sandstorm", "leech-seed"))
def test_end_of_turn_chip_to_half_switches_the_holder_out_at_the_end_of_the_turn(monkeypatch, foe, kind):
    def seeded(result):
        return kind is None or hit(result, side=1)

    result = seek(monkeypatch, seeded, (user(GROWL, ability="emergency-exit"), *bench("둘째")), (foe,),
                  carried=(battle.Carry(55),))
    left = exits(result, 0)
    sent = of(result, SendOut, side=0)
    assert len(left) == 1 and [event.turn for event in sent] == [1]
    assert result.events.index(left[0]) > max(result.events.index(event) for event in of(result, Action))
    assert result.events.index(sent[0]) > result.events.index(left[0])


def test_a_sitrus_berry_that_lifts_the_holder_over_half_keeps_it_in(monkeypatch):
    result = fight(monkeypatch, (holder("사용자", item="sitrus-berry", ability="emergency-exit", moves=(GROWL,)),
                                 *bench("둘째")), (holder(ability="sand-stream", moves=(GROWL,)),),
                   carried=(battle.Carry(55),))
    assert not exits(result, 0)
    assert not of(result, SendOut, side=0)


def test_a_sitrus_berry_eaten_after_leech_seed_keeps_the_holder_in(monkeypatch):
    result = seek(monkeypatch, lambda run: hit(run, side=1),
                  (holder("사용자", item="sitrus-berry", ability="emergency-exit", moves=(GROWL,)), *bench("둘째")),
                  (holder(moves=(LEECH_SEED,), speed=200),), carried=(battle.Carry(55),))
    assert [heal.item for heal in of(result, ItemHeal, side=0)] == ["sitrus-berry"]
    assert not exits(result, 0)
    assert not of(result, SendOut, side=0)


def test_hazards_to_half_switch_a_pivoted_in_holder_straight_out(monkeypatch):
    team = (user(GROWL, U_TURN, speed=200), holder("둘째", ability="emergency-exit"), *bench("셋째"))
    result = fight(monkeypatch, team, (holder(moves=(STEALTH_ROCK, GROWL)),), turns=2, picks={(0, 2): 1, (1, 2): 1},
                   carried=(battle.Carry(100), battle.Carry(55)))
    assert [event.member for event in of(result, SendOut, side=0, turn=2)] == [1, 2]
    assert len(exits(result, 0, turn=2)) == 1


def test_entry_hazards_to_half_switch_the_newcomer_straight_out(monkeypatch):
    team = (user(GROWL), holder("둘째", ability="emergency-exit"), *bench("셋째"))
    result = fight(monkeypatch, team, (holder(moves=(STEALTH_ROCK, TACKLE), speed=200, attack=255),), turns=2,
                   picks={(1, 2): 1}, carried=(battle.Carry(1), battle.Carry(55)))
    assert [event.member for event in of(result, SendOut, side=0, turn=2)] == [1, 2]
    assert len(exits(result, 0, turn=2)) == 1


# Eject Pack


def test_eject_pack_switches_its_holder_out_after_a_foes_drop(monkeypatch):
    result = fight(monkeypatch, (user(GROWL, speed=200),), (holder(item="eject-pack"), *bench("둘째")))
    used = packs(result, 1)
    assert len(used) == 1 and used[0].effect == switching.USED
    assert [event.member for event in of(result, SendOut, side=1)] == [1]
    assert not of(result, Action, side=1)


@pytest.mark.parametrize("move", (CLOSE_COMBAT, DRACO_METEOR), ids=("close-combat", "draco-meteor"))
def test_eject_pack_switches_out_after_its_holders_own_drop_before_the_slower_foe_moves(monkeypatch, move):
    result = seek(monkeypatch, hit, (holder("사용자", item="eject-pack", moves=(move,), speed=200), *bench("둘째")),
                  (holder(**HEAVY),))
    sent = of(result, SendOut, side=0)
    assert len(packs(result, 0)) == 1 and [event.member for event in sent] == [1]
    assert result.events.index(sent[0]) < result.events.index(of(result, Action, side=1)[0])
    assert of(result, Action, side=1)[0].defender == "둘째"


def test_eject_pack_readiness_is_spent_when_a_foe_leaving_on_its_button_blocks_it(monkeypatch):
    result = seek(monkeypatch, hit,
                  (holder("사용자", item="eject-pack", moves=(CLOSE_COMBAT,), speed=200), *bench("둘째")),
                  (holder(item="eject-button", **HEAVY), *bench("셋째")), turns=2)
    assert not packs(result, 0) and not of(result, SendOut, turn=1, side=0)
    assert [event.member for event in of(result, SendOut, turn=1, side=1)] == [1]
    assert len(packs(result, 0, turn=2)) == 1


def test_eject_pack_is_used_up_when_a_red_card_drags_its_holder(monkeypatch):
    result = seek(monkeypatch, hit,
                  (holder("사용자", item="eject-pack", moves=(CLOSE_COMBAT,), speed=200), *bench("둘째")),
                  (holder(item="red-card", **HEAVY),))
    assert of(result, Action, side=0)[0].defender_item == "red-card"
    assert len(packs(result, 0)) == 1 and len(of(result, SendOut, side=0)) == 1


def test_eject_pack_answers_a_lead_intimidate_before_the_first_move(monkeypatch):
    result = fight(monkeypatch, (holder("사용자", item="eject-pack"), *bench("둘째")),
                   (holder(ability="intimidate", moves=(GROWL,)),))
    sent = of(result, SendOut, side=0)
    assert len(packs(result, 0)) == 1 and [event.member for event in sent] == [1]
    assert result.events.index(sent[0]) < result.events.index(of(result, Action)[0])


def test_eject_pack_answers_an_intimidate_that_replaces_a_fainted_foe(monkeypatch):
    foe_team = (battle.replace(mon("선봉", ("normal",), level=1)), holder("위협", ability="intimidate", moves=(GROWL,)))
    result = fight(monkeypatch, (holder("사용자", item="eject-pack", speed=200, attack=255), *bench("둘째")), foe_team)
    assert of(result, Action, side=0)[0].knockout
    assert len(packs(result, 0)) == 1
    assert [(event.side, event.member) for event in of(result, SendOut)] == [(1, 1), (0, 1)]


def test_eject_pack_answers_an_intimidate_that_a_u_turn_brings_in(monkeypatch):
    foe_team = (holder(moves=(U_TURN,), speed=200), holder("위협", ability="intimidate", moves=(GROWL,)))
    result = fight(monkeypatch, (holder("사용자", item="eject-pack", **HEAVY), *bench("둘째")), foe_team)
    assert len(packs(result, 0)) == 1
    assert [(event.side, event.member) for event in of(result, SendOut)] == [(1, 1), (0, 1)]


def test_eject_pack_answers_an_intimidate_from_a_mega_evolution(monkeypatch):
    menace = replace(MEGA, ability_id="intimidate")
    result = fight(monkeypatch, (holder("사용자", item="eject-pack"), *bench("둘째")),
                   (mega_mon("메가", mega=menace, moves=(GROWL,)),))
    mega = of(result, MegaEvolution, side=1)
    sent = of(result, SendOut, side=0)
    assert len(mega) == 1 and len(packs(result, 0)) == 1
    assert result.events.index(mega[0]) < result.events.index(sent[0]) < result.events.index(of(result, Action)[0])


def test_eject_pack_takes_a_u_turn_users_switch_after_gooey(monkeypatch):
    result = fight(monkeypatch, (holder("사용자", item="eject-pack", moves=(U_TURN,), speed=200), *bench(*BENCH)),
                   (holder(ability="gooey", **HEAVY),))
    assert len(packs(result, 0)) == 1
    assert [event.member for event in of(result, SendOut, side=0)] == [1]


def test_parting_shot_leaves_an_eject_pack_alone(monkeypatch):
    result = fight(monkeypatch, (user(PARTING_SHOT, speed=200), *bench("둘째")),
                   (holder(item="eject-pack"), *bench("둘째")))
    assert of(result, Action, side=0)[0].effect == "parting-shot"
    assert not packs(result, 1)
    assert [event.side for event in of(result, SendOut)] == [0]


def test_eject_pack_with_nobody_waiting_stays_held(monkeypatch):
    result = fight(monkeypatch, (user(GROWL, speed=200),), (holder(item="eject-pack"),))
    assert not packs(result, 1) and not of(result, SendOut)


# Every self-switch stays in the active member's group


@pytest.mark.parametrize(("item", "ability", "move"), [
    ("eject-button", None, TACKLE), ("eject-pack", None, GROWL), (None, "emergency-exit", TACKLE)])
def test_a_gym_lead_never_switches_its_ace_in_early(monkeypatch, item, ability, move):
    trainer = (battle.replace(mega_mon("선봉", moves=(GROWL,)), item=item, ability=ability), mega_mon("에이스"))
    monkeypatch.setattr(battle, "_choose", lambda teams, side, arena, weather: 0)
    monkeypatch.setattr(battle, "TURN_LIMIT", 1)
    result = battle.simulate(((user(move, speed=200, attack=255),), trainer), 0, finale=1)
    assert of(result, Action, side=0)[0].defender == "선봉"
    assert not of(result, SendOut, side=1)


# Narration


def test_the_narration_says_dragon_tail_met_ingrain(monkeypatch):
    result = seek(monkeypatch, lambda run: hit(run, turn=2), (user(DRAGON_TAIL),),
                  (holder(moves=(INGRAIN,), speed=200), *bench("둘째")), turns=2)
    assert not of(result, SendOut, side=1, turn=2)
    assert "🔴 선봉 🌱뿌리박기 교체되지 않는다" in lines(result)


def test_the_narration_says_emergency_exit_switched_out(monkeypatch):
    result = fight(monkeypatch, (user(TACKLE, ability="emergency-exit"), *bench("둘째")),
                   (holder(speed=200, attack=255),), carried=(battle.Carry(55),))
    assert any("[위기회피]" in line and narration.ABILITY_EFFECT_TEXT[switching.EXITS] in line
               for line in lines(result))
