import random

import pytest
from attacks import attack, duel, first_seed
from status_moves import data_move, put, resolve, weather
from test_ability_forms import PREY, holder
from test_battle import TACKLE, mon
from test_status_switching import act as switch_act
from test_status_switching import squad

from ypoke import abilities, battle, combatants, effects
from ypoke.effects import hook_names, switching
from ypoke.effects.ability_forms import FORM

FLY, DIG, DIVE, SURF, CHLOROBLAST = attack(19), attack(91), attack(291), attack(57), attack(835)
TOXIC, RELIC_SONG, SKY_DROP = data_move(92), attack(547), attack(507)
STUFF_CHEEKS, TEATIME, BATON_PASS = data_move(747), data_move(752), data_move(226)
BERRY = "sitrus-berry"
# Bot volatiles Baton Pass leaves behind: Showdown marks them noCopy, the user's own move ends them before Baton Pass
# acts, or they last only the turn they are set.
NOT_PASSED = frozenset({
    "destiny-bond", "disable", "encore", "foresight", "glaive-rush", "imprison", "lock-on", "miracle-eye",
    "nightmare", "salt-cure", "syrup-bomb", "torment",
    "bide", "charge-turn", "grudge", "rage", "rampage", "recharge", "rollout", "semi-invulnerable", "sky-drop", "uproar",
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


@pytest.mark.parametrize(("move", "chipped"), [(DIG, False), (DIVE, False), (FLY, True)])
def test_digging_and_diving_shelter_the_user_from_sandstorm_but_flying_does_not(move, chipped):
    user, foe, arena = duel()
    armed(user, move)
    arena.weather = weather("sandstorm")
    act(user, foe, arena)
    battle._weather_upkeep(1, (user, foe), arena.weather, [])
    assert (user.hp < user.max_hp) == chipped


@pytest.mark.parametrize(("types", "lands"), [(("poison",), True), (("normal",), False)])
def test_toxic_from_a_poison_type_reaches_a_foe_up_in_the_sky(types, lands):
    user, foe, arena = duel(user_types=types)
    armed(foe, FLY)
    act(foe, user, arena)
    used = resolve(user, foe, TOXIC, arena)
    assert (used.missed, foe.status) == (not lands, "toxic" if lands else None)


@pytest.mark.parametrize(("move", "power", "chance"), [
    (attack(905), abilities.SHEER_FORCE_POWER, 1.0), (attack(856), abilities.SHEER_FORCE_POWER, 1.0),
    (TACKLE, 1.0, 1.0)])
def test_sheer_force_powers_up_electro_shot_and_order_up_and_leaves_their_effects(move, power, chance):
    user, foe, _ = duel()
    user.combatant = battle.replace(user.combatant, ability="sheer-force")
    assert battle.hooks.ability(user, "modify_power", move, move.power, user, foe, None) == power
    assert battle.hooks.ability(user, "secondary_chance", move) == chance


@pytest.mark.parametrize(("ability", "foe_types", "forms"), [
    ("serene-grace", ("normal",), ["pirouette", "base"]), ("sheer-force", ("normal",), ["base", "base"]),
    ("serene-grace", ("ghost",), ["base", "base"])])
def test_relic_song_switches_meloetta_between_aria_and_pirouette_on_each_hit(ability, foe_types, forms):
    assert combatants.MOVE_FORMS[648] == {"pirouette": 10018}
    fighter, foe, arena = holder(ability, "pirouette", moves=(RELIC_SONG,))
    foe.combatant = battle.replace(foe.combatant, types=foe_types)
    seen = []
    for turn in (1, 2):
        act(fighter, foe, arena, seed=turn, turn=turn)
        seen.append(fighter.memory.get(FORM, "base"))
    assert seen == forms


@pytest.mark.parametrize("item", [None, "power-herb"])
def test_sky_drop_holds_the_foe_in_the_sky_until_it_drops_it(item):
    user, foe, arena, lift = lifted(item=item)
    assert (lift.effect, foe.hp, user.item) == ("sky-drop", foe.max_hp, item)
    assert act(foe, user, arena).blocked == "sky-drop" and user.hp == user.max_hp
    drop = act(user, foe, arena, turn=2)
    assert not drop.failed and foe.hp < foe.max_hp
    assert not act(foe, user, arena, turn=2).blocked


def test_sky_drop_lets_go_of_the_foe_once_its_user_faints():
    user, foe, arena, _ = lifted()
    user.hp = 0
    assert not act(foe, user, arena).blocked


@pytest.mark.parametrize(("substitute", "weight", "lifts"), [(True, 0, False), (False, 2000, False), (False, 1999, True)])
def test_sky_drop_cannot_lift_a_substitute_or_a_foe_of_200_kg(substitute, weight, lifts):
    user, foe, arena = facing(weight=weight)
    if substitute:
        foe.volatiles["substitute"] = 1
    used = act(user, foe, arena)
    assert (used.effect == "sky-drop", used.failed) == (lifts, not lifts)
    assert ("sky-drop" in user.volatiles) == lifts


@pytest.mark.parametrize(("types", "hurt"), [(("flying",), False), (("normal",), True)])
def test_sky_drop_does_nothing_to_a_flying_foe_when_it_drops_it(types, hurt):
    user, foe, arena, _ = lifted(foe_types=types)
    drop = act(user, foe, arena, turn=2)
    assert (drop.failed, foe.hp < foe.max_hp) == (not hurt, hurt)


def lifted(foe_types=("normal",), item=None):
    user, foe, arena = facing(foe_types)
    user.item = item
    return user, foe, arena, act(user, foe, arena)


def facing(foe_types=("normal",), **foe):
    arena = battle._Arena()
    arena.teams = (battle._Team((mon("사용자", ("normal",), moves=(SKY_DROP,)),), arena=arena),
                   battle._Team((battle.replace(mon("상대", foe_types, moves=(TACKLE,)), **foe),), arena=arena, side=1))
    return arena.teams[0].active, arena.teams[1].active, arena
