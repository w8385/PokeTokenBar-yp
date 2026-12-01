"""Status moves that change a Pokémon's type or ability until it switches out (`battle._Fighter.leave` brings back
what it came in with). `user` and `foe` are `battle._Fighter`s."""

from dataclasses import replace

from ypoke import abilities, battle, battle_data, move_power, tera_forms
from ypoke import field_states as fs
from ypoke.effects import hooks, loaded, register
from ypoke.effects.conditions import reaches
from ypoke.effects.moves import StatusMove
from ypoke.effects.protection import last_move
from ypoke.move_effects import POWDER_MOVES
from ypoke.type_chart import TYPE_NAMES_KO, effectiveness

ADDED_TYPE = "added-type"
SUPPRESSED = "suppressed-ability"
SILVALLY = 773
# Showdown's setType leaves these species' types alone.
TYPE_LOCKED = frozenset({tera_forms.ARCEUS, SILVALLY})
# Showdown `abilities.ts` flags; its four Embody Aspect forms are the one `embody-aspect` here.
CANT_SUPPRESS = frozenset({
    "as-one-glastrier", "as-one-spectrier", "battle-bond", "comatose", "disguise", "gulp-missile", "ice-face",
    "multitype", "power-construct", "rks-system", "schooling", "shields-down", "stance-change", "tera-shift",
    "zen-mode", "zero-to-hero",
})
FAIL_ROLE_PLAY = frozenset({
    "as-one-glastrier", "as-one-spectrier", "battle-bond", "comatose", "commander", "disguise", "embody-aspect",
    "flower-gift", "forecast", "hunger-switch", "ice-face", "illusion", "imposter", "multitype", "neutralizing-gas",
    "poison-puppeteer", "power-construct", "power-of-alchemy", "protosynthesis", "quark-drive", "receiver",
    "rks-system", "schooling", "shields-down", "stance-change", "tera-shell", "tera-shift", "teraform-zero", "trace",
    "wonder-guard", "zen-mode", "zero-to-hero",
})
NO_ENTRAIN = FAIL_ROLE_PLAY
FAIL_SKILL_SWAP = frozenset({
    "as-one-glastrier", "as-one-spectrier", "battle-bond", "comatose", "commander", "disguise", "embody-aspect",
    "hunger-switch", "ice-face", "illusion", "multitype", "neutralizing-gas", "poison-puppeteer", "power-construct",
    "protosynthesis", "quark-drive", "rks-system", "schooling", "shields-down", "stance-change", "tera-shell",
    "tera-shift", "teraform-zero", "wonder-guard", "zen-mode", "zero-to-hero",
})
# Showdown runs Imposter on switch-in only, and Air Lock and Cloud Nine announce themselves only then.
SWITCH_IN_ONLY = frozenset({"imposter", "air-lock", "cloud-nine"})


@register("moves", "conversion", "conversion-2", "camouflage", "reflect-type")
class OwnType(StatusMove):
    """The user's type becomes that of its first move unless it has it already (Conversion), a random type it lacks
    that resists the foe's last move as the foe types it, with none resisting a Stellar move (Conversion 2), the
    terrain's or Normal (Camouflage), or the foe's (Reflect
    Type). Picked when the foe's attacks would hit the new type less hard; for Conversion 2, every type it may pick."""

    def wanted(self, move, team, foes, side, arena, weather):
        user, foe = team.active, foes.active
        types = self._types(user, foe, arena, lambda options: max(options, key=lambda kind: exposure(kind, foe)))
        return types is not None and exposure(types, foe) < exposure(user.combatant.types, foe)

    def _apply(self, move, user, foe, side, turn, arena, rng):
        types = self._types(user, foe, arena, rng.choice)
        if types is None:
            return "", ()
        reshape(user, types=types)
        return self.key, ()

    def _types(self, user, foe, arena, pick) -> tuple[str, ...] | None:
        """The user's new types, None when the move fails; `pick` chooses among Conversion 2's types."""
        if not retypable(user):
            return None
        if self.key == "conversion":
            kind = user.combatant.moves[0].type
            return (kind,) if kind and kind not in user.combatant.types else None
        if self.key == "conversion-2":
            last = last_move(foe)
            options = resisting(last and move_power.typed(last, arena.weather.kind, foe), user)
            return pick(options) if options else None
        if self.key == "camouflage":
            types = (fs.TERRAIN_TYPES.get(arena.terrain, "normal"),)
            return None if types == user.combatant.types else types
        return foe.combatant.types


