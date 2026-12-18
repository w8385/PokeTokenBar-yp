import fnmatch
import importlib.util
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
UI = "Sources/PokeTokenBar/UI"
GIT_ENV = {"GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@example.com", "GIT_COMMITTER_NAME": "t",
           "GIT_COMMITTER_EMAIL": "t@example.com", "GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_SYSTEM": os.devnull}
README = {"README.md": "assets/screenshot-shop.png", "README.ko.md": "assets/screenshot-shop-ko.png",
          "README.ja.md": "assets/screenshot-shop-ja.png"}


class ReleaseAssetGateTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.repo = Path(temp.name)
        self.env = {k: v for k, v in os.environ.items() if not k.startswith(("PTB_", "GIT_"))} | GIT_ENV
        scripts = self.repo / "scripts"
        scripts.mkdir()
        for name in ("release-asset-gate.py", "fork-release.sh", "png-diff.py"):
            shutil.copy(ROOT / "scripts" / name, scripts / name)
        self.git("init", "-q", "-b", "main")
        for readme, image in README.items():
            self.write(readme, f'<img src="{image}">\n')
        self.write(f"{UI}/ShopView.swift", "struct ShopView {}\n")
        self.write(f"{UI}/Design/Palette.swift", "enum Palette {}\n")
        self.draw("screenshot-shop", "v1")
        self.commit("feat(shop): add the shop")
        self.git("tag", "v1.0.0")

    def test_ui_feat_without_a_new_readme_image_stops_with_exit_2(self):
        self.write(f"{UI}/ShopView.swift", "struct ShopView { let eggs = 3 }\n")
        self.draw("screenshot-shop", "v2")
        self.commit("feat(shop): sell eggs")
        self.assertEqual(self.gate().returncode, 2)

    def test_ui_feat_with_a_new_image_in_every_readme_passes(self):
        self.write(f"{UI}/ShopView.swift", "struct ShopView { let eggs = 3 }\n")
        self.draw("screenshot-shop", "v2")
        self.draw("screenshot-eggs", "v1")
        self.show_in_readmes("screenshot-eggs")
        self.commit("feat(shop): sell eggs")
        result = self.gate()
        self.assertEqual(result.returncode, 0, result.stdout)

    def test_a_new_image_missing_from_one_readme_does_not_count(self):
        self.write(f"{UI}/ShopView.swift", "struct ShopView { let eggs = 3 }\n")
        self.draw("screenshot-shop", "v2")
        self.draw("screenshot-eggs", "v1")
        self.show_in_readmes("screenshot-eggs", skip="README.ja.md")
        self.commit("feat(shop): sell eggs")
        self.assertEqual(self.gate().returncode, 2)

    def test_an_app_resource_under_assets_is_not_a_readme_image(self):
        self.write(f"{UI}/ShopView.swift", "struct ShopView { let eggs = 3 }\n")
        self.draw("screenshot-shop", "v2")
        self.write("assets/trainers/kanto-1.png", "sprite")
        self.commit("feat(shop): sell eggs")
        self.assertEqual(self.gate().returncode, 2)

    def test_a_changed_screen_needs_every_language_variant_redrawn(self):
        self.write(f"{UI}/ShopView.swift", "struct ShopView { let price = 2 }\n")
        self.write("assets/screenshot-shop.png", "v2")
        self.commit("fix(shop): price")
        result = self.gate()
        self.assertEqual(result.returncode, 1)
        self.assertIn("ShopView.swift", result.stdout)
        self.draw("screenshot-shop", "v3")
        self.commit("docs: redraw the shop")
        self.assertEqual(self.gate().returncode, 0)

    def test_an_unchanged_image_with_a_changed_source_fails_when_the_fresh_render_differs(self):
        self.write(f"{UI}/ShopView.swift", "struct ShopView { let price = 2 }\n")
        self.commit("fix(shop): price")
        fresh = self.render("fresh", "v2")
        result = self.gate(PTB_README_FRESH_DIR=fresh)
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("differs from the fresh render", result.stdout)

    def test_a_fresh_render_identical_to_every_committed_variant_clears_the_screen(self):
        self.write(f"{UI}/ShopView.swift", "struct ShopView { let price = 2 }\n")
        self.commit("refactor(shop): price")
        result = self.gate(PTB_README_FRESH_DIR=self.render("fresh", "v1"))
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn("screenshot-shop matches a fresh render", result.stdout)

    def test_differences_only_where_two_fresh_renders_disagree_are_noise(self):
        self.write(f"{UI}/ShopView.swift", "struct ShopView { let price = 2 }\n")
        self.commit("refactor(shop): price")
        fresh = self.render("fresh", "v1", clock=(200, 0, 0, 255))
        second = self.render("second", "v1", clock=(0, 200, 0, 255))
        self.assertEqual(self.gate(PTB_README_FRESH_DIR=fresh).returncode, 1)
        result = self.gate(PTB_README_FRESH_DIR=fresh, PTB_README_NOISE_DIR=second)
        self.assertEqual(result.returncode, 0, result.stdout)

    def test_no_fresh_render_or_a_missing_variant_still_fails(self):
        self.write(f"{UI}/ShopView.swift", "struct ShopView { let price = 2 }\n")
        self.commit("refactor(shop): price")
        result = self.gate()
        self.assertEqual(result.returncode, 1)
        self.assertIn("No fresh render", result.stdout)
        fresh = self.render("fresh", "v1")
        (Path(fresh) / "screenshot-shop-ja.png").unlink()
        result = self.gate(PTB_README_FRESH_DIR=fresh)
        self.assertEqual(result.returncode, 1)
        self.assertIn("screenshot-shop-ja.png missing from the fresh render", result.stdout)

    def test_one_matching_family_does_not_clear_a_sibling_family_that_differs(self):
        self.draw_pet_panel()
        result = self.gate(PTB_README_FRESH_DIR=self.render(
            "fresh", {"screenshot-floating-friends": "v1", "screenshot-pet-interactions": "bubble"}))
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("redraw assets/screenshot-pet-interactions{,-ko,-ja}", result.stdout)
        self.assertIn("differs from the fresh render", result.stdout)
        self.assertNotIn("assets/screenshot-floating-friends{", result.stdout)

    def test_a_screen_clears_when_every_png_family_matches_and_gif_only_families_are_skipped(self):
        self.draw_pet_panel()
        result = self.gate(PTB_README_FRESH_DIR=self.render(
            "fresh", {"screenshot-floating-friends": "v1", "screenshot-pet-interactions": "v1"}))
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn("screenshot-floating-friends matches a fresh render", result.stdout)
        self.assertIn("screenshot-pet-interactions matches a fresh render", result.stdout)

    def test_a_redrawn_family_and_a_matching_sibling_clear_the_screen_together(self):
        self.draw_pet_panel()
        self.draw("screenshot-pet-interactions", "v2")
        self.commit("docs: redraw the pet interactions")
        result = self.gate(PTB_README_FRESH_DIR=self.render("fresh", {"screenshot-floating-friends": "v1"}))
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn("assets/screenshot-pet-interactions redrawn", result.stdout)

    def test_redrawing_another_screen_does_not_cover_a_mapped_one(self):
        self.write(f"{UI}/ShopView.swift", "struct ShopView { let price = 2 }\n")
        self.draw("screenshot-bag", "v1")
        self.commit("fix(shop): price")
        self.assertEqual(self.gate().returncode, 1)

    def test_an_unmapped_ui_file_needs_some_readme_image_changed(self):
        self.write(f"{UI}/Design/Palette.swift", "enum Palette { static let a = 1 }\n")
        self.commit("refactor: palette")
        self.assertEqual(self.gate().returncode, 1)

    def test_a_screen_no_readme_image_draws_needs_no_redraw(self):
        self.write(f"{UI}/TradeOfferView.swift", "struct TradeOfferView {}\n")
        self.commit("fix(trade): offer view")
        self.assertEqual(self.gate().returncode, 0)

    def test_a_feat_that_only_loosens_access_control_needs_no_new_image(self):
        self.base_with("TradeOfferView.swift", "struct TradeOfferView {\n    private static var deviceName = \"x\"\n"
                                               "    private(set) var appVersion = 1\n}\n")
        self.write(f"{UI}/TradeOfferView.swift", "struct TradeOfferView {\n    static var deviceName = \"x\"\n"
                                                 "    fileprivate(set)   var appVersion = 1\n}\n")
        self.commit("feat(settings): expose the device name")
        result = self.gate()
        self.assertEqual(result.returncode, 0, result.stdout)

    def test_an_access_change_next_to_one_real_line_still_needs_a_new_image(self):
        self.base_with("TradeOfferView.swift", "struct TradeOfferView {\n    private static var deviceName = \"x\"\n}\n")
        self.write(f"{UI}/TradeOfferView.swift", "struct TradeOfferView {\n    static var deviceName = \"y\"\n}\n")
        self.commit("feat(settings): expose the device name")
        self.assertEqual(self.gate().returncode, 2)

    def test_a_feat_that_adds_a_line_under_ui_still_needs_a_new_image(self):
        self.base_with("TradeOfferView.swift", "struct TradeOfferView {\n    static var deviceName = \"x\"\n}\n")
        self.write(f"{UI}/TradeOfferView.swift", "struct TradeOfferView {\n    static var deviceName = \"x\"\n"
                                                 "    static var appVersion = 1\n}\n")
        self.commit("feat(settings): show the version")
        self.assertEqual(self.gate().returncode, 2)

    def test_a_feat_with_one_access_only_file_and_one_real_file_still_needs_a_new_image(self):
        self.base_with("TradeOfferView.swift", "struct TradeOfferView {\n    private static var deviceName = \"x\"\n}\n")
        self.write(f"{UI}/TradeOfferView.swift", "struct TradeOfferView {\n    static var deviceName = \"x\"\n}\n")
        self.write(f"{UI}/Design/Palette.swift", "enum Palette { static let a = 1 }\n")
        self.commit("feat(settings): expose the device name")
        self.assertEqual(self.gate().returncode, 2)

    def test_a_feat_that_only_renames_a_ui_file_still_needs_a_new_image(self):
        self.base_with("TradeOfferView.swift", "struct TradeOfferView {}\n")
        self.git("mv", f"{UI}/TradeOfferView.swift", f"{UI}/TradeCard.swift")
        self.commit("feat(trade): rename the offer view")
        self.assertEqual(self.gate().returncode, 2)

    def test_a_feat_that_only_reindents_a_line_still_needs_a_new_image(self):
        self.base_with("TradeOfferView.swift", "struct TradeOfferView {\n    let title = 1\n}\n")
        self.write(f"{UI}/TradeOfferView.swift", "struct TradeOfferView {\n        let title = 1\n}\n")
        self.commit("feat(trade): reindent the title")
        self.assertEqual(self.gate().returncode, 2)

    def test_removing_the_word_private_from_a_string_literal_is_a_real_change(self):
        self.base_with("TradeOfferView.swift", "struct TradeOfferView {\n    let title = \"private static var\"\n}\n")
        self.write(f"{UI}/TradeOfferView.swift", "struct TradeOfferView {\n    let title = \"static var\"\n}\n")
        self.commit("feat(trade): rename the title")
        self.assertEqual(self.gate().returncode, 2)

    def test_fork_release_stops_before_building_when_the_gate_fails(self):
        self.write(f"{UI}/ShopView.swift", "struct ShopView { let eggs = 3 }\n")
        self.commit("feat(shop): sell eggs")
        result = self.fork_release()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("asset gate failed", result.stderr)
        self.assertFalse((self.repo / "build-reached").exists())

    def test_fork_release_check_only_runs_the_gate_against_the_given_base(self):
        self.write(f"{UI}/ShopView.swift", "struct ShopView { let eggs = 3 }\n")
        self.commit("feat(shop): sell eggs")
        failed = self.run_script("--check-only", "v1.0.0")
        self.assertNotEqual(failed.returncode, 0)
        self.draw("screenshot-shop", "v2")
        self.draw("screenshot-eggs", "v1")
        self.show_in_readmes("screenshot-eggs")
        self.commit("docs: draw the egg shelf")
        passed = self.run_script("--check-only", "v1.0.0")
        self.assertEqual(passed.returncode, 0, passed.stdout + passed.stderr)

    def test_fork_release_skip_flag_reaches_the_build_and_lands_in_the_notes(self):
        self.write(f"{UI}/ShopView.swift", "struct ShopView { let eggs = 3 }\n")
        self.commit("feat(shop): sell eggs")
        result = self.fork_release(PTB_ASSET_GATE_SKIP="screens reviewed by the integrator")
        self.assertTrue((self.repo / "build-reached").exists(), result.stdout + result.stderr)
        notes = (self.repo / "build/release-notes-v1.1.0.md").read_text()
        self.assertIn("README asset gate skipped: screens reviewed by the integrator", notes)

    def fork_release(self, **env):
        (self.repo / "notes.md").write_text("## New\n")
        stubs = self.repo / "stubs"
        stubs.mkdir()
        self.stub(stubs / "gh", "echo v1.0.0")
        for name in ("sign-with-key.sh", "xcode-pin.sh"):
            self.stub(self.repo / "scripts" / name, "exit 0")
        self.stub(self.repo / "scripts/build-app.sh", "touch build-reached; exit 7")
        return self.run_script("v1.1.0", "notes.md", PATH=f"{stubs}{os.pathsep}{self.env['PATH']}", **env)

    def run_script(self, *args, **env):
        return subprocess.run(["bash", "scripts/fork-release.sh", *args], cwd=self.repo, env=self.env | env,
                              capture_output=True, text=True)

    def gate(self, **env):
        return subprocess.run(["python3", "scripts/release-asset-gate.py", "v1.0.0"], cwd=self.repo,
                              env=self.env | env, capture_output=True, text=True)

    def draw_pet_panel(self):
        self.draw("screenshot-floating-friends", "v1")
        self.draw("screenshot-pet-interactions", "v1")
        self.write("assets/floating-pet.gif", "gif")
        self.commit("docs: draw the floating pet")
        self.git("tag", "-f", "v1.0.0")
        self.write(f"{UI}/FloatingPetPanel.swift", "struct FloatingPetPanel { let bubble = true }\n")
        self.commit("fix(pet): speech bubble")

    def base_with(self, ui_file, text):
        self.write(f"{UI}/{ui_file}", text)
        self.commit("chore: seed the file")
        self.git("tag", "-f", "v1.0.0")

    def render(self, name, content, clock=None):
        renders = tempfile.TemporaryDirectory()
        self.addCleanup(renders.cleanup)
        out = Path(renders.name) / name
        families = content if isinstance(content, dict) else {"screenshot-shop": content}
        for family, drawn in families.items():
            for suffix in ("", "-ko", "-ja"):
                png(out / f"{family}{suffix}.png", drawn, clock)
        return str(out)

    def stub(self, path, body):
        path.write_text(f"#!/bin/sh\n{body}\n")
        path.chmod(0o755)

    def draw(self, family, content):
        for suffix in ("", "-ko", "-ja"):
            png(self.repo / f"assets/{family}{suffix}.png", content)

    def show_in_readmes(self, family, skip=None):
        for readme, suffix in (("README.md", ""), ("README.ko.md", "-ko"), ("README.ja.md", "-ja")):
            if readme != skip:
                path = self.repo / readme
                path.write_text(path.read_text() + f'<img src="assets/{family}{suffix}.png">\n')

    def write(self, relative, text):
        path = self.repo / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)

    def commit(self, message):
        self.git("add", "-A")
        self.git("commit", "-q", "-m", message)

    def git(self, *args):
        subprocess.run(["git", *args], cwd=self.repo, env=self.env, check=True, capture_output=True)


