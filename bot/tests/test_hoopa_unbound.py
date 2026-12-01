import pytest
from attacks import attack, duel
from test_attack_two_turn import act, armed

from fixed_clock import fixed_now
from ypoke import battle, pokeapi
from ypoke.battle import Change
from ypoke.effects.callers import transform
from ypoke.pokeapi import PokeAPIService
from ypoke.store import Store
from ypoke.upload_server import PartyError, check_moves

CONFINED, UNBOUND = 720, 10086
HYPERSPACE_HOLE, HYPERSPACE_FURY, PSYCHIC = 593, 621, 94
FURY = attack(HYPERSPACE_FURY)


def test_hyperspace_fury_from_hoopa_unbound_breaks_protect_and_lowers_its_own_defense():
    user, foe, fury = fury_on_a_protected_foe(UNBOUND)
    assert fury.defender_hp < 100 and not fury.blocked
    assert Change(1, foe.combatant.name, "guard-lifted") in fury.changes and "protect" not in foe.volatiles
    assert user.stages["defense"] == -1


@pytest.mark.parametrize("pokemon_id", [CONFINED, None, 25])
def test_hyperspace_fury_fails_from_any_other_pokemon(pokemon_id):
    user, foe, fury = fury_on_a_protected_foe(pokemon_id)
    assert fury.defender_hp == 100 and "protect" in foe.volatiles and user.stages["defense"] == 0
    assert battle._move_score(user, foe, FURY, None) == 0.0


def test_a_pokemon_transformed_into_hoopa_unbound_can_use_hyperspace_fury():
    user, foe, arena = duel(foe_types=("psychic",))
    armed(foe, FURY)
    as_hoopa(foe, UNBOUND)
    transform(user, foe)
    assert act(user, foe, arena).defender_hp < 100


def fury_on_a_protected_foe(pokemon_id):
    user, foe, arena = duel(foe_types=("psychic",))
    armed(user, FURY)
    as_hoopa(user, pokemon_id)
    foe.volatiles["protect"] = True
    return user, foe, act(user, foe, arena)


def as_hoopa(fighter, pokemon_id):
    fighter.combatant = battle.replace(fighter.combatant, pokemon_id=pokemon_id)


def test_the_unbound_variety_brings_its_own_types_stats_and_ability(api):
    unbound = api.pokemon(UNBOUND)
    assert unbound["types"] == ["psychic", "dark"]
    assert list(unbound["base"].values()) == [80, 160, 60, 170, 130, 80]
    assert [entry["name"] for entry in api.abilities(UNBOUND)] == ["magician"]


def test_an_unbound_upload_with_hyperspace_fury_passes_and_one_still_holding_the_hole_does_not(api):
    check_moves([{"pokemon_id": UNBOUND, "level": 50, "moves": [HYPERSPACE_FURY, PSYCHIC]}], api.attacking_moves)
    check_moves([{"pokemon_id": CONFINED, "level": 50, "moves": [HYPERSPACE_HOLE, PSYCHIC]}], api.attacking_moves)
    with pytest.raises(PartyError):
        check_moves([{"pokemon_id": UNBOUND, "level": 50, "moves": [HYPERSPACE_HOLE]}], api.attacking_moves)


@pytest.fixture
def api(tmp_path, monkeypatch):
    bodies = {
        "pokemon/10086": pokemon_body("hoopa-unbound", HYPERSPACE_FURY, PSYCHIC),
        "pokemon/720": pokemon_body("hoopa", HYPERSPACE_HOLE, PSYCHIC),
        "pokemon-species/720": {"names": [{"language": {"name": "ko"}, "name": "후파"}]},
        f"move/{HYPERSPACE_FURY}": move_body(HYPERSPACE_FURY, "dark"),
        f"move/{HYPERSPACE_HOLE}": move_body(HYPERSPACE_HOLE, "psychic"),
        f"move/{PSYCHIC}": move_body(PSYCHIC, "psychic"),
    }
    monkeypatch.setattr(pokeapi, "_get_json", lambda url: bodies["/".join(url.rstrip("/").rsplit("/", 2)[-2:])])
    return PokeAPIService(Store(str(tmp_path / "bot.sqlite3"), fixed_now))


def pokemon_body(name, *learned):
    return {
        "name": name, "species": {"url": "https://pokeapi.co/api/v2/pokemon-species/720/"}, "weight": 4900,
        "types": [{"slot": 2, "type": {"name": "dark"}}, {"slot": 1, "type": {"name": "psychic"}}],
        "stats": [{"stat": {"name": stat}, "base_stat": value} for stat, value in zip(
            ("hp", "attack", "defense", "special-attack", "special-defense", "speed"), (80, 160, 60, 170, 130, 80))],
        "abilities": [{"ability": {"name": "magician", "url": "https://pokeapi.co/api/v2/ability/170/"},
                       "slot": 1, "is_hidden": False}],
        "moves": [{"move": {"name": f"m{move_id}", "url": f"https://pokeapi.co/api/v2/move/{move_id}/"},
                   "version_group_details": [{"level_learned_at": 1, "move_learn_method": {"name": "level-up"},
                                              "version_group": {"name": "scarlet-violet",
                                                                "url": "https://pokeapi.co/api/v2/version-group/25/"}}]}
                  for move_id in learned],
    }


def move_body(move_id, kind):
    return {"id": move_id, "names": [], "name": f"move-{move_id}", "type": {"name": kind}, "power": 100,
            "damage_class": {"name": "special"}, "accuracy": 100, "pp": 5, "priority": 0, "meta": None}
