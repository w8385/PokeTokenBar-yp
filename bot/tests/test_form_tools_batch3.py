import pytest

from ypoke import battle_data, remote_train, training_editor
from ypoke.remote_ops import View
from ypoke.upload_server import _form_option

ORICORIO_FORMS = [{"form": "baile", "pokemon_id": 741, "ability": None, "tools": ["redNectar"]},
                  {"form": "pom-pom", "pokemon_id": 10123, "ability": None, "tools": ["yellowNectar"]},
                  {"form": "pau", "pokemon_id": 10124, "ability": None, "tools": ["pinkNectar"]},
                  {"form": "sensu", "pokemon_id": 10125, "ability": None, "tools": ["purpleNectar"]}]
ORICORIO = {"id": "p1", "pokemon_id": 741, "form": "baile", "form_tool": "purpleNectar", "forms": ORICORIO_FORMS}
DUSK_MANE = {"id": "p2", "pokemon_id": 10155, "form": "dusk", "form_tool": "nSolarizer", "forms": [
    {"form": "normal", "pokemon_id": 800, "ability": None, "tools": ["nSolarizer"]},
    {"form": "dusk", "pokemon_id": 10155, "ability": None, "tools": ["nSolarizer"]},
    {"form": "dawn", "pokemon_id": 10156, "ability": None, "tools": ["nSolarizer", "nLunarizer"]}]}
ZYGARDE = {"id": "p3", "pokemon_id": 718, "form": "fifty", "form_tool": "zygardeCube", "forms": [
    {"form": "fifty", "pokemon_id": 718, "ability": None},
    {"form": "ten-power-construct", "pokemon_id": 10118, "ability": "power-construct"}]}


def bag_of(*keys):
    lines = [{"key": key, "name": key, "count": 1} for key in keys]
    return View(party=[], pool=[], bag=lines, wallet=0, shop=[], uploaded_at="", remote_ops=True, pending=())


def change(member, form, pokemon_id, *keys):
    return remote_train._form_change(bag_of(*keys), member, {"form": form, "to_pokemon_id": pokemon_id})


def offered(member, *keys):
    select = training_editor._form_select(bag_of(*keys), member)
    return [] if select is None else [option["value"].split("|")[1] for option in select["options"]]


@pytest.mark.parametrize(("form", "pokemon_id", "nectar"), [
    ("pom-pom", 10123, "yellowNectar"), ("pau", 10124, "pinkNectar"), ("sensu", 10125, "purpleNectar")])
def test_each_oricorio_style_takes_its_own_nectar(form, pokemon_id, nectar):
    apply, reason = change(ORICORIO, form, pokemon_id, nectar)
    assert reason is None and apply is not None
    assert change(ORICORIO, form, pokemon_id, *{"yellowNectar", "pinkNectar", "purpleNectar"} - {nectar}) == (
        None, remote_train.NO_ITEM)


def test_a_player_with_only_the_purple_nectar_is_offered_only_sensu_style():
    assert offered(ORICORIO, "purpleNectar") == ["sensu"]
    assert offered(ORICORIO) == []


def test_splitting_dusk_mane_takes_the_n_solarizer():
    assert change(DUSK_MANE, "normal", 800, "nSolarizer")[1] is None
    assert change(DUSK_MANE, "normal", 800, "nLunarizer") == (None, remote_train.NO_ITEM)


def test_dusk_mane_to_dawn_wings_takes_both_fusion_items():
    assert change(DUSK_MANE, "dawn", 10156, "nSolarizer", "nLunarizer")[1] is None
    assert change(DUSK_MANE, "dawn", 10156, "nLunarizer") == (None, remote_train.NO_ITEM)
    assert offered(DUSK_MANE, "nLunarizer") == []
    assert offered(DUSK_MANE, "nSolarizer") == ["normal"]


def test_a_form_without_tools_falls_back_to_the_species_form_tool():
    assert change(ZYGARDE, "ten-power-construct", 10118, "zygardeCube")[1] is None
    assert change(ZYGARDE, "ten-power-construct", 10118) == (None, remote_train.NO_ITEM)


def test_the_upload_keeps_a_well_formed_tools_list_and_drops_the_form_list_on_a_bad_one():
    good = {"form": "dawn", "pokemon_id": 10156, "ability": None, "tools": ["nSolarizer", "nLunarizer"]}
    assert _form_option(good) == good
    assert _form_option({**good, "tools": None}) == {"form": "dawn", "pokemon_id": 10156, "ability": None}
    for bad in ([], "nLunarizer", ["n lunarizer"], [7], ["x"] * 9):
        assert _form_option({**good, "tools": bad}) is None


@pytest.mark.parametrize("form", ["baile", "pom-pom", "pau", "sensu", "dusk", "dawn", "fifty", "ten",
                                  "ten-power-construct", "fifty-power-construct"])
def test_every_batch_three_form_has_a_korean_name_in_training(form):
    assert form in training_editor.FORM_NAMES


@pytest.mark.parametrize("slug", ["red-nectar", "yellow-nectar", "pink-nectar", "purple-nectar",
                                  "n-solarizer--merge", "n-lunarizer--merge", "zygarde-cube"])
def test_every_new_form_key_item_is_an_inert_battle_item(slug):
    entry = battle_data.read("items")[slug]
    assert "inert" in entry["effect"] and entry["names"]["ko"]
