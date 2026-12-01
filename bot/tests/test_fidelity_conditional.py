"""S11 conditional and variable-power moves pinned to Showdown gen9 (5b88c476): each test runs the branch that
triggers the Showdown behaviour and the branch that does not."""

import random
from dataclasses import replace

from attacks import attack, draws, duel, first_seed
from status_moves import data_move, put, resolve
from test_attack_lock_bind import turn_of
from test_attack_two_turn import act, armed
from test_battle import mon

from ypoke import battle
from ypoke.battle import _Arena, _Team
from ypoke.fighter import Carry
from ypoke.effects import hooks
from ypoke.effects.variable_power import echoed_multiplier, strikers

TACKLE, FAKE_OUT, FIRST_IMPRESSION, GLAIVE_RUSH, ECHOED_VOICE = (attack(33), attack(252), attack(660), attack(862),
                                                                 attack(497))
FUSION_FLARE, FUSION_BOLT, ASSURANCE, BEAK_BLAST, SURF = attack(558), attack(559), attack(372), attack(690), attack(57)
SUCKER_PUNCH, THUNDERCLAP, UPPER_HAND, QUICK_ATTACK = attack(389), attack(909), attack(918), attack(98)
HYPER_BEAM, BEAT_UP, PHOTON_GEYSER, SHELL_SIDE_ARM = attack(63), attack(251), attack(722), attack(801)
POLTERGEIST, BARB_BARRAGE, STRUGGLE = attack(809), attack(839), battle.STRUGGLE
ME_FIRST, SUBSTITUTE, BELLY_DRUM, SPLASH = data_move(382), data_move(164), data_move(187), data_move(150)
SPIKY_SHIELD = data_move(596)


def test_fake_out_and_first_impression_fail_after_a_turn_the_user_flinched():
    for move in (FAKE_OUT, FIRST_IMPRESSION):
        user, foe, arena = duel(hp=255)
        armed(user, move)
        user.volatiles["flinch"] = True
        assert turn_of(user, foe, arena, 1).defender_hp == 100
        assert turn_of(user, foe, arena, 2).failed
        user, foe, arena = duel(hp=255)
        armed(user, move)
        assert not turn_of(user, foe, arena, 1).failed


def test_glaive_rush_ends_when_its_user_moves_again_so_a_slower_foe_is_not_doubled():
    user, foe, arena = duel(hp=255)
    armed(user, GLAIVE_RUSH, TACKLE)
    plain = battle._unrolled_damage(foe, user, TACKLE, 1.0, None)
    turn_of(user, foe, arena, 1)
    arena.turn = 2
    assert battle._unrolled_damage(foe, user, TACKLE, 1.0, None) == 2 * plain and battle._sure_hit(foe, user)
    act(user, foe, arena, index=1, turn=2)
    assert "glaive-rush" not in user.volatiles
    assert battle._unrolled_damage(foe, user, TACKLE, 1.0, None) == plain


def test_glaive_rush_used_again_stays_doubled_and_a_miss_ends_it():
    user, foe, arena = duel(hp=255)
    foe.hp = foe.max_hp = 999
    armed(user, GLAIVE_RUSH)
    turn_of(user, foe, arena, 1)
    turn_of(user, foe, arena, 2)
    assert user.volatiles["glaive-rush"] == 2
    user.stages["accuracy"] = -6
    miss = first_seed(lambda seed: random.Random(seed).random() * 100 >= GLAIVE_RUSH.accuracy / 3)
    arena.turn = 3
    assert act(user, foe, arena, seed=miss, turn=3).missed
    assert "glaive-rush" not in user.volatiles


def test_echoed_voice_grows_for_both_sides_on_each_try_even_a_miss_and_resets_after_a_quiet_turn():
    user, foe, arena = duel(hp=255)
    for fighter in (user, foe):
        fighter.hp = fighter.max_hp = 999
        armed(fighter, ECHOED_VOICE)
    user.stages["accuracy"] = -6
    miss = first_seed(lambda seed: random.Random(seed).random() * 100 >= ECHOED_VOICE.accuracy / 3)
    assert turn_of(user, foe, arena, 1, rng=random.Random(miss)).missed
    arena.turn = 2
    assert echoed_multiplier(arena) == 2
    turn_of(foe, user, arena, 2)
    turn_of(user, foe, arena, 2)
    arena.turn = 3
    assert echoed_multiplier(arena) == 3
    for turn in (3, 4, 5, 6):
        turn_of(foe, user, arena, turn)
    arena.turn = 7
    assert echoed_multiplier(arena) == 5
    arena.turn = 8
    assert echoed_multiplier(arena) == 1


