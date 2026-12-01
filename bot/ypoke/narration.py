"""Battle result card and turn log, built only from events the simulation produced."""

from collections.abc import Sequence
from dataclasses import dataclass
from enum import Enum

from ypoke.abilities import FORMS as ABILITY_FORMS
from ypoke.abilities import NAMES as ABILITY_NAMES
from ypoke.battle import (
    BATTLE_LEVEL, AbilityAct, AbilityEntry, AbilityField, AbilityRetype, AbilityTransform, AbilityTrigger, Action,
    BattleResult, Change, Combatant, Event, FieldEnd, FieldStart, FormShift, HazardDamage, HazardHit, ItemEffect,
    ItemHeal, MegaEvolution, SendOut, StatusDamage, TerrainHeal, TrickRoomEnd, VolatileEnd, VolatileTick,
    WeatherDamage, WeatherEnd, YawnSleep,
)
from ypoke.dex import bar, sprite_url
from ypoke.items import FORM_BOUND, ITEM_NAMES, known
from ypoke.type_chart import TYPE_NAMES_KO

MAX_LOG_BLOCKS = 44
MAX_TAGS = 2
PRACTICE_NOTE = "연습 대결"
SKIPPED_MARK = "⋯"
SIDE_MARKERS = ("🔵", "🔴")
FAINTED = "💥"
FAINTED_TAG = "쓰러짐"
WAITING = "대기"
WEATHER_ICON = {"sun": "☀️", "rain": "☔", "sandstorm": "🏜️", "hail": "🌨️", "snow": "❄️", "strong-winds": "🌀난기류"}
STATUS_ICON = {
    "burn": "🔥화상", "paralysis": "⚡마비", "poison": "☠️독", "toxic": "☠️맹독", "sleep": "💤잠듦",
    "freeze": "🧊얼음", "confusion": "💫혼란",
}
RESIDUAL_ICON = {"burn": "🔥", "poison": "☠️", "toxic": "☠️"}
STATE_LABEL = {
    "electric-terrain": "⚡일렉트릭필드", "grassy-terrain": "🌿그래스필드", "psychic-terrain": "🔮사이코필드",
    "misty-terrain": "🌫️미스트필드", "reflect": "🛡️리플렉터", "light-screen": "🛡️빛의장막", "aurora-veil": "🛡️오로라베일",
    "stealth-rock": "🪨스텔스록", "spikes": "📌압정", "toxic-spikes": "☠️독압정", "sticky-web": "🕸️끈적끈적네트",
    "tailwind": "🍃순풍", "safeguard": "✨신비의부적", "mist": "🌁흰안개", "lucky-chant": "🍀주술", "gravity": "🌍중력",
    "mud-sport": "🟫흙놀이", "water-sport": "💦물놀이", "ion-deluge": "⚡플라스마샤워",
    "magic-room": "🪄매직룸", "wonder-room": "🌀원더룸",
}
BLOCKED_TAG = {
    "paralysis": "⚡몸이 저려 못 움직임", "sleep": "💤자는 중", "freeze": "🧊얼어서 못 움직임",
    "gravity": "🌍중력 때문에 기술을 못 씀", "psychic-terrain": "🔮사이코필드에 막힘",
    "protect": "🛡️방어에 막힘", "kings-shield": "🛡️킹실드에 막힘", "spiky-shield": "🌵니들가드에 막힘",
    "baneful-bunker": "☠️토치카에 막힘", "obstruct": "🛡️블로킹에 막힘", "silk-trap": "🕸️실크트랩에 막힘",
    "burning-bulwark": "🔥화염의수호에 막힘", "mat-block": "🛡️마룻바닥세워막기에 막힘",
    "quick-guard": "🛡️퍼스트가드에 막힘", "crafty-shield": "🛡️트릭가드에 막힘", "substitute": "🧸대타에 막힘",
    "taunt": "😤도발 때문에 못 씀", "disable": "🚫사슬묶기로 못 씀", "torment": "😈트집 때문에 연달아 못 씀",
    "heal-block": "🚫회복봉인으로 못 씀", "imprison": "🔒봉인되어 못 씀", "powder": "💥분진이 터졌다",
    "flinch": "😖풀죽어서 못 움직임", "throat-chop": "🤐소리 기술을 못 씀", "recharge": "😮‍💨반동으로 못 움직임",
    "sky-drop": "🪂하늘에 붙잡혀 못 움직임", "lost-focus": "😵집중이 흐트러졌다", "shell-trap": "🐚트랩이 터지지 않았다",
    "magic-coat": "🪞매직코트로 되받아쳤다", "snatch": "🫳가로채기에 빼앗겼다",
    "ingrain": "🌱뿌리를 박아 버텼다",
}
RECOVERED_TAG = {"sleep": "💤깸", "freeze": "🧊풀림", "confusion": "💫풀림"}
FORM_CAPTION = {
    "mask": "가면", "terastal": "테라스탈폼", "stellar": "스텔라폼", "origin": "오리진폼", "crowned-sword": "검왕의모습",
    "crowned-shield": "방패왕의모습", "base": "원래모습", "zen": "달마모드", "school": "군집의모습",
    "blade": "블레이드폼", "core": "코어의모습", "complete": "퍼펙트폼", "busted": "탈이 벗겨진 모습",
    "noice": "나이스페이스", "ice-face": "아이스페이스", "gulping": "찌로꼬를 문 모습", "gorging": "피카츄를 문 모습",
    "hangry": "배고픈모양", "sunny": "태양의모습", "rainy": "빗방울의모습", "snowy": "설운의모습", "sunshine": "포지폼",
    "pirouette": "스텝폼",
    "hero": "마이티폼", "land": "랜드폼", **{slug: f"{ITEM_NAMES[slug]} 모습" for slug in FORM_BOUND},
}
ITEM_EFFECT_TEXT = {
    "cure": "상태 회복", "restore": "능력 회복", "first": "선제공격", "burn": "🔥화상", "toxic": "☠️맹독",
    "got": "손에 넣음", "eaten": "먹음", "lost": "녹아 없어짐", "burnt": "불타 없어짐",
    "confusion": "💫혼란", "focus": "🎯급소율↑", "accuracy": "🎯다음 기술 명중↑", "pp": "PP 회복",
    "spent": "써서 위력↑", "popped": "터짐", "used": "발동", "charged": "써서 바로 공격",
    "guard": "능력 하락을 막음", "energized": "부스트", "flung": "내던짐",
}
TRICK_ROOM_ICON = "🔀"
ROCK_ICON = "🪨"
EFFECT_TEXT = {
    "trick-room": f"{TRICK_ROOM_ICON}공간이 뒤틀렸다", "trick-room-off": f"{TRICK_ROOM_ICON}공간이 돌아왔다",
    "stealth-rock": f"{ROCK_ICON}상대 쪽에 돌이 떠 있다", "swords-dance": "⚔️공격이 크게 올랐다",
    "electric-terrain": "⚡일렉트릭필드가 깔렸다", "grassy-terrain": "🌿그래스필드가 깔렸다",
    "psychic-terrain": "🔮사이코필드가 깔렸다", "misty-terrain": "🌫️미스트필드가 깔렸다",
    "reflect": "🛡️물리 피해가 줄어든다", "light-screen": "🛡️특수 피해가 줄어든다", "aurora-veil": "🛡️받는 피해가 줄어든다",
    "spikes": "📌상대 쪽에 압정이 깔렸다", "toxic-spikes": "☠️상대 쪽에 독압정이 깔렸다",
    "sticky-web": "🕸️상대 쪽에 끈적끈적네트가 깔렸다", "tailwind": "🍃순풍이 분다",
    "safeguard": "✨상태이상을 막는다", "mist": "🌁능력이 떨어지지 않는다", "lucky-chant": "🍀급소를 막는다",
    "gravity": "🌍중력이 강해졌다", "haze": "🌫️모든 능력 변화가 사라졌다", "defog": "💨안개를 걷어냈다",
    "court-change": "🔄양쪽 필드를 바꿨다", "tidy-up": "🧹주변을 정리했다 (공격·스피드↑)",
    "psych-up": "🪞상대의 능력 변화를 따라 했다", "topsy-turvy": "🙃상대의 능력 변화가 뒤집혔다",
    "stage-swap": "🔁상대와 능력 변화를 바꿨다", "stat-swap": "🔁능력치가 바뀌었다",
    "wish": "🌠소원을 빌었다", "aqua-ring": "💧물의 고리를 둘렀다", "ingrain": "🌱뿌리를 박았다",
    "heal-bell": "🔔동료의 상태이상이 나았다", "healing-wish": "🌙몸을 바쳐 다음 동료를 회복시킨다",
    "memento": "🖤몸을 바쳤다 →", "revival-blessing": "✨",
    **dict.fromkeys(("protect", "kings-shield", "spiky-shield", "baneful-bunker", "obstruct", "silk-trap",
                     "burning-bulwark", "mat-block"), "🛡️방어 태세"),
    "quick-guard": "🛡️선제공격을 막는다", "crafty-shield": "🛡️변화 기술을 막는다", "endure": "💪버티기 태세",
    "substitute": "🧸대타를 세웠다", "shed-tail": "🧸꼬리를 잘라 대타를 남겼다",
    "destiny-bond": "👻쓰러뜨린 상대를 길동무로 삼는다", "grudge": "👻쓰러뜨린 기술의 PP를 없앤다",
    "perish-song": "🎵멸망의 노래 (3턴 뒤 모두 기절)", "magnet-rise": "🧲공중에 떴다",
    "imprison": "🔒같은 기술을 봉인했다", "ion-deluge": "⚡노말 기술이 전기 타입이 된다",
    "magic-coat": "🪞변화 기술을 되받아친다", "snatch": "🫳상대의 변화 기술을 가로챈다",
    "mud-sport": "🟫전기 기술이 약해졌다", "water-sport": "💦불꽃 기술이 약해졌다",
    "focus-energy": "🎯급소에 맞히기 쉬워졌다", "laser-focus": "🎯다음 공격이 급소에 맞는다",
    "conversion": "🔀첫 기술의 타입이 됐다", "conversion-2": "🔀상대 기술에 강한 타입이 됐다",
    "camouflage": "🎨주변에 맞는 타입이 됐다", "reflect-type": "🪞상대와 같은 타입이 됐다",
    "role-play": "🎭상대의 특성을 따라 했다", "doodle": "🎨상대의 특성을 따라 그렸다",
    "recycle": "♻️다 쓴 도구를 되살렸다", "teatime": "🍵모두 나무열매를 먹었다",
    "magic-room": "🪄지닌 도구가 효과를 잃었다", "magic-room-off": "🪄매직룸이 풀렸다",
    "wonder-room": "🌀방어와 특방이 뒤바뀌었다", "wonder-room-off": "🌀원더룸이 풀렸다",
    "stuff-cheeks": "🐿️나무열매를 먹었다",
    "teleport": "✨순간이동으로 물러났다", "baton-pass": "🪄바통을 넘겼다",
    "chilly-reception": "❄️눈을 부르고 물러났다", "chilly-reception-dry": "🥶썰렁한 농담을 하고 물러났다",
    "force-switch": "🌪️상대를 강제로 교체시켰다",
    "mimic": "🪞상대의 기술을 따라 배웠다", "sketch": "✏️상대의 기술을 스케치했다", "transform": "🔄상대로 변신했다",
    "charge-turn": "⏳힘을 모으는 중", "flying": "🕊️하늘 높이 날아올랐다", "underground": "⛏️땅속으로 파고들었다",
    "sky-drop": "🪂상대를 붙잡고 하늘 높이 날아올랐다",
    "underwater": "🌊물속으로 숨었다", "vanished": "👻모습을 감췄다", "bide": "😤참는 중",
    "delayed-hit": "🔮미래로 공격을 보냈다",
}
# Effects whose line shows HP after the move: the attacker's, or the defender's ({foe} {defender}%).
HP_TEXT = {
    "heal": "💚{attacker}%", "rest": "💚{attacker}%", "heal-foe": "→ {foe} 💚{defender}%",
    "pain-split": "→ 체력을 나눴다 {attacker}% · {foe} {defender}%", "oozed": "💥{attacker}%",
}
FORM_CHANGE = {"mega": ("메가진화", "메가"), "primal": ("원시회귀", "원시"), "ultra": ("울트라버스트", "울트라")}
STAT_SHORT = {
    "attack": "공격", "defense": "방어", "special_attack": "특공", "special_defense": "특방", "speed": "스피드",
    "accuracy": "명중", "evasion": "회피",
}
CHANGES_IN_TEXT = frozenset({"swords-dance", "tidy-up"})
# Effects whose line names the foe, then this text and the changes.
ON_FOE_TEXT = {
    "inflict": "", "swagger": "", "toxic-thread": "", "psycho-shift": "",
    "leech-seed": "🌱씨앗을 심었다", "nightmare": "😱악몽", "curse": "👻저주 (자신 HP 1/2)", "taunt": "😤도발",
    "encore": "👏앙코르", "disable": "🚫마지막 기술을 묶었다", "torment": "😈트집", "spite": "마지막 기술 PP 4 감소",
    "heal-block": "🚫회복을 막았다", "embargo": "🚫도구를 막았다", "foresight": "👁️정체를 간파했다",
    "miracle-eye": "👁️정체를 간파했다", "lock-on": "🎯조준했다", "telekinesis": "🌀띄웠다",
    "electrify": "⚡기술이 전기 타입이 된다", "powder": "💥분진을 뿌렸다", "octolock": "🐙문어굳히기",
    "tar-shot": "🛢️타르 (불꽃에 약해짐)",
    "soak": "💧물 타입이 됐다", "magic-powder": "✨에스퍼 타입이 됐다", "trick-or-treat": "🎃고스트 타입이 더해졌다",
    "forests-curse": "🌳풀 타입이 더해졌다", "skill-swap": "🔄특성을 맞바꿨다", "entrainment": "💃특성을 옮겼다",
    "simple-beam": "🌀특성이 단순이 됐다", "worry-seed": "😟특성이 불면이 됐다", "gastro-acid": "🧪특성이 사라졌다",
    "trick": "🎁도구를 맞바꿨다", "switcheroo": "🎁도구를 맞바꿨다", "bestow": "🎁도구를 건넸다",
    "corrosive-gas": "🧪도구를 녹였다", "parting-shot": "💬버리기 대사를 남기고 물러났다",
}
VOLATILE_LABEL = {
    "wish": "🌠소원", "aqua-ring": "💧물의고리", "ingrain": "🌱뿌리박기", "healing-wish": "🌙치유소원",
    "substitute": "🧸대타", "shed-tail": "🧸대타 이어받음",
    "leech-seed": "🌱씨뿌리기", "leech-seed-heal": "🌱씨뿌리기 흡수", "nightmare": "😱악몽", "curse": "👻저주",
    "perish-song": "🎵멸망 카운트", "taunt": "😤도발", "encore": "👏앙코르", "disable": "🚫사슬묶기",
    "heal-block": "🚫회복봉인", "embargo": "🚫금제", "magnet-rise": "🧲전자부유", "telekinesis": "🌀텔레키네시스",
    "octolock": "🐙문어굳히기 방어·특방↓", "destiny-bond": "👻길동무", "grudge": "👻원념",
    "magic-coat": "🪞매직코트", "snatch": "🫳가로채기", "lock-on": "🎯조준", "foresight": "👁️간파",
    "miracle-eye": "👁️간파", "torment": "😈트집", "imprison": "🔒봉인", "electrify": "⚡전자화", "powder": "💥분진",
    "tar-shot": "🛢️타르", "focus-energy": "🎯기충전", "laser-focus": "🎯레이저포커스",
    "baton-pass": "🪄바통 이어받음", "transform": "🔄변신",
    "throat-chop": "🤐지옥찌르기", "salt-cure": "🧂소금절이", "syrup-bomb": "🍯사탕범벅 스피드↓",
    "binding": "🪢조이기", "rampage": "🔒날뛰기",
}
# Changes an attack left on a Pokémon beyond a status or a stat stage.
CHANGE_TEXT = {
    "reset": "🌫️능력 변화 사라짐", "grounded": "⬇️땅에 떨어짐", "throat-chop": "🤐소리 기술 봉인",
    "salt-cure": "🧂소금절이", "syrup-bomb": "🍯사탕범벅", "heal-block": "🚫회복봉인", "leech-seed": "🌱씨뿌리기",
    "spite": "마지막 기술 PP↓", "ability-lost": "🧪특성 사라짐", "lost-fire": "🔥불꽃 타입 잃음",
    "lost-electric": "⚡전기 타입 잃음", "crash": "💥크래시 데미지", "hp-cost": "💥HP 절반 소모",
    "ohko": "💀일격필살", "healed": "💚HP 회복", "binding": "🪢조여졌다", "rampage": "🔒날뛰기 시작",
    "uproar": "📢소란 시작", "rollout": "🔒구르기 시작", "fatigue": "💫지쳐서 혼란", "woke": "⏰잠에서 깼다",
    "guard-lifted": "🛡️방어가 풀렸다", "flash-fire": "🔥불꽃 위력 상승", "autotomize": "🪶몸이 가벼워졌다",
}
# What an ability did, by `AbilityAct.effect` or `AbilityEntry.effect`; `{detail}` is a type, item, ability or stat.
ABILITY_EFFECT_TEXT = {
    "first": "선제공격", "guard": "능력이 떨어지지 않는다", "charge": "⚡충전", "weather": "{detail}",
    "terrain": "{detail}", "hazard": "상대 쪽에 {detail} 깔림", "dance": "따라 춤췄다",
    "disable": "{detail} 🚫사슬묶기", "perish": "🎵멸망 카운트", "spread": "특성 전염", "swap": "특성 교환",
    "stole": "{detail} 훔쳤다", "breaks": "상대 특성을 무시한다", "gas": "상대 특성이 사라졌다",
    "trace": "{detail} 복사", "retype": "{detail} 타입이 되었다", "retype-back": "원래 타입으로 돌아왔다",
    "zero": "날씨와 필드가 사라졌다", "disguise": "탈이 대신 맞았다", "spit": "삼킨 것을 뱉었다",
    "paradox": "{detail} 강화", "harvest": "{detail} 수확", "chew": "{detail} 되새김",
    "clears-weather": "날씨 효과 없음", "anchored": "교체되지 않는다", "exits": "체력이 줄어 물러난다",
}
# Text after the ability name when it stopped a move, in place of "에 막힘".
ABILITY_BLOCKED_TEXT = {
    "truant": " 게으름을 피우고 있다", "magic-bounce": "로 되받아쳤다", "prankster": " 악 타입에는 통하지 않았다",
}
VOLATILE_END_TEXT = {"substitute": "부서졌다", "destiny-bond": "발동", "grudge": "발동 (그 기술 PP 0)",
                     "binding": "풀려났다", "rampage": "끝 💫지쳐서 혼란"}


