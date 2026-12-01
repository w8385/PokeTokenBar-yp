"""Status moves that guard the user for the turn (the Protect family, Endure, Quick Guard, Crafty Shield, Mat Block)
and Substitute, and the attacks that break through them (Feint). A guard used again on the next turn works with a 1/3 chance per straight success (Gen 9); the
chooser never uses one two turns in a row. `user`, `foe` and `fighter` are `battle._Fighter`s."""

from ypoke import battle
from ypoke.effects import REGISTRY, Handler, hooks, register
from ypoke.effects.conditional import first_action_spent
from ypoke.effects.healing import foe_hit
from ypoke.effects.moves import StatusMove
from ypoke.effects.stats import arg, shift

STREAK_ODDS = 3
SUBSTITUTE_SHARE = 4
SPIKY_SHARE = 8
ENDURE_PAYOFF = frozenset({175, 179, 283})
# Move id → the PokéAPI variety id of the only Pokémon that can use it (Hyperspace Fury needs Hoopa Unbound).
OWN_USER = {464: 491, 621: 10086}
TICKING_STATUSES = ("poison", "toxic", "burn")
TICKING_STATES = ("leech-seed", "perish-song", "curse", "nightmare", "octolock", "salt-cure")


class Guard(StatusMove):
    """Sets a state on the user that lasts until the end of the turn and never misses. It fails when the user moves
    last, and on a repeat turn unless the 1/3-per-success draw lands (`rolls`). A `counted` success adds to the
    streak the next guard draws against."""

    counted = True
    rolls = True

    def never_misses(self, move, user):
        return True

    def wanted(self, move, team, foes, side, arena, weather):
        user = team.active
        return not guarded_last_turn(user, arena) and self._worth(user, foes.active, weather)

    def _apply(self, move, user, foe, side, turn, arena, rng):
        streak = streak_of(user, turn)
        if foe.acted or not self._ready(user) or (self.rolls and streak and rng.random() * STREAK_ODDS ** streak >= 1):
            user.memory["guard"] = (turn, 0)
            return "", ()
        user.memory["guard"] = (turn, streak + 1 if self.counted else 0)
        user.volatiles[self.key] = True
        return self.key, ()

    def _worth(self, user, foe, weather) -> bool:
        return stalling(user, foe)

    def _ready(self, user) -> bool:
        return True

    def volatile_end(self, name, fighter, side, turn, rng):
        del fighter.volatiles[name]
        return None


def guarded_last_turn(user, arena) -> bool:
    return user.memory.get("guard", (None, 0))[0] == arena.turn - 1


def stalling(user, foe) -> bool:
    """A turn of guarding gains something: the user's Wish lands, or the foe takes damage at the end of it."""
    arena = user.arena
    wish_lands = arena is not None and arena.pending[user.side].get("wish", (None,))[0] == arena.turn
    return (wish_lands or foe.status in TICKING_STATUSES
            or any(state in foe.volatiles for state in TICKING_STATES))


def streak_of(user, turn: int) -> int:
    last_turn, streak = user.memory.get("guard", (None, 0))
    return streak if last_turn == turn - 1 else 0


@register("moves", "protect")
class Protect(Guard):
    """Stops every move Showdown flags `protect`, status moves too unless `blocks_status` is false."""

    blocks_status = True

    def stops_move(self, name, move, priority, target):
        if not move.flagged("protect") or breaks_guard(move, target):
            return None
        return name if attacking(move) or self.blocks_status else None


def breaks_guard(move, target) -> bool:
    """The move, or the ability of the foe facing `target` that uses it (Unseen Fist), passes a guard."""
    if hooks.move(move, "breaks_guard", default=False):
        return True
    user = target.arena.foe_of(target) if target.arena is not None else None
    return user is not None and hooks.ability(user, "breaks_guard", move, user, default=False)


def attacking(move) -> bool:
    return move.effect not in battle.STATUS_EFFECTS and not move.weather


def aimed(move) -> bool:
    return move.effect in battle.STATUS_EFFECTS and hooks.move(move, "targets_foe", default=False)


@register("moves", "kings-shield", "obstruct", "silk-trap")
class DropShield(Protect):
    """Stops attacks only; a contact one also lowers its user's stat."""

    blocks_status = False
    DROPS = {"kings-shield": ("attack", -1), "obstruct": ("defense", -2), "silk-trap": ("speed", -1)}

    def punishes(self, name, move, attacker, side, rng):
        if not attacking(move) or not battle.makes_contact(attacker, move):
            return ()
        holder = attacker.arena.foe_of(attacker) if attacker.arena is not None else None
        dropped = shift(attacker, side, *self.DROPS[name], by=holder)
        return (dropped,) if dropped else ()