def test_fusion_flare_is_not_doubled_after_a_fusion_bolt_that_missed():
    user, foe, arena = duel(hp=255)
    armed(user, FUSION_FLARE)
    armed(foe, FUSION_BOLT)
    arena.turn = 1
    single = battle._unrolled_damage(user, foe, FUSION_FLARE, 1.0, None)
    foe.stages["accuracy"] = -6
    miss = first_seed(lambda seed: random.Random(seed).random() * 100 >= FUSION_BOLT.accuracy / 3)
    missed = act(foe, user, arena, seed=miss)
    foe.flopped = missed.missed
    assert missed.missed and battle._unrolled_damage(user, foe, FUSION_FLARE, 1.0, None) == single
    foe.flopped = False
    assert battle._unrolled_damage(user, foe, FUSION_FLARE, 1.0, None) > 1.9 * single


def test_assurance_doubles_after_any_damage_but_not_after_hp_the_target_paid():
    user, foe, arena = duel(hp=255)
    armed(user, ASSURANCE)
    single = battle._unrolled_damage(user, foe, ASSURANCE, 1.0, None)
    foe.item = "life-orb"
    armed(foe, TACKLE)
    act(foe, user, arena)
    assert foe.hp < foe.max_hp and battle._unrolled_damage(user, foe, ASSURANCE, 1.0, None) > 1.9 * single
    for paid in (SUBSTITUTE, BELLY_DRUM, STRUGGLE):
        user, foe, arena = duel(hp=255)
        armed(foe, paid)
        act(foe, user, arena)
        assert foe.hp < foe.max_hp and not foe.hurt_this_turn, paid.name
    foe.hp -= 1
    assert foe.hurt_this_turn
    foe.leave()
    assert not foe.hurt_this_turn


def test_beak_blast_burns_a_contact_hitter_while_heating_up_even_if_its_user_then_cannot_move():
    user, foe, arena = duel()
    armed(user, BEAK_BLAST)
    user.choice = 0
    armed(foe, TACKLE)
    act(foe, user, arena)
    assert foe.status == "burn"
    user.status = "paralysis"
    full = first_seed(lambda seed: random.Random(seed).random() < 0.25)
    assert act(user, foe, arena, seed=full).defender_hp == 100
    for blocked in ("used", "surf"):
        user, foe, arena = duel()
        armed(user, BEAK_BLAST)
        user.choice = 0
        armed(foe, SURF if blocked == "surf" else TACKLE)
        if blocked == "used":
            act(user, foe, arena)
        act(foe, user, arena)
        assert foe.status is None, blocked


def test_sucker_punch_thunderclap_and_upper_hand_fail_against_a_recharging_foe():
    for move, foe_move in ((SUCKER_PUNCH, TACKLE), (THUNDERCLAP, TACKLE), (UPPER_HAND, QUICK_ATTACK)):
        user, foe, arena = duel(hp=255)
        foe.hp = foe.max_hp = 999
        armed(user, move)
        armed(foe, HYPER_BEAM, foe_move)
        turn_of(foe, user, arena, 1)
        foe.choice = 1
        arena.turn = 2
        assert act(user, foe, arena, turn=2).failed, move.name
        foe.volatiles.pop("recharge")
        assert not act(user, foe, arena, turn=2).failed, move.name


def test_sucker_punch_counts_a_picked_me_first_but_upper_hand_does_not():
    user, foe, arena = duel()
    armed(user, SUCKER_PUNCH, UPPER_HAND)
    armed(foe, ME_FIRST)
    foe.choice = 0
    assert not act(user, foe, arena).failed
    assert act(user, foe, arena, index=1).failed


def test_beat_up_always_includes_its_statused_user_and_skips_a_statused_or_fainted_ally():
    arena = _Arena()
    team = _Team((mon("사용자", ("dark",), moves=(BEAT_UP,)), mon("동료", ("fighting",)), mon("셋째", ("normal",))),
                 arena=arena)
    foe = _Team((mon("상대", ("normal",)),), arena=arena, side=1)
    arena.teams = (team, foe)
    user = team.active
    user.status = "burn"
    assert len(strikers(user)) == 3
    assert hooks.move(BEAT_UP, "hit_count", user) == 3
    team.carried = (None, Carry(100, "burn"), Carry(0))
    assert [member.name for member in strikers(user)] == ["사용자"]