class Label(Enum):
    WEATHER = "weather"
    STATUS = "status"
    RESIDUAL = "residual"
    STATE = "state"
    BLOCKED = "blocked"
    RECOVERED = "recovered"
    FORM_CAPTION = "form-caption"
    ITEM_EFFECT = "item-effect"
    EFFECT = "effect"
    HP = "hp"
    FORM_CHANGE = "form-change"
    STAT = "stat"
    ON_FOE = "on-foe"
    VOLATILE = "volatile"
    CHANGE = "change"
    ABILITY_EFFECT = "ability-effect"
    ABILITY_BLOCKED = "ability-blocked"
    VOLATILE_END = "volatile-end"


LABELS: dict[Label, dict[str, str] | dict[str, tuple[str, str]]] = {
    Label.WEATHER: WEATHER_ICON, Label.STATUS: STATUS_ICON, Label.RESIDUAL: RESIDUAL_ICON, Label.STATE: STATE_LABEL,
    Label.BLOCKED: BLOCKED_TAG, Label.RECOVERED: RECOVERED_TAG, Label.FORM_CAPTION: FORM_CAPTION,
    Label.ITEM_EFFECT: ITEM_EFFECT_TEXT, Label.EFFECT: EFFECT_TEXT, Label.HP: HP_TEXT, Label.FORM_CHANGE: FORM_CHANGE,
    Label.STAT: STAT_SHORT, Label.ON_FOE: ON_FOE_TEXT, Label.VOLATILE: VOLATILE_LABEL, Label.CHANGE: CHANGE_TEXT,
    Label.ABILITY_EFFECT: ABILITY_EFFECT_TEXT, Label.ABILITY_BLOCKED: ABILITY_BLOCKED_TEXT,
    Label.VOLATILE_END: VOLATILE_END_TEXT,
}


