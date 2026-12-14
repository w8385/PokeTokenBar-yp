"""Slash command logic, independent of Slack transport."""

import random
import re
import secrets
from collections.abc import Callable, Mapping
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, replace
from datetime import UTC, datetime, timedelta, timezone
from functools import partial
from urllib.parse import urlencode

from ypoke import blocks as kit
from ypoke import entry_rules
from ypoke.battle import Combatant, simulate
from ypoke.clock import Clock
from ypoke.combatants import combatant
from ypoke.dex import NATIONAL_TOTAL, progress_fields, progress_lines, sprite_url
from ypoke.lineup_editor import LineupEditor
from ypoke.messages import DirectMessage
from ypoke.miracle import MiracleService
from ypoke.narration import PRACTICE_NOTE, Card, Matchup, battle_card, battle_header
from ypoke.pokeapi import PokeAPIService
from ypoke.remote_ops import RemoteOps
from ypoke.remote_views import (
    BAG_COMMAND,
    BOX_COMMAND,
    MIRACLE_COMMAND,
    PARTY_COMMAND,
    REMOTE_COMMANDS,
    REMOTE_WORDS,
    SHOP_COMMAND,
    TRADE_COMMAND,
    TRAINING_COMMAND,
    RemoteViews,
)
from ypoke.shop_editor import ShopEditor
from ypoke.trade_editor import TradeEditor
from ypoke.trades import TradeService
from ypoke.training_editor import TrainingEditor
from ypoke.store import PendingChallenge, Record, Store
from ypoke.tower import MODE_NAMES, TROPHY_EMOJI
from ypoke.upload_server import MAX_PARTY_SIZE

REGISTER_LINK = "poketokenbar://ypoke-register"
DOWNLOAD_URL = "https://github.com/w8385/PokeTokenBar-yp/releases/latest"
REGISTER_ACTION_ID = "open_poketokenbar"
REMATCH_ACTION_ID = "rematch"
REMATCH_LABEL = "다시 붙기"
REMATCH_DENIED = "대결한 두 사람만 누를 수 있어요."
REMATCH_LOSER_ONLY = "다시 붙기는 진 쪽만 누를 수 있어요."
REMATCH_USED = "이미 다시 붙었어요."
SECTION_TEXT_LIMIT = 3000
LOG_BLOCK_LIMIT = 50
LOG_TEXT = "대결 로그"
FIELD_TEXT_LIMIT = 2000
ECHO_ARG_LIMIT = 200
_REMATCH_VALUE = re.compile(r"([UW][A-Z0-9]+):([UW][A-Z0-9]+)(?::([1-6]))?(?::([UW][A-Z0-9]+))?")
FULL_ENTRY_WORD = "풀"
_SIZE_WORD = re.compile(r"([1-6])(?::\1)?")
_MENTION_SPLIT = re.compile(r"(<@[UW][A-Z0-9]+(?:\|[^>]*)?>)")
_MENTION = re.compile(r"<@([UW][A-Z0-9]+)(?:\|[^>]*)?>")
KST = timezone(timedelta(hours=9), "KST")
MAX_SPECIES_ID = 1025
RANKING_SIZE = 10
PENDING_LIFETIME = timedelta(hours=24)
PROMPT_INTERVAL = timedelta(hours=24)
RESPONSE_URL_LIFETIME = timedelta(minutes=30)
PENDING_HEADER = "기다리던 포켓몬이 올라와서 대결을 시작해요!"
NETWORK_NOTE = "포켓몬은 앱이 회사 네트워크에서 한 번 켜져 있어야 올라가요. 올라오면 대결이 바로 열려요(24시간 안)."

BATTLE_COMMAND = "/대결"
LINK_COMMAND = "/포켓몬연결"
RECORD_COMMAND = "/전적"
RANKING_COMMAND = "/랭킹"
DEX_COMMAND = "/도감"
TOWER_COMMAND = "/타워"
UMBRELLA_COMMAND = "/ypoke"
COMMAND_NAMES = (
    BATTLE_COMMAND, LINK_COMMAND, RECORD_COMMAND, RANKING_COMMAND, DEX_COMMAND, TOWER_COMMAND, UMBRELLA_COMMAND,
    *REMOTE_COMMANDS,
)
MENTION_WORDS = {
    "대결": BATTLE_COMMAND,
    "battle": BATTLE_COMMAND,
    "전적": RECORD_COMMAND,
    "랭킹": RANKING_COMMAND,
    "연결": LINK_COMMAND,
    "도감": DEX_COMMAND,
    "타워": TOWER_COMMAND,
    **REMOTE_WORDS,
}
HELP_WORDS = frozenset({"", "help", "도움말"})
HELP_PUBLIC_LINE = f"YPoke 명령 목록은 `{UMBRELLA_COMMAND}`로 누구나 볼 수 있어요."

