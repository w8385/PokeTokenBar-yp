from dataclasses import replace

import pytest
from attacks import attack
from status_moves import data_move
from test_battle import TACKLE, mon
from test_tera_items import MEGA
from test_tera_items import mon as mega_mon

from ypoke import battle, gym_battle, narration
from ypoke.battle_events import AbilityAct, AbilityTrigger, Action, HazardDamage, MegaEvolution, SendOut
from ypoke.effects import switching

ROAR, WHIRLWIND, DRAGON_TAIL, CIRCLE_THROW = data_move(46), data_move(18), attack(525), attack(509)
PROTECT, SUBSTITUTE, INGRAIN, STEALTH_ROCK = data_move(182), data_move(164), data_move(275), data_move(446)
PHAZERS = (ROAR, WHIRLWIND, DRAGON_TAIL, CIRCLE_THROW)
BENCH = ("둘째", "셋째")


def fight(monkeypatch, user, foes, seed=0, turns=1, picks=None, carried=()):
    """`simulate` for `turns` turns with each side using the move `picks[(side, turn)]` (default its first)."""
    picks = picks or {}
    monkeypatch.setattr(battle, "_choose", lambda teams, side, arena, weather: picks.get((side, arena.turn), 0))
    monkeypatch.setattr(battle, "TURN_LIMIT", turns)
    return battle.simulate((user, foes), seed, carried)


def user(*moves, ability=None, item=None, **stats):
    return battle.replace(mon("사용자", ("normal",), moves=moves, **stats), ability=ability, item=item)


def foes(*bench, ability=None, moves=(TACKLE,), item=None, lead_types=("normal",)):
    lead = battle.replace(mon("선봉", lead_types, moves=moves), ability=ability, item=item)
    return (lead, *(mon(name, ("normal",)) for name in bench))


def of(result, kind, turn=1, side=None):
    return [event for event in result.events if isinstance(event, kind) and getattr(event, "turn", turn) == turn
            and (side is None or event.side == side)]


def landed(monkeypatch, move, foe_team, **kwargs):
    """The first seed's run whose user's move did not miss."""
    for seed in range(50):
        result = fight(monkeypatch, user(move, **kwargs), foe_team, seed=seed)
        if not of(result, Action, side=0)[0].missed:
            return result
    raise AssertionError("every seed missed")


@pytest.mark.parametrize("move", PHAZERS, ids=lambda move: move.name)
def test_each_phazing_move_drags_in_a_random_member_of_the_foes_bench(monkeypatch, move):
    entered = set()
    for seed in range(40):
        result = fight(monkeypatch, user(move), foes(*BENCH), seed=seed)
        used = of(result, Action, side=0)[0]
        if used.missed:
            continue
        sent = of(result, SendOut, side=1)
        assert len(sent) == 1 and result.events.index(sent[0]) > result.events.index(used)
        entered.add(sent[0].member)
    assert entered == {1, 2}


@pytest.mark.parametrize(("move", "failed"), [(ROAR, True), (WHIRLWIND, True), (DRAGON_TAIL, False),
                                              (CIRCLE_THROW, False)], ids=lambda value: getattr(value, "name", ""))
def test_with_no_member_waiting_roar_fails_and_dragon_tail_only_deals_damage(monkeypatch, move, failed):
    result = landed(monkeypatch, move, foes())
    used = of(result, Action, side=0)[0]
    assert not of(result, SendOut, side=1)
    assert used.failed == failed and (used.defender_hp < 100) != failed


@pytest.mark.parametrize("move", PHAZERS, ids=lambda move: move.name)
def test_the_dragged_in_member_does_not_act_that_turn(monkeypatch, move):
    result = landed(monkeypatch, move, foes(*BENCH, moves=(ROAR,)), speed=200)
    assert [event.side for event in of(result, Action)] == [0]


@pytest.mark.parametrize("move", (ROAR, WHIRLWIND, DRAGON_TAIL), ids=lambda move: move.name)
def test_a_phazing_move_moves_after_a_slower_foes_attack(monkeypatch, move):
    result = landed(monkeypatch, move, foes(*BENCH), speed=200)
    assert [event.side for event in of(result, Action)] == [1, 0]


@pytest.mark.parametrize(("ability", "move"), [(ability, move) for ability in ("suction-cups", "guard-dog")
                                               for move in (ROAR, WHIRLWIND)])
def test_suction_cups_and_guard_dog_make_roar_fail(monkeypatch, ability, move):
    result = fight(monkeypatch, user(move), foes(*BENCH, ability=ability))
    used = of(result, Action, side=0)[0]
    assert (used.failed, used.blocked, of(result, SendOut, side=1)) == (True, ability, [])