def retypable(fighter) -> bool:
    """Whether a move can set the fighter's types: not once it terastallized, never Arceus' or Silvally's."""
    return not fighter.combatant.tera and fighter.combatant.pokemon_id not in TYPE_LOCKED


def resisting(last, user) -> list[tuple[str, ...]]:
    """The types the user lacks that resist or ignore the type of `last`."""
    if last is None or not last.type:
        return []
    return [(kind,) for kind in TYPE_NAMES_KO
            if kind not in user.combatant.types and effectiveness(last.type, (kind,)) < 1]


def exposure(types: tuple[str, ...], foe) -> float:
    """How hard the foe's best-typed attack hits `types`."""
    return max((effectiveness(known.type, types) for known, pp in zip(foe.combatant.moves, foe.pp)
                if known.damaging and known.type and pp > 0), default=1.0)


def swap_abilities(source, target) -> None:
    """Skill Swap and Wandering Spirit: both abilities change first, then each starts, the target's first."""
    theirs = target.combatant.ability
    reshape(target, ability=source.combatant.ability)
    reshape(source, ability=theirs)
    for gainer, foe in ((target, source), (source, target)):
        for event in started(gainer, foe):
            battle._announce(gainer, event)


def take_ability(fighter, ability: str | None, foe) -> None:
    """Showdown's setAbility: the fighter's ability becomes `ability`, which starts at once. One taken away (None,
    Gastro Acid and Core Enforcer) stays in `SUPPRESSED` for Trace to copy."""
    lost = fighter.combatant.ability
    if ability is None:
        fighter.memory[SUPPRESSED] = lost
    if lost != ability:
        reshape(fighter, ability=None)
        restart_after_gas(fighter, lost, foe)
    reshape(fighter, ability=ability)
    for event in started(fighter, foe):
        battle._announce(fighter, event)


def restart_after_gas(fighter, lost: str | None, foe) -> None:
    """Once the fighter's Neutralizing Gas is gone, the foe's ability it kept quiet starts again."""
    if (fighter.combatant.ability is None and hooks.call("abilities", lost, "suppresses_abilities", default=False)
            and foe.hp > 0 and foe.combatant.ability not in abilities.UNSUPPRESSED and not shielded(foe)):
        for event in started(foe, fighter):
            battle._announce(foe, event)


def started(fighter, foe) -> list:
    """The events of the Start of an ability the fighter just got, empty for one Showdown runs only on switch-in."""
    if fighter.ability in SWITCH_IN_ONLY or fighter.arena is None:
        return []
    return battle._start(fighter, foe, fighter.side, fighter.arena.weather)


def reshape(fighter, **fields) -> None:
    fighter.entered_as = fighter.entered_as or fighter.combatant
    fighter.combatant = replace(fighter.combatant, **fields)


@register("moves", "soak", "magic-powder", "trick-or-treat", "forests-curse")
class FoeType(StatusMove):
    """The foe becomes pure Water (Soak) or Psychic (Magic Powder, a powder Grass types ignore) unless `retypable`
    says no, or gains Ghost
    (Trick-or-Treat) or Grass (Forest's Curse) in place of a type one of those added before. Picked when the user's
    attacks would hit the new type harder."""

    hits_foe = True
    BECOMES = {"soak": "water", "magic-powder": "psychic"}
    ADDS = {"trick-or-treat": "ghost", "forests-curse": "grass"}

    def wanted(self, move, team, foes, side, arena, weather):
        user, foe = team.active, foes.active
        types = self._types(move, foe)
        return (types is not None and reaches(move, user, foe)
                and offense(user, types) > offense(user, foe.combatant.types))

    def _apply(self, move, user, foe, side, turn, arena, rng):
        types = self._types(move, foe)
        if types is None:
            return "", ()
        reshape(foe, types=types)
        if self.key in self.ADDS:
            foe.memory[ADDED_TYPE] = self.ADDS[self.key]
        return self.key, ()

    def _types(self, move, foe) -> tuple[str, ...] | None:
        types = foe.combatant.types
        if foe.combatant.tera or move.id in POWDER_MOVES and "grass" in types:
            return None
        if self.key in self.BECOMES:
            if not retypable(foe):
                return None
            changed = (self.BECOMES[self.key],)
        else:
            added = self.ADDS[self.key]
            changed = (*(kind for kind in types if kind != foe.memory.get(ADDED_TYPE)), added)
            changed = types if added in types else changed
        return None if changed == types else changed


