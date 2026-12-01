import random

import pytest
from attacks import attack, duel, first_seed
from status_moves import data_move, put, resolve
from test_ability_forms import PREY, holder
from test_battle import TACKLE, mon
from test_status_switching import act as switch_act
from test_status_switching import squad

from ypoke import battle, effects
from ypoke.effects import hook_names, switching
from ypoke.effects.ability_forms import FORM

FLY, DIVE, SURF, CHLOROBLAST = attack(19), attack(291), attack(57), attack(835)
STUFF_CHEEKS, TEATIME, BATON_PASS = data_move(747), data_move(752), data_move(226)
BERRY = "sitrus-berry"
# Bot volatiles Baton Pass leaves behind: Showdown marks them noCopy, the user's own move ends them before Baton Pass
# acts, or they last only the turn they are set.
NOT_PASSED = frozenset({
    "destiny-bond", "disable", "encore", "foresight", "glaive-rush", "imprison", "lock-on", "miracle-eye",
    "nightmare", "salt-cure", "syrup-bomb", "torment",
    "bide", "charge-turn", "grudge", "rage", "rampage", "recharge", "rollout", "semi-invulnerable", "uproar",
    "baneful-bunker", "burning-bulwark", "crafty-shield", "electrify", "endure", "flinch", "kings-shield",
    "magic-coat", "mat-block", "obstruct", "powder", "protect", "quick-guard", "roost", "silk-trap", "snatch",
    "spiky-shield",
})


def act(user, foe, arena, index=0, seed=0, turn=1):
    fighters = (user, foe) if user.side == 0 else (foe, user)
    return battle._act(turn, user.side, fighters, index, arena.weather, random.Random(seed), arena)


def armed(user, *moves):
    user.combatant = battle.replace(user.combatant, moves=moves)
    user.pp = [move.pp for move in moves]


@pytest.mark.parametrize(("ability", "paid"), [("rock-head", 0), (None, 74)])
def test_chloroblast_costs_half_max_hp_rounded_up_unless_rock_head_blocks_it(ability, paid):
    arena = battle._Arena()
    user = put(mon("사용자", ("grass",)), arena, ability=ability)
    foe = put(mon("상대", ("normal",)), arena, 1)
    armed(user, CHLOROBLAST)
    seed = first_seed(lambda seed: random.Random(seed).random() * 100 < CHLOROBLAST.accuracy)
    assert user.max_hp % 2 == 1
    assert not act(user, foe, arena, seed=seed).missed
    assert user.max_hp - user.hp == paid
    assert battle.hooks.move(CHLOROBLAST, "hp_paid", user) == paid


@pytest.mark.parametrize(("stage", "after", "kept"), [(6, 6, BERRY), (4, 6, None)])
def test_stuff_cheeks_fails_and_keeps_the_berry_when_defense_cannot_rise(stage, after, kept):
    user, foe, arena = duel()
    user.item, user.stages["defense"] = BERRY, stage
    used = resolve(user, foe, STUFF_CHEEKS, arena)
    assert (bool(used.effect), user.stages["defense"], user.item) == (stage < 6, after, kept)


def test_stuff_cheeks_is_not_picked_at_plus_six_defense():
    teams, arena = squad((STUFF_CHEEKS, TACKLE), bench=False)
    user = teams[0].active
    user.item = BERRY
    user.hp = user.max_hp // 3
    assert battle.hooks.move(STUFF_CHEEKS, "wanted", teams[0], teams[1], 0, arena, None)
    user.stages["defense"] = 6
    assert not battle.hooks.move(STUFF_CHEEKS, "wanted", teams[0], teams[1], 0, arena, None)


@pytest.mark.parametrize(("hides", "foe_item"), [(True, BERRY), (False, None)])
def test_teatime_leaves_the_berry_of_a_foe_hiding_out_of_reach(hides, foe_item):
    user, foe, arena = duel()
    if hides:
        armed(foe, FLY)
        act(foe, user, arena)
    user.item = foe.item = BERRY
    used = resolve(user, foe, TEATIME, arena)
    assert (used.effect, user.item, foe.item) == ("teatime", None, foe_item)