class ActionState(Enum):
    """What an `Action` line says, in the order `action_state` tells them apart."""

    SELF_HIT = "self-hit"
    STOPPED = "stopped"
    COULD_NOT_ACT = "could-not-act"
    DOUSED = "doused"
    WEATHER = "weather"
    YAWN = "yawn"
    THUNDER_WAVE = "thunder-wave"
    ON_FOE = "on-foe"
    HP = "hp"
    EFFECT_SAYS_ALL = "effect-says-all"
    EFFECT = "effect"
    FAILED = "failed"
    MISSED = "missed"
    IMMUNE = "immune"
    HIT = "hit"


ABILITY_FORM_KINDS = frozenset(kind for forms in ABILITY_FORMS.values() for kinds in forms.values() for kind in kinds) | {"base"}


@dataclass(frozen=True)
class Portrait:
    """One active Pokémon as drawn: `form_id` is the `/pokemon` id of the form it shows."""

    form_id: int
    shiny: bool
    name: str

    @property
    def url(self) -> str:
        return sprite_url(self.form_id, self.shiny)


@dataclass(frozen=True)
class Matchup:
    """The two active Pokémon: `left` is the challenger's."""

    left: Portrait
    right: Portrait

    @property
    def caption(self) -> str:
        return f"{SIDE_MARKERS[0]} {self.left.name} vs {SIDE_MARKERS[1]} {self.right.name}"


