"""Weather moves read the weather as it acts on one Pokémon (Showdown's `effectiveWeather`): a Utility Umbrella keeps
sun and rain off its holder, and a Mega Sol mover's moves act in sun whatever the item. Accuracy reads the target's
weather (Hurricane, Thunder, the three storms), power, type, healing and stages the user's (Solar Beam, Solar Blade,
Weather Ball, Morning Sun, Synthesis, Moonlight, Growth), Hydro Steam's sun boost the user's and the Fire and Water
boost the target's, and sun keeps the target from freezing. Values are pinned to Showdown at `SHOWDOWN_COMMIT`."""

import pytest
from attacks import first_seed
from status_moves import put, resolve, weather
from test_battle import mon

from ypoke import battle, move_power
from ypoke.battle import _Arena
from ypoke.moves import from_data

UMBRELLA = "utility-umbrella"
HURRICANE, THUNDER = from_data(542), from_data(87)
BLEAKWIND_STORM, WILDBOLT_STORM, SANDSEAR_STORM = from_data(846), from_data(847), from_data(848)
SOLAR_BEAM, SOLAR_BLADE, WEATHER_BALL, HYDRO_STEAM = from_data(76), from_data(669), from_data(311), from_data(876)
MORNING_SUN, SYNTHESIS, MOONLIGHT, GROWTH = from_data(234), from_data(235), from_data(236), from_data(74)
STORMS = (BLEAKWIND_STORM, WILDBOLT_STORM, SANDSEAR_STORM)
ICE_BEAM = from_data(58)


def facing(kind=None, user_item=None, foe_item=None, user_ability=None):
    arena = _Arena()
    if kind:
        arena.weather = weather(kind)
    user = put(mon("사용자", ("normal",)), arena, item=user_item, ability=user_ability)
    foe = put(mon("상대", ("normal",)), arena, 1, item=foe_item)
    return user, foe, arena


def aim(move, kind, **items):
    user, foe, arena = facing(kind, **items)
    return battle._aim(user, foe, move, arena.weather)


@pytest.mark.parametrize("move", [HURRICANE, THUNDER])
def test_rain_sure_hit_and_sun_fifty_read_the_targets_weather(move):
    assert not aim(move, "rain").checks
    assert aim(move, "rain", user_item=UMBRELLA).checks is False
    sheltered = aim(move, "rain", foe_item=UMBRELLA)
    assert sheltered.checks and sheltered.accuracy == 70
    assert aim(move, "sun").accuracy == 50 and aim(move, "sun", user_item=UMBRELLA).accuracy == 50
    assert aim(move, "sun", foe_item=UMBRELLA).accuracy == 70
    assert aim(move, None).checks and aim(move, None).accuracy == 70


@pytest.mark.parametrize("move", STORMS)
def test_the_storms_never_miss_in_rain_unless_the_target_holds_an_umbrella(move):
    assert not aim(move, "rain").checks and not aim(move, "rain", user_item=UMBRELLA).checks
    sheltered = aim(move, "rain", foe_item=UMBRELLA)
    assert sheltered.checks and sheltered.accuracy == 80
    assert aim(move, None).checks and aim(move, None).accuracy == 80
    assert aim(move, "sun").accuracy == 80


def test_the_storms_keep_their_secondary_effects():
    assert BLEAKWIND_STORM.stat_changes == (("speed", -1),) and BLEAKWIND_STORM.stat_chance == 30
    assert (WILDBOLT_STORM.ailment, WILDBOLT_STORM.ailment_chance) == ("paralysis", 20)
    assert (SANDSEAR_STORM.ailment, SANDSEAR_STORM.ailment_chance) == ("burn", 20)


def test_a_mega_sol_user_aims_in_sun_whatever_the_umbrellas():
    for items in ({}, {"foe_item": UMBRELLA}, {"user_item": UMBRELLA}):
        aimed = aim(THUNDER, "rain", user_ability="mega-sol", **items)
        assert aimed.checks and aimed.accuracy == 50


@pytest.mark.parametrize("kind", ["rain", "sun"])
def test_the_ai_estimates_accuracy_in_the_targets_weather(kind):
    user, foe, _ = facing(kind)
    _, sheltered, _ = facing(kind, foe_item=UMBRELLA)
    open_score = battle._damage_score(user, foe, THUNDER, kind)
    umbrella_score = battle._damage_score(user, sheltered, THUNDER, kind)
    assert umbrella_score / open_score == pytest.approx(0.7 if kind == "rain" else 70 / 50)


def test_the_ai_finishes_only_with_a_move_that_cannot_miss_in_the_targets_weather():
    user, foe, _ = facing("rain")
    _, sheltered, _ = facing("rain", foe_item=UMBRELLA)
    foe.hp = sheltered.hp = 1
    assert battle._surely_finishes(user, foe, THUNDER, "rain")
    assert not battle._surely_finishes(user, sheltered, THUNDER, "rain")


