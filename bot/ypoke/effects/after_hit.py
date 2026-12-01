"""Attacks that act on the target or the user once they hit: they take or burn held items, change stat stages, ground
the target, leave a state on it, or take a type from the user. The states they leave count down like the status
moves' (`fighter.volatiles[key]` holds the turns left). `user`, `target` and `fighter` are `battle._Fighter`s."""

from ypoke import battle, items, move_power
from ypoke.effects import Handler, hooks, register
from ypoke.effects.ability_damage import sheer_forced
from ypoke.effects.changers import CANT_SUPPRESS, reshape, shielded, take_ability
from ypoke.effects.item_moves import hold, received, yields
from ypoke.effects.secondary import afflict
from ypoke.effects.stats import arg, shift
from ypoke.effects.volatiles import due, hurt, mark_source, source_in, ticked
from ypoke.move_effects import SOUND_MOVES

FELL_STINGER_STAGES = 3
EERIE_SPELL_PP = 3
SALT_CURE_SHARE = 8
SALT_CURE_HARSH_SHARE = 4
SALT_CURE_HARSH_TYPES = ("water", "steel")
SYRUP_TURNS = 3
THROAT_CHOP_TURNS = 2
HEAL_BLOCK_TURNS = 2
GRAV_APPLE_BOOST = 1.5
LIFTING_STATES = ("magnet-rise", "telekinesis")
STOLEN = "spectral-thief-stolen"
SHOWDOWN_STATUSES = {"brn": "burn", "par": "paralysis", "psn": "poison", "tox": "toxic"}


@register("moves", "steal-item")
class StealItem(Handler):
    """Thief and Covet take the target's item when the user holds none."""

    by_id = True

    def after_hit(self, move, user, target, hit):
        if not hit.reached or user.hp == 0 or move_power.holds_item(user) or target.item is None or not yields(target):
            return ()
        item = target.item
        hold(target, None)
        hold(user, item)
        log(user).extend(received(user, user.side, turn(user)))
        return ()


@register("moves", "eat-berry")
class EatBerry(Handler):
    """Pluck and Bug Bite eat the target's berry, and its effect acts on the user."""

    by_id = True

    def after_hit(self, move, user, target, hit):
        berry = target.item
        if not hit.reached or user.hp == 0 or not hooks.has("items", berry, "eaten") or move_power.kept(target):
            return ()
        hold(target, None)
        held = user.item
        user.item = berry
        log(user).append(hooks.call("items", berry, "eaten", user, user.side, turn(user)))
        user.item = held
        return ()


@register("moves", "fling")
class Fling(Handler):
    """Throws the user's held item (`items.FLING`): its power, and its status, flinch, berry or herb on the target.
    The item is used up once the move is used, also into Protect. Fails with no item the user can throw."""

    by_id = True

    def fails(self, move, user, target):
        return flung(user) is None

    def base_power(self, move, power, scene):
        item = flung(scene.user)
        return power if item is None else items.FLING[item]["basePower"]

    def secondary(self, move, user, target, side, rng):
        item = flung(user)
        thrown = items.FLING.get(item, {})
        if hooks.has("items", item, "eaten"):
            battle._append(log(user), _held_by(target, item, "eaten", target, 1 - side, turn(user)))
        elif "effect" in thrown:
            battle._append(log(user), _held_by(target, item, "on_update", target, 1 - side, turn(user)))
        elif battle._chance_scale(move, user, target) == 0:
            return ()
        elif "status" in thrown:
            change = afflict(SHOWDOWN_STATUSES[thrown["status"]], user, target, side, rng)
            return () if change is None else (change,)
        elif "volatileStatus" in thrown and not target.acted and not battle._blocks_ailment(target, "flinch"):
            target.volatiles["flinch"] = True
        return ()

    def once_used(self, move, user):
        item = flung(user)
        if item is not None:
            user.item = None
            log(user).append(battle.ItemEffect(turn(user), user.side, user.combatant.name, item, "flung"))
        return ()


def flung(user) -> str | None:
    item = hooks.held(user)
    return item if item in items.FLING and move_power.holds_removable_item(user) else None


def _held_by(fighter, item, hook, *args):
    """The item's `hook` acting on `fighter` as if it held the item, which keeps its own."""
    held = fighter.item
    fighter.item = item
    event = hooks.call("items", item, hook, *args)
    fighter.item = held
    return event


@register("moves", "burn-berry")
class BurnBerry(Handler):
    """Incinerate burns up the target's berry or gem."""

    by_id = True

    def secondary(self, move, user, target, side, rng):
        item = target.item
        if not (hooks.has("items", item, "eaten") or item in items.GEMS) or move_power.kept(target):
            return ()
        hold(target, None)
        log(user).append(battle.ItemEffect(turn(user), 1 - side, target.combatant.name, item, "burnt"))
        return ()