@dataclass(frozen=True)
class Card:
    """What the result card and its thread log show. `log` is one mrkdwn text per turn (`*N턴*` then one action per
    line) and a `⋯ N턴 생략` text for each gap; `log_matchups[i]` is the matchup drawn above `log[i]`, set where the
    active pair or a Mega form changes; `highlights` is the deciding knockout of a full-lineup battle."""

    columns: tuple[str, str]
    title: str = ""
    detail: str = ""
    highlights: tuple[str, ...] = ()
    log: tuple[str, ...] = ()
    sprite: tuple[str, str] | None = None
    log_matchups: tuple[Matchup | None, ...] = ()
    practice: bool = False
    note: str | None = None
    rules: tuple[str, ...] = ()


def battle_header(
    trainers: tuple[str, str], sides: tuple[Sequence[Combatant], Sequence[Combatant]], result: BattleResult,
    practice: bool = False,
) -> str:
    """`🏆 <winner> 승 · 3:3 · 9턴`; `trainers` are Slack mentions (or "YPoke"), challenger first."""
    header = f"{_title(trainers, result)} · {_detail(sides, result)}"
    return f"{header} · {PRACTICE_NOTE}" if practice else header


def battle_card(
    trainers: tuple[str, str], sides: tuple[Sequence[Combatant], Sequence[Combatant]], result: BattleResult,
    practice: bool = False,
) -> Card:
    megas = {(event.side, event.pokemon): event.kind for event in result.events if isinstance(event, MegaEvolution)}
    columns = tuple(
        _column(side, trainers[side], roster, result.remaining[side] if side < len(result.remaining) else (), megas)
        for side, roster in enumerate(sides)
    )
    decisive = _decisive_line(result) if len(sides[0]) > 1 or len(sides[1]) > 1 else None
    entries = _log_entries(result, MAX_LOG_BLOCKS, sides)
    return Card(
        columns, _title(trainers, result), _detail(sides, result), (decisive,) if decisive else (),
        tuple(text for text, _ in entries), _winner_sprite(sides[result.winner], result),
        tuple(matchup for _, matchup in entries), practice,
    )


