"""Held items: PokéAPI item slugs the battle simulation understands (`data/battle/items.json`) and the numbers their
handlers (`ypoke.effects.items`) use. Anything else is ignored."""

from ypoke import battle_data
from ypoke.effects import hooks

LEFTOVERS = "leftovers"
CHOICE_SCARF = "choice-scarf"
CHOICE_BAND = "choice-band"
CHOICE_SPECS = "choice-specs"
FOCUS_SASH = "focus-sash"
FOCUS_BAND = "focus-band"
LIFE_ORB = "life-orb"
EXPERT_BELT = "expert-belt"
ASSAULT_VEST = "assault-vest"
EVIOLITE = "eviolite"
ROCKY_HELMET = "rocky-helmet"
SITRUS_BERRY = "sitrus-berry"
LUM_BERRY = "lum-berry"
WHITE_HERB = "white-herb"
BLACK_SLUDGE = "black-sludge"
SHELL_BELL = "shell-bell"
BIG_ROOT = "big-root"
MUSCLE_BAND = "muscle-band"
WISE_GLASSES = "wise-glasses"
SCOPE_LENS = "scope-lens"
RAZOR_CLAW = "razor-claw"
QUICK_CLAW = "quick-claw"
BRIGHT_POWDER = "bright-powder"
WIDE_LENS = "wide-lens"
WEAKNESS_POLICY = "weakness-policy"
FLAME_ORB = "flame-orb"
TOXIC_ORB = "toxic-orb"
CHARCOAL = "charcoal"
STELLAR_CRYSTAL = "stellar-crystal"
PUNCHING_GLOVE = "punching-glove"
PROTECTIVE_PADS = "protective-pads"
FLING = battle_data.table("showdown-fling")["items"]
BERRY_KEYS = ("stat-berry", "starf-berry", "lansat-berry", "micle-berry", "custap-berry", "flavor-berry", "oran-berry",
              "leppa-berry", "cure-berry", "enigma-berry", "recoil-berry", "guard-berry")
EFFECT_KEYS = frozenset({
    LEFTOVERS, CHOICE_SCARF, CHOICE_BAND, CHOICE_SPECS, FOCUS_SASH, FOCUS_BAND, LIFE_ORB, EXPERT_BELT, ASSAULT_VEST,
    EVIOLITE, ROCKY_HELMET, SITRUS_BERRY, LUM_BERRY, WHITE_HERB, BLACK_SLUDGE, SHELL_BELL, BIG_ROOT, MUSCLE_BAND,
    WISE_GLASSES, SCOPE_LENS, RAZOR_CLAW, QUICK_CLAW, BRIGHT_POWDER, WIDE_LENS, WEAKNESS_POLICY, PUNCHING_GLOVE,
    "type-boost", "resist-berry", "plate", "origin-boost", "weather-rock", "status-orb", "state-extender",
    "hazard-boots", PROTECTIVE_PADS, *BERRY_KEYS, "gem", "air-balloon", "hit-stat-item", "blunder-policy",
    "throat-spray", "adrenaline-orb", "room-service", "mirror-herb", "mental-herb", "power-herb", "terrain-seed",
    "booster-energy", "utility-umbrella", "safety-goggles", "covert-cloak", "clear-amulet", "ability-shield",
    "speed-halver", "iron-ball", "moves-last", "species-stat", "species-crit", "incense",
    "zoom-lens", "metronome", "loaded-dice", "flinch-item", "grip-claw", "binding-band", "sticky-barb", "float-stone",
    "ring-target", "drive", "memory", "red-card", "eject-button", "eject-pack",
})

TYPE_ORDER = ("fire", "water", "electric", "grass", "ice", "fighting", "poison", "ground", "flying", "psychic", "bug",
              "rock", "ghost", "dragon", "dark", "steel", "normal", "fairy")


def _in_type_order(by_item: dict[str, str]) -> dict[str, str]:
    return dict(sorted(by_item.items(), key=lambda pair: TYPE_ORDER.index(pair[1])))


TYPE_BOOST_ITEMS = _in_type_order(battle_data.args("items", "type-boost", "type"))
# Halves one hit of the type, then is used up. All but Chilan wait for a super-effective hit.
RESIST_BERRIES = _in_type_order(battle_data.args("items", "resist-berry", "type"))
PLATES = _in_type_order(battle_data.args("items", "plate", "type"))
# The types an origin item boosts; it works only on its own species (`tera_forms.usable_item`).
ORIGIN_BOOSTS = battle_data.args("items", "origin-boost", "types")
INCENSES = battle_data.args("items", "incense", "type")
# item slug -> the stats it multiplies on its own species (Light Ball: Pikachu's Attack and Special Attack)
SPECIES_STATS = battle_data.args("items", "species-stat", "stats")
SPECIES_CRIT_STAGES = battle_data.args("items", "species-crit", "stages")
# item slug -> the species it works on; on any other it does nothing (`tera_forms.usable_item`)
SPECIES_ITEMS = {slug: frozenset((species,) if isinstance(species, int) else species)
                 for key in ("origin-boost", "species-stat", "species-crit")
                 for slug, species in battle_data.args("items", key, "species").items()}