HELP_TEXT = (
    "*YPoke 대결*\n"
    f"`{BATTLE_COMMAND} @상대` 한 마리씩 내보내 1:1로 붙어요. 앱 대결 탭에서 고른 첫 포켓몬이 나가요. 안 골랐으면 지금 키우는 포켓몬이 나가요.\n"
    f"`{BATTLE_COMMAND} @상대 4`처럼 1~6을 붙이면 앱 대결 탭에서 고른 앞의 그 수만큼 순서대로 나가요. `4:4`도 되고 `풀`은 6이에요. "
    "고른 포켓몬이 그보다 적으면 있는 만큼 나가요. 쓰러지면 다음 포켓몬이 나와요. 교체는 없어요.\n"
    "알만 있으면 대여 포켓몬이 상대 레벨로 나가요. 상대가 아직 준비 전이면 연결 안내를 보내요. 준비되면 결과가 이 채널에 올라가요.\n"
    f"`{BATTLE_COMMAND} @YPoke [1-6]` 또는 `@YPoke 대결 [1-6]` 봇이 무작위 포켓몬으로 연습 대결을 해요. 전적에 안 남아요.\n"
    f"`{LINK_COMMAND}` 앱 연결 링크를 DM으로 보내요. 채널에는 링크를 받았다는 한 줄만 올라가요. 다시 하면 새 링크가 나오고 옛 연결은 끊겨요.\n"
    f"`{RECORD_COMMAND} [@누구]` 승패를 이 채널에 올려요.\n"
    f"`{RANKING_COMMAND}` 이번 주(월요일 0시부터) 승리 순위를 이 채널에 올려요.\n"
    f"`{DEX_COMMAND} [@누구]` 도감 수·이로치 수·지역별 진행·대표 포켓몬을 이 채널에 올려요. 앱을 켜 둬야 도감이 올라가요.\n"
    f"`{TOWER_COMMAND} [@누구]` 배틀 타워 최고 연승 순위를, 누구를 붙이면 그 사람의 모드별 기록을 이 채널에 올려요.\n"
    "위 명령 결과는 누가 어떤 명령을 썼는지와 함께 채널에 올라가요. 연결 링크·토큰과 잘못 쓴 명령의 안내는 나만 봐요.\n"
    "*내 포켓몬 (나만 봐요)*\n"
    "앱이 회사에서 마지막으로 동기화한 내용에 슬랙에서 한 작업을 더해서 보여 줘요.\n"
    f"`{PARTY_COMMAND}` 대결 엔트리의 순서·레벨·성격·특성·도구·기술을 보여 줘요. "
    "새 앱이면 여기서 포켓몬을 바꾸고, 순서를 옮기고, 기술과 지닌 도구를 고를 수 있어요. "
    f"바꾼 엔트리는 `{BATTLE_COMMAND}`에 바로 쓰이고 앱은 다음에 회사에서 동기화할 때 받아요.\n"
    f"`{BOX_COMMAND} [이름] [쪽]` 박스 포켓몬을 쪽마다 보여 줘요. 이름으로 찾으면 `엔트리에 넣기` 버튼이 붙어요.\n"
    f"`{BAG_COMMAND}` 쓸 수 있는 토큰·가방 도구·대기 중인 슬랙 작업을 보여 줘요.\n"
    f"`{SHOP_COMMAND} [이름]` 앱 상점의 물건을 앱 값으로 사요. 쓸 수 있는 토큰은 마지막 동기화 잔액에서 대기 중인 구매·트레이닝을 뺀 만큼이에요. "
    f"산 물건은 `{BAG_COMMAND}`와 `{PARTY_COMMAND}` 도구에 바로 들어오고, 앱은 다음에 회사에서 동기화할 때 사요.\n"
    f"`{TRAINING_COMMAND} [이름]` 엔트리·박스 포켓몬에 민트·특성캡슐·특성패치·은색병뚜껑·금색병뚜껑·흉내허브를 쓰고, 폼과 기술을 바꿔요. "
    f"민트·흉내허브는 가방에 없으면 토큰으로 사서 쓰고, 나머지 도구는 가방에 있어야 해요. "
    f"바꾼 포켓몬은 `{BATTLE_COMMAND}`에 바로 쓰이고 앱은 다음에 회사에서 동기화할 때 받아요.\n"
    f"`{TRADE_COMMAND} [@상대] [이름]` 박스 포켓몬을 골라 동료에게 교환을 제안하고, 진행 중인 교환을 보고 취소해요. "
    "상대가 고르고 수락하는 건 지금처럼 DM에서 해요.\n"
    f"`{MIRACLE_COMMAND} [이름]` 박스 포켓몬을 미라클 교환에 올리고, 올린 포켓몬을 내려요. "
    f"`{PARTY_COMMAND}`에서 엔트리에 넣었거나 `{TRAINING_COMMAND}`를 한 포켓몬은 앱이 회사에서 동기화한 뒤에 교환할 수 있어요. "
    "받은 포켓몬은 앱이 회사에서 동기화할 때 들어와요.\n"
    f"`{UMBRELLA_COMMAND}` 이 도움말이에요. `{UMBRELLA_COMMAND} 도감`·`{UMBRELLA_COMMAND} 파티`처럼 뒤에 명령을 붙여도 돼요.\n"
    "스레드에서는 `@YPoke 대결 @상대`처럼 멘션으로 불러요. `@YPoke 전적`·`@YPoke 랭킹`·`@YPoke 도감`·`@YPoke 연결`·`@YPoke 파티`도 돼요.\n"
    "*앱 대결 탭*\n"
    "체육관·아지트·사천왕·배틀 타워 도전은 앱 대결 탭에서 해요. 슬랙 명령은 없어요. "
    f"배틀 타워 기록은 `{TOWER_COMMAND}`로 봐요. 처음 타워 주인을 이기거나 연승 도전이 최고 기록으로 끝나면 "
    "대결 채널에 올라가요. 앱 타워 화면에서 끌 수 있어요.\n"
    "*교환*\n"
    "대결로는 포켓몬이 오가지 않아요. 졸업한 포켓몬은 앱 친구 탭이나 박스 상세의 교환 제안, "
    f"또는 `{TRADE_COMMAND}`로 연결한 동료와 맞바꿔요. "
    "상대가 DM에서 돌려줄 포켓몬을 고르고 수락하면, 제안한 사람이 DM에서 확인해요. "
    "두 앱 모두 다음 동기화 때 받아요. 제안은 24시간 뒤 사라져요.\n"
    f"박스 상세의 미라클 교환이나 `{MIRACLE_COMMAND}`로 올리면 대결 채널에 카드가 올라가요.먼저 교환하기를 누르고 자기 포켓몬을 고른 사람과 바로 바뀌어요. "
    "한 번에 한 마리, 24시간 동안 열려 있어요.\n"
    f"앱 받기: <{DOWNLOAD_URL}|PokeTokenBar>"
)


