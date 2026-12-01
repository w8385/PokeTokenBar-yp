"""Attacks that work only at the right moment: on the user's first turn in, against a foe about to attack, after a
hit on the user, against a sleeping foe or one holding an item. `fails` judges the moment as the move is used; the
move chooser runs before this turn's picks, so there `target.choice` is the foe's pick from the last turn. A move
that judges a hit taken this turn does so in `use`, and `wasted` is the chooser's guess at it. `user` and `target`
are `battle._Fighter`s."""

from ypoke import battle, move_power
from ypoke.effects import Handler, register
from ypoke.effects.stats import arg
from ypoke.effects.two_turn import RECHARGE_TURNS

GLAIVE_RUSH_DAMAGE = 2.0
ME_FIRST = 382


class Condition(Handler):
    by_id = True


@register("moves", "first-turn")
class FirstTurn(Condition):
    """Fake Out and First Impression: only on the user's first turn since it came in, even if it could not move on an
    earlier one, and not after a dance it copied (Showdown's activeMoveActions)."""

    def fails(self, move, user, target):
        return first_action_spent(user)


@register("moves", "foe-attacking")
class FoeAttacking(Condition):
    """Sucker Punch and Thunderclap: only against a target that is about to use a damaging move or Me First; Upper
    Hand (`args.priority`) needs a damaging move with raised priority. A target that must recharge uses no move."""

    def fails(self, move, user, target):
        if target.acted or recharging(target):
            return True
        picked = picked_move(target)
        if arg(move, "priority", False):
            return not picked.damaging or battle._move_priority(target, picked) <= 0
        return not picked.damaging and picked.id != ME_FIRST


@register("moves", "focus-punch")
class FocusPunch(Condition):
    """Fails once the foe's damage struck the user this turn; the chooser expects that from a foe that attacks."""

    def use(self, move, user, foe, side, turn, weather, arena, rng):
        return {"failed": True, "blocked": "lost-focus"} if user.hit_by_foe else None

    def wasted(self, move, user, target):
        return "substitute" not in user.volatiles and not recharging(target) and picked_move(target).damaging


@register("moves", "shell-trap")
class ShellTrap(Condition):
    """Goes off only after a physical hit struck the user this turn."""

    def use(self, move, user, foe, side, turn, weather, arena, rng):
        return None if user.hurt is not None and user.hurt.physical else {"failed": True, "blocked": self.key}

    def wasted(self, move, user, target):
        picked = picked_move(target)
        return recharging(target) or not (picked.damaging and picked.physical)


@register("moves", "beak-blast")
class BeakBlast(Condition):
    """Burns each foe whose contact hit strikes the user this turn until the beak is used; a user stopped before using
    it (asleep, fully paralyzed) stays heated for the rest of the turn, and one recharging never heats up."""

    def tries(self, move, user, arena):
        user.memory[self.key] = _turn(user)

    def contact_taken(self, move, user, attacker):
        if (recharging(user) or user.memory.get(self.key) == _turn(user)
                or not battle._open_to("burn", attacker, True) or battle._blocks_ailment(attacker, "burn")):
            return ()
        return (battle._inflict("burn", attacker, attacker.side, None, user),)


@register("moves", "last-resort")
class LastResort(Condition):
    """Fails until the user has used each of its other moves, and always when it knows no other."""

    def fails(self, move, user, target):
        others = [index for index, known in enumerate(user.combatant.moves) if known.id != move.id]
        return not others or any(user.pp[index] == user.combatant.moves[index].pp for index in others)


@register("moves", "belch")
class Belch(Condition):
    """Fails until the user has eaten a berry in this battle."""

    def fails(self, move, user, target):
        return not user.ate_berry


@register("moves", "shares-type")
class SharesType(Condition):
    """Synchronoise: only on a target that shares a type with the user."""

    def fails(self, move, user, target):
        return not set(user.combatant.types) & set(target.combatant.types)


@register("moves", "target-item")
class TargetItem(Condition):
    """Poltergeist: only on a target holding an item, one the battle does not model too."""

    def fails(self, move, user, target):
        return not move_power.holds_item(target)


@register("moves", "target-asleep")
class TargetAsleep(Condition):
    """Dream Eater: only on a sleeping target."""

    def fails(self, move, user, target):
        return battle._status_of(target) != "sleep"


@register("moves", "user-asleep")
class UserAsleep(Condition):
    """Snore: only while the user sleeps, which it does not stop."""

    def acts_asleep(self, move):
        return True

    def fails(self, move, user, target):
        return battle._status_of(user) != "sleep"


@register("moves", "no-repeat")
class NoRepeat(Condition):
    """Gigaton Hammer and Blood Moon fail right after the user used them."""

    def fails(self, move, user, target):
        return user.last_used is not None and user.combatant.moves[user.last_used].id == move.id


@register("moves", "glaive-rush")
class GlaiveRush(Condition):
    """Once it hits, moves on the user never miss and deal double damage until the user tries its next move, or the
    end of the next turn when it gets none. The state holds the turn it hit."""

    def after_move(self, move, user, target, result):
        user.volatiles[self.key] = _turn(user)
        return ()

    def sure_hit(self, name, attacker):
        return True

    def takes_more(self, name, attacker, move):
        return GLAIVE_RUSH_DAMAGE

    def after_own_move(self, name, holder, move):
        if _turn(holder) > holder.volatiles[name]:
            del holder.volatiles[name]

    def volatile_end(self, name, fighter, side, turn, rng):
        if turn > fighter.volatiles[name]:
            del fighter.volatiles[name]


def first_action_spent(fighter) -> bool:
    """It tried a move or copied a dance since it came in, or a turn went by without it acting (Showdown's
    activeMoveActions)."""
    return (fighter.copied_dance or fighter.last_used is not None
            or fighter.arena is not None and fighter.arena.turn > fighter.entered_turn + 1)


def recharging(fighter) -> bool:
    """It rests this turn after Hyper Beam (Showdown's mustrecharge)."""
    return 0 < fighter.volatiles.get("recharge", 0) < RECHARGE_TURNS


def picked_move(fighter):
    """The move `fighter` picked: this turn's once the turn is under way, the last turn's while moves are chosen."""
    return battle.STRUGGLE if fighter.choice is None else fighter.combatant.moves[fighter.choice]


def _turn(fighter) -> int:
    return fighter.arena.turn if fighter.arena is not None else 0