def _title(trainers: tuple[str, str], result: BattleResult) -> str:
    return f"🏆 {trainers[result.winner]} 승"


def _detail(sides: tuple[Sequence[Combatant], Sequence[Combatant]], result: BattleResult) -> str:
    return f"{len(sides[0])}:{len(sides[1])} · {result.turns}턴"


def _winner_sprite(roster: Sequence[Combatant], result: BattleResult) -> tuple[str, str] | None:
    """The image URL and name of the winner's Pokémon that was still standing last, in the form it ended in:
    its Mega, Primal, Tera or held-item form, never the form a transformed Ditto copied."""
    hps = result.remaining[result.winner] if result.winner < len(result.remaining) else ()
    standing = [index for index, hp in enumerate(hps) if hp and index < len(roster)]
    if not standing or roster[standing[-1]].pokemon_id is None:
        return None
    member = roster[standing[-1]]
    form_id = _final_forms(result.events).get((result.winner, member.name), member.pokemon_id)
    return sprite_url(form_id, member.shiny), member.name


def _final_forms(events: Sequence[Event]) -> dict[tuple[int, str], int]:
    return {(event.side, event.pokemon): event.form_id for event in events
            if isinstance(event, (MegaEvolution, FormShift)) and event.form_id is not None}


def _column(side: int, trainer: str, roster: Sequence[Combatant], hps: Sequence[int | None],
            megas: dict[tuple[int, str], str]) -> str:
    lines = [f"{SIDE_MARKERS[side]} *{trainer}*"]
    for index, member in enumerate(roster):
        hp = hps[index] if index < len(hps) else None
        label = _member_label(member, megas.get((side, member.name)))
        if hp is None:
            lines.append(f"{label} {WAITING}")
        elif hp == 0:
            lines.append(f"{label} {FAINTED}")
        else:
            lines.append(f"{label} {bar(hp, 100)} {hp}%")
    return "\n".join(lines)


def _member_label(member: Combatant, mega: str | None) -> str:
    label = member.name
    if member.shiny:
        label += "✨"
    if member.rental:
        label += "(대여)"
    if mega:
        label += f"({FORM_CHANGE[mega][1]})"
    if member.level != BATTLE_LEVEL:
        label += f" Lv{member.level}"
    if known(member.item):
        label += f" @{ITEM_NAMES[member.item]}"
    return label


def _decisive_line(result: BattleResult) -> str | None:
    """The faint that ended the battle; none when the turn limit ended it."""
    loser = 1 - result.winner
    if not (result.remaining and result.remaining[loser] and all(hp == 0 for hp in result.remaining[loser])):
        return None
    event = next((event for event in reversed(result.events) if _faint_side(event) == loser), None)
    if event is None:
        return None
    return f"{FAINTED} 결정타 {_decisive_text(event)}"


def _decisive_text(event: Event) -> str:
    if isinstance(event, Action):
        self_hit = action_state(event) is ActionState.SELF_HIT
        return f"{event.attacker} 💫혼란 자해" if self_hit else f"{event.attacker} {event.move}"
    if isinstance(event, ItemHeal):
        return f"{event.pokemon} @{ITEM_NAMES[event.item]}"
    if isinstance(event, HazardDamage):
        return f"{event.pokemon} {ROCK_ICON}스텔스록"
    if isinstance(event, HazardHit):
        return f"{event.pokemon} {STATE_LABEL[event.hazard]}"
    if isinstance(event, VolatileTick):
        return f"{event.pokemon} {VOLATILE_LABEL[event.kind]}"
    if isinstance(event, AbilityAct):
        return f"{event.pokemon} [{ABILITY_NAMES[event.ability]}]"
    icon =RESIDUAL_ICON[event.kind] if isinstance(event, StatusDamage) else WEATHER_ICON[event.weather]
    return f"{event.pokemon} {icon}"


def _faint_side(event: Event) -> int | None:
    """The side whose Pokémon fainted from this event, if any (a knockout and the attacker's own faint)."""
    if isinstance(event, Action):
        if event.knockout:
            return 1 - event.side
        return event.side if event.attacker_fainted else None
    if isinstance(event, (StatusDamage, WeatherDamage, ItemHeal, HazardDamage, HazardHit, VolatileTick)) and event.fainted:
        return event.side
    if isinstance(event, AbilityAct) and (event.fainted or event.foe_fainted):
        return event.side if event.fainted else 1 - event.side
    return None


@dataclass
class _Turn:
    number: int
    lines: list[str]
    essential: bool = False
    matchup: Matchup | None = None

    def render(self) -> str:
        return "\n".join([f"*{self.number}턴*", *self.lines])


def battle_log(result: BattleResult, budget: int = MAX_LOG_BLOCKS) -> tuple[str, ...]:
    """One text per turn. When the turns do not fit `budget` blocks, the first and last `ends` turns stay with
    every turn that has a faint or a send-out, and each gap becomes one `⋯ N턴 생략` text."""
    return tuple(text for text, _ in _log_entries(result, budget))


def _log_entries(result: BattleResult, budget: int,
                 sides: tuple[Sequence[Combatant], Sequence[Combatant]] | None = None) -> list[tuple[str, Matchup | None]]:
    turns = _turns(result.events, sides)
    ends = len(turns)
    while True:
        entries = _entries(turns, ends)
        if len(entries) <= budget or ends <= 1:
            return entries
        ends -= 1


