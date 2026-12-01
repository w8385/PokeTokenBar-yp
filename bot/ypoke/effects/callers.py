"""Status moves that use another move in their place (`calls`): the called move acts as if its user had picked it,
and the action names the caller in `via`. Then the copiers, which change the user's moveset for the battle only:
Mimic until the user switches out, Sketch for the rest of the battle, Transform the whole Pokémon until it switches
out. `user` and `foe` are `battle._Fighter`s; each is picked when the move it would use scores higher than the
user's best damaging move. Which moves each one may use comes from Showdown's move flags (`data/battle/moves.json`):
`metronome` and `mirror` allow a move, `nosleeptalk`, `charge`, `noassist`, `failcopycat`, `failmefirst`, `failmimic`
and `nosketch` bar it."""

from dataclasses import replace
from functools import cache

from ypoke import battle, battle_data, moves
from ypoke.effects import Handler, register
from ypoke.effects.changers import reshape, started
from ypoke.effects.moves import StatusMove
from ypoke.effects.protection import last_move

NATURE_POWER = {"electric-terrain": 85, "grassy-terrain": 412, "misty-terrain": 585, "psychic-terrain": 94}
PLAIN_NATURE_POWER = 161
ME_FIRST_BOOST = 1.5
TRANSFORM_PP = 5
# Showdown's `isNonstandard` values Metronome still calls; it skips "Past", "LGPE" and the rest.
METRONOME_NONSTANDARD = (None, "Unobtainable")
SLEEP_TALK_BARS = ("nosleeptalk", "charge")


class Caller(Handler):
    def calls(self, move, user, foe, side, arena, rng):
        return self._pick(move, user, foe, side, arena, rng)

    def wanted(self, move, team, foes, side, arena, weather):
        user, foe = team.active, foes.active
        return worth(self._expected(move, user, foe, side, arena, weather), user, foe, weather)

    def _pick(self, move, user, foe, side, arena, rng):
        raise NotImplementedError

    def _expected(self, move, user, foe, side, arena, weather):
        """The move the chooser expects the call to use."""
        raise NotImplementedError


@register("moves", "mirror-move")
class MirrorMove(Caller):
    """The move the foe used last, when Showdown flags it `mirror`."""

    def _pick(self, move, user, foe, side, arena, rng):
        return mirrored(foe)

    def _expected(self, move, user, foe, side, arena, weather):
        return mirrored(foe)


@register("moves", "copycat")
class Copycat(Caller):
    """The move used last by either side (the called one, after a caller), unless Showdown flags it `failcopycat`."""

    def _pick(self, move, user, foe, side, arena, rng):
        return copied(arena)

    def _expected(self, move, user, foe, side, arena, weather):
        return copied(arena)


@register("moves", "me-first")
class MeFirst(Caller):
    """The damaging move the foe picked this turn, at 1.5× power, before the foe acts; fails once it has acted, while
    it recharges, or on a move Showdown flags `failmefirst`. The chooser expects the foe's best damaging move and
    needs to move first."""

    def _pick(self, move, user, foe, side, arena, rng):
        waiting = not foe.acted and foe.choice is not None and "recharge" not in foe.volatiles
        return first(foe.combatant.moves[foe.choice]) if waiting else None

    def _expected(self, move, user, foe, side, arena, weather):
        faster = (user.stat("speed", weather) > foe.stat("speed", weather)) != bool(arena.trick_room)
        index = battle._best_move(foe, user, weather) if faster and "recharge" not in foe.volatiles else None
        picked = None if index is None else first(foe.combatant.moves[index])
        return None if picked is None else self.boosts_call(move, picked)

    def boosts_call(self, move, called):
        return replace(called, power=int(called.power * ME_FIRST_BOOST))


@register("moves", "nature-power")
class NaturePower(Caller):
    """Thunderbolt, Energy Ball, Moonblast or Psychic on a terrain, Tri Attack without one."""

    def _pick(self, move, user, foe, side, arena, rng):
        return nature_move(arena.terrain)

    def _expected(self, move, user, foe, side, arena, weather):
        return nature_move(arena.terrain)


class LastResort(Caller):
    """A random move: picked only when no damaging move of the user can hurt the foe."""

    def wanted(self, move, team, foes, side, arena, weather):
        user, foe = team.active, foes.active
        return battle._best_score(user, foe, weather) == 0 and bool(self._pool(move, user, side, arena))

    def _pick(self, move, user, foe, side, arena, rng):
        pool = self._pool(move, user, side, arena)
        return rng.choice(pool) if pool else None

    def _pool(self, move, user, side, arena) -> tuple:
        raise NotImplementedError


@register("moves", "metronome")
class Metronome(LastResort):
    """Any move the battle runs that Showdown flags `metronome` and still has in its current games."""

    def _pool(self, move, user, side, arena):
        return metronome_pool()


@register("moves", "assist")
class Assist(LastResort):
    """A move of another member of the user's team, fainted ones too, unless Showdown flags it `noassist`."""

    def _pool(self, move, user, side, arena):
        team = arena.teams[side] if arena.teams else None
        if team is None:
            return ()
        return tuple(known for index, member in enumerate(team.roster) if index != team.current
                     for known in member.moves if not known.flagged("noassist"))