# item slug -> (the move its form's holder knows, the move it becomes: Iron Head, Behemoth Blade)
CROWNED_MOVES = {slug: tuple(entry["args"]["move"]) for slug, entry in battle_data.with_key("items", "form-item").items()
                 if "move" in entry["args"]}
# item slug -> the species whose form it sets and that cannot lose it (Genesect's drives, Silvally's memories)
FORM_BOUND = {slug: species for key in ("drive", "memory")
              for slug, species in battle_data.args("items", key, "species").items()}
WEATHER_ROCKS = battle_data.args("items", "weather-rock", "weathers")
OGERPON_MASKS = tuple(battle_data.with_key("items", "ogerpon-mask"))
ORB_AILMENTS = battle_data.args("items", "status-orb", "ailment")
EXTENDED_STATES = battle_data.args("items", "state-extender", "states")
STAT_BERRIES = battle_data.args("items", "stat-berry", "stat")
# A flavor berry confuses a holder whose nature lowers this stat.
FLAVOR_BERRIES = battle_data.args("items", "flavor-berry", "disliked")
CURE_BERRIES = battle_data.args("items", "cure-berry", "cures")
# The move class (physical: True) whose hit sets the berry off.
RECOIL_BERRIES = battle_data.args("items", "recoil-berry", "physical")
GUARD_BERRIES = battle_data.args("items", "guard-berry", "physical")
GEMS = _in_type_order(battle_data.args("items", "gem", "type"))
# item slug -> (the move type whose hit sets it off, the stat it raises a stage)
HIT_STAT_ITEMS = {slug: (entry["args"]["type"], entry["args"]["stat"])
                  for slug, entry in battle_data.with_key("items", "hit-stat-item").items()}
# item slug -> (the terrain that sets it off, the stat it raises a stage)
TERRAIN_SEEDS = {slug: (entry["args"]["terrain"], entry["args"]["stat"])
                 for slug, entry in battle_data.with_key("items", "terrain-seed").items()}
ITEM_NAMES = battle_data.bot_names("items", unless="mega-stone")
LEFTOVERS_FRACTION = 16
BLACK_SLUDGE_HURT_FRACTION = 8
LIFE_ORB_RECOIL_FRACTION = 10
ROCKY_HELMET_FRACTION = 6
SITRUS_THRESHOLD_FRACTION = 2
SITRUS_HEAL_FRACTION = 4
SHELL_BELL_FRACTION = 8
FOCUS_BAND_CHANCE = 0.1
QUICK_CLAW_CHANCE = 0.2
CHOICE_MULTIPLIER = 1.5
VEST_MULTIPLIER = 1.5
LIFE_ORB_MULTIPLIER = 1.3
BOOST_MULTIPLIER = 1.2
BAND_MULTIPLIER = 1.1
BIG_ROOT_MULTIPLIER = 1.3
RESIST_BERRY_MULTIPLIER = 0.5
BRIGHT_POWDER_ACCURACY = 0.9
WIDE_LENS_ACCURACY = 1.1
ROCK_WEATHER_TURNS = 8
PINCH_FRACTION = 4
ORAN_HEAL = 10
FLAVOR_HEAL_FRACTION = 3
LEPPA_PP = 10
ENIGMA_HEAL_FRACTION = 4
RECOIL_BERRY_FRACTION = 8
STARF_STAGES = 2
MICLE_ACCURACY = 1.2
GEM_MULTIPLIER = 1.3
BLUNDER_POLICY_STAGES = 2
SPEED_HALVED = 0.5
SPECIES_STAT_MULTIPLIER = 2.0
ZOOM_LENS_ACCURACY = 1.2
METRONOME_STEP = 0.2
METRONOME_MAX_STEPS = 5
LOADED_DICE_HITS = (4, 5)
FLINCH_ITEM_CHANCE = 0.1
GRIP_CLAW_TURNS = 7
BINDING_BAND_SHARE = 6
STICKY_BARB_FRACTION = 8
FLOAT_STONE_WEIGHT = 0.5


def known(item: str | None) -> str | None:
    return item if item in ITEM_NAMES else None


def stat_multiplier(item: str | None, key: str, can_evolve: bool = False) -> float:
    return hooks.call("items", item, "modify_stat", key, None, False, can_evolve, None, default=1.0)


def damage_multiplier(item: str | None, move_type: str | None, effectiveness: float, physical: bool = True,
                      punch: bool = False) -> float:
    return hooks.call("items", item, "modify_damage", move_type, effectiveness, physical, punch, default=1.0)


def weather_turns(item: str | None, weather: str, default: int) -> int:
    return hooks.call("items", item, "weather_turns", weather, default, default=default)