@pytest.mark.parametrize("ability", ("suction-cups", "guard-dog"))
def test_suction_cups_and_guard_dog_hold_against_dragon_tail_and_say_so(monkeypatch, ability):
    result = landed(monkeypatch, DRAGON_TAIL, foes(*BENCH, ability=ability))
    assert not of(result, SendOut, side=1)
    assert [(act.ability, act.effect) for act in of(result, AbilityAct, side=1)] == [(ability, switching.ANCHORED)]


@pytest.mark.parametrize("move", PHAZERS, ids=lambda move: move.name)
def test_mold_breaker_drags_a_suction_cups_holder_out(monkeypatch, move):
    result = landed(monkeypatch, move, foes(*BENCH, ability="suction-cups"), ability="mold-breaker")
    assert len(of(result, SendOut, side=1)) == 1


@pytest.mark.parametrize("move", PHAZERS, ids=lambda move: move.name)
def test_ingrain_holds_the_foe_in(monkeypatch, move):
    for seed in range(50):
        result = fight(monkeypatch, user(move), foes(*BENCH, moves=(INGRAIN,)), seed=seed, turns=2,
                       picks={(0, 1): None})
        used = of(result, Action, turn=2, side=0)[0]
        if not used.missed:
            break
    assert not of(result, SendOut, turn=2, side=1)
    assert used.blocked == ("ingrain" if move in (ROAR, WHIRLWIND) else "")


@pytest.mark.parametrize(("move", "dragged"), [(ROAR, True), (WHIRLWIND, True), (DRAGON_TAIL, False),
                                               (CIRCLE_THROW, False)], ids=lambda value: getattr(value, "name", ""))
def test_roar_passes_a_substitute_and_dragon_tail_only_breaks_into_it(monkeypatch, move, dragged):
    result = landed(monkeypatch, move, foes(*BENCH, moves=(SUBSTITUTE,)))
    assert of(result, Action, side=1)[0].effect == "substitute"
    assert bool(of(result, SendOut, side=1)) == dragged


@pytest.mark.parametrize(("move", "dragged"), [(ROAR, True), (WHIRLWIND, True), (DRAGON_TAIL, False),
                                               (CIRCLE_THROW, False)], ids=lambda value: getattr(value, "name", ""))
def test_roar_passes_protect_and_dragon_tail_does_not(monkeypatch, move, dragged):
    result = fight(monkeypatch, user(move), foes(*BENCH, moves=(PROTECT,)))
    assert of(result, Action, side=1)[0].effect == "protect"
    assert bool(of(result, SendOut, side=1)) == dragged
    assert of(result, Action, side=0)[0].blocked == ("" if dragged else "protect")


@pytest.mark.parametrize("move", PHAZERS, ids=lambda move: move.name)
def test_the_dragged_in_member_takes_the_hazards_and_its_entry_ability_acts(monkeypatch, move):
    bench = (battle.replace(mon("둘째", ("normal",)), ability="intimidate"),)
    for seed in range(50):
        result = fight(monkeypatch, user(STEALTH_ROCK, move), (foes()[0], *bench), seed=seed, turns=2,
                       picks={(0, 2): 1})
        if not of(result, Action, turn=2, side=0)[0].missed:
            break
    sent = of(result, SendOut, turn=2, side=1)
    hurt = of(result, HazardDamage, turn=2, side=1)
    assert len(sent) == 1 and len(hurt) == 1 and result.events.index(hurt[0]) > result.events.index(sent[0])
    assert [trigger.ability for trigger in result.events[result.events.index(hurt[0]):]
            if isinstance(trigger, AbilityTrigger)] == ["intimidate"]


def test_magic_bounce_turns_roar_back_on_its_user(monkeypatch):
    result = fight(monkeypatch, (user(ROAR), mon("후속", ("normal",))), foes(*BENCH, ability="magic-bounce"))
    assert of(result, Action, side=0)[0].blocked == "magic-bounce"
    assert [event.side for event in of(result, SendOut)] == [0]


def test_dragon_tail_drags_even_when_rocky_helmet_knocks_its_user_out(monkeypatch):
    team = (user(DRAGON_TAIL, speed=200), mon("후속", ("normal",)))
    for seed in range(50):
        result = fight(monkeypatch, team, foes(*BENCH, item="rocky-helmet", moves=(STEALTH_ROCK,)), seed=seed,
                       carried=(battle.Carry(1),))
        used = of(result, Action, side=0)[0]
        if not used.missed:
            break
    assert used.attacker_hp == 0
    assert len(of(result, SendOut, side=1)) == 1


