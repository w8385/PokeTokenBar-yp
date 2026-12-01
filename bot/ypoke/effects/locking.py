"""Attacks that hold a Pokémon in place. A lock makes its user repeat the move with no PP paid (Outrage, Rollout):
`fighter.volatiles[key]` holds the uses left and `fighter.memory[key]` the move, the turn it last landed, how many
times in a row and what the last use did. Uproar and Bide lock their user too, each with its own state. A bind hurts
its target at each end of turn (Wrap).
`user`, `target` and `fighter` are `battle._Fighter`s."""

from ypoke import battle
from ypoke.effects import Handler, hooks, register
from ypoke.effects.stats import DEFENSE_CURL_POWER, shift
from ypoke.effects.volatiles import due, hurt, ticked

RAMPAGE_USES = (2, 3)
UPROAR_TURNS = 3
ROLLOUT_USES = 5
BIDE_TURNS = 2
BIND_TURNS = (4, 5)
BIND_SHARE = 8


class Lock(Handler):
    """The user repeats the move for `_uses` turns in a row; a turn it does not land the move ends the lock early,
    and `_spent` acts when the lock runs its course."""

    by_id = True

    def draws(self, move, user, rng):
        if self.key not in user.volatiles:
            user.volatiles[self.key] = self._uses(rng)
            user.memory[self.key] = (move, _turn(user), 0, ())
        landed = user.memory[self.key][2] + 1
        user.volatiles[self.key] -= 1
        spent = ()
        if not user.volatiles[self.key]:
            del user.volatiles[self.key]
            spent = self._spent(user, rng)
        user.memory[self.key] = (move, _turn(user), landed, spent)

    def after_move(self, move, user, target, result):
        _, _, landed, spent = user.memory[self.key]
        started = landed == 1 and self.key in user.volatiles
        return (*((battle.Change(user.side, user.combatant.name, self.key),) if started else ()), *spent)

    def readied(self, name, fighter):
        return fighter.memory[name][0]

    def forces_move(self, name, attacker):
        return attacker.last_used

    def volatile_end(self, name, fighter, side, turn, rng):
        if fighter.memory[name][1] != turn:
            del fighter.volatiles[name]

    def _uses(self, rng) -> int:
        raise NotImplementedError

    def _spent(self, user, rng) -> tuple:
        return ()


@register("moves", "rampage")
class Rampage(Lock):
    """Outrage and Thrash: two or three turns, then the tired user is confused. Its last turn tires the user even when
    the move misses or the user cannot move; an earlier such turn ends it untired, and so does falling asleep."""

    def _uses(self, rng):
        return rng.randint(*RAMPAGE_USES)

    def _spent(self, user, rng):
        return (battle.Change(user.side, user.combatant.name, "fatigue"),) if _tire(user, rng) else ()

    def volatile_end(self, name, fighter, side, turn, rng):
        if fighter.status == "sleep":
            del fighter.volatiles[name]
            return None
        if fighter.memory[name][1] == turn:
            return None
        if fighter.volatiles.pop(name) == 1 and _tire(fighter, rng):
            return battle.VolatileEnd(turn, side, fighter.combatant.name, name)
        return None


@register("moves", "uproar")
class Uproar(Handler):
    """Three turns from the one it first lands, through that third turn's end, whether or not each use lands; no
    Pokémon in the field falls asleep meanwhile, and each hit wakes a sleeping target. `fighter.volatiles[key]` is the
    last turn of the uproar and `fighter.memory[key]` the move and the turn it started."""

    by_id = True

    def draws(self, move, user, rng):
        if not _uproaring(user):
            user.volatiles[self.key] = _turn(user) + UPROAR_TURNS - 1
            user.memory[self.key] = (move, _turn(user))

    def after_move(self, move, user, target, result):
        woke = target.status == "sleep" and target.hp > 0
        if woke:
            target.status, target.sleep_left = None, 0
        return (*((battle.Change(target.side, target.combatant.name, "woke"),) if woke else ()),
                *((battle.Change(user.side, user.combatant.name, self.key),) if user.memory[self.key][1] == _turn(
                    user) else ()))

    def readied(self, name, fighter):
        return fighter.memory[name][0] if _uproaring(fighter) else None

    def forces_move(self, name, attacker):
        return attacker.last_used if _uproaring(attacker) else None

    def guards_field_ailment(self, name, ailment, holder):
        return ailment == "sleep" and _uproaring(holder)

    def volatile_end(self, name, fighter, side, turn, rng):
        if turn > fighter.volatiles[name]:
            del fighter.volatiles[name]
        elif "throat-chop" in fighter.volatiles:
            fighter.volatiles[name] = turn