def png(path, content, clock=None):
    from PIL import Image
    path.parent.mkdir(parents=True, exist_ok=True)
    shade = sum(content.encode()) % 256
    image = Image.new("RGBA", (40, 20), (shade, 255 - shade, 128, 255))
    if clock:
        image.paste(Image.new("RGBA", (6, 4), clock), (30, 14))
    image.save(path)


class ScreenMapTests(unittest.TestCase):
    def setUp(self):
        spec = importlib.util.spec_from_file_location("release_asset_gate", ROOT / "scripts/release-asset-gate.py")
        self.gate = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(self.gate)

    def test_every_screen_glob_matches_a_ui_file(self):
        ui_files = [p.relative_to(ROOT / UI).as_posix() for p in (ROOT / UI).rglob("*.swift")]
        for pattern, _ in self.gate.SCREENS:
            self.assertTrue(any(fnmatch.fnmatchcase(f, pattern) for f in ui_files), pattern)

    def test_every_mapped_family_has_an_image(self):
        images = {self.gate.family_of(p.relative_to(ROOT).as_posix()) for p in (ROOT / "assets").iterdir()
                  if self.gate.README_IMAGE_RE.match(p.relative_to(ROOT).as_posix())}
        for pattern, families in self.gate.SCREENS:
            for family in families:
                self.assertIn(family, images, pattern)

    def test_every_drawn_screen_maps_a_png_family(self):
        images = [p.relative_to(ROOT).as_posix() for p in (ROOT / "assets").iterdir()]
        for pattern, families in self.gate.SCREENS:
            if families:
                self.assertTrue(any(self.gate.has_png(f, images) for f in families), pattern)


if __name__ == "__main__":
    unittest.main()