@dataclass(frozen=True)
class Where:
    """Where a command was used. `response_url` is the slash command's, which Slack honours for 30 minutes."""

    channel_id: str
    thread_ts: str | None = None
    response_url: str | None = None


@dataclass(frozen=True)
class Reply:
    """`echo` names who ran which slash command; it heads the visible messages (`in_channel` or `public`).

    A battle result is a card message, `summary` (the header line, also its `text`), `card` (header, lineups and
    the turn log for its thread) and `rematch` (the button value). `spent_card` is set when this press used up the pressed card's button.
    `public` is a line the channel sees beside a private `text`. `image_url` is shown beside `text`.
    `fields` (Slack's 2-column grid) follow `lead`, the part of `text` above them, in the blocks; `text` stays the fallback.
    `blocks`, when set, are the whole private message.
    """

    text: str
    in_channel: bool = False
    direct_messages: tuple[DirectMessage, ...] = ()
    echo: str | None = None
    summary: str | None = None
    card: Card | None = None
    rematch: str | None = None
    spent_card: bool = False
    public: str | None = None
    image_url: str | None = None
    fields: tuple[str, ...] = ()
    lead: str | None = None
    blocks: tuple[dict, ...] = ()


@dataclass(frozen=True)
class Delivery:
    """A pending battle's result for the place it was asked for; `where.response_url` is None once stale."""

    challenger_id: str
    where: Where
    reply: Reply

    @property
    def text(self) -> str:
        return self.reply.text


@dataclass(frozen=True)
class _Match:
    challenger_id: str
    opponent_id: str
    sides: tuple[tuple[Combatant, ...], tuple[Combatant, ...]]
    seed: int
    practice: bool
    pokemon: tuple[int, int]
    size: int
    notes: tuple[str, ...] = ()


