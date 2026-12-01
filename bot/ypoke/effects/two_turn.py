"""Attacks that take two turns: a charge turn before the hit (Solar Beam), a turn hidden out of reach before it (Fly,
Dig), or a turn of rest after it (Hyper Beam). The charged move waits in `fighter.volatiles[key]`, so switching out
or failing to act on the next turn drops it. `user` and `fighter` are `battle._Fighter`s."""

from ypoke import battle
from ypoke.effects import Handler, hooks, register
from ypoke.effects.stats import arg, shift_all

TWO_TURN_SHARE = 0.5
RECHARGE_TURNS = 2
RELEASED = "released"
WEATHER_SHELTERS = ("underground", "underwater")


@register("moves", "charge-turn")
class ChargeTurn(Handler):
    """Charges for a turn, then hits on the next one. A weather in `args.skips_in` lets it hit at once (Solar Beam in
    sun); `args.raise` lifts the user's stats as it charges (Skull Bash), in that weather too (Electro Shot). The
    user's ability acts on the move as the charge starts (Protean, Gulp Missile on Dive), not again on the hit."""

    by_id = True

    def charges(self, move, user, side, weather):
        user.memory.pop(RELEASED, None)
        raised = shift_all(user, side, arg(move, "raise", ()))
        if weather in arg(move, "skips_in", ()):
            return "", raised
        turn = user.arena.turn if user.arena else 0
        if hooks.item(user, "skips_charge", default=False):
            herb, user.item = user.item, None
            battle._announce(user, battle.ItemEffect(turn, side, user.combatant.name, herb, "charged"))
            return "", raised
        user.volatiles[self.key] = move
        battle._announce(user, hooks.ability(user, "before_move", move, user, side, turn))
        return self._shown(move), raised

    def readied(self, name, fighter):
        fighter.memory[RELEASED] = fighter.volatiles.pop(name)
        return fighter.memory[RELEASED]

    def forces_move(self, name, attacker):
        return attacker.last_used

    def score_share(self, move, weather, user):
        skips = weather in arg(move, "skips_in", ()) or hooks.item(user, "skips_charge", default=False)
        return 1.0 if skips else TWO_TURN_SHARE

    def _shown(self, move) -> str:
        return self.key


@register("moves", "semi-invulnerable")
class SemiInvulnerable(ChargeTurn):
    """Hides for a turn (`args.where`: flying, underground, underwater, vanished), then hits. While hidden only a
    move that reaches that place hits it (`reaches`). Underground or underwater the weather does not chip it."""

    def hides(self, name, move, holder):
        return hooks.move(move, "reaches", arg(holder.volatiles[name], "where"), default=0.0)

    def blocks_weather_chip(self, name, holder):
        return arg(holder.volatiles[name], "where") in WEATHER_SHELTERS

    def _shown(self, move) -> str:
        return arg(move, "where")


@register("moves", "sky-drop")
class SkyDrop(SemiInvulnerable):
    """Lifts the foe into the sky with the user, then drops it on the next turn. The lift needs no accuracy draw and
    Power Herb does not cut it short; it fails on a Substitute or a foe of `args.max_weight` hectograms or more. The
    lifted foe cannot move until the user lets go, and a Flying foe takes nothing from the drop."""

    def charges(self, move, user, side, weather):
        user.memory.pop(RELEASED, None)
        foe = user.arena.foe_of(user) if user.arena else None
        if (foe is None or foe.hp == 0 or self.fails(move, user, foe) or battle._stopped(user, foe, move)
                or battle._dodges(user, foe, move)):
            return "", ()
        user.volatiles[self.key] = move
        battle._announce(user, hooks.ability(user, "before_move", move, user, side, user.arena.turn))
        return self.key, ()

    def fails(self, move, user, target):
        released = user.memory.get(RELEASED)
        if released is not None and released.id == move.id:
            return "flying" in target.combatant.types
        return "substitute" in target.volatiles or battle._weight(target) >= arg(move, "max_weight")

    def bans_foe_move(self, name, move, fighter):
        holder = fighter.arena.foe_of(fighter)
        return name if holder is None or holder.hp > 0 else None

    def score_share(self, move, weather, user):
        return TWO_TURN_SHARE

    def _shown(self, move) -> str:
        return self.key


@register("moves", "reaches-hidden")
class ReachesHidden(Handler):
    """Hits a target hiding in `args.where` (Earthquake on Dig), with `args.power` times the power (default 1)."""

    by_id = True

    def reaches(self, move, where):
        return arg(move, "power", 1.0) if where == arg(move, "where") else 0.0


@register("moves", "recharge")
class Recharge(Handler):
    """After a hit its user rests through its next turn (Hyper Beam); a miss or a failure needs no rest."""

    by_id = True

    def after_move(self, move, user, target, result):
        user.volatiles[self.key] = RECHARGE_TURNS

    def bans_move(self, name, move, fighter):
        return name if fighter.volatiles[name] < RECHARGE_TURNS else None

    def volatile_end(self, name, fighter, side, turn, rng):
        fighter.volatiles[name] -= 1
        if not fighter.volatiles[name]:
            del fighter.volatiles[name]

    def score_share(self, move, weather, user):
        return TWO_TURN_SHARE
