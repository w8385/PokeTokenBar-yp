"""Status moves that restore HP or cure a status. A move's `args` give its `share` of the user's max HP (2: half) and
whether it also cures the user (`cure`). `user`, `foe` and `fighter` are `battle._Fighter`s. A healing move is
picked at half HP or below when it heals more than the foe's best hit takes away."""

from dataclasses import replace

from ypoke import battle, battle_data, move_power
from ypoke.effects import hooks, register
from ypoke.effects.moves import StatusMove
from ypoke.effects.stats import Stages, arg, guarded, shift

LOW_HP = 2
LAST_RESORT = 4
HALF = 0.5
TWO_THIRDS = 0.667
WEATHER_WEAK = 0.25
RING_SHARE = 16
SWALLOW_SHARES = {1: 0.25, 2: 0.5, 3: 1}
REST_TURNS = 2
REFRESHED = ("burn", "poison", "toxic", "paralysis")
MODIFIER_BASE = 4096
HEALING_WISH, LUNAR_DANCE = 1, 2


class Heal(StatusMove):
    """Restores `_amount` HP; fails at full HP unless it cured a status."""

    snatchable = True

    def heals(self, move):
        return True

    def wanted(self, move, team, foes, side, arena, weather):
        user = team.active
        return worth_healing(user, foes.active, self._amount(move, user, foes.active, arena), weather)

    def _apply(self, move, user, foe, side, turn, arena, rng):
        cured = cure(user, side) if arg(move, "cure") else ()
        if user.hp == user.max_hp and not cured:
            return "", ()
        restore(user, self._amount(move, user, foe, arena))
        return "heal", cured

    def _amount(self, move, user, foe, arena) -> int:
        share = arg(move, "share", LOW_HP)
        if arg(move, "cure"):
            return modify(user.max_hp, 1 / share)
        return (2 * user.max_hp + share) // (2 * share)