def offense(user, types: tuple[str, ...]) -> float:
    """How hard the user's best-typed attack hits `types`."""
    return max((effectiveness(known.type, types) for known, pp in zip(user.combatant.moves, user.pp)
                if known.damaging and known.type and pp > 0), default=1.0)


@register("moves", "role-play", "doodle", "skill-swap", "entrainment", "simple-beam", "worry-seed", "gastro-acid")
class Ability(StatusMove):
    """The user copies the foe's ability (Role Play, Doodle), the two swap (Skill Swap), the foe gets the user's
    (Entrainment), Simple (Simple Beam) or Insomnia, which wakes it (Worry Seed), or loses its own (Gastro Acid).
    Each fails on the foe's and the user's abilities Showdown's flags name (`FOE_BLOCKS`, `USER_BLOCKS`). Picked when
    the foe's ability does something in battle; a move that hands the user the foe's or the foe the user's only when
    the user's own does nothing."""

    GIVES = {"simple-beam": "simple", "worry-seed": "insomnia", "gastro-acid": None}
    FOE_BLOCKS = {
        "role-play": FAIL_ROLE_PLAY | CANT_SUPPRESS, "doodle": FAIL_ROLE_PLAY | CANT_SUPPRESS,
        "skill-swap": FAIL_SKILL_SWAP, "entrainment": CANT_SUPPRESS | {"truant"},
        "simple-beam": CANT_SUPPRESS | {"truant"}, "worry-seed": CANT_SUPPRESS | {"truant"},
        "gastro-acid": CANT_SUPPRESS,
    }
    USER_BLOCKS = {
        "role-play": CANT_SUPPRESS, "doodle": CANT_SUPPRESS, "skill-swap": FAIL_SKILL_SWAP,
        "entrainment": NO_ENTRAIN | CANT_SUPPRESS,
    }

    def wanted(self, move, team, foes, side, arena, weather):
        user, foe = team.active, foes.active
        if self._after(user, foe) is None or self.targets_foe(move) and not reaches(move, user, foe):
            return False
        if self.key == "worry-seed" and foe.status == "sleep":
            return False
        return works(foe.ability) and (self.key in self.GIVES or not works(user.ability))

    def targets_foe(self, move):
        return self.key not in ("role-play", "doodle")

    def _aimed(self, move):
        return True

    def _apply(self, move, user, foe, side, turn, arena, rng):
        after = self._after(user, foe)
        if after is None:
            return "", ()
        if self.key == "skill-swap":
            swap_abilities(user, foe)
            return self.key, ()
        mine, theirs = after
        if mine != user.ability:
            take_ability(user, mine, foe)
        if theirs != foe.ability:
            take_ability(foe, theirs, user)
        if theirs == "insomnia" and foe.status == "sleep":
            foe.status, foe.sleep_left = None, 0
        return self.key, ()

    def _after(self, user, foe) -> tuple[str | None, str | None] | None:
        """The user's and the foe's abilities after the move, None when it fails. Role Play and Doodle read the foe's
        own ability, also one Gastro Acid took away or Neutralizing Gas keeps quiet."""
        if not self.targets_foe(None):
            copied = foe.combatant.ability or foe.memory.get(SUPPRESSED)
            if copied in self.FOE_BLOCKS[self.key] or user.ability in self.USER_BLOCKS[self.key] or shielded(user):
                return None
            return None if copied in (None, user.ability) else (copied, foe.combatant.ability)
        if foe.ability in self.FOE_BLOCKS[self.key] or shielded(foe):
            return None
        if self.key in self.GIVES:
            given = self.GIVES[self.key]
            return None if foe.ability == given else (user.ability, given)
        if user.ability in self.USER_BLOCKS[self.key] or shielded(user) and self.key != "entrainment":
            return None
        if self.key == "skill-swap":
            return foe.ability, user.ability
        if user.ability in (None, foe.ability):
            return None
        return user.ability, user.ability


def works(ability: str | None) -> bool:
    """Whether the battle runs the ability: an ability it leaves `todo` or inert does nothing."""
    entry = battle_data.table("abilities").get(ability) if ability else None
    return entry is not None and any(key in loaded()["abilities"] for key in battle_data.keys(entry))


def shielded(fighter) -> bool:
    """Whether the fighter's item keeps its ability from being changed or lost (Ability Shield)."""
    return bool(hooks.item(fighter, "shields_ability", default=False))
