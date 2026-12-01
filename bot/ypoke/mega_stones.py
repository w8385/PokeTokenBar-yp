"""Mega Stones: held-item slug -> (base `/pokemon` id, Mega form `/pokemon` id). One stone per Pokémon with a Mega form."""

from ypoke import abilities, battle_data
from ypoke.entry_rules import FORM_SPECIES

MEGA_STONE = "mega-stone"
PRIMAL_ORB = "primal-orb"
ULTRA_BURST = "ultra-burst"
DRAGON_ASCENT = "dragon-ascent"
ITEM_EFFECT_KEYS = frozenset({MEGA_STONE, PRIMAL_ORB, ULTRA_BURST})


def _forms(kind: str, key: str) -> dict:
    return {name: (entry["args"]["species"], entry["args"]["form"])
            for name, entry in battle_data.with_key(kind, key).items()}


def _holders(key: str) -> dict[str, dict[int, int]]:
    """Showdown's `megaStone` map: holder `/pokemon` id -> its form id. `args.holders` when not just the species."""
    return {name: {int(holder): form for holder, form in entry["args"]["holders"].items()}
            if "holders" in entry["args"] else {entry["args"]["species"]: entry["args"]["form"]}
            for name, entry in battle_data.with_key("items", key).items()}


MEGA_STONES: dict[str, tuple[int, int]] = _forms("items", MEGA_STONE)
# Primal Reversion works like a Mega Evolution here and takes the same once-per-battle slot.
PRIMAL_ORBS: dict[str, tuple[int, int]] = _forms("items", PRIMAL_ORB)
# Ultra Burst also takes the Mega Evolution slot.
ULTRA_BURSTS: dict[str, tuple[int, int]] = _forms("items", ULTRA_BURST)
HOLDERS: dict[str, dict[int, int]] = {key: holders for kind in ITEM_EFFECT_KEYS
                                      for key, holders in _holders(kind).items()}
# species -> (the move that lets it Mega Evolve with no stone, its Mega form `/pokemon` id)
MOVE_MEGAS = {species: (move_id, form) for move_id, (species, form) in _forms("moves", DRAGON_ASCENT).items()}


def move_mega_form_id(pokemon_id: int, move_ids: tuple[int, ...], item: str | None) -> int | None:
    """Mega Rayquaza: the Mega form id when the Pokémon knows its move and holds no Mega Stone, else None."""
    entry = MOVE_MEGAS.get(pokemon_id)
    if entry is None or entry[0] not in move_ids or item in MEGA_STONES:
        return None
    return entry[1]


def reachable_form_id(item: str | None, pokemon_id: int, ability: str | None) -> int | None:
    """`mega_form_id`, or the Mega a form its ability gives it opens (Power Construct's Zygarde-Complete)."""
    forms = [pokemon_id, *(form for form in abilities.FORMS.get(ability, {}).get(pokemon_id, {}).values() if form)]
    return next((mega for mega in (mega_form_id(item, form) for form in forms) if mega is not None), None)


def mega_form_id(item: str | None, pokemon_id: int) -> int | None:
    """The Mega (Primal, Ultra) form `/pokemon` id when `pokemon_id` can use `item`, else None. Some stones need a
    variety: Zygardite needs Zygarde-Complete, Ultranecrozium Z Dusk Mane or Dawn Wings."""
    return HOLDERS.get(item or "", {}).get(pokemon_id)


def bound(item: str | None, pokemon_id: int) -> bool:
    """Whether Showdown keeps the item on the holder: a Mega Stone or Primal orb on any forme of its species, even
    one that cannot use it, and Ultranecrozium Z on anyone."""
    if item in ULTRA_BURSTS:
        return True
    entry = MEGA_STONES.get(item or "") or PRIMAL_ORBS.get(item or "")
    return entry is not None and FORM_SPECIES.get(pokemon_id, pokemon_id) == entry[0]