def modify(value: int, factor: float) -> int:
    """Showdown's `modify`: `value` times `factor` as a 4096ths fixed point, rounded half down."""
    return (int(value * int(factor * MODIFIER_BASE)) + MODIFIER_BASE // 2 - 1) // MODIFIER_BASE


def rooted(fighter, amount: int) -> int:
    """The HP a drain, Leech Seed, Ingrain, Aqua Ring or Strength Sap gives back after the healer's item."""
    return hooks.item(fighter, "modify_drain", amount, default=amount)


def worth_healing(user, foe, amount: int, weather) -> bool:
    return user.hp * LOW_HP <= user.max_hp and min(amount, user.max_hp - user.hp) > foe_hit(user, foe, weather)


def foe_hit(user, foe, weather) -> float:
    """The foe's best mean hit on `user`."""
    return max((battle._unrolled_damage(foe, user, typed, battle._multiplier(typed, user, weather), weather)
                for move in foe.combatant.moves if move.damaging
                for typed in (move_power.typed(move, weather, foe),)), default=0)


def cure(fighter, side: int) -> tuple:
    if fighter.status is None:
        return ()
    fighter.status, fighter.toxic_ticks, fighter.sleep_left = None, 0, 0
    return (battle.Change(side, fighter.combatant.name, "cure"),)


def restore(fighter, amount: int) -> None:
    fighter.hp = min(fighter.max_hp, fighter.hp + max(1, amount))


register("moves", "heal")(Heal)


@register("moves", "weather-heal")
class WeatherHeal(Heal):
    """Half, two thirds in its `strong` weather, a quarter in any other weather unless `weak` is false, by the weather
    on the user (Utility Umbrella keeps sun and rain off it)."""

    def _amount(self, move, user, foe, arena):
        kind = move_power.weather_on(user, user, arena.weather.kind)
        if kind == arg(move, "strong"):
            return modify(user.max_hp, TWO_THIRDS)
        if kind and kind != battle.STRONG_WINDS and arg(move, "weak", True):
            return modify(user.max_hp, WEATHER_WEAK)
        return modify(user.max_hp, HALF)


@register("moves", "roost")
class Roost(Heal):
    """Also lands the user: it loses its Flying type until the end of the turn."""

    def _apply(self, move, user, foe, side, turn, arena, rng):
        effect, changes = super()._apply(move, user, foe, side, turn, arena, rng)
        types = user.combatant.types
        if effect and "flying" in types:
            user.entered_as = user.entered_as or user.combatant
            user.combatant = replace(user.combatant, types=tuple(kind for kind in types if kind != "flying")
                                     or ("normal",))
            user.volatiles[self.key] = types
        return effect, changes

    def volatile_end(self, name, fighter, side, turn, rng):
        fighter.combatant = replace(fighter.combatant, types=fighter.volatiles.pop(name))
        return None


@register("moves", "swallow")
class Swallow(Heal):
    """Spends the Stockpile count, even at full HP: a quarter, half or all of the HP, and the Defense and Sp. Def it
    raised."""

    def wanted(self, move, team, foes, side, arena, weather):
        return team.active.memory.get("stockpile", 0) > 0 and super().wanted(move, team, foes, side, arena, weather)

    def _apply(self, move, user, foe, side, turn, arena, rng):
        count = user.memory.get("stockpile", 0)
        if not count:
            return "", ()
        healed = user.hp < user.max_hp
        if healed:
            restore(user, self._amount(move, user, foe, arena))
        del user.memory["stockpile"]
        return ("heal" if healed else ""), tuple(change for key in ("defense", "special_defense")
                                                 if (change := shift(user, side, key, -count)) is not None)

    def _amount(self, move, user, foe, arena):
        count = user.memory.get("stockpile", 0)
        return modify(user.max_hp, SWALLOW_SHARES[count]) if count else 0


@register("moves", "wish")
class Wish(Heal):
    """At the end of the next turn, whoever then stands in the user's place gets half the user's max HP."""

    def wanted(self, move, team, foes, side, arena, weather):
        user = team.active
        return (self.key not in arena.pending[side] and user.hp * LOW_HP <= user.max_hp
                and foe_hit(user, foes.active, weather) < user.hp)

    def _apply(self, move, user, foe, side, turn, arena, rng):
        if self.key in arena.pending[side]:
            return "", ()
        arena.pending[side][self.key] = (turn + 1, user.max_hp // LOW_HP)
        return self.key, ()

    def end_of_turn(self, name, fighter, side, turn, rng):
        pending = fighter.arena.pending[side]
        due, amount = pending[name]
        if turn < due:
            return None
        del pending[name]
        if turn > due or fighter.hp == fighter.max_hp:
            return None
        restore(fighter, amount)
        return battle.VolatileTick(turn, side, fighter.combatant.name, name, fighter.hp_percent)


@register("moves", "heal-foe")
class HealFoe(Heal):
    """Heals the foe by half, or two thirds in its `terrain` (Heal Pulse, Floral Healing). Never picked."""

    hits_foe = True

    def wanted(self, move, team, foes, side, arena, weather):
        return False

    def _apply(self, move, user, foe, side, turn, arena, rng):
        if foe.hp == foe.max_hp:
            return "", ()
        boosted = arena.terrain and arena.terrain == arg(move, "terrain")
        restore(foe, modify(foe.max_hp, TWO_THIRDS) if boosted else half_up(foe.max_hp))
        return "heal-foe", ()


@register("moves", "purify")
class Purify(Heal):
    """Cures the foe's status and heals the user by half; fails on a foe with no status."""

    hits_foe = True

    def wanted(self, move, team, foes, side, arena, weather):
        return foes.active.status is not None and super().wanted(move, team, foes, side, arena, weather)

    def _apply(self, move, user, foe, side, turn, arena, rng):
        cured = cure(foe, 1 - side)
        if not cured:
            return "", ()
        restore(user, half_up(user.max_hp))
        return "heal", cured


def half_up(value: int) -> int:
    return -(-value // LOW_HP)


@register("moves", "strength-sap")
class StrengthSap(Heal):
    """Heals by the foe's Attack stat at its stage, without abilities or items, and lowers it. Heals even when the
    drop is blocked; fails at -6, or when the drop is blocked and the user is at full HP."""

    hits_foe = True

    def _apply(self, move, user, foe, side, turn, arena, rng):
        if foe.stages["attack"] == -battle.MAX_STAGE:
            return "", ()
        amount = rooted(user, self._amount(move, user, foe, arena))
        dropped = shift(foe, 1 - side, "attack", -1, guarded=guarded(user, foe), by=user)
        changes = () if dropped is None else (dropped,)
        if hooks.ability(foe, "inverts_drain", default=False):
            user.hp = max(0, user.hp - (0 if battle._chip_free(user) else max(1, amount)))
            arena.log.append(battle.AbilityAct(turn, 1 - side, foe.combatant.name, foe.ability))
            return "oozed", changes
        if user.hp == user.max_hp:
            return ("heal" if changes else ""), changes
        restore(user, amount)
        return "heal", changes

    def _amount(self, move, user, foe, arena):
        stage = foe.stages["attack"]
        raw = foe.stats["attack"]
        return raw * (2 + stage) // 2 if stage >= 0 else raw * 2 // (2 - stage)


@register("moves", "pain-split")
class PainSplit(Heal):
    """Both Pokémon take the average of their HP; the one that loses HP is not hurt this turn (Showdown's sethp)."""

    hits_foe = True

    def _apply(self, move, user, foe, side, turn, arena, rng):
        average = (user.hp + foe.hp) // 2
        for fighter in (user, foe):
            level = min(fighter.max_hp, average)
            if level < fighter.hp:
                fighter.pay_hp(fighter.hp - level)
            else:
                fighter.hp = level
        return "pain-split", ()

    def _amount(self, move, user, foe, arena):
        return (user.hp + foe.hp) // 2 - user.hp


@register("moves", "rest")
class Rest(Heal):
    """Fully heals and sleeps two turns; fails at full HP or when the user cannot fall asleep."""

    def wanted(self, move, team, foes, side, arena, weather):
        user = team.active
        return (user.hp * LAST_RESORT <= user.max_hp and sleepable(user)
                and user.max_hp - user.hp > foe_hit(user, foes.active, weather))

    def _apply(self, move, user, foe, side, turn, arena, rng):
        if user.hp == user.max_hp or user.status == "sleep" or not sleepable(user):
            return "", ()
        user.hp = user.max_hp
        user.status, user.toxic_ticks, user.sleep_left = "sleep", 0, REST_TURNS
        return "rest", (battle.Change(side, user.combatant.name, "sleep"),)


def sleepable(fighter) -> bool:
    return (not any(battle._field(fighter, "guards_ailment", "sleep", fighter, False))
            and not battle._hushed("sleep", fighter) and not battle._blocks_ailment(fighter, "sleep"))


@register("moves", "aqua-ring", "ingrain")
class Ring(StatusMove):
    """Heals 1/16 at the end of each turn while the user stays in; Ingrain also roots it to the ground."""

    snatchable = True

    def heals(self, move):
        return True

    def wanted(self, move, team, foes, side, arena, weather):
        return self.key not in team.active.volatiles and team.active.hp * LOW_HP > team.active.max_hp

    def _apply(self, move, user, foe, side, turn, arena, rng):
        if self.key in user.volatiles:
            return "", ()
        user.volatiles[self.key] = True
        return self.key, ()

    def volatile_end(self, name, fighter, side, turn, rng):
        if fighter.hp == fighter.max_hp:
            return None
        restore(fighter, rooted(fighter, max(1, fighter.max_hp // RING_SHARE)))
        return battle.VolatileTick(turn, side, fighter.combatant.name, name, fighter.hp_percent)

    def grounds(self, name):
        return name == "ingrain"


@register("moves", "heal-bell")
class HealBell(StatusMove):
    """Cures the status of every member of the user's team, in the field or still to come (Heal Bell,
    Aromatherapy)."""

    snatchable = True

    def wanted(self, move, team, foes, side, arena, weather):
        return team.active.status is not None or sum(status is not None for status in statuses(team)) > 1

    def _apply(self, move, user, foe, side, turn, arena, rng):
        team = arena.teams[side] if arena.teams else None
        if team is None:
            cured = cure(user, side)
            return ("heal-bell" if cured else ""), cured
        if not any(status is not None for status in statuses(team)):
            return "", ()
        cured = cure(user, side)
        for fighter in team.fighters.values():
            if fighter.hp > 0:
                cure(fighter, side)
        team.carried = tuple(carry and replace(carry, status=None) for carry in team.carried)
        return "heal-bell", cured


def statuses(team) -> list:
    """The statuses of the members not fainted: entered ones, then those still to come."""
    return [*(fighter.status for fighter in team.fighters.values() if fighter.hp > 0),
            *(carry.status for index, carry in enumerate(team.carried)
              if carry is not None and index not in team.fighters)]


@register("moves", "refresh")
class Refresh(StatusMove):
    snatchable = True

    def wanted(self, move, team, foes, side, arena, weather):
        return team.active.status in REFRESHED

    def _apply(self, move, user, foe, side, turn, arena, rng):
        return ("heal", cure(user, side)) if user.status in REFRESHED else ("", ())


@register("moves", "healing-wish")
class HealingWish(StatusMove):
    """The user faints and the next member to come in that is hurt or has a status is fully healed and cured;
    Lunar Dance also counts and restores spent PP. Fails with no member to come. It waits on the side as a hazard
    that goes once it acts."""

    def wanted(self, move, team, foes, side, arena, weather):
        return team.has_next and last_stand(team.active, foes.active, weather)

    def _apply(self, move, user, foe, side, turn, arena, rng):
        team = arena.teams[side] if arena.teams else None
        if team is None or not team.has_next:
            return "", ()
        user.hp = 0
        slug = (battle_data.table("moves").get(str(move.id)) or {}).get("slug")
        arena.hazards[side][self.key] = LUNAR_DANCE if slug == "lunar-dance" else HEALING_WISH
        return self.key, ()

    def hazard(self, name, kind, fighter, side, turn, rng):
        restores_pp = kind == LUNAR_DANCE
        if fighter.hp == fighter.max_hp and fighter.status is None and not (restores_pp and spent_pp(fighter)):
            return None
        del fighter.arena.hazards[side][name]
        fighter.hp, fighter.status, fighter.toxic_ticks, fighter.sleep_left = fighter.max_hp, None, 0, 0
        if restores_pp:
            fighter.pp = [move.pp for move in fighter.combatant.moves]
        return battle.VolatileTick(turn, side, fighter.combatant.name, name, fighter.hp_percent)


def spent_pp(fighter) -> bool:
    return any(left < move.pp for left, move in zip(fighter.pp, fighter.combatant.moves))


def last_stand(user, foe, weather) -> bool:
    """At a quarter HP or below and the foe's best hit would knock the user out."""
    return user.hp * LAST_RESORT <= user.max_hp and foe_hit(user, foe, weather) >= user.hp


@register("moves", "revival-blessing")
class RevivalBlessing(StatusMove):
    """Revives the first fainted member at half HP and sends it to the back of the queue."""

    def wanted(self, move, team, foes, side, arena, weather):
        return any(fighter.hp == 0 for fighter in team.fighters.values())

    def _apply(self, move, user, foe, side, turn, arena, rng):
        team = arena.teams[side] if arena.teams else None
        fallen = next((index for index, fighter in (team.fighters.items() if team else ()) if fighter.hp == 0), None)
        if fallen is None:
            return "", ()
        fighter = team.fighters[fallen]
        fighter.hp, fighter.status = fighter.max_hp // LOW_HP, None
        team.queue.append(fallen)
        return "revival-blessing", (battle.Change(side, fighter.combatant.name, "revive"),)


@register("moves", "memento")
class Memento(Stages):
    """Lowers the foe's Attack and Sp. Atk, and the user faints, even when the drop did not land."""

    snatchable = False

    def wanted(self, move, team, foes, side, arena, weather):
        return team.has_next and last_stand(team.active, foes.active, weather)

    def _apply(self, move, user, foe, side, turn, arena, rng):
        _, landed = super()._apply(move, user, foe, side, turn, arena, rng)
        user.hp = 0
        return "memento", landed