class CommandHandler:
    def __init__(
        self,
        store: Store,
        pokeapi: PokeAPIService,
        public_url: str | None = None,
        *,
        now: Clock,
        bot_user_id: str | None = None,
        home_channel: str | None = None,
        remote: RemoteOps | None = None,
        trades: TradeService | None = None,
        miracle: MiracleService | None = None,
        new_seed: Callable[[], int] = lambda: secrets.randbits(31),
    ):
        """`trades` and `miracle` are the services the HTTP server uses; without them `/교환` gets its own and
        `/미라클` has no board to post on."""
        self._store = store
        self._remote = remote or RemoteOps(store, now)
        trades = trades or TradeService(store, now, bot_user_id=bot_user_id, holds=self._remote.holds)
        self._views = RemoteViews(store, self._remote, self._species_name)
        self.editor = LineupEditor(self._remote, self._views, pokeapi.attacking_moves, self._species_name)
        self.shop = ShopEditor(self._remote, self._views)
        self.training = TrainingEditor(self._remote, self._views, pokeapi.attacking_moves,
                                       lambda pokemon_id: self._pokeapi.abilities(pokemon_id), self._species_name)
        self.trading = TradeEditor(self._remote, self._views, trades, miracle or MiracleService(trades, None, now))
        self._pokeapi = pokeapi
        self._public_url = public_url
        self._now = now
        self._new_seed = new_seed
        self._bot_user_id = bot_user_id
        self._help = f"{HELP_TEXT}\n대결 채널: <#{home_channel}>" if home_channel else HELP_TEXT

    def handle_mention(self, user_id: str, text: str, where: Where | None = None) -> Reply:
        """An `@YPoke …` message. Slack runs no slash commands in threads, so this covers every command."""
        command, rest = parse_mention(text, self._bot_user_id)
        if command is None:
            return Reply(self._help)
        if command == BATTLE_COMMAND and not _MENTION.search(rest):
            return self._start(user_id, self._bot_user_id, where, size=battle_size(rest))
        return self.handle(user_id, rest, command, where)

    @property
    def bot_user_id(self) -> str | None:
        return self._bot_user_id

    def handle(
        self, user_id: str, text: str, command: str = BATTLE_COMMAND, where: Where | None = None, echo: bool = False
    ) -> Reply:
        """`where` is needed to keep a challenge pending until both sides have uploaded.

        With `echo`, a visible reply carries the line saying who typed the command (a slash command is invisible).
        """
        line = command_echo(user_id, command, text) if echo else None
        return _echoed(self._dispatch(user_id, text, command, where, line), line)

    def rematch(self, user_id: str, value: str, where: Where, card_ts: str) -> Reply:
        """The 다시 붙기 button on the result card posted at `card_ts` in `where.channel_id`: the two who fought may
        rerun the matchup, in a recorded battle only the loser, and each card's button works once."""
        parsed = _REMATCH_VALUE.fullmatch(value)
        if parsed is None:
            return Reply(REMATCH_DENIED)
        challenger_id, opponent_id, size, loser_id = parsed.groups()
        if user_id not in (challenger_id, opponent_id):
            return Reply(REMATCH_DENIED)
        if opponent_id != self._bot_user_id:
            loser_id = loser_id or self._store.latest_loser(challenger_id, opponent_id)
            if loser_id is None:
                return Reply(REMATCH_DENIED)
            if user_id != loser_id:
                return Reply(REMATCH_LOSER_ONLY)
        if not self._store.claim_rematch(where.channel_id, card_ts):
            return Reply(REMATCH_USED)
        line = f"<@{user_id}> 님이 {REMATCH_LABEL}를 눌렀어요"
        reply = _echoed(self._start(challenger_id, opponent_id, where, line, int(size or 1)), line)
        return replace(reply, spent_card=True)

    def run_pending(self, user_id: str) -> list[Delivery]:
        """After `user_id` uploads: play every pending challenge of theirs whose sides are now both ready, once."""
        now = self._now()
        deliveries = []
        for challenge in self._store.pending_for(user_id, since=now - PENDING_LIFETIME):
            try:
                match = self._prepare(challenge.challenger_id, challenge.opponent_id, challenge.size)
            except OSError:
                continue
            if match is None or not self._store.claim_pending(challenge):
                continue
            fresh = now - challenge.created_at < RESPONSE_URL_LIFETIME
            where = Where(challenge.channel_id, challenge.thread_ts, challenge.response_url if fresh else None)
            reply = self._result(match)
            reply = replace(reply, card=replace(reply.card, note=PENDING_HEADER), echo=challenge.echo)
            deliveries.append(Delivery(challenge.challenger_id, where, reply))
        return deliveries

    def _dispatch(self, user_id: str, text: str, command: str, where: Where | None, echo: str | None) -> Reply:
        if command == UMBRELLA_COMMAND:
            if text.strip().lower() in HELP_WORDS:
                return Reply(self._help, public=HELP_PUBLIC_LINE)
            command, text = parse_mention(text, self._bot_user_id)
        mention = _MENTION.search(text)
        if command == LINK_COMMAND:
            return self._register(user_id)
        if command == RECORD_COMMAND:
            return self._record(mention.group(1) if mention else user_id)
        if command == DEX_COMMAND:
            return self._dex(user_id, mention.group(1) if mention else user_id)
        if command == RANKING_COMMAND:
            return self._ranking()
        if command == TOWER_COMMAND:
            return self._tower(mention.group(1)) if mention else self._tower_ranking()
        if command in REMOTE_COMMANDS:
            screens = {PARTY_COMMAND: self.editor, BOX_COMMAND: self.editor, SHOP_COMMAND: self.shop,
                       TRAINING_COMMAND: self.training, TRADE_COMMAND: self.trading, MIRACLE_COMMAND: self.trading}
            screen = screens.get(command, self._views).handle(user_id, command, text)
            return Reply(screen.text, blocks=tuple(screen.blocks))
        if command == BATTLE_COMMAND and mention:
            if mention.group(1) == user_id:
                return Reply("자기 자신과는 대결할 수 없어요.")
            return self._start(user_id, mention.group(1), where, echo, battle_size(text))
        return Reply(self._help)

    def _register(self, user_id: str) -> Reply:
        token = self._store.issue_token(user_id)
        return Reply(
            "DM으로 연결 링크를 보냈어요.",
            direct_messages=(DirectMessage(user_id, "PokeTokenBar를 YPoke에 연결하세요.", self._link_blocks(token)),),
            public=f"<@{user_id}>님이 YPoke 연결 링크를 받았어요.",
        )

    def _link_blocks(self, token: str) -> list[dict]:
        query = {"token": token}
        if self._public_url:
            query["server"] = self._public_url
        link = f"{REGISTER_LINK}?{urlencode(query)}"
        return [
            kit.section("버튼을 누르면 PokeTokenBar가 YPoke에 연결돼요."),
            kit.actions([kit.button("PokeTokenBar 연결", REGISTER_ACTION_ID, style="primary", url=link)]),
            kit.context(f"버튼이 안 되면 앱 설정에 이 토큰을 붙여 넣어 주세요: `{token}`"),
            kit.context(f"앱이 없으면 <{DOWNLOAD_URL}|여기서 받아요>."),
        ]

    def _record(self, user_id: str) -> Reply:
        record = self._store.record(user_id)
        return Reply(f"<@{user_id}> 전적: {record.wins}승 {record.losses}패", in_channel=True)

    def _dex(self, user_id: str, target_id: str) -> Reply:
        """The target's uploaded dex summary, visible where it was asked for; the not-ready lines stay private."""
        who = f"<@{target_id}>"
        if target_id == self._bot_user_id:
            return Reply("YPoke는 도감이 없어요.")
        summary = self._store.dex(target_id)
        if summary is None:
            if not self._store.is_linked(target_id):
                hint = f" `{LINK_COMMAND}`로 연결해 주세요." if target_id == user_id else ""
                return Reply(f"{who}님은 아직 YPoke에 연결하지 않았어요.{hint}")
            return Reply(f"{who}님의 도감은 아직 올라오지 않았어요. 앱을 최신 버전으로 켜 두면 올라와요.")
        head = [
            f"📖 {who}님의 도감",
            f"전체 *{summary['owned']}*/{NATIONAL_TOTAL} · ✨ 이로치 *{summary['shiny']}*",
        ]
        representative = summary.get("representative")
        tail = []
        image_url = None
        if representative is not None:
            name = self._species_name(representative["pokemon_id"])
            tail = [f"대표 포켓몬: {name}{' ✨' if representative['shiny'] else ''}"]
            image_url = sprite_url(representative["pokemon_id"], representative["shiny"])
        return Reply(
            "\n".join(head + progress_lines(summary) + tail), in_channel=True, image_url=image_url,
            fields=tuple(progress_fields(summary)), lead="\n".join(head + tail),
        )

    def _species_name(self, pokemon_id: int) -> str:
        try:
            return self._pokeapi.pokemon(pokemon_id)["name_ko"]
        except OSError:
            return f"#{pokemon_id}"

    def _ranking(self) -> Reply:
        start = week_start(self._now())
        records = self._store.records_since(start)
        if not records:
            return Reply("이번 주에는 아직 대결이 없어요.", in_channel=True)
        ranked = sorted(records.items(), key=lambda item: (
            -item[1].wins, -_win_rate(item[1]), item[1].wins + item[1].losses, item[0],
        ))[:RANKING_SIZE]
        monday = start.astimezone(KST)
        lines = [f"🏆 이번 주 랭킹 ({monday.month}/{monday.day} 월요일부터)"]
        for rank, (user_id, record) in enumerate(ranked, start=1):
            lines.append(
                f"{rank}. <@{user_id}> {record.wins}승 {record.losses}패 ({round(_win_rate(record) * 100)}%)"
            )
        return Reply("\n".join(lines), in_channel=True)

    def _tower_ranking(self) -> Reply:
        lines = ["🏯 배틀 타워 최고 연승"]
        for mode, name in MODE_NAMES.items():
            bests = self._store.tower_bests(mode, RANKING_SIZE)
            if bests:
                lines.append(f"*{name}*")
                lines += [f"{rank}. <@{user_id}> {best}연승" for rank, (user_id, best) in enumerate(bests, start=1)]
        if len(lines) == 1:
            return Reply("아직 배틀 타워 기록이 없어요.", in_channel=True)
        return Reply("\n".join(lines), in_channel=True)

    def _tower(self, user_id: str) -> Reply:
        parts = []
        for mode, name in MODE_NAMES.items():
            run = self._store.tower_run(user_id, mode) or {}
            trophies = "".join(TROPHY_EMOJI[trophy] for trophy in run.get("trophies", []) if trophy in TROPHY_EMOJI)
            parts.append(f"{name} 최고 {run.get('best', 0)}연승 (지금 {run.get('streak', 0)}연승){trophies}")
        return Reply(f"<@{user_id}> 배틀 타워: " + " · ".join(parts), in_channel=True)

    def _start(
        self, challenger_id: str, opponent_id: str, where: Where | None, echo: str | None = None, size: int = 1
    ) -> Reply:
        """A battle against `opponent_id` with each side's first `size` Pokémon; against the bot it is a practice
        battle and nothing is stored."""
        try:
            match = self._prepare(challenger_id, opponent_id, size)
        except OSError:
            return Reply("포켓몬 정보를 불러오지 못했어요. 잠시 뒤 다시 해 주세요.")
        if match is None:
            return self._wait(challenger_id, opponent_id, where, echo, size)
        return self._result(match)

    def _wait(self, challenger_id: str, opponent_id: str, where: Where | None, echo: str | None, size: int) -> Reply:
        """Keep the challenge until both sides have uploaded, and send the side(s) without one the link button."""
        if where is not None:
            self._store.save_pending(PendingChallenge(
                challenger_id, opponent_id, where.channel_id, where.thread_ts, where.response_url, self._now(), echo,
                size,
            ))
        not_ready = [user for user in (challenger_id, opponent_id)
                     if user != self._bot_user_id and self._store.party(user) is None]
        prompts = tuple(prompt for user in not_ready
                        if (prompt := self._link_prompt(user, challenger_id, opponent_id)) is not None)
        opponent = self._label(opponent_id)
        if challenger_id in not_ready:
            text = (
                "아직 내 포켓몬이 YPoke에 없어요. DM의 연결 버튼을 누르고 회사 네트워크에서 앱을 한 번 켜 두면 "
                f"{opponent}과(와)의 대결이 바로 열려요. 24시간이 지나면 취소돼요."
            )
            if opponent_id in not_ready:
                text += f" {opponent}님도 아직 준비 전이라 연결 안내를 보냈어요."
            text += f" DM이 안 보이면 `{LINK_COMMAND}`를 써 주세요. 앱은 <{DOWNLOAD_URL}|여기서> 받아요."
            public = (
                f"<@{challenger_id}>님은 아직 YPoke에 포켓몬이 없어요. "
                "DM의 연결 버튼을 누르고 회사 네트워크에서 앱을 켜 두면 이 대결이 열려요."
            )
            return Reply(text, direct_messages=prompts, public=public)
        return Reply(
            f"{opponent}님은 아직 YPoke에 포켓몬이 없어서 연결 안내를 DM으로 보냈어요. "
            "준비되면 이 대결 결과를 여기에 올릴게요. 24시간이 지나면 취소돼요.",
            in_channel=True,
            direct_messages=prompts,
        )

    def _link_prompt(self, user_id: str, challenger_id: str, opponent_id: str) -> DirectMessage | None:
        """The /포켓몬연결 button for a challenge side with no upload, at most once per `PROMPT_INTERVAL`.

        The new token is added beside any existing one, so an app that is linked but offline keeps working.
        """
        now = self._now()
        if not self._store.mark_prompted(user_id, since=now - PROMPT_INTERVAL, at=now):
            return None
        token = self._store.issue_token(user_id, keep_existing=True)
        if user_id == challenger_id:
            intro = f"{self._label(opponent_id)}과(와)의 대결이 기다리고 있어요."
        else:
            intro = f"<@{challenger_id}>님이 YPoke 대결을 신청했어요."
        return DirectMessage(user_id, intro, [kit.section(intro), *self._link_blocks(token), kit.context(NETWORK_NOTE)])

    def _prepare(self, challenger_id: str, opponent_id: str, size: int) -> _Match | None:
        """Both sides' first `size` combatants, or None while a side has no upload. Raises OSError when PokéAPI is down."""
        challenger = self._remote.party(challenger_id)
        if challenger is None:
            return None
        mine = entry_rules.lineup(challenger.party)
        entry = mine.fighters[:size]
        notes = mine.notes(f"<@{challenger_id}>", size)
        seed = self._new_seed()
        if opponent_id == self._bot_user_id:
            wild = [{"pokemon_id": species, "level": member["level"], "shiny": False, "ivs": {}}
                    for species, member in zip(bot_entry(seed, len(entry)), entry)]
            return _Match(challenger_id, opponent_id, self._combatants(entry, wild), seed, practice=True,
                          pokemon=(entry[0]["pokemon_id"], wild[0]["pokemon_id"]), size=size, notes=notes)
        opponent = self._remote.party(opponent_id)
        if opponent is None:
            return None
        theirs = entry_rules.lineup(opponent.party)
        rival = theirs.fighters[:size]
        return _Match(challenger_id, opponent_id, self._combatants(entry, rival), seed, practice=False,
                      pokemon=(entry[0]["pokemon_id"], rival[0]["pokemon_id"]), size=size,
                      notes=notes + theirs.notes(f"<@{opponent_id}>", size))

    def _result(self, match: _Match) -> Reply:
        result = simulate(match.sides, match.seed)
        rematch = f"{match.challenger_id}:{match.opponent_id}:{match.size}"
        if not match.practice:
            winner_id, loser_id = (
                (match.challenger_id, match.opponent_id) if result.winner == 0 else (match.opponent_id, match.challenger_id)
            )
            self._store.record_battle(
                match.challenger_id, match.opponent_id, winner_id, match.seed, pokemon=match.pokemon, turns=result.turns
            )
            rematch += f":{loser_id}"
        trainers = (f"<@{match.challenger_id}>", self._label(match.opponent_id))
        summary = battle_header(trainers, match.sides, result, match.practice)
        return Reply(
            summary,
            in_channel=True,
            summary=summary,
            card=replace(battle_card(trainers, match.sides, result, match.practice), rules=match.notes),
            rematch=rematch,
        )

    def _label(self, user_id: str | None) -> str:
        return f"<@{user_id}>" if user_id else "YPoke"

    def _combatants(
        self, challenger: list[dict], opponent: list[dict]
    ) -> tuple[tuple[Combatant, ...], tuple[Combatant, ...]]:
        first, second = rental_levels(challenger, opponent)
        with ThreadPoolExecutor(max_workers=len(first) + len(second)) as pool:
            combatants = tuple(pool.map(partial(combatant, self._pokeapi), [*first, *second]))
        return combatants[:len(first)], combatants[len(first):]


