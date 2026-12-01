import re
import secrets
from pathlib import Path
from secrets import randbits as real_randbits

SOURCE = Path(__file__).resolve().parent.parent / "ypoke"
ENTROPY = re.compile(r"\b(from (secrets|random) import\b|secrets\.(randbits|randbelow|choice)\s*\(|random\.Random\(\s*\)"
                     r"|random\.(random|randint|randrange|choice|choices|sample|shuffle|uniform|getrandbits)\s*\()")
INJECTED_SEED = re.compile(r"new_seed: Callable\[\[\], int\] = lambda: secrets\.randbits\(31\)")


def unseeded_draws(root: Path) -> list[str]:
    draws = []
    for path in sorted(root.rglob("*.py")):
        for number, line in enumerate(path.read_text().splitlines(), 1):
            if ENTROPY.search(line) and not INJECTED_SEED.search(line):
                draws.append(f"{path.relative_to(root)}:{number}: {line.strip()}")
    return draws


def test_the_bot_draws_random_seeds_only_through_an_injected_new_seed():
    assert unseeded_draws(SOURCE) == []


def test_the_scan_finds_each_unseeded_spelling_and_lets_the_injected_default_through(tmp_path):
    source = tmp_path / "draws.py"
    source.write_text("a = secrets.randbits(31)\nb = random.random()\nc = random.Random()\nd = random.choice(xs)\n"
                      "e = secrets.randbelow(9)\nf = random.Random(seed)\ng = rng.choice(xs)\n"
                      "def h(new_seed: Callable[[], int] = lambda: secrets.randbits(31)): ...\n"
                      "from secrets import randbits\n")

    assert [draw.split(":")[1] for draw in unseeded_draws(tmp_path)] == ["1", "2", "3", "4", "5", "9"]


def test_every_bot_test_runs_with_secrets_randbits_pinned():
    assert secrets.randbits is not real_randbits
    assert secrets.randbits(31) == secrets.randbits(31)
