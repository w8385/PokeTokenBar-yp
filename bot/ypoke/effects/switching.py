"""Status moves that switch their user out: the next member of its group comes in as after a pivot attack
(`battle._pivot`); each fails with no member waiting. Then the phazing moves and Red Card, which drag a Pokémon out
for a random member of its side once the action ends (`battle._drag_out`), Suction Cups, which holds its holder in,
and what switches its holder out on its own (`battle.EJECTED`): Eject Button, Eject Pack, Emergency Exit and Wimp Out.
`user` and `foe` are `battle._Fighter`s."""

from ypoke import battle
from ypoke.effects import Handler, hooks, register
from ypoke.effects.moves import StatusMove
from ypoke.effects.stats import drop_wanted, shift_all

SNOW = "snow"
STAYS_DRY = "chilly-reception-dry"
PARTING_DROPS = (("attack", -1), ("special_attack", -1))
# The user's own states Baton Pass hands to the member coming in, with its stat stages and confusion.
PASSED = frozenset({"aqua-ring", "binding", "charge", "curse", "embargo", "focus-energy", "heal-block", "ingrain",
                    "laser-focus", "leech-seed", "magnet-rise", "octolock", "perish-song", "substitute", "tar-shot",
                    "taunt", "telekinesis", "throat-chop", "wish"})
HARMFUL = ("binding", "curse", "embargo", "heal-block", "leech-seed", "octolock", "perish-song", "tar-shot",
           "throat-chop")
PASS_WORTH = 2
ANCHORED = "anchored"
EXITS = "exits"
USED = "used"


class SelfSwitch(StatusMove):
    """Picked when the foe has a super-effective hit on the user and a member can come in."""

    def wanted(self, move, team, foes, side, arena, weather):
        user, foe = team.active, foes.active
        return team.pivot_target() is not None and battle._threatened(user, foe, weather)

    def _apply(self, move, user, foe, side, turn, arena, rng):
        team = arena.teams[side] if arena.teams else None
        if team is None or team.pivot_target() is None:
            return "", ()
        return self.key, self._before(move, user, foe, side, arena)

    def _before(self, move, user, foe, side, arena) -> tuple:
        return ()

    def switches_user_out(self, move):
        return True


@register("moves", "teleport")
class Teleport(SelfSwitch):
    pass


@register("moves", "chilly-reception")
class ChillyReception(SelfSwitch):
    """Starts snow, unless it already snows or winds hold the sky, and switches out either way."""

    def _apply(self, move, user, foe, side, turn, arena, rng):
        effect, changes = super()._apply(move, user, foe, side, turn, arena, rng)
        weather = arena.weather
        if not effect or weather.current == SNOW or weather.held:
            return effect and STAYS_DRY, changes
        weather.kind = SNOW
        weather.turns_left = hooks.item(user, "weather_turns", SNOW, battle.WEATHER_TURNS, default=battle.WEATHER_TURNS)
        return effect, changes


@register("moves", "parting-shot")
class PartingShot(SelfSwitch):
    """Lowers the foe's Attack and Special Attack by one; the user stays in when neither drop lands. Picked like the
    other self-switches when a drop would matter."""

    hits_foe = True

    def wanted(self, move, team, foes, side, arena, weather):
        return (super().wanted(move, team, foes, side, arena, weather)
                and drop_wanted(PARTING_DROPS, team.active, foes.active, weather))

    def _apply(self, move, user, foe, side, turn, arena, rng):
        team = arena.teams[side] if arena.teams else None
        if team is None or team.pivot_target() is None:
            return "", ()
        guarded = battle._stats_guarded(foe, not battle._infiltrates(user))
        ready = battle.EJECT_PACK in foe.memory
        landed = shift_all(foe, 1 - side, PARTING_DROPS, guarded=guarded, by=user)
        if not ready:
            foe.memory.pop(battle.EJECT_PACK, None)
        return (self.key if landed else ""), landed


@register("moves", "baton-pass")
class BatonPass(SelfSwitch):
    """The member coming in takes over the user's stat stages, confusion and the states in `PASSED`. Picked while the
    user has at least two stages more raised than lowered, or a Substitute, and none of `HARMFUL` on it."""

    def wanted(self, move, team, foes, side, arena, weather):
        user = team.active
        if team.pivot_target() is None or any(key in user.volatiles for key in HARMFUL):
            return False
        return sum(user.stages.values()) >= PASS_WORTH or "substitute" in user.volatiles

    def _before(self, move, user, foe, side, arena):
        volatiles = {key: value for key, value in user.volatiles.items() if key in PASSED}
        arena.hazards[side][self.key] = (dict(user.stages), user.confusion_left, volatiles)
        return ()

    def hazard(self, name, passed, fighter, side, turn, rng):
        del fighter.arena.hazards[side][name]
        stages, confusion, volatiles = passed
        fighter.stages, fighter.confusion_left = dict(stages), confusion
        fighter.volatiles.update(volatiles)
        return battle.VolatileTick(turn, side, fighter.combatant.name, name, fighter.hp_percent)