def rental_levels(challenger: list[dict], opponent: list[dict]) -> tuple[list[dict], list[dict]]:
    """A rental takes the other side's lead level (the battle cap applies after); two rentals keep their own."""
    if challenger[0].get("rental") and not opponent[0].get("rental"):
        return [{**member, "level": opponent[0]["level"]} for member in challenger], opponent
    if opponent[0].get("rental") and not challenger[0].get("rental"):
        return challenger, [{**member, "level": challenger[0]["level"]} for member in opponent]
    return challenger, opponent


def parse_mention(text: str, bot_user_id: str | None) -> tuple[str | None, str]:
    """Return the slash command an `@YPoke …` message asks for, and its text without the bot's own mentions."""
    rest = _MENTION.sub(lambda match: "" if match.group(1) == bot_user_id else match.group(0), text)
    command = next((MENTION_WORDS[word] for word in rest.lower().split() if word in MENTION_WORDS), None)
    return command, rest.strip()


def battle_size(text: str) -> int:
    """The lineup size the battle text asks for: a word `1`–`6` or `N:N`, `풀` for 6; else 1."""
    for word in _MENTION.sub(" ", text).split():
        if word == FULL_ENTRY_WORD:
            return MAX_PARTY_SIZE
        if size := _SIZE_WORD.fullmatch(word):
            return int(size.group(1))
    return 1


