import importlib.util
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TESTS = ROOT / "Tests/PokeTokenBarTests"


class ReadmeRenderCoverageTests(unittest.TestCase):
    def setUp(self):
        spec = importlib.util.spec_from_file_location("release_asset_gate", ROOT / "scripts/release-asset-gate.py")
        self.gate = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(self.gate)

    def test_the_readme_render_writes_every_png_family_the_gate_maps(self):
        sources = "\n".join(path.read_text() for path in render_sources(readme_render_classes()))
        missing = [family for family in self.mapped_png_families() if not writes(sources, family)]
        self.assertEqual(missing, [], "no test in the README render (scripts/ui-shots.sh, PTB_README_SHOT_DIR) "
                                      "writes these families, so the asset gate can never match them to a fresh render")

    def test_the_scan_misses_a_family_no_render_source_names(self):
        self.assertTrue(writes('shot(page, "screenshot-shop\\(suffix)", in: dir)', "screenshot-shop"))
        self.assertTrue(writes('appendingPathComponent("screenshot-pet-xp\\(suffix).png")', "screenshot-pet-xp"))
        self.assertTrue(writes('shot(home, "screenshot-home", in: dir)', "screenshot-home"))
        self.assertFalse(writes('shot(page, "screenshot-shop-search\\(suffix)", in: dir)', "screenshot-shop"))
        self.assertFalse(writes("// screenshot-growth-mode", "screenshot-growth-mode"))

    def mapped_png_families(self):
        images = [p.relative_to(ROOT).as_posix() for p in (ROOT / "assets").iterdir()]
        families = sorted({family for _, mapped in self.gate.SCREENS for family in mapped})
        return [f for f in families if self.gate.has_png(f, images)]


def readme_render_classes():
    text = (ROOT / "scripts/ui-shots.sh").read_text()
    match = re.search(r'"PTB_README_SHOT_DIR:([^"]+)"', text)
    if not match:
        raise AssertionError("scripts/ui-shots.sh has no PTB_README_SHOT_DIR suite")
    return match.group(1).split("|")


def render_sources(classes):
    declares = re.compile(r"^(?:@MainActor )?(?:final )?(?:class|extension) (" + "|".join(classes) + r")\b", re.M)
    files = [path for path in sorted(TESTS.glob("*.swift")) if declares.search(path.read_text())]
    found = {m.group(1) for path in files for m in declares.finditer(path.read_text())}
    if found != set(classes):
        raise AssertionError(f"README render classes without a source file: {sorted(set(classes) - found)}")
    return files


def writes(source, family):
    return re.search('"' + re.escape(family) + r'(\\\(suffix\)(\.png)?"|\.png"|")', source) is not None


if __name__ == "__main__":
    unittest.main()