@register("moves", "force-switch")
class ForceSwitch(StatusMove):
    """Roar and Whirlwind drag the foe out, past its Protect and Substitute. They fail with no member waiting on the
    foe's side, and on a foe `anchor` holds in. Picked while the foe has at least two stages raised or a Substitute,
    and a member waiting."""

    hits_foe = True

    def breaks_guard(self, move):
        return True

    def passes_substitute(self, move):
        return True

    def wanted(self, move, team, foes, side, arena, weather):
        foe = foes.active
        if not battle.draggable(foes) or anchor(foe):
            return False
        return sum(max(0, stage) for stage in foe.stages.values()) >= PASS_WORTH or "substitute" in foe.volatiles

    def use(self, move, user, foe, side, turn, weather, arena, rng):
        used = super().use(move, user, foe, side, turn, weather, arena, rng)
        if used.get("failed") and not used.get("blocked") and _waiting(foe):
            used["blocked"] = anchor(foe)
        return used

    def _apply(self, move, user, foe, side, turn, arena, rng):
        if not _waiting(foe) or anchor(foe):
            return "", ()
        foe.memory[battle.DRAGGED] = True
        return self.key, ()


@register("moves", "drag-out")
class DragOut(Handler):
    """Dragon Tail and Circle Throw drag the foe out once a hit reached it, not its Substitute, even when the hit's
    answer (Rocky Helmet) knocks the user out. Nothing happens with no member waiting."""

    def forces_switch(self, move, user, target, result):
        if target.hp > 0 and any(hit.reached for hit in result.hits) and _waiting(target):
            drag(target)


@register("items", "red-card")
class RedCard(Handler):
    """A damaging move that reached the holder drags its user out once the action ends. The card is used up even when
    the user is held in, and not used with no member waiting on the user's side or while either Pokémon is already
    leaving."""

    def after_move_secondary(self, name, hit):
        holder, user = hit.target, hit.user
        if not hit.reached or holder.hp == 0 or user.hp == 0 or not _waiting(user) or _leaving(holder, user):
            return False
        holder.item = None
        drag(user)
        return True


@register("items", "eject-button")
class EjectButton(Handler):
    """A damaging move that reached the holder switches it out once the action ends, in place of the user's pivot."""

    def after_move_secondary(self, name, hit):
        holder = hit.target
        if not hit.reached or holder.hp == 0 or not _waiting(holder) or _leaving(holder, hit.user):
            return False
        holder.item = None
        holder.memory[battle.EJECTED] = True
        return True


@register("items", "eject-pack")
class EjectPack(Handler):
    """A lowered stat stage readies it (`battle.EJECT_PACK`); once the action, a switch-in, a Mega Evolution or the end
    of the turn is over, the holder switches out. That moment spends the readiness even when the pack stays held: a
    fainted holder, no member waiting, or a Pokémon already leaving on its own."""

    def after_drop(self, name, fighter):
        fighter.memory[battle.EJECT_PACK] = True

    def switch_point(self, name, fighter, side, turn):
        if (not fighter.memory.pop(battle.EJECT_PACK, False) or fighter.hp == 0 or not _waiting(fighter)
                or any(battle.EJECTED in active.memory for active in _actives(fighter))):
            return None
        fighter.item = None
        fighter.memory[battle.EJECTED] = True
        return battle.ItemEffect(turn, side, fighter.combatant.name, name, USED)


@register("abilities", "emergency-exit")
class EmergencyExit(Handler):
    """Emergency Exit and Wimp Out: a fall from over half its HP to half or less switches the holder out once the
    action ends, in place of any other Pokémon's own switch-out, unless it is already leaving or no member is waiting.
    `settle` first lets the holder's item answer the fall (Sitrus Berry), which can lift it back over half."""

    def drops_below_half(self, name, fighter, before, settle):
        if not _halved(fighter, before) or not _waiting(fighter) or _leaving(fighter):
            return None
        if settle:
            battle._announce(fighter, hooks.item(fighter, "on_update", fighter, fighter.side, fighter.arena.turn))
            if not _halved(fighter, before):
                return None
        for active in _actives(fighter):
            active.memory.pop(battle.EJECTED, None)
        fighter.memory[battle.EJECTED] = True
        return battle.AbilityAct(fighter.arena.turn, fighter.side, fighter.combatant.name, fighter.ability,
                                 effect=EXITS)


@register("abilities", "suction-cups")
class SuctionCups(Handler):
    def anchors(self, name):
        return True


def drag(fighter) -> None:
    """Marks `fighter` to be dragged out once the action ends, or announces what holds it in."""
    held = anchor(fighter)
    if not held:
        fighter.memory[battle.DRAGGED] = True
        return
    turn, name = fighter.arena.turn, fighter.combatant.name
    if held == fighter.ability:
        battle._announce(fighter, battle.AbilityAct(turn, fighter.side, name, held, effect=ANCHORED))
    else:
        battle._announce(fighter, battle.VolatileTick(turn, fighter.side, name, held, fighter.hp_percent,
                                                      effect=ANCHORED))


def anchor(fighter) -> str:
    """What holds `fighter` in against a phazing move, "" when nothing does: its ability (Suction Cups, Guard Dog,
    unless the user's Mold Breaker leaves it out), then Ingrain."""
    if hooks.ability(fighter, "anchors", default=False):
        return fighter.ability
    return "ingrain" if "ingrain" in fighter.volatiles else ""


def _waiting(fighter) -> bool:
    arena = fighter.arena
    return arena is not None and arena.teams is not None and bool(battle.draggable(arena.teams[fighter.side]))


def _leaving(*fighters) -> bool:
    return any(battle.DRAGGED in fighter.memory or battle.EJECTED in fighter.memory for fighter in fighters)


def _actives(fighter) -> tuple:
    return tuple(team.active for team in fighter.arena.teams)


def _halved(fighter, before: int) -> bool:
    return 0 < fighter.hp and fighter.hp * 2 <= fighter.max_hp < before * 2