def test_photon_geyser_is_physical_when_the_users_staged_attack_beats_its_special_attack_and_ignores_abilities():
    user, foe, arena = duel(attack=120)
    foe.stats["defense"] *= 4
    assert hooks.move(PHOTON_GEYSER, "category", user, foe, draws())
    assert hooks.move(PHOTON_GEYSER, "stat_source", user, foe, None) == (user, "attack", "defense")
    assert hooks.move(PHOTON_GEYSER, "ignores_ability", default=False)
    user.item = "choice-specs"
    assert hooks.move(PHOTON_GEYSER, "category", user, foe, draws())
    user.stages["special_attack"] = 2
    assert not hooks.move(PHOTON_GEYSER, "category", user, foe, draws())
    assert hooks.move(PHOTON_GEYSER, "stat_source", user, foe, None) == (user, "special_attack", "special_defense")


def test_a_physical_photon_geyser_is_halved_by_reflect_not_light_screen_and_does_not_touch():
    lost = {}
    for screen in (None, "reflect", "light-screen"):
        user, foe, arena = duel(attack=120)
        armed(user, PHOTON_GEYSER)
        foe.item = "rocky-helmet"
        if screen:
            arena.sides[1][screen] = 5
        act(user, foe, arena)
        lost[screen] = foe.max_hp - foe.hp
        assert user.hp == user.max_hp
    assert lost["light-screen"] == lost[None] and lost["reflect"] < 0.6 * lost[None]


def test_shell_side_arm_breaks_a_tie_half_the_time_from_staged_stats_without_items():
    user, foe, arena = duel()
    user.item = "choice-band"
    assert hooks.move(SHELL_SIDE_ARM, "category", user, foe, draws(0.49))
    assert not hooks.move(SHELL_SIDE_ARM, "category", user, foe, draws(0.5))
    assert hooks.move(SHELL_SIDE_ARM, "stat_source", user, foe, None) == (user, "special_attack", "special_defense")
    user.stages["attack"] = 1
    assert hooks.move(SHELL_SIDE_ARM, "category", user, foe, draws())
    user.stages["attack"], foe.stages["special_defense"] = 0, -1
    assert not hooks.move(SHELL_SIDE_ARM, "category", user, foe, draws(0.0))


def test_shell_side_arm_under_wonder_room_reads_the_other_defenses_stage():
    user, foe, arena = duel()
    arena.rooms["wonder-room"] = 5
    foe.stages["defense"] = 1
    assert hooks.move(SHELL_SIDE_ARM, "category", user, foe, draws())
    foe.stages["defense"], foe.stages["special_defense"] = 0, 1
    assert not hooks.move(SHELL_SIDE_ARM, "category", user, foe, draws(0.0))


def test_shell_side_arm_touches_and_counts_for_counter_only_in_a_use_that_went_physical():
    for raised, physical in (("attack", True), ("special_attack", False)):
        user, foe, arena = duel()
        armed(user, SHELL_SIDE_ARM)
        foe.item = "rocky-helmet"
        user.stages[raised] = 1
        act(user, foe, arena)
        assert foe.hp < foe.max_hp and (user.hp < user.max_hp) == physical, raised
        assert foe.hurt.physical == physical and foe.hurt.contact == physical, raised
    assert not battle.makes_contact(user, SHELL_SIDE_ARM)


def test_shell_side_arm_is_punished_by_spiky_shield_only_in_a_use_that_went_physical():
    for raised, physical in (("attack", True), ("special_attack", False)):
        arena = _Arena()
        user, foe = put(mon("사용자", ("normal",)), arena), put(mon("상대", ("normal",)), arena, 1)
        assert not resolve(foe, user, SPIKY_SHIELD, arena).failed
        user.stages[raised] = 1
        assert resolve(user, foe, SHELL_SIDE_ARM, arena).blocked == "spiky-shield"
        assert (user.hp < user.max_hp) == physical, raised


def test_shell_side_arm_tie_goes_physical_about_half_the_time_like_showdowns_105_of_200():
    user, foe, arena = duel()
    physical = sum(hooks.move(SHELL_SIDE_ARM, "category", user, foe, random.Random(seed)) for seed in range(200))
    assert 80 <= physical <= 120


def test_poltergeist_hits_a_target_holding_an_item_the_battle_does_not_model():
    user, foe, arena = duel(user_types=("ghost",))
    armed(user, POLTERGEIST)
    assert act(user, foe, arena).failed
    foe.combatant = replace(foe.combatant, item="odd-keystone")
    hit = first_seed(lambda seed: random.Random(seed).random() * 100 < POLTERGEIST.accuracy)
    assert not act(user, foe, arena, seed=hit).failed
    foe.item_lost = True
    assert act(user, foe, arena, seed=hit).failed


def test_barb_barrage_poisons_about_half_the_time():
    poisoned = 0
    for seed in range(200):
        user, foe, arena = duel(foe_types=("normal",))
        armed(user, BARB_BARRAGE)
        act(user, foe, arena, seed=seed)
        poisoned += foe.status == "poison"
    assert 80 <= poisoned <= 120
