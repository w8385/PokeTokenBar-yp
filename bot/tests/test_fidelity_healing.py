import random

import pytest
from status_moves import data_move, pair, put, resolve, weather
from test_battle import TACKLE, mon

from ypoke import battle, items
from ypoke.battle import _Arena, _Team
from ypoke.effects import hooks

RECOVER, ROOST, SLACK_OFF, MILK_DRINK = data_move(105), data_move(355), data_move(303), data_move(208)
SOFT_BOILED, HEAL_ORDER, LIFE_DEW, JUNGLE_HEALING = data_move(135), data_move(456), data_move(791), data_move(816)
LUNAR_BLESSING, PURIFY, SWALLOW, SYNTHESIS = data_move(849), data_move(685), data_move(256), data_move(235)
MORNING_SUN, MOONLIGHT, SHORE_UP, HEAL_PULSE = data_move(234), data_move(236), data_move(659), data_move(505)
FLORAL_HEALING, AQUA_RING, INGRAIN, LEECH_SEED = data_move(666), data_move(392), data_move(275), data_move(73)
STRENGTH_SAP, WISH, U_TURN, HEALING_WISH = data_move(668), data_move(273), data_move(369), data_move(361)
LUNAR_DANCE, COURT_CHANGE, RAPID_SPIN, DEFOG = data_move(461), data_move(756), data_move(229), data_move(432)
STOCKPILE = data_move(254)
HALF_HEALS = (RECOVER, ROOST, SLACK_OFF, MILK_DRINK, SOFT_BOILED, HEAL_ORDER)


@pytest.mark.parametrize("move", HALF_HEALS, ids=lambda move: move.name)
@pytest.mark.parametrize(("max_hp", "healed"), ((235, 118), (325, 163), (234, 117)))
def test_a_half_heal_rounds_an_odd_max_hp_up(move, max_hp, healed):
    assert _healed(move, max_hp) == healed


@pytest.mark.parametrize(("move", "max_hp", "healed"), (
        (LIFE_DEW, 202, 51), (LIFE_DEW, 235, 59), (LIFE_DEW, 236, 59),
        (JUNGLE_HEALING, 202, 50), (JUNGLE_HEALING, 235, 59), (LUNAR_BLESSING, 202, 50), (LUNAR_BLESSING, 235, 59)))
def test_life_dew_rounds_a_quarter_half_up_and_jungle_healing_half_down(move, max_hp, healed):
    assert _healed(move, max_hp) == healed


@pytest.mark.parametrize(("max_hp", "healed"), ((175, 88), (235, 118)))
def test_purify_heals_half_rounded_up(max_hp, healed):
    user, foe, arena = _duel(max_hp)
    foe.status = "poison"
    resolve(user, foe, PURIFY, arena)
    assert user.hp - 1 == healed and foe.status is None


@pytest.mark.parametrize(("max_hp", "count", "healed"), ((103, 1, 26), (103, 2, 51), (235, 1, 59), (235, 2, 117)))
def test_swallow_heals_its_share_rounded_half_down(max_hp, count, healed):
    user, foe, arena = _duel(max_hp)
    for _ in range(count):
        resolve(user, foe, STOCKPILE, arena)
    assert resolve(user, foe, SWALLOW, arena).effect == "heal"
    assert user.hp - 1 == healed and "stockpile" not in user.memory


def test_swallow_at_full_hp_fails_but_still_spends_the_stockpile_and_its_defenses():
    user, foe, arena = _duel(235)
    for _ in range(2):
        resolve(user, foe, STOCKPILE, arena)
    user.hp = user.max_hp
    used = resolve(user, foe, SWALLOW, arena)
    assert used.failed and "stockpile" not in user.memory
    assert (user.stages["defense"], user.stages["special_defense"]) == (0, 0)


@pytest.mark.parametrize("move", (SYNTHESIS, MORNING_SUN, MOONLIGHT), ids=lambda move: move.name)
@pytest.mark.parametrize(("kind", "max_hp", "healed"), (("sun", 175, 117), ("rain", 235, 59), (None, 175, 87)))
def test_a_weather_heal_rounds_its_share_half_down(move, kind, max_hp, healed):
    assert _healed(move, max_hp, kind) == healed


def test_shore_up_heals_two_thirds_in_a_sandstorm_rounded_half_down():
    assert _healed(SHORE_UP, 175, "sandstorm") == 117


@pytest.mark.parametrize("move", (HEAL_PULSE, FLORAL_HEALING), ids=lambda move: move.name)
@pytest.mark.parametrize(("max_hp", "healed"), ((175, 88), (235, 118)))
def test_a_foe_heal_rounds_half_up(move, max_hp, healed):
    user, foe, arena = _duel(100, foe_max_hp=max_hp)
    resolve(user, foe, move, arena)
    assert foe.hp - 1 == healed


def test_floral_healing_in_grassy_terrain_heals_two_thirds_rounded_half_down():
    user, foe, arena = _duel(100, foe_max_hp=235)
    arena.terrain = "grassy-terrain"
    resolve(user, foe, FLORAL_HEALING, arena)
    assert foe.hp - 1 == 157