@register("moves", "fell-stinger")
class FellStinger(Handler):
    by_id = True

    def after_move_secondary_self(self, move, user, target, result):
        if not result.reached or target.hp > 0 or user.hp == 0:
            return ()
        change = shift(user, user.side, "attack", FELL_STINGER_STAGES)
        return () if change is None else (change,)


@register("moves", "spectral-thief")
class SpectralThief(Handler):
    """Takes the target's raised stages once the move lands, before the damage. `before_hit` only notes the target,
    as `draws` runs after the immunity and accuracy checks but is not told the target."""

    by_id = True

    def before_hit(self, move, user, target):
        user.memory[self.key] = target

    def draws(self, move, user, rng):
        target = user.memory.pop(self.key, None)
        if target is None:
            return
        stolen = []
        for key, stage in target.stages.items():
            if stage > 0:
                target.stages[key] = 0
                stolen.append(shift(user, user.side, key, stage))
        user.memory[STOLEN] = tuple(change for change in stolen if change is not None)

    def after_move(self, move, user, target, result):
        return user.memory.pop(STOLEN, ())


@register("moves", "clear-smog")
class ClearSmog(Handler):
    by_id = True

    def secondary(self, move, user, target, side, rng):
        if not any(target.stages.values()):
            return ()
        target.stages = dict.fromkeys(target.stages, 0)
        return (battle.Change(1 - side, target.combatant.name, "reset"),)


@register("moves", "smack-down")
class SmackDown(Handler):
    """Smack Down and Thousand Arrows bring an airborne target down until it switches out, and one flying up (Fly)
    down before it strikes. A target already grounded, or floating only on an Air Balloon, gets no state."""

    by_id = True

    def secondary(self, move, user, target, side, rng):
        hiding = target.volatiles.get("semi-invulnerable")
        flying = hiding is not None and arg(hiding, "where") == "flying"
        lifted = any(state in target.volatiles for state in LIFTING_STATES)
        if not (flying or lifted or _airborne(target)):
            return ()
        for state in (*LIFTING_STATES, *("semi-invulnerable",) * flying):
            target.volatiles.pop(state, None)
        target.volatiles[self.key] = True
        return (battle.Change(1 - side, target.combatant.name, "grounded"),)

    def grounds(self, name):
        return True


@register("moves", "hits-airborne")
class HitsAirborne(Handler):
    by_id = True

    def hits_airborne(self, move):
        return True


class Countdown(Handler):
    """A state left on the target that lasts `turns` turns, this one included; `_tick` acts at each end of turn."""

    by_id = True
    turns = 0

    def secondary(self, move, user, target, side, rng):
        if self.key in target.volatiles or secondary_blocked(move, user, target):
            return ()
        target.volatiles[self.key] = self.turns or True
        return (battle.Change(1 - side, target.combatant.name, self.key),)

    def volatile_end(self, name, fighter, side, turn, rng):
        tick = self._tick(fighter, side, turn)
        if fighter.volatiles[name] is not True:
            fighter.volatiles[name] -= 1
            if fighter.volatiles[name] <= 0:
                del fighter.volatiles[name]
                end = battle.VolatileEnd(turn, side, fighter.combatant.name, name)
                return end if tick is None else (tick, end)
        return tick

    def _tick(self, fighter, side, turn):
        return None


@register("moves", "throat-chop")
class ThroatChop(Countdown):
    turns = THROAT_CHOP_TURNS

    def bans_move(self, name, move, fighter):
        return name if move.id in SOUND_MOVES else None


@register("moves", "salt-cure")
class SaltCure(Countdown):
    """The target loses 1/8 of its max HP at each end of turn, Water and Steel types 1/4, until it switches out."""

    def tick_due(self, name, fighter):
        return due(fighter, self._share(fighter))

    def _tick(self, fighter, side, turn):
        hurt(fighter, self._share(fighter))
        return ticked(fighter, side, turn, self.key)

    def _share(self, fighter) -> int:
        harsh = any(kind in fighter.combatant.types for kind in SALT_CURE_HARSH_TYPES)
        return SALT_CURE_HARSH_SHARE if harsh else SALT_CURE_SHARE


@register("moves", "syrup-bomb")
class SyrupBomb(Countdown):
    """The target's Speed drops one stage at each of the next three ends of turn, a drop by the user, until the user
    leaves the field."""

    turns = SYRUP_TURNS

    def secondary(self, move, user, target, side, rng):
        changes = super().secondary(move, user, target, side, rng)
        if changes:
            mark_source(user, target, self.key)
        return changes

    def volatile_end(self, name, fighter, side, turn, rng):
        if not source_in(fighter, side, self.key):
            del fighter.volatiles[name]
            return battle.VolatileEnd(turn, side, fighter.combatant.name, name)
        return super().volatile_end(name, fighter, side, turn, rng)

    def _tick(self, fighter, side, turn):
        by = fighter.arena.foe_of(fighter) if fighter.arena is not None else None
        shift(fighter, side, "speed", -1, guarded=battle._stats_guarded(fighter), by=by)
        return ticked(fighter, side, turn, self.key)


