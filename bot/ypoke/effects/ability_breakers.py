"""Abilities that reach past or take over other abilities: ignoring the target's (Mold Breaker), switching the foe's
off (Neutralizing Gas) or copying the foe's (Trace). `fighter` and `foe` are
`battle._Fighter`s."""

from ypoke import battle
from ypoke.effects import Handler, register
from ypoke.effects.changers import (
    CANT_SUPPRESS, FAIL_ROLE_PLAY, SUPPRESSED, reshape, restart_after_gas, shielded, started,
)

# Showdown's `notrace` list is its `failroleplay` list without Wonder Guard.
UNTRACEABLE = FAIL_ROLE_PLAY - {"wonder-guard"} | CANT_SUPPRESS


@register("abilities", "mold-breaker")
class MoldBreaker(Handler):
    """Mold Breaker, Teravolt, Turboblaze: the holder's moves leave the target's breakable ability out."""

    def on_entry(self, name, fighter, foe, side, weather):
        return battle.AbilityEntry(side, fighter.combatant.name, name, effect="breaks")

    def breaks_abilities(self, name, move):
        return True


@register("abilities", "neutralizing-gas")
class NeutralizingGas(Handler):
    """The foe's abilities do nothing while the holder is out, but the ones bound to a form (`UNSUPPRESSED`). Once
    the holder switches out or faints, the foe's ability starts again."""

    def on_entry(self, name, fighter, foe, side, weather):
        return battle.AbilityEntry(side, fighter.combatant.name, name, effect="gas")

    def suppresses_abilities(self, name):
        return True

    def on_switch_out(self, name, fighter, side):
        _gas_gone(name, fighter)

    def on_faint(self, name, fighter):
        _gas_gone(name, fighter)


def _gas_gone(name, fighter):
    foe = fighter.arena.foe_of(fighter) if fighter.arena is not None else None
    if foe is not None:
        reshape(fighter, ability=None)
        restart_after_gas(fighter, name, foe)


@register("abilities", "trace")
class Trace(Handler):
    """Copies the foe's ability, which then starts (a traced Intimidate), also one Gastro Acid or Core Enforcer took
    away. One that finds nothing to copy keeps looking,
    and copies the next foe that comes in, unless an Ability Shield stopped it when it started."""

    def on_entry(self, name, fighter, foe, side, weather):
        fighter.memory[name] = not shielded(fighter)
        return _traced(name, fighter, foe, side)

    def on_update(self, name, fighter, side, turn):
        return _traced(name, fighter, fighter.arena.foe_of(fighter) if fighter.arena is not None else None, side)


def _traced(name, fighter, foe, side):
    copied = None if foe is None else foe.ability or foe.memory.get(SUPPRESSED)
    if copied in (None, *UNTRACEABLE) or not fighter.memory.get(name) or foe.hp == 0:
        return None
    reshape(fighter, ability=copied)
    return battle.AbilityEntry(side, fighter.combatant.name, name, effect="trace", detail=copied), *started(fighter, foe)