@register("moves", "rollout")
class Rollout(Lock):
    """Five turns, doubling its power with each hit in a row, and again while the user is curled (Defense Curl)."""

    def _uses(self, rng):
        return ROLLOUT_USES

    def base_power(self, move, power, scene):
        memory = scene.user.memory.get(self.key)
        landed = memory[2] if memory else 0
        curled = DEFENSE_CURL_POWER if "defense-curl" in scene.user.volatiles else 1
        if scene.hit is not None:
            return power * 2 ** max(0, landed - 1) * curled
        return power * (2 ** landed if self.key in scene.user.volatiles else 1) * curled


@register("moves", "bide")
class Bide(Handler):
    """Stores the HP foes' hits take from it for two turns, then strikes for twice that; fails when it took none. A
    turn its user cannot move ends it. `fighter.volatiles[key]` is the turns left, the HP stored, the move and the
    turn it was last used."""

    by_id = True

    def use(self, move, user, foe, side, turn, weather, arena, rng):
        stored = user.volatiles.get(self.key)
        if stored is None:
            user.volatiles[self.key] = [BIDE_TURNS, 0, move, turn]
            return {"effect": self.key}
        stored[0] -= 1
        stored[3] = turn
        if stored[0]:
            return {"effect": self.key}
        del user.volatiles[self.key]
        user.memory[self.key] = 2 * stored[1]
        return None if stored[1] else {"failed": True}

    def struck(self, name, hit):
        hit.target.volatiles[name][1] += hit.current.damage

    def after_own_move(self, name, fighter, move):
        if fighter.volatiles[name][3] != _turn(fighter):
            del fighter.volatiles[name]

    def fixed_damage(self, move, user, target, rng):
        return user.memory.pop(self.key, 0) if rng is not None else 0

    def readied(self, name, fighter):
        return fighter.volatiles[name][2]

    def forces_move(self, name, attacker):
        return attacker.last_used


@register("moves", "rage")
class Rage(Handler):
    """From a Rage that landed until its user next tries a move, each foe's hit raises the user's Attack at once.
    `fighter.volatiles[key]` is the turn that Rage landed."""

    by_id = True

    def draws(self, move, user, rng):
        user.volatiles[self.key] = _turn(user)

    def struck(self, name, hit):
        raised = shift(hit.target, hit.target.side, "attack", 1)
        return None if raised is None else (raised,)

    def after_own_move(self, name, fighter, move):
        if fighter.volatiles[name] != _turn(fighter):
            del fighter.volatiles[name]


@register("moves", "binding")
class Binding(Handler):
    """Wrap and its kind: the target loses 1/8 of its max HP at each end of turn for four or five turns, while the
    user stays in. The user's item can make it last longer (Grip Claw) or hurt more (Binding Band)."""

    by_id = True

    def secondary(self, move, user, target, side, rng):
        if self.key in target.volatiles:
            return ()
        user.memory[self.key] = token = (_turn(user), user.combatant.name)
        turns = hooks.item(user, "bind_turns", default=None) or rng.randint(*BIND_TURNS)
        target.volatiles[self.key] = [turns, token, hooks.item(user, "bind_share", default=BIND_SHARE)]
        return (battle.Change(1 - side, target.combatant.name, self.key),)

    def tick_due(self, name, fighter):
        turns, _, share = fighter.volatiles[name]
        return due(fighter, share) if turns else 0

    def volatile_end(self, name, fighter, side, turn, rng):
        bind = fighter.volatiles[name]
        if bind[0] == 0 or not _held(fighter, side, bind[1]):
            del fighter.volatiles[name]
            return battle.VolatileEnd(turn, side, fighter.combatant.name, name)
        bind[0] -= 1
        hurt(fighter, bind[2])
        return ticked(fighter, side, turn, name)


def _held(fighter, side: int, token: tuple) -> bool:
    """Whether the Pokémon that bound `fighter` is still in: the foe facing it carries the bind's token."""
    teams = fighter.arena.teams if fighter.arena is not None else None
    if teams is None:
        return True
    binder = teams[1 - side].active
    return binder.hp > 0 and binder.memory.get("binding") == token


def _tire(fighter, rng) -> bool:
    if not battle._open_to("confusion", fighter):
        return False
    fighter.confusion_left = rng.randint(*battle.CONFUSION_TURNS)
    return True


def _uproaring(fighter) -> bool:
    return "uproar" in fighter.volatiles and _turn(fighter) <= fighter.volatiles["uproar"]


def _turn(fighter) -> int:
    return fighter.arena.turn if fighter.arena is not None else 0
