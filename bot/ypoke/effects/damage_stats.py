"""Attacks that deal damage from other stats than their class's: the target's Defense for a special move (Psyshock),
the target's Attack (Foul Play), the user's Defense (Body Press) or the better class (Shell Side Arm); and attacks that
ignore the target's stat stages (Sacred Sword) or its ability (Sunsteel Strike). `user` and `target` are
`battle._Fighter`s."""

from ypoke import battle
from ypoke.effects import Handler, register
from ypoke.effects.stats import arg


@register("moves", "stat-source")
class StatSource(Handler):
    """`args.attack` and `args.defense` name the stats; `args.from` "target" takes the attack stat from the target."""

    by_id = True

    def stat_source(self, move, user, target, weather):
        source = target if arg(move, "from") == "target" else user
        return source, arg(move, "attack"), arg(move, "defense")


@register("moves", "best-category")
class BestCategory(Handler):
    """Shell Side Arm is physical, and then makes contact, when Showdown's damage estimate from the user's Attack and
    the target's Defense beats the special one, and on a tie half the time; Photon Geyser (`args.user_only`) when the
    user's Attack beats its Special Attack. Stats count their stages but no item or ability. A use takes its class in
    `category`; the chooser's estimate calls a tie special."""

    by_id = True

    def category(self, move, user, target, rng):
        return self._physical(move, user, target, lambda: rng.random() < 0.5)

    def stat_source(self, move, user, target, weather):
        return user, *battle.STAT_PAIRS[move.physical or self._physical(move, user, target, lambda: False)]

    def contact(self, move, user):
        return move.physical and not arg(move, "user_only", False)

    def _physical(self, move, user, target, tie) -> bool:
        if arg(move, "user_only", False):
            return _staged(user, "attack") > _staged(user, "special_attack")
        return _beats(move, user, target, tie)


def _beats(move, user, target, tie) -> bool:
    physical = _estimate(move, user, target, "attack", "defense")
    special = _estimate(move, user, target, "special_attack", "special_defense")
    return physical > special or physical == special and tie()


def _estimate(move, user, target, attack: str, defense: str) -> int:
    level = 2 * user.combatant.level // 5 + 2
    return level * move.power * _staged(user, attack) // max(1, _staged(target, defense)) // 50


def _staged(fighter, key: str) -> int:
    """Showdown's getStat(key, unboosted=false, unmodified=true): under Wonder Room the stat keeps its own value but
    takes the other defense's stage."""
    raw = fighter.stats[key]
    stage = fighter.stages[next(iter(battle._field(fighter, "swaps_stat", key)), key)]
    multiplier = (2 + abs(stage)) / 2
    return int(raw * multiplier) if stage >= 0 else int(raw / multiplier)


@register("moves", "ignores-stages")
class IgnoresStages(Handler):
    by_id = True

    def ignores_stages(self, move):
        return True


@register("moves", "ignores-ability")
class IgnoresAbility(Handler):
    by_id = True

    def ignores_ability(self, move):
        return True