def battle_turns(result: BattleResult) -> list[tuple[int, list[str]]]:
    """Every turn's log lines in order; unlike `battle_log` no turn is left out."""
    return [(turn.number, turn.lines) for turn in _turns(result.events)]


def split_side(line: str) -> tuple[int | None, str]:
    """The side a log line is about (0 or 1, None when it names no side) and the line without its marker."""
    arrow = "↪ " if line.startswith("↪ ") else ""
    body = line.removeprefix(arrow)
    for side, marker in enumerate(SIDE_MARKERS):
        if body.startswith(marker):
            return side, f"{arrow}{body.removeprefix(marker).lstrip()}"
    return None, line


def _entries(turns: list[_Turn], ends: int) -> list[tuple[str, Matchup | None]]:
    """A matchup that starts on a left-out turn is drawn above that gap's `⋯ N턴 생략` text."""
    entries: list[tuple[str, Matchup | None]] = []
    skipped = 0
    gap_matchup: Matchup | None = None
    for index, turn in enumerate(turns):
        if index < ends or index >= len(turns) - ends or turn.essential:
            if skipped:
                entries.append((f"{SKIPPED_MARK} {skipped}턴 생략", gap_matchup))
                skipped, gap_matchup = 0, None
            entries.append((turn.render(), turn.matchup))
        else:
            skipped += 1
            gap_matchup = turn.matchup or gap_matchup
    return entries


class _Lineups:
    """Which member of each side is out and the form each member shows. Only send-ins, Mega Evolutions and lasting
    forms count; ability forms that flip back and forth (Stance Change, Hunger Switch) stay in the text."""

    def __init__(self, sides: tuple[Sequence[Combatant], Sequence[Combatant]]):
        self._sides = sides
        self._active = [0, 0]
        self._forms: dict[tuple[int, int], int] = {}

    def apply(self, event: Event) -> None:
        if isinstance(event, SendOut):
            self._active[event.side] = event.member if event.member >= 0 else self._active[event.side] + 1
        elif isinstance(event, (MegaEvolution, FormShift)) and event.form_id is not None and (
                isinstance(event, MegaEvolution) or event.kind not in ABILITY_FORM_KINDS):
            self._forms[(event.side, self._active[event.side])] = event.form_id

    def matchup(self) -> Matchup | None:
        portraits = []
        for side, roster in enumerate(self._sides):
            member = self._active[side]
            if member >= len(roster) or roster[member].pokemon_id is None:
                return None
            combatant = roster[member]
            form_id = self._forms.get((side, member), combatant.pokemon_id)
            portraits.append(Portrait(form_id, combatant.shiny, combatant.name))
        return Matchup(*portraits)


def _turns(events: list[Event], sides: tuple[Sequence[Combatant], Sequence[Combatant]] | None = None) -> list[_Turn]:
    """Group events by turn. Entry events (no turn of their own) join the send-out they directly follow;
    those before any turn open turn 1. With `sides`, a turn whose matchup differs from the last one drawn
    carries it."""
    turns: list[_Turn] = []
    opening: list[str] = []
    sent: dict[int, int] = {}
    lineups = _Lineups(sides) if sides is not None else None
    drawn: Matchup | None = None
    for event in events:
        if lineups is not None:
            lineups.apply(event)
        if isinstance(event, FormShift):
            (turns[-1].lines if turns else opening).append(_form_line(event))
            continue
        if isinstance(event, (AbilityTrigger, MegaEvolution)):
            current = turns[-1].lines if turns else opening
            if event.side in sent:
                current[sent[event.side]] += f" {_entry_effect(event)}"
            else:
                current.append(_entry_segment(event))
            continue
        if isinstance(event, AbilityAct) and not turns:
            opening += _event_lines(event)
            continue
        if not isinstance(event, SendOut):
            sent = {}
        if not turns or turns[-1].number != event.turn:
            matchup = lineups.matchup() if lineups is not None else None
            turns.append(_Turn(event.turn, opening, matchup=matchup if matchup != drawn else None))
            drawn = matchup or drawn
            opening = []
        turn = turns[-1]
        lines = _event_lines(event)
        if isinstance(event, SendOut):
            sent[event.side] = len(turn.lines)
            turn.essential = True
        elif _faint_side(event) is not None:
            turn.essential = True
        turn.lines += lines
    return turns


def _form_line(event: FormShift) -> str:
    marker = SIDE_MARKERS[event.side]
    if event.kind == "mask":
        tag = _change_tag(event.change, event.side)
        return f"{marker} {event.pokemon}의 가면이 빛났다!{f' {tag}' if tag else ''}"
    caption = FORM_CAPTION[event.kind]
    return f"{marker} {event.pokemon}{_topic_particle(event.pokemon)} {caption}{_subject_particle(caption)} 되었다!"


def _topic_particle(name: str) -> str:
    last = ord(name[-1])
    if not 0xAC00 <= last <= 0xD7A3:
        return "은(는)"
    return "은" if (last - 0xAC00) % 28 else "는"


def _subject_particle(word: str) -> str:
    last = ord(word[-1])
    if not 0xAC00 <= last <= 0xD7A3:
        return "이(가)"
    return "이" if (last - 0xAC00) % 28 else "가"


def _entry_effect(event: AbilityTrigger | MegaEvolution) -> str:
    if isinstance(event, MegaEvolution):
        word = FORM_CHANGE[event.kind][0]
        return f"{word} [{event.ability}]" if event.ability else word
    if isinstance(event, AbilityField) and event.terrain:
        effect = STATE_LABEL[event.terrain]
    elif isinstance(event, AbilityField):
        effect = f"{'·'.join(STATE_LABEL[key] for key in event.cleared)} 사라짐"
    elif isinstance(event, AbilityTransform):
        effect = f"{event.into}{_direction_particle(event.into)} 변신"
    elif isinstance(event, AbilityRetype):
        effect = f"{TYPE_NAMES_KO.get(event.into, event.into)} 타입이 되었다"
    elif isinstance(event, AbilityEntry):
        effect = " ".join(filter(None, [_ability_effect(event.effect, event.detail),
                                        *(_change_tag(change, -1) for change in event.changes)]))
    else:
        effect = WEATHER_ICON[event.weather] if event.weather else _change_tag(event.change, -1)
    return " ".join(filter(None, [f"[{ABILITY_NAMES[event.ability]}]", effect, _cleared_note(event.cleared_by)]))