def test_a_dragged_out_member_comes_back_later_with_the_hp_it_left_with_and_the_replay_follows(monkeypatch):
    result = fight(monkeypatch, user(ROAR, TACKLE), foes("둘째"), turns=3, picks={(0, 1): 1})
    assert [(event.turn, event.member) for event in result.events if isinstance(event, SendOut)] == [(2, 1), (3, 0)]
    hp_left = of(result, Action, turn=1, side=0)[0].defender_hp
    replay = gym_battle._events(result, ([0], [0, 1]), ())
    switches = [event for event in replay if event["type"] == "switch" and event["side"] == 1]
    assert [(event["turn"], event["member"], event["hp"]) for event in switches] == [
        (0, 0, 100), (2, 1, 100), (3, 0, hp_left)]
    assert narration.battle_turns(result)


@pytest.mark.parametrize(("move", "foe_team", "line"), [
    (ROAR, foes(*BENCH), "🔵 사용자 › 울부짖기 🌪️상대를 강제로 교체시켰다"),
    (ROAR, foes(*BENCH, ability="suction-cups"), "🔵 사용자 › 울부짖기 → [흡반]에 막힘"),
    (DRAGON_TAIL, foes(*BENCH, ability="guard-dog"), "🔴 선봉 [파수견] 교체되지 않는다"),
])
def test_the_narration_says_what_a_phazing_move_did(monkeypatch, move, foe_team, line):
    result = landed(monkeypatch, move, foe_team)
    assert line in [text for _, lines in narration.battle_turns(result) for text in lines]


def test_the_narration_says_ingrain_held(monkeypatch):
    result = fight(monkeypatch, user(ROAR), foes(*BENCH, moves=(INGRAIN,)), turns=2, picks={(0, 1): None})
    assert "🔵 사용자 › 울부짖기 → 🌱뿌리를 박아 버텼다" in [text for _, lines in narration.battle_turns(result)
                                                     for text in lines]


def test_roar_before_a_gym_finale_never_brings_out_the_ace_or_its_mega_early(monkeypatch):
    trainer = (mega_mon("메가1", mega=MEGA), mega_mon("둘째"), mega_mon("에이스", mega=MEGA))
    dragged = set()
    for seed in range(20):
        monkeypatch.setattr(battle, "_choose", lambda teams, side, arena, weather: 0)
        monkeypatch.setattr(battle, "TURN_LIMIT", 4)
        result = battle.simulate(((user(ROAR, hp=255),), trainer), seed, finale=2)
        sent = [event.member for event in result.events if isinstance(event, SendOut) and event.side == 1]
        dragged.update(sent)
        assert 2 not in sent
        assert [event.pokemon for event in result.events if isinstance(event, MegaEvolution)] == ["메가1"]
        assert not [event for event in gym_battle._events(result, ([0], [0, 1, 2]), (), finale=2)
                    if event["type"] == "finale"]
    assert dragged == {0, 1}


def test_the_ace_comes_out_with_its_line_and_mega_once_the_members_before_it_fall(monkeypatch):
    trainer = (mega_mon("메가1", mega=MEGA), mega_mon("둘째"), mega_mon("에이스", mega=MEGA))
    attacker = replace(user(ROAR, TACKLE, speed=200), base=battle.BaseStats(255, 255, 100, 255, 100, 200))
    monkeypatch.setattr(battle, "_choose", lambda teams, side, arena, weather: int(side == 0 and arena.turn > 1))
    monkeypatch.setattr(battle, "TURN_LIMIT", 10)
    result = battle.simulate(((attacker,), trainer), 0, finale=2)
    entrance = next(event for event in result.events if isinstance(event, SendOut) and event.member == 2)
    falls = [event for event in result.events[:result.events.index(entrance)]
             if isinstance(event, Action) and event.side == 0 and event.knockout]
    assert len(falls) == 2
    assert [event.pokemon for event in result.events if isinstance(event, MegaEvolution)] == ["메가1", "에이스"]
    finale = [event["turn"] for event in gym_battle._events(result, ([0], [0, 1, 2]), (), finale=2)
              if event["type"] == "finale"]
    assert finale == [entrance.turn]


@pytest.mark.parametrize(("stages", "bench", "ability", "wanted"), [
    (2, BENCH, None, True), (1, BENCH, None, False), (2, (), None, False), (2, BENCH, "suction-cups", False)])
def test_the_chooser_roars_away_raised_stages_when_a_member_waits(stages, bench, ability, wanted):
    arena = battle._Arena()
    teams = (battle._Team((user(ROAR),), arena=arena), battle._Team(foes(*bench, ability=ability), arena=arena, side=1))
    arena.teams = teams
    teams[1].active.stages["attack"] = stages
    assert bool(battle.hooks.move(ROAR, "wanted", teams[0], teams[1], 0, arena, None)) == wanted