@register("moves", "psychic-noise")
class PsychicNoise(Handler):
    """Heal Block on the target for two turns."""

    by_id = True

    def secondary(self, move, user, target, side, rng):
        if "heal-block" in target.volatiles or secondary_blocked(move, user, target):
            return ()
        target.volatiles["heal-block"] = HEAL_BLOCK_TURNS
        return (battle.Change(1 - side, target.combatant.name, "heal-block"),)


@register("moves", "sappy-seed")
class SappySeed(Handler):
    """Leech Seed on the target, which Grass types shrug off."""

    by_id = True

    def secondary(self, move, user, target, side, rng):
        if "leech-seed" in target.volatiles or "grass" in target.combatant.types:
            return ()
        target.volatiles["leech-seed"] = True
        return (battle.Change(1 - side, target.combatant.name, "leech-seed"),)


@register("moves", "eerie-spell")
class EerieSpell(Handler):
    by_id = True

    def secondary(self, move, user, target, side, rng):
        if target.last_used is None or target.pp[target.last_used] == 0 or secondary_blocked(move, user, target):
            return ()
        target.pp[target.last_used] = max(0, target.pp[target.last_used] - EERIE_SPELL_PP)
        return (battle.Change(1 - side, target.combatant.name, "spite"),)


@register("moves", "core-enforcer")
class CoreEnforcer(Handler):
    """A target that already moved this turn loses its ability, also through its Substitute."""

    by_id = True

    def after_sub_damage(self, move, user, target, hit):
        return self.secondary(move, user, target, user.side, None)

    def secondary(self, move, user, target, side, rng):
        if not target.acted or target.ability is None or target.ability in CANT_SUPPRESS or shielded(target):
            return ()
        take_ability(target, None, user)
        return (battle.Change(1 - side, target.combatant.name, "ability-lost"),)


@register("moves", "if-raised")
class IfRaised(Handler):
    """Burning Jealousy burns and Alluring Voice confuses a target whose stats rose this turn (`args.ailment`)."""

    by_id = True

    def secondary(self, move, user, target, side, rng):
        if not target.raised or secondary_blocked(move, user, target):
            return ()
        landed = afflict(arg(move, "ailment"), user, target, side, rng)
        return () if landed is None else (landed,)


@register("moves", "loses-type")
class LosesType(Handler):
    """Burn Up and Double Shock fail unless the user has the move's type, then take that type from it."""

    by_id = True

    def fails(self, move, user, target):
        return move.type not in user.combatant.types

    def after_move(self, move, user, target, result):
        if move.type not in user.combatant.types:
            return ()
        reshape(user, types=tuple(kind for kind in user.combatant.types if kind != move.type))
        return (battle.Change(user.side, user.combatant.name, f"lost-{move.type}"),)


@register("moves", "wakes-target")
class WakesTarget(Handler):
    """Smelling Salts and Wake-Up Slap double their power on a target with `args.status`, then cure it; Sparkling Aria
    (`args.power` 1) only cures a burn, which Shield Dust keeps (a secondary there, a direct effect for the others)."""

    by_id = True

    def base_power(self, move, power, scene):
        return power * arg(move, "power", 2) if battle._status_of(scene.target) == arg(move, "status") else power

    def secondary(self, move, user, target, side, rng):
        if target.status != arg(move, "status") or secondary_blocked(move, user, target):
            return ()
        target.status, target.sleep_left = None, 0
        return (battle.Change(1 - side, target.combatant.name, "cure"),)


@register("moves", "false-swipe")
class FalseSwipe(Handler):
    by_id = True

    def spares(self, move):
        return True


@register("moves", "plasma-fists")
class PlasmaFists(Handler):
    """Normal moves turn Electric for the rest of the turn (Ion Deluge)."""

    by_id = True

    def after_move(self, move, user, target, result):
        if user.arena is not None:
            user.arena.rooms.setdefault("ion-deluge", 1)
        return ()


@register("moves", "grav-apple")
class GravApple(Handler):
    by_id = True

    def base_power(self, move, power, scene):
        arena = scene.user.arena
        return power * GRAV_APPLE_BOOST if arena is not None and arena.gravity else power


def secondary_blocked(move, user, target) -> bool:
    """The target's Shield Dust or Covert Cloak keeps off the move's Showdown `secondaries`, not its other effects."""
    return sheer_forced(move) and battle._chance_scale(move, user, target) == 0


def _airborne(fighter) -> bool:
    """A Flying type or Levitate holder that no state or item grounds (Gravity, Ingrain, Iron Ball)."""
    floats = "flying" in fighter.combatant.types or hooks.ability(fighter, "airborne", default=False)
    return floats and not (any(battle._field(fighter, "grounds")) or hooks.item(fighter, "grounds", default=False))


def log(fighter) -> list:
    return fighter.arena.log if fighter.arena is not None else []


def turn(fighter) -> int:
    return fighter.arena.turn if fighter.arena is not None else 0
