"""The S11 leftovers pinned to Showdown gen9 (5b88c476): each test runs the branch that triggers the Showdown
behaviour and the branch that does not."""

import random
from dataclasses import replace

from attacks import attack, duel, first_seed
from status_moves import data_move
from test_attack_lock_bind import turn_of
from test_attack_two_turn import _teams, act, armed

from ypoke import battle

TACKLE, FAKE_OUT, FIRST_IMPRESSION, ASSURANCE, BEAK_BLAST = attack(33), attack(252), attack(660), attack(372), attack(690)
HYPER_BEAM, UPPER_HAND, BRAVE_BIRD, DRAIN_PUNCH, GRASSY_GLIDE = attack(63), attack(918), attack(413), attack(409), attack(803)
PAIN_SPLIT, SWORDS_DANCE, MAT_BLOCK, THUNDER_WAVE = data_move(220), data_move(14), data_move(561), data_move(86)
THRASH = attack(37)


def test_pain_split_lowers_the_healthier_side_without_doubling_assurance():
    user, foe, arena = duel(hp=255)
    armed(user, ASSURANCE)
    single = battle._unrolled_damage(user, foe, ASSURANCE, 1.0, None)
    armed(foe, PAIN_SPLIT)
    user.pay_hp(user.max_hp - user.max_hp // 4)
    act(foe, user, arena)
    assert foe.hp < foe.max_hp and user.hp > user.max_hp // 4
    assert not foe.hurt_this_turn and not user.hurt_this_turn
    assert battle._unrolled_damage(user, foe, ASSURANCE, 1.0, None) == single
    foe.hp -= 1
    assert battle._unrolled_damage(user, foe, ASSURANCE, 1.0, None) > 1.9 * single


def test_a_dance_copied_on_the_turn_it_came_in_spends_fake_out_first_impression_and_mat_block():
    for move in (FAKE_OUT, FIRST_IMPRESSION, MAT_BLOCK):
        for dance in (SWORDS_DANCE, TACKLE):
            user, dancer, arena = duel(hp=255)
            dancer.combatant = replace(dancer.combatant, ability="dancer")
            armed(dancer, move)
            armed(user, dance)
            dancer.entered_turn = 1
            copied = battle._danced(1, 0, (user, dancer), act(user, dancer, arena), 0, arena.weather,
                                    random.Random(0), arena)
            assert bool(copied) == (dance is SWORDS_DANCE)
            user.acted = False
            assert act(dancer, user, arena, turn=2).failed == bool(copied), (move.name, dance.name)


def test_mat_block_fails_after_a_first_turn_its_user_slept_through():
    user, foe, arena = duel(hp=255)
    armed(user, MAT_BLOCK)
    user.status, user.sleep_left = "sleep", 1
    assert turn_of(user, foe, arena, 1).blocked == "sleep"
    assert turn_of(user, foe, arena, 2).failed
    user, foe, arena = duel(hp=255)
    armed(user, MAT_BLOCK)
    assert not turn_of(user, foe, arena, 1).failed


def test_beak_blast_stopped_before_it_was_used_still_burns_a_later_contact_hitter():
    full = first_seed(lambda seed: random.Random(seed).random() < 0.25)
    used = first_seed(lambda seed: random.Random(seed).random() >= 0.25)
    for seed, burns in ((full, True), (used, False)):
        user, foe, arena = duel()
        armed(user, BEAK_BLAST)
        user.choice = 0
        user.status = "paralysis"
        armed(foe, TACKLE)
        assert bool(act(user, foe, arena, seed=seed).move) != burns
        user.acted = True
        act(foe, user, arena)
        assert (foe.status == "burn") == burns, seed


def test_beak_blast_picked_while_recharging_does_not_heat_up():
    user, foe, arena = duel(hp=255)
    foe.hp = foe.max_hp = 999
    armed(user, BEAK_BLAST, HYPER_BEAM)
    armed(foe, TACKLE)
    turn_of(user, foe, arena, 1, index=1)
    assert battle._choose(_teams(user, foe, arena), 0, arena, None) == 0
    user.choice = 0
    act(foe, user, arena, turn=2)
    assert foe.status is None
    user.volatiles.pop("recharge")
    act(foe, user, arena, turn=2)
    assert foe.status == "burn"


def test_beak_blast_user_that_spent_its_recharge_turn_first_burns_no_later_hitter():
    user, foe, arena = duel(hp=255)
    foe.hp = foe.max_hp = 999
    armed(user, BEAK_BLAST, HYPER_BEAM)
    armed(foe, TACKLE)
    turn_of(user, foe, arena, 1, index=1)
    assert turn_of(user, foe, arena, 2, index=0).blocked == "recharge"
    act(foe, user, arena, turn=2)
    assert foe.status is None


def test_beak_blast_known_by_a_user_locked_into_thrash_is_never_picked():
    user, foe, arena = duel(hp=255)
    foe.hp = foe.max_hp = 999
    armed(user, THRASH, BEAK_BLAST)
    turn_of(user, foe, arena, 1)
    assert "rampage" in user.volatiles
    assert battle._choose(_teams(user, foe, arena), 0, arena, None) == 0


def test_upper_hand_reads_priority_raised_by_gale_wings_triage_and_grassy_glide():
    cases = (
        (BRAVE_BIRD, "gale-wings", None, True), (BRAVE_BIRD, None, None, False),
        (DRAIN_PUNCH, "triage", None, True), (DRAIN_PUNCH, None, None, False),
        (GRASSY_GLIDE, None, "grassy-terrain", True), (GRASSY_GLIDE, None, None, False),
        (THUNDER_WAVE, "prankster", None, False),
    )
    for move, ability, terrain, works in cases:
        user, foe, arena = duel(hp=255)
        foe.hp = foe.max_hp = 999
        if ability:
            foe.combatant = replace(foe.combatant, ability=ability)
        arena.terrain = terrain
        armed(user, UPPER_HAND)
        armed(foe, move)
        foe.choice = 0
        assert act(user, foe, arena).failed != works, (move.name, ability, terrain)
    user, foe, arena = duel(hp=255)
    foe.combatant = replace(foe.combatant, ability="gale-wings")
    foe.hp -= 1
    armed(user, UPPER_HAND)
    armed(foe, BRAVE_BIRD)
    foe.choice = 0
    assert act(user, foe, arena).failed