@register("moves", "spiky-shield")
class SpikyShield(Protect):
    """A contact move's user loses 1/8 of its max HP."""

    def punishes(self, name, move, attacker, side, rng):
        if attacking(move) and battle.makes_contact(attacker, move) and not battle._chip_free(attacker):
            attacker.hp = max(0, attacker.hp - max(1, attacker.max_hp // SPIKY_SHARE))
        return ()


@register("moves", "baneful-bunker")
class AilmentShield(Protect):
    """A contact move's user is poisoned (Baneful Bunker) or burned (Burning Bulwark)."""

    AILMENTS = {"baneful-bunker": "poison", "burning-bulwark": "burn"}

    def punishes(self, name, move, attacker, side, rng):
        ailment = self.AILMENTS[name]
        if (not attacking(move) or not battle.makes_contact(attacker, move) or not battle._open_to(ailment, attacker, True)
                or battle._blocks_ailment(attacker, ailment)):
            return ()
        return (battle._inflict(ailment, attacker, side, rng, attacker.arena and attacker.arena.foe_of(attacker)),)


@register("moves", "burning-bulwark")
class BurningBulwark(AilmentShield):
    """Stops attacks only."""

    blocks_status = False


@register("moves", "mat-block")
class MatBlock(Protect):
    """Stops attacks, on the user's first turn in only, like Fake Out."""

    blocks_status = False
    counted = False
    rolls = False

    def _worth(self, user, foe, weather):
        return not first_action_spent(user)

    def _ready(self, user):
        return not first_action_spent(user)


@register("moves", "quick-guard")
class QuickGuard(Guard):
    """Stops the foe's raised-priority moves. It never draws against the streak but adds to it. Picked when the
    foe's last move was one."""

    rolls = False

    def _worth(self, user, foe, weather):
        last = last_move(foe)
        return last is not None and last.priority > 0 and attacking(last)

    def stops_move(self, name, move, priority, target):
        return name if priority > 0 and move.flagged("protect") and not breaks_guard(move, target) else None


@register("moves", "crafty-shield")
class CraftyShield(Guard):
    """Stops the foe's status moves aimed at the user. Picked when the foe's last move was one."""

    counted = False
    rolls = False

    def _worth(self, user, foe, weather):
        last = last_move(foe)
        return last is not None and aimed(last)

    def stops_move(self, name, move, priority, target):
        return name if aimed(move) else None


def last_move(fighter):
    """The move `fighter` used last, which the chooser expects it to use again."""
    return None if fighter.last_used is None else fighter.combatant.moves[fighter.last_used]


@register("moves", "endure")
class Endure(Guard):
    """A hit that would knock the user out this turn leaves it 1 HP. Picked when the foe can knock the user out and
    the user has Flail, Reversal or Endeavor to follow, or the end of this turn finishes the foe and spares it."""

    def _worth(self, user, foe, weather):
        return (user.hp > 1 and foe_hit(user, foe, weather) >= user.hp
                and (any(move.id in ENDURE_PAYOFF for move in user.combatant.moves) or outlasts(user, foe, weather)))

    def endures(self, name, fighter, from_full, rng):
        return True


def outlasts(user, foe, weather) -> bool:
    return end_of_turn_loss(foe, weather) >= foe.hp and end_of_turn_loss(user, weather) == 0


def end_of_turn_loss(fighter, weather) -> int:
    """Weather chip, burn or poison and the Pokémon's own states, without the heals between them."""
    return (battle._weather_chip(fighter, weather) + _status_loss(fighter)
            + sum(hooks.key("moves", kind, "tick_due", fighter, default=0) for kind in list(fighter.volatiles)))


def _status_loss(fighter) -> int:
    due = fighter.residual_due()
    if due == 0 or battle._chip_free(fighter) or hooks.ability(fighter, "welcomes_ailment", fighter.status,
                                                                default=False):
        return 0
    return hooks.ability(fighter, "modify_status_damage", due, fighter.status, default=due)


@register("moves", "substitute")
class Substitute(StatusMove):
    """Pays a quarter of the max HP for a doll that takes hits and stops the foe's status moves until it breaks.
    Moves Showdown flags `bypasssub` and an Infiltrator user pass it. Picked above half HP when a hit would not break it at once or the
    foe has a status move for the user. Making one frees the user from a binding move (Wrap)."""

    def wanted(self, move, team, foes, side, arena, weather):
        user, foe = team.active, foes.active
        return (self.key not in user.volatiles and user.hp * 2 > user.max_hp
                and (foe_hit(user, foe, weather) < user.max_hp // SUBSTITUTE_SHARE
                     or any(aimed(foe_move) for foe_move in foe.combatant.moves)))

    def _apply(self, move, user, foe, side, turn, arena, rng):
        cost = max(1, user.max_hp // SUBSTITUTE_SHARE)
        if self.key in user.volatiles or user.hp <= cost:
            return "", ()
        user.pay_hp(cost)
        user.volatiles[self.key] = cost
        user.volatiles.pop("binding", None)
        return self.key, ()

    def shields(self, name, move, user):
        return None if bypasses(move, user) else name

    def takes_hit(self, name, damage, attacker, defender, move):
        if bypasses(move, attacker):
            return None
        taken = min(damage, defender.volatiles[name])
        doll = defender.volatiles[name] - damage
        log = defender.arena.log if defender.arena is not None else []
        turn = defender.arena.turn if defender.arena is not None else 0
        if doll <= 0:
            del defender.volatiles[name]
            log.append(battle.VolatileEnd(turn, defender.side, defender.combatant.name, name))
        else:
            defender.volatiles[name] = doll
            share = max(1, doll * 100 // max(1, defender.max_hp // SUBSTITUTE_SHARE))
            log.append(battle.VolatileTick(turn, defender.side, defender.combatant.name, name, share))
        return taken


def bypasses(move, user) -> bool:
    return (move.flagged("bypasssub") or battle._infiltrates(user)
            or hooks.move(move, "passes_substitute", default=False))


@register("moves", "breaks-guard")
class BreaksGuard(Handler):
    """Passes the Protect family and Quick Guard. With `args.lifts` a hit also takes the target's guard down (Feint)
    and ends its guard streak, and with `args.substitute` the move passes a Substitute too (Hyperspace Hole). A move in
    `OWN_USER` fails from any other Pokémon but a transformed one."""

    by_id = True

    def breaks_guard(self, move):
        return True

    def fails(self, move, user, target):
        return not own_user(move, user)

    def passes_substitute(self, move):
        return arg(move, "substitute", False)

    def after_move(self, move, user, target, result):
        guards = [name for name in target.volatiles if isinstance(REGISTRY["moves"].get(name), (Protect, QuickGuard,
                                                                                                CraftyShield))]
        if not arg(move, "lifts", False) or not guards:
            return ()
        for name in guards:
            del target.volatiles[name]
        target.memory["guard"] = (target.memory.get("guard", (None, 0))[0], 0)
        return (battle.Change(target.side, target.combatant.name, "guard-lifted"),)


def own_user(move, user) -> bool:
    owner = OWN_USER.get(move.id)
    return owner is None or user.combatant.pokemon_id == owner or "transform" in user.volatiles


@register("moves", "shed-tail")
class ShedTail(StatusMove):
    """Pays half the max HP, rounded up, for a Substitute that the next member takes over as the user switches out;
    fails with no member to come or a Substitute up already."""

    def wanted(self, move, team, foes, side, arena, weather):
        return team.pivot_target() is not None and affords(team.active)

    def _apply(self, move, user, foe, side, turn, arena, rng):
        team = arena.teams[side] if arena.teams else None
        if team is None or team.pivot_target() is None or not affords(user):
            return "", ()
        cost = shed_cost(user)
        user.pay_hp(cost)
        arena.hazards[side][self.key] = max(1, user.max_hp // SUBSTITUTE_SHARE)
        return self.key, ()

    def switches_user_out(self, move):
        return True

    def hazard(self, name, layers, fighter, side, turn, rng):
        del fighter.arena.hazards[side][name]
        fighter.volatiles["substitute"] = layers
        return battle.VolatileTick(turn, side, fighter.combatant.name, name)


def affords(user) -> bool:
    return "substitute" not in user.volatiles and user.hp > shed_cost(user)


def shed_cost(user) -> int:
    return (user.max_hp + 1) // 2


def own_user(move, user) -> bool:
    """A move in `OWN_USER` works only from its Pokémon or one transformed (Dark Void from Darkrai)."""
    owner = OWN_USER.get(move.id)
    return owner is None or user.combatant.pokemon_id == owner or "transform" in user.volatiles