@register("moves", "sleep-talk")
class SleepTalk(Caller):
    """One of the user's own moves, at random, while it sleeps, but those Showdown flags `nosleeptalk` or `charge`.
    Picked whenever the user will still be asleep."""

    def acts_asleep(self, move):
        return True

    def wanted(self, move, team, foes, side, arena, weather):
        user = team.active
        asleep = user.sleep_left > 0 if user.status == "sleep" else battle._status_of(user) == "sleep"
        return asleep and bool(own_calls(user))

    def _pick(self, move, user, foe, side, arena, rng):
        pool = own_calls(user) if battle._status_of(user) == "sleep" else ()
        return rng.choice(pool) if pool else None


class Copier(StatusMove):
    """The foe's last move takes the copier's slot; fails while the user is transformed, on a move it knows, or on
    one Showdown flags `bar`. Picked when that move scores higher than the user's best."""

    bar = ""

    def wanted(self, move, team, foes, side, arena, weather):
        user, foe = team.active, foes.active
        copied = self._copied(user, foe)
        return copied is not None and worth(copied, user, foe, weather)

    def _apply(self, move, user, foe, side, turn, arena, rng):
        copied = self._copied(user, foe)
        if copied is None:
            return "", ()
        self._copy(user, slot(user, move), copied)
        return self.key, ()

    def _copied(self, user, foe):
        copied = last_move(foe)
        if copied is None or "transform" in user.volatiles or copied.flagged(self.bar) or knows(user, copied):
            return None
        return copied

    def _copy(self, user, index, copied) -> None:
        raise NotImplementedError


@register("moves", "mimic")
class Mimic(Copier):
    """Until the user switches out, with the copied move's full PP."""

    bar = "failmimic"

    def _copy(self, user, index, copied):
        user.entered_pp = user.entered_pp or list(user.pp)
        reshape(user, moves=swapped(user.combatant.moves, index, copied))
        user.pp[index] = copied.pp


@register("moves", "sketch")
class Sketch(Copier):
    """For the rest of the battle, with the copied move's full PP; the saved party keeps Sketch."""

    bar = "nosketch"

    def _copy(self, user, index, copied):
        user.combatant = replace(user.combatant, moves=swapped(user.combatant.moves, index, copied))
        user.pp[index] = copied.pp
        if user.entered_as is not None:
            user.entered_as = replace(user.entered_as, moves=swapped(user.entered_as.moves, index, copied))
        if user.entered_pp is not None:
            user.entered_pp[index] = copied.pp


@register("moves", "transform")
class Transform(StatusMove):
    """The user takes the foe's types, ability, stats but HP, stat stages and moves (5 PP each) until it switches
    out; fails on a foe behind a Substitute or on one transformed already. Picked while the foe's stats outweigh the
    user's."""

    def wanted(self, move, team, foes, side, arena, weather):
        user, foe = team.active, foes.active
        return transformable(user, foe) and sum(foe.stats.values()) > sum(user.stats.values())

    def _apply(self, move, user, foe, side, turn, arena, rng):
        if not transformable(user, foe):
            return "", ()
        transform(user, foe)
        return self.key, ()


def transform(user, foe) -> None:
    """The user copies the foe; the copied ability starts unless the user already had it."""
    had = user.combatant.ability
    user.entered_stats = user.entered_stats or dict(user.stats)
    user.entered_pp = user.entered_pp or list(user.pp)
    reshape(user, types=foe.combatant.types, ability=foe.ability, moves=foe.combatant.moves)
    user.stats, user.stages = dict(foe.stats), dict(foe.stages)
    user.pp = [min(TRANSFORM_PP, known.pp) for known in foe.combatant.moves]
    user.volatiles["transform"] = foe.combatant.pokemon_id
    user.locked = None
    if user.combatant.ability != had:
        for event in started(user, foe):
            battle._announce(user, event)


def worth(called, user, foe, weather) -> bool:
    return (called is not None and called.damaging
            and battle._move_score(user, foe, called, weather) > battle._best_score(user, foe, weather))


def mirrored(foe):
    used = last_move(foe)
    return used if used is not None and used.flagged("mirror") else None


def copied(arena):
    used = arena.last_move
    return used if used is not None and not used.flagged("failcopycat") else None


def first(picked):
    """The foe's picked move, or None for a status move or one flagged `failmefirst`."""
    return None if not picked.damaging or picked.flagged("failmefirst") else picked


def nature_move(terrain):
    return moves.from_data(NATURE_POWER.get(terrain, PLAIN_NATURE_POWER))


@cache
def metronome_pool() -> tuple:
    entries = battle_data.table("moves")
    return tuple(moves.from_data(move_id) for move_id in sorted(map(int, entries))
                 if "metronome" in entries[str(move_id)].get("flags", ())
                 and entries[str(move_id)].get("nonstandard") in METRONOME_NONSTANDARD
                 and not battle_data.is_todo(entries[str(move_id)]))


def own_calls(user) -> tuple:
    return tuple(known for known in user.combatant.moves if not any(map(known.flagged, SLEEP_TALK_BARS)))


def knows(user, move) -> bool:
    return any(known.id == move.id and known.name == move.name for known in user.combatant.moves)


def slot(user, move) -> int:
    return next(index for index, known in enumerate(user.combatant.moves) if known.id == move.id)


def swapped(known: tuple, index: int, move) -> tuple:
    return (*known[:index], move, *known[index + 1:])


def transformable(user, foe) -> bool:
    return "transform" not in user.volatiles and not {"transform", "substitute"} & foe.volatiles.keys()