def _cleared_note(ability: str) -> str:
    return f"({ABILITY_NAMES[ability]}: 효과 없음)" if ability else ""


def _direction_particle(name: str) -> str:
    last = ord(name[-1])
    if not 0xAC00 <= last <= 0xD7A3:
        return "(으)로"
    return "로" if (last - 0xAC00) % 28 in (0, 8) else "으로"


def _entry_segment(event: AbilityTrigger | MegaEvolution) -> str:
    return f"{SIDE_MARKERS[event.side]} {event.pokemon} {_entry_effect(event)}"


def _event_lines(event: Event) -> list[str]:
    """The log lines of one event: what happened, then a faint line for each Pokémon the line does not already
    show fainting (an attack's knocked-out target ends its line with 💥)."""
    if isinstance(event, WeatherEnd):
        return [f"{WEATHER_ICON[event.weather]}끝"]
    if isinstance(event, TrickRoomEnd):
        return [f"{TRICK_ROOM_ICON}트릭룸 끝"]
    if isinstance(event, FieldEnd):
        side = f"{SIDE_MARKERS[event.side]} " if event.side >= 0 else ""
        return [f"{side}{STATE_LABEL[event.kind]} {f'사라짐 ({event.move})' if event.move else '끝'}"]
    marker = SIDE_MARKERS[event.side]
    if isinstance(event, SendOut):
        return [f"↪ {marker} {event.pokemon} 등장"]
    if isinstance(event, HazardDamage):
        return [f"{marker} {event.pokemon} {ROCK_ICON}스텔스록 {event.hp}%",
                *([_faint_line(event.pokemon)] if event.fainted else [])]
    if isinstance(event, FieldStart):
        return [f"{marker} 쪽에 {STATE_LABEL[event.kind]} 깔림"]
    if isinstance(event, HazardHit):
        return [_hazard_line(event, marker), *([_faint_line(event.pokemon)] if event.fainted else [])]
    if isinstance(event, TerrainHeal):
        return [f"{marker} {event.pokemon} {STATE_LABEL['grassy-terrain']} {event.hp}%"]
    if isinstance(event, YawnSleep):
        return [f"{marker} {event.pokemon} 💤잠듦 (하품)"]
    if isinstance(event, (StatusDamage, WeatherDamage)):
        icon = RESIDUAL_ICON[event.kind] if isinstance(event, StatusDamage) else WEATHER_ICON[event.weather]
        return [f"{marker} {event.pokemon} {icon} {event.hp}%", *([_faint_line(event.pokemon)] if event.fainted else [])]
    if isinstance(event, ItemHeal):
        return [f"{marker} {event.pokemon} @{ITEM_NAMES[event.item]} {event.hp}%",
                *([_faint_line(event.pokemon)] if event.fainted else [])]
    if isinstance(event, ItemEffect):
        tags = [_change_tag(change, -1) for change in event.changes]
        return [" ".join([f"{marker} {event.pokemon} @{ITEM_NAMES[event.item]} {ITEM_EFFECT_TEXT[event.effect]}",
                          *tags])]
    if isinstance(event, VolatileTick) and event.effect:
        return [f"{marker} {event.pokemon} {VOLATILE_LABEL[event.kind]} {ABILITY_EFFECT_TEXT[event.effect]}"]
    if isinstance(event, VolatileTick):
        shown = f"{event.count}" if event.count is not None else f"{event.hp}%"
        return [f"{marker} {event.pokemon} {VOLATILE_LABEL[event.kind]} {shown}",
                *([_faint_line(event.pokemon)] if event.fainted else [])]
    if isinstance(event, VolatileEnd):
        return [f"{marker} {event.pokemon} {VOLATILE_LABEL[event.kind]} {VOLATILE_END_TEXT.get(event.kind, '끝')}"]
    if isinstance(event, AbilityAct):
        return [_ability_line(event, marker), *([_faint_line(event.pokemon)] if event.fainted else []),
                *([_faint_line(event.foe)] if event.foe_fainted else [])]
    lines = [" ".join(filter(None, [_action_line(event, marker), _cleared_note(event.cleared_by)]))]
    if event.attacker_fainted:
        lines.append(_faint_line(event.attacker))
    return lines


def _ability_line(event: AbilityAct, marker: str) -> str:
    """The holder's own changes read bare; the changes it made on the foe follow `→ foe`."""
    on_foe = [change for change in event.changes if change.side != event.side]
    parts = [f"{marker} {event.pokemon} [{ABILITY_NAMES[event.ability]}]", _ability_effect(event.effect, event.detail),
             *(_change_tag(change, -1) for change in event.changes if change.side == event.side),
             f"{event.hp}%" if event.hp is not None else ""]
    if event.foe:
        parts.append(f"→ {event.foe}" + (f" {event.foe_hp}%" if event.foe_hp is not None else ""))
    elif on_foe:
        parts.append(" ".join([f"→ {on_foe[0].pokemon}", *(_change_tag(change, -1) for change in on_foe)]))
    return " ".join(filter(None, parts))


def _ability_effect(effect: str, detail: str) -> str:
    if not effect:
        return ""
    name = (TYPE_NAMES_KO.get(detail) or ITEM_NAMES.get(detail) or ABILITY_NAMES.get(detail)
            or WEATHER_ICON.get(detail) or STATE_LABEL.get(detail) or STAT_SHORT.get(detail) or detail)
    return ABILITY_EFFECT_TEXT[effect].format(detail=name)


def _hazard_line(event: HazardHit, marker: str) -> str:
    head = f"{marker} {event.pokemon} {STATE_LABEL[event.hazard]}"
    if event.cleared:
        return f"{head} 흡수"
    return f"{head} {_change_tag(event.change, event.side)}" if event.change else f"{head} {event.hp}%"


