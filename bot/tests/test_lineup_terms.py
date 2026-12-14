"""The bot names the battle lineup like the app (대결 엔트리 · battle lineup · 対戦エントリー), never the party word."""

import ast
import json
import re
from pathlib import Path

import pytest

import ypoke
from ypoke.gym_battle import GHOST_LINE

BOT_DIR = Path(ypoke.__file__).parent.parent
PARTY_WORD = re.compile(r"파티|라인업|パーティ|\bpart(y|ies)\b", re.IGNORECASE)
COMMAND_WORD = re.compile(r"/파티|(@YPoke|\{UMBRELLA_COMMAND\}) 파티")


@pytest.mark.parametrize("path", sorted((BOT_DIR / "ypoke").rglob("*.py")), ids=lambda path: path.name)
def test_bot_texts_never_call_the_lineup_a_party(path):
    hits = [f"{path.name}:{line} {text[:80]!r}" for line, text in user_facing_texts(path.read_text()) if party_words(text)]
    assert hits == []


def test_ghost_line_names_the_battle_lineup_in_every_language():
    assert {language: party_words(line) for language, line in GHOST_LINE.items()} == dict.fromkeys(GHOST_LINE, [])


def test_slash_command_descriptions_never_call_the_lineup_a_party():
    manifest = json.loads((BOT_DIR / "deploy/slack-manifest.json").read_text())
    commands = manifest["features"]["slash_commands"]
    assert [command["command"] for command in commands if party_words(command["description"])] == []


def test_the_scan_catches_the_party_word_and_spares_the_command():
    assert party_words("*내 대결 파티* (2마리)") == ["파티"]
    assert party_words("A coworker's last uploaded party.") == ["party"]
    assert party_words("同僚が最後にアップロードしたパーティです。") == ["パーティ"]
    assert party_words("`/파티`를 다시 열어 주세요. `@YPoke 파티`도 돼요.") == []


def user_facing_texts(source: str) -> list[tuple[int, str]]:
    tree = ast.parse(source)
    docstrings = {id(body[0].value) for node in ast.walk(tree)
                  if isinstance(node, (ast.Module, ast.ClassDef, ast.FunctionDef, ast.AsyncFunctionDef))
                  and (body := node.body) and isinstance(body[0], ast.Expr)}
    formatted_parts = {id(part) for node in ast.walk(tree) if isinstance(node, ast.JoinedStr) for part in node.values}
    texts = []
    for node in ast.walk(tree):
        if isinstance(node, ast.JoinedStr):
            texts.append((node.lineno, "".join(map(literal_text, node.values))))
        elif isinstance(node, ast.Constant) and id(node) not in docstrings and id(node) not in formatted_parts:
            texts.append((node.lineno, literal_text(node)))
    return [(line, text) for line, text in texts if re.search(r"[가-힣ぁ-ヿ]", text)]


def literal_text(node: ast.expr) -> str:
    if isinstance(node, ast.Constant):
        return node.value if isinstance(node.value, str) else ""
    value = node.value if isinstance(node, ast.FormattedValue) else node
    return "{" + value.id + "}" if isinstance(value, ast.Name) else "{}"


def party_words(text: str) -> list[str]:
    return [match.group(0) for match in PARTY_WORD.finditer(COMMAND_WORD.sub("", text))]