@pytest.mark.parametrize("key", ["charge", "tar-shot", "octolock", "throat-chop", "binding", "wish"])
def test_baton_pass_hands_over_every_state_showdown_copies(key):
    teams, arena = squad((BATON_PASS,))
    teams[0].active.volatiles.update({key: [3, 1] if key in ("binding", "wish") else True, "encore": 2})
    used, active = switch_act(teams, arena)
    assert used.effect == "baton-pass" and active.combatant.name == "후속"
    assert key in active.volatiles and "encore" not in active.volatiles


def test_every_volatile_is_either_passed_by_baton_pass_or_listed_as_left_behind():
    states = {key for key, handler in effects.loaded()["moves"].items()
              if {"volatile_end", "readied"} & set(hook_names(handler))}
    states |= {"charge", "substitute", "bide"}
    assert not switching.PASSED & NOT_PASSED
    assert states - switching.PASSED - NOT_PASSED == set()


@pytest.mark.parametrize(("share", "caught"), [(1, "gulping"), (2, "gorging")])
def test_dive_catches_prey_as_it_goes_under_and_not_again_as_it_comes_up(share, caught):
    fighter, foe, arena = holder("gulp-missile", *PREY, moves=(DIVE,))
    fighter.hp = fighter.max_hp // share
    assert act(fighter, foe, arena).effect == "underwater"
    assert fighter.memory[FORM] == caught
    assert not resolve(foe, fighter, SURF, arena, turn=1).missed
    assert fighter.memory[FORM] == "base"
    assert act(fighter, foe, arena, turn=2).defender_hp < 100
    assert fighter.memory[FORM] == "base"


@pytest.mark.parametrize(("user_ability", "foe_ability", "healed"), [
    (None, "unnerve", True), ("klutz", None, False), (None, None, True)])
def test_stuff_cheeks_eats_past_unnerve_and_uses_up_an_idle_berry_to_no_effect(user_ability, foe_ability, healed):
    arena = battle._Arena()
    arena.teams = (battle._Team((battle.replace(mon("사용자", ("normal",)), ability=user_ability, item=BERRY),),
                                arena=arena),
                   battle._Team((battle.replace(mon("상대", ("normal",)), ability=foe_ability),), arena=arena, side=1))
    user, foe = arena.teams[0].active, arena.teams[1].active
    user.hp = user.max_hp // 2
    used = resolve(user, foe, STUFF_CHEEKS, arena)
    assert (used.effect, user.stages["defense"], user.item) == ("stuff-cheeks", 2, None)
    assert (user.hp > user.max_hp // 2) == healed


@pytest.mark.parametrize(("item", "turns"), [(None, 2), ("power-herb", 1)])
def test_protean_retypes_the_user_as_a_two_turn_move_starts_and_only_once(item, turns):
    arena = battle._Arena()
    user = put(mon("사용자", ("normal",)), arena, item=item, ability="protean")
    foe = put(mon("상대", ("normal",)), arena, 1)
    armed(user, FLY)
    act(user, foe, arena)
    assert user.combatant.types == ("flying",)
    if turns == 2:
        act(user, foe, arena, turn=2)
        assert user.combatant.types == ("flying",)


@pytest.mark.parametrize(("key", "wanted"), [("octolock", False), ("tar-shot", False), ("charge", True)])
def test_the_chooser_keeps_a_harmful_state_from_being_baton_passed(key, wanted):
    teams, arena = squad((BATON_PASS,))
    user = teams[0].active
    user.stages["attack"] = 2
    user.volatiles[key] = True
    assert bool(battle.hooks.move(BATON_PASS, "wanted", teams[0], teams[1], 0, arena, None)) == wanted


@pytest.mark.parametrize(("foe_ability", "healed"), [("unnerve", True), (None, True)])
def test_teatime_feeds_a_berry_past_unnerve(foe_ability, healed):
    arena = battle._Arena()
    arena.teams = (battle._Team((battle.replace(mon("사용자", ("normal",)), item=BERRY),), arena=arena),
                   battle._Team((battle.replace(mon("상대", ("normal",)), ability=foe_ability),), arena=arena, side=1))
    user, foe = arena.teams[0].active, arena.teams[1].active
    user.hp = user.max_hp // 2
    assert resolve(user, foe, TEATIME, arena).effect == "teatime"
    assert user.item is None and (user.hp > user.max_hp // 2) == healed