def reply_thread_ts(event: dict) -> str:
    """Answer inside the mention's thread; a top-level mention starts one."""
    return event.get("thread_ts") or event["ts"]


def bot_entry(seed: int, count: int) -> list[int]:
    return random.Random(seed).sample(range(1, MAX_SPECIES_ID + 1), count)


def week_start(now: datetime) -> datetime:
    """Monday 00:00 KST of the week containing `now`, in UTC."""
    local = now.astimezone(KST)
    monday = (local - timedelta(days=local.weekday())).replace(hour=0, minute=0, second=0, microsecond=0)
    return monday.astimezone(UTC)


def _win_rate(record: Record) -> float:
    return record.wins / (record.wins + record.losses)


def command_echo(user_id: str, command: str, text: str) -> str:
    """Who ran which command: the command and its text in code, user mentions outside it so they stay mentions."""
    parts = [f"`{command}`"]
    for chunk in _MENTION_SPLIT.split(text[:ECHO_ARG_LIMIT]):
        mention = _MENTION.fullmatch(chunk)
        if mention:
            parts.append(f"<@{mention.group(1)}>")
            continue
        plain = re.sub(r"[`<>]", "", chunk).strip()
        if plain:
            parts.append(f"`{plain}`")
    return f"<@{user_id}> 님이 {' '.join(parts)} 을(를) 썼어요"