@pytest.mark.parametrize(("item", "ability", "charges"), [
    (None, None, False), (UMBRELLA, None, True), (UMBRELLA, "mega-sol", False)])
def test_solar_beam_skips_its_charge_in_sun_on_the_user(item, ability, charges):
    kind = "rain" if ability else "sun"
    user, foe, arena = facing(kind, user_item=item, user_ability=ability)
    assert (resolve(user, foe, SOLAR_BEAM, arena).effect == "charge-turn") is charges
    user, foe, _ = facing(kind, user_item=item, user_ability=ability)
    share = battle._move_score(user, foe, SOLAR_BEAM, kind) / battle._damage_score(user, foe, SOLAR_BEAM, kind)
    assert share == pytest.approx(0.5 if charges else 1.0)


@pytest.mark.parametrize(("move", "full"), [(SOLAR_BEAM, 120), (SOLAR_BLADE, 125)])
def test_solar_moves_are_not_weakened_in_rain_on_an_umbrella_holder(move, full):
    def power(kind, **items):
        user, foe, _ = facing(kind, **items)
        return move_power.power(move, user, foe, kind, 1.0)

    assert power("rain") == full / 2 and power("rain", user_item=UMBRELLA) == full
    assert power("rain", foe_item=UMBRELLA) == full / 2
    assert power("sandstorm", user_item=UMBRELLA) == full / 2 and power(None, user_item=UMBRELLA) == full


@pytest.mark.parametrize(("kind", "kept"), [("sun", "fire"), ("rain", "water"), ("sandstorm", "rock")])
def test_weather_ball_is_a_plain_normal_move_for_an_umbrella_holder_in_sun_or_rain(kind, kept):
    def shape(**items):
        user, foe, _ = facing(kind, **items)
        return move_power.typed(WEATHER_BALL, kind, user).type, move_power.power(WEATHER_BALL, user, foe, kind, 1.0)

    assert shape() == (kept, 100) and shape(foe_item=UMBRELLA) == (kept, 100)
    assert shape(user_item=UMBRELLA) == (("rock", 100) if kind == "sandstorm" else ("normal", 50))


@pytest.mark.parametrize("move", [MORNING_SUN, SYNTHESIS, MOONLIGHT])
@pytest.mark.parametrize(("kind", "plain", "umbrella"), [
    (None, (1, 2), (1, 2)), ("sun", (2, 3), (1, 2)), ("rain", (1, 4), (1, 2)), ("sandstorm", (1, 4), (1, 4))])
def test_weather_heals_read_the_weather_on_the_user(move, kind, plain, umbrella):
    for item, (part, whole) in ((None, plain), (UMBRELLA, umbrella)):
        user, foe, arena = facing(kind, user_item=item)
        user.hp = 1
        resolve(user, foe, move, arena)
        assert user.hp == 1 + (2 * user.max_hp * part + whole - 1) // (2 * whole)


def test_a_mega_sol_umbrella_holder_heals_two_thirds_in_rain():
    user, foe, arena = facing("rain", user_item=UMBRELLA, user_ability="mega-sol")
    user.hp = 1
    resolve(user, foe, MORNING_SUN, arena)
    assert user.hp == 1 + user.max_hp * 2 // 3


@pytest.mark.parametrize(("kind", "user_item", "foe_item", "boost"), [
    ("sun", None, None, 1.5), ("sun", UMBRELLA, None, 0.5), ("sun", None, UMBRELLA, 1.5), ("sun", UMBRELLA, UMBRELLA, 1.0),
    ("rain", None, None, 1.5), ("rain", UMBRELLA, None, 1.5), ("rain", None, UMBRELLA, 1.0), (None, None, None, 1.0)])
def test_hydro_steam_takes_its_sun_boost_from_the_users_weather(kind, user_item, foe_item, boost):
    user, foe, _ = facing(kind, user_item=user_item, foe_item=foe_item)
    assert battle._weather_boost(HYDRO_STEAM, kind, user, foe) == boost


@pytest.mark.parametrize(("kind", "foe_item", "frozen"), [
    (None, None, True), ("sun", None, False), ("sun", UMBRELLA, True), ("rain", None, True)])
def test_sun_keeps_a_pokemon_from_freezing_unless_it_holds_an_umbrella(kind, foe_item, frozen):
    seed = first_seed(lambda seed: freezes(None, None, seed))
    assert freezes(kind, foe_item, seed) is frozen


def freezes(kind, foe_item, seed):
    user, foe, arena = facing(kind, foe_item=foe_item)
    resolve(user, foe, ICE_BEAM, arena, seed=seed)
    return foe.status == "freeze"


@pytest.mark.parametrize(("item", "stages"), [(None, 2), (UMBRELLA, 1)])
def test_growth_doubles_only_in_sun_on_the_user(item, stages):
    user, foe, arena = facing("sun", user_item=item)
    resolve(user, foe, GROWTH, arena)
    assert (user.stages["attack"], user.stages["special_attack"]) == (stages, stages)