@pytest.mark.parametrize("move", (AQUA_RING, INGRAIN), ids=lambda move: move.name)
@pytest.mark.parametrize(("max_hp", "item", "healed"),
                         ((200, None, 12), (200, items.BIG_ROOT, 16), (210, None, 13), (210, items.BIG_ROOT, 17)))
def test_big_root_raises_the_ring_heal_by_5324_4096ths(move, max_hp, item, healed):
    user, foe, arena = _duel(max_hp, item=item)
    resolve(user, foe, move, arena)
    user.hp = 1
    _upkeep(battle._volatile_upkeep, user, foe, 1)
    assert user.hp - 1 == healed


@pytest.mark.parametrize(("foe_max_hp", "item", "healed"),
                         ((100, None, 12), (100, items.BIG_ROOT, 16), (180, None, 22), (180, items.BIG_ROOT, 29)))
def test_big_root_raises_what_leech_seed_gives_back(foe_max_hp, item, healed):
    teams, arena = pair((LEECH_SEED,))
    user, foe = teams[0].active, teams[1].active
    user.item, user.max_hp, user.hp = item, 200, 1
    foe.max_hp = foe.hp = foe_max_hp
    assert resolve(user, foe, LEECH_SEED, arena).effect == "leech-seed"
    _upkeep(battle._volatile_upkeep, user, foe, 1)
    assert (foe_max_hp - foe.hp, user.hp - 1) == (foe_max_hp // 8, healed)


@pytest.mark.parametrize(("title", "item", "foe_ability", "stage", "healed", "dropped"), (
        ("plain", None, None, 0, 120, True),
        ("big root", items.BIG_ROOT, None, 0, 156, True),
        ("clear body", None, "clear-body", 0, 120, False),
        ("huge power", None, "huge-power", 0, 120, True),
        ("raised", None, None, 2, 240, True),
        ("lowered", None, None, -2, 60, True)))
def test_strength_sap_heals_by_the_staged_unmodified_attack_even_when_the_drop_is_blocked(
        title, item, foe_ability, stage, healed, dropped):
    user, foe, arena = _duel(400, item=item, foe_ability=foe_ability)
    foe.stats["attack"], foe.stages["attack"] = 120, stage
    used = resolve(user, foe, STRENGTH_SAP, arena)
    assert used.effect == "heal" and user.hp - 1 == healed
    assert foe.stages["attack"] == stage - dropped


def test_strength_sap_heals_through_mist_and_a_choice_band():
    user, foe, arena = _duel(400)
    foe.item, arena.sides[1]["mist"] = "choice-band", 5
    foe.stats["attack"] = 120
    assert resolve(user, foe, STRENGTH_SAP, arena).effect == "heal" and user.hp - 1 == 120
    assert foe.stages["attack"] == 0


@pytest.mark.parametrize(("foe_ability", "failed"), ((None, False), ("clear-body", True)))
def test_strength_sap_at_full_hp_fails_only_when_the_drop_is_blocked(foe_ability, failed):
    user, foe, arena = _duel(400, foe_ability=foe_ability)
    user.hp = user.max_hp
    assert resolve(user, foe, STRENGTH_SAP, arena).failed is failed
    assert foe.stages["attack"] == (0 if failed else -1)


def test_strength_sap_fails_on_a_foe_at_minus_six():
    user, foe, arena = _duel(400)
    foe.stages["attack"] = -battle.MAX_STAGE
    assert resolve(user, foe, STRENGTH_SAP, arena).failed and user.hp == 1


def test_wish_heals_the_member_that_took_the_users_place():
    teams, arena = _squad((WISH, U_TURN), (TACKLE, U_TURN))
    wisher, replacement = teams[0].active, teams[0].fighters[1]
    wisher.max_hp = wisher.hp = 235
    _turn(teams, arena, 1, 0)
    _turn(teams, arena, 2, 1)
    assert teams[0].active is replacement and replacement.max_hp > 127
    assert replacement.hp == 127 and wisher.hp == 235 and "wish" not in arena.pending[0]


def test_wish_heals_its_user_when_it_stays_in():
    teams, arena = _squad((WISH, U_TURN), (TACKLE, U_TURN))
    wisher = teams[0].active
    wisher.max_hp, wisher.hp = 235, 1
    _turn(teams, arena, 1, 0)
    assert wisher.hp == 1
    _turn(teams, arena, 2, None)
    assert wisher.hp == 118


def test_wish_heals_the_replacement_of_a_user_knocked_out_the_turn_it_wished():
    teams, arena = _squad((WISH, U_TURN), (TACKLE, U_TURN))
    replacement = teams[0].fighters[1]
    teams[0].active.max_hp = 235
    _turn(teams, arena, 1, 0, faint=True)
    assert teams[0].active is replacement and replacement.hp == 10
    _turn(teams, arena, 2, None)
    assert replacement.hp == 127


def test_wish_is_lost_when_its_slot_is_empty_at_the_end_of_the_due_turn():
    teams, arena = _squad((WISH, U_TURN), (TACKLE, U_TURN))
    replacement = teams[0].fighters[1]
    teams[0].active.max_hp = 235
    _turn(teams, arena, 1, 0)
    _turn(teams, arena, 2, None, faint=True)
    assert teams[0].active is replacement
    _turn(teams, arena, 3, None)
    assert replacement.hp == 10 and "wish" not in arena.pending[0]


@pytest.mark.parametrize(("move", "need", "spent"), (
        (HEALING_WISH, "hurt", True), (HEALING_WISH, "status", True), (HEALING_WISH, "pp", False),
        (HEALING_WISH, "none", False), (LUNAR_DANCE, "hurt", True), (LUNAR_DANCE, "status", True),
        (LUNAR_DANCE, "pp", True), (LUNAR_DANCE, "none", False)))
def test_healing_wish_waits_for_a_member_that_needs_it(move, need, spent):
    teams, arena = _squad((move,), (TACKLE, U_TURN), third=True)
    second, third = teams[0].fighters[1], teams[0].fighters[2]
    second.hp = second.max_hp if need != "hurt" else 50
    second.status = "burn" if need == "status" else None
    second.pp[1] -= 5 if need == "pp" else 0
    _turn(teams, arena, 1, 0)
    assert teams[0].active is second and second.hp == second.max_hp and second.status is None
    assert second.pp[1] == (U_TURN.pp - 5 if need == "pp" and move is HEALING_WISH else U_TURN.pp)
    assert ("healing-wish" in arena.hazards[0]) is not spent
    _turn(teams, arena, 2, 1)
    assert teams[0].active is third and (third.hp == third.max_hp) is not spent
    assert "healing-wish" not in arena.hazards[0]


def test_court_change_leaves_a_waiting_healing_wish_on_its_side_and_spin_ignores_it():
    teams, arena = _squad((HEALING_WISH,), (RAPID_SPIN, U_TURN), third=True)
    teams[0].fighters[1].hp = teams[0].fighters[1].max_hp
    _turn(teams, arena, 1, 0)
    assert "healing-wish" in arena.hazards[0]
    assert not hooks.move(RAPID_SPIN, "wanted", teams[0], teams[1], 0, arena, arena.weather.kind, default=False)
    assert not hooks.move(DEFOG, "wanted", teams[0], teams[1], 0, arena, arena.weather.kind, default=False)
    arena.hazards[1]["spikes"] = 1
    resolve(teams[1].active, teams[0].active, COURT_CHANGE, arena)
    assert arena.hazards == [{"healing-wish": 1, "spikes": 1}, {}]
    for clearer in (DEFOG, RAPID_SPIN):
        arena.hazards[0]["spikes"] = 1
        resolve(teams[0].active, teams[1].active, clearer, arena)
        assert arena.hazards[0] == {"healing-wish": 1}, clearer.name


def _healed(move, max_hp, kind=None):
    user, foe, arena = _duel(max_hp)
    if kind:
        arena.weather = weather(kind)
    resolve(user, foe, move, arena, weather=arena.weather)
    return user.hp - 1


def _duel(max_hp, foe_max_hp=None, item=None, foe_ability=None):
    arena = _Arena()
    user = put(mon("사용자", ("normal",)), arena, item=item)
    foe = put(mon("상대", ("normal",)), arena, 1, ability=foe_ability)
    user.max_hp, user.hp = max_hp, 1
    if foe_max_hp:
        foe.max_hp, foe.hp = foe_max_hp, 1
    return user, foe, arena


def _upkeep(step, user, foe, turn):
    events = []
    step(turn, (user, foe), events, random.Random(0))
    return events


def _squad(user_moves, next_moves, third=False):
    """The user, then a member at 10 HP with `next_moves` and with `third` a member at 5 HP, against a foe."""
    arena = _Arena()
    members = (mon("사용자", ("normal",), moves=tuple(user_moves)), mon("다음", ("normal",), moves=tuple(next_moves)),
               *((mon("셋째", ("normal",)),) if third else ()))
    teams = (_Team(members, arena=arena), _Team((mon("상대", ("normal",)),), arena=arena, side=1))
    arena.teams = teams
    for index, hp in ((1, 10), (2, 5))[:len(members) - 1]:
        teams[0].place(index, battle._Fighter.enter(members[index]))
        teams[0].fighters[index].hp = hp
    return teams, arena


def _turn(teams, arena, turn, index, faint=False):
    """Side 0 uses move `index` (none when None) and pivots out if it does; with `faint` the user is knocked out
    after it moves. Then the end of the turn runs, sending in a replacement."""
    arena.turn = turn
    rng = random.Random(0)
    if index is not None:
        fighters = (teams[0].active, teams[1].active)
        used = battle._act(turn, 0, fighters, index, arena.weather, rng, arena)
        if battle._pivots(teams[0], used, fighters[0].combatant.moves[index]):
            battle._pivot(teams, 0, turn, arena, arena.weather, rng, [])
    if faint:
        teams[0].active.hp = 0
    battle._end_of_turn(turn, teams, arena.weather, arena, rng, [])