def _echoed(reply: Reply, echo: str | None) -> Reply:
    return replace(reply, echo=echo) if echo and (reply.in_channel or reply.public) else reply


def fallback_text(reply: Reply) -> str:
    """Notification text of a visible battle result."""
    return "\n".join(line for line in (reply.echo, reply.summary) if line)


def result_blocks(reply: Reply) -> list[dict]:
    """The result card: echo and tags, the header with the winner's sprite, both lineups side by side and the
    rematch button. The turn log goes in the card's thread (`log_messages`)."""
    card = reply.card
    blocks: list[dict] = []
    context = [line for line in (reply.echo, card.note, PRACTICE_NOTE if card.practice else None, *card.rules) if line]
    if context:
        blocks.append(kit.context(*context))
    blocks.append(kit.section(fit("\n".join([f"*{card.title}*", card.detail, *card.highlights]), SECTION_TEXT_LIMIT),
                              accessory=kit.image(*card.sprite) if card.sprite else None))
    blocks.append(kit.section(fields=[fit(column, FIELD_TEXT_LIMIT) for column in card.columns]))
    blocks.append(kit.actions([kit.button(REMATCH_LABEL, REMATCH_ACTION_ID, reply.rematch)]))
    return blocks


@dataclass(frozen=True)
class LogMessage:
    """One thread reply of the turn log. `plain` is the same message with every picture as a small-sprite line, for
    when Slack refuses `blocks`; `drawn` are the matchups shown as pictures."""

    text: str
    blocks: list[dict]
    plain: list[dict]
    drawn: tuple[Matchup, ...]