def _faint_line(name: str) -> str:
    return f"{FAINTED} {name} {FAINTED_TAG}"


def _action_line(event: Action, marker: str) -> str:
    head = " ".join([marker, event.attacker, *(RECOVERED_TAG[kind] for kind in event.recovered)])
    state = action_state(event)
    tags = [_change_tag(change, event.side) for change in event.changes]
    match state:
        case ActionState.SELF_HIT:
            return f"{head} 💫혼란 자해 {event.attacker_hp}%"
        case ActionState.STOPPED:
            tags = list(filter(None, [ON_FOE_TEXT.get(event.effect, ""), *tags]))
            return " ".join([f"{head} › {event.move} → {_blocked_tag(event.blocked)}", *tags])
        case ActionState.COULD_NOT_ACT:
            return f"{head} {_blocked_tag(event.blocked)}"
    head = f"{head} › {event.via}: {event.move}" if event.via else f"{head} › {event.move}"
    match state:
        case ActionState.DOUSED:
            return f"{head} → 실패 ({WEATHER_ICON[event.weather]})"
        case ActionState.WEATHER:
            return f"{head} {WEATHER_ICON[event.weather]}"
        case ActionState.YAWN:
            return f"{head} → {event.defender} 졸음"
        case ActionState.THUNDER_WAVE:
            return f"{head} → {event.defender} {STATUS_ICON['paralysis']}"
        case ActionState.ON_FOE:
            tags = [("자신 " if change.kind in STATUS_ICON and change.side == event.side else "") + tag
                    for change, tag in zip(event.changes, tags)]
            return " ".join(filter(None, [f"{head} → {event.defender}", ON_FOE_TEXT[event.effect], *tags]))
        case ActionState.HP:
            text = HP_TEXT[event.effect].format(attacker=event.attacker_hp, defender=event.defender_hp,
                                                foe=event.defender)
            return " ".join([head, text, *tags])
        case ActionState.EFFECT_SAYS_ALL:
            return f"{head} {EFFECT_TEXT[event.effect]}"
        case ActionState.EFFECT:
            return " ".join(filter(None, [head, EFFECT_TEXT.get(event.effect, "→"), *tags]))
        case ActionState.FAILED:
            return f"{head} → 실패"
        case ActionState.MISSED:
            return " ".join([f"{head} → 빗나감", *tags])
        case ActionState.IMMUNE:
            return " ".join(filter(None, [head, "→", event.defender, "무효", _ability_tag(event), *tags]))
    hp = FAINTED if event.knockout else f"{event.defender_hp}%"
    item_tags = [f"@{ITEM_NAMES[item]}" for item in (event.attacker_item, event.defender_item) if item]
    pivot = ["↩교체"] if event.pivoted else []
    return " ".join([f"{head} → {event.defender} {hp}", *_hit_tags(event)[:MAX_TAGS], *item_tags, *pivot])


def action_state(event: Action) -> ActionState:
    if event.blocked == "confusion":
        return ActionState.SELF_HIT
    if event.blocked:
        return ActionState.STOPPED if event.move else ActionState.COULD_NOT_ACT
    if event.weather:
        return ActionState.DOUSED if event.failed else ActionState.WEATHER
    if event.effect == "yawn":
        return ActionState.YAWN
    if event.effect == "thunder-wave":
        return ActionState.THUNDER_WAVE
    if event.effect in ON_FOE_TEXT:
        return ActionState.ON_FOE
    if event.effect in HP_TEXT:
        return ActionState.HP
    if event.effect in CHANGES_IN_TEXT or event.effect and not event.changes:
        return ActionState.EFFECT_SAYS_ALL
    if event.effect:
        return ActionState.EFFECT
    if event.failed:
        return ActionState.FAILED
    if event.missed:
        return ActionState.MISSED
    if event.multiplier == 0:
        return ActionState.IMMUNE
    return ActionState.HIT


def _blocked_tag(blocked: str) -> str:
    if blocked in BLOCKED_TAG:
        return BLOCKED_TAG[blocked]
    if blocked in ITEM_NAMES:
        return f"@{ITEM_NAMES[blocked]}에 막힘"
    return f"[{ABILITY_NAMES[blocked]}]{ABILITY_BLOCKED_TEXT.get(blocked, '에 막힘')}"


def _hit_tags(event: Action) -> list[str]:
    """In the order they are kept when more than `MAX_TAGS` apply; a held item that triggered is always shown."""
    tags = []
    if event.critical:
        tags.append("급소")
    if event.multiplier > 1:
        tags.append("효과 굉장")
    elif event.multiplier < 1:
        tags.append("효과 별로")
    if event.ability:
        tags.append(_ability_tag(event))
    tags += [_change_tag(change, event.side) for change in event.changes]
    if event.hits > 1:
        tags.append(f"{event.hits}연타")
    if event.drained:
        tags.append("흡수")
    if event.recoil:
        tags.append("반동")
    return tags


def _ability_tag(event: Action) -> str:
    return f"[{ABILITY_NAMES[event.ability]}]" if event.ability else ""


def _change_tag(change: Change | None, acting_side: int) -> str:
    if change is None:
        return ""
    if change.kind in STATUS_ICON:
        return STATUS_ICON[change.kind]
    if change.kind == "cure":
        return f"{'자신 ' if change.side == acting_side else ''}상태 회복"
    if change.kind == "thaw":
        return "🧊해동"
    if change.kind == "revive":
        return f"{change.pokemon} 부활"
    if change.kind in CHANGE_TEXT:
        return f"{'자신 ' if change.side == acting_side else ''}{CHANGE_TEXT[change.kind]}"
    arrows = ("↑" if change.stages > 0 else "↓") * (2 if abs(change.stages) >= 2 else 1)
    return f"{'자신 ' if change.side == acting_side else ''}{STAT_SHORT[change.kind]}{arrows}"