def log_messages(reply: Reply, pictures: Mapping[Matchup, dict] | None = None) -> list[LogMessage]:
    """The turn log in order, split into messages of at most `LOG_BLOCK_LIMIT` blocks: each turn is a full-width
    section, and a changed matchup is drawn above it with its picture from `pictures` (else a small-sprite line).
    A picture always opens the same message as the turn below it."""
    card = reply.card
    pictures = pictures or {}
    units: list[tuple[list[dict], list[dict], tuple[Matchup, ...]]] = []
    for index, entry in enumerate(card.log):
        turn = kit.section(fit(entry, SECTION_TEXT_LIMIT))
        matchup = card.log_matchups[index] if index < len(card.log_matchups) else None
        if matchup is None:
            units.append(([turn], [turn], ()))
            continue
        line = matchup_line(matchup)
        picture = pictures.get(matchup)
        units.append(([picture or line, turn], [line, turn], (matchup,) if picture else ()))
    chunks: list[tuple[list[dict], list[dict], tuple[Matchup, ...]]] = []
    for blocks, plain, drawn in units:
        if not chunks or len(chunks[-1][0]) + len(blocks) > LOG_BLOCK_LIMIT:
            chunks.append(([], [], ()))
        chunks[-1] = (chunks[-1][0] + blocks, chunks[-1][1] + plain, chunks[-1][2] + drawn)
    return [
        LogMessage(f"{LOG_TEXT} {number}/{len(chunks)}" if len(chunks) > 1 else LOG_TEXT, blocks, plain, drawn)
        for number, (blocks, plain, drawn) in enumerate(chunks, start=1)
    ]


def matchup_line(matchup: Matchup) -> dict:
    """A matchup without its picture: both small sprites around the names."""
    return kit.context(kit.image(matchup.left.url, matchup.left.name), matchup.caption,
                       kit.image(matchup.right.url, matchup.right.name))


def message_blocks(reply: Reply, visible: bool) -> list[dict] | None:
    """Blocks of a plain reply: the lead (with the echo line when `visible`) and thumbnail, then the field grid."""
    if reply.blocks:
        return list(reply.blocks)
    if not reply.fields:
        text = "\n".join(filter(None, (reply.echo, reply.text))) if visible else reply.text
        return image_blocks(text, reply.image_url)
    lead = "\n".join(filter(None, (reply.echo if visible else None, reply.lead)))
    blocks = image_blocks(lead, reply.image_url) or [kit.section(fit(lead, SECTION_TEXT_LIMIT))]
    blocks.append(kit.section(fields=reply.fields))
    return blocks


def image_blocks(text: str, image_url: str | None) -> list[dict] | None:
    """`text` with a thumbnail beside it, or None when there is no image and the plain text is enough."""
    if image_url is None:
        return None
    return [kit.section(fit(text, SECTION_TEXT_LIMIT), accessory=kit.image(image_url, "대표 포켓몬"))]


def fit(text: str, limit: int) -> str:
    return text if len(text) <= limit else f"{text[:limit - 1]}…"
