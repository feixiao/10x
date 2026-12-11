#!/usr/bin/env python3
"""Tests for per-language solo-starter installation via scripts/bootstrap-starter.sh."""

import os
import stat
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
BOOTSTRAP = REPO_ROOT / "scripts" / "bootstrap-starter.sh"
TEMPLATE_SCRIPTS = [
    REPO_ROOT / "templates" / "solo-starter" / "scripts" / "post-edit-check.sh",
    REPO_ROOT / "templates" / "solo-starter" / "scripts" / "verify-changed.sh",
    REPO_ROOT / "templates" / "solo-starter" / "scripts" / "init-hooks.sh",
]


def run_bootstrap(cwd: Path, *args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["bash", str(BOOTSTRAP), *args],
        cwd=cwd,
        text=True,
        capture_output=True,
    )


def init_git_repo(path: Path) -> None:
    subprocess.run(["git", "init", "-q"], cwd=path, check=True)


def read_text(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def assert_no_markers(tc: unittest.TestCase, repo: Path) -> None:
    for rel in [
        "AGENTS.md",
        "scripts/post-edit-check.sh",
        "scripts/verify-changed.sh",
        ".agents/skills/trace/SKILL.md",
        ".agents/skills/spec-change/SKILL.md",
        ".agents/skills/verify-diff/SKILL.md",
    ]:
        content = read_text(repo / rel)
        tc.assertNotIn("@lang:", content, f"Leftover @lang marker in {rel}")
        tc.assertNotIn("@endlang", content, f"Leftover @endlang marker in {rel}")


def assert_valid_shell(tc: unittest.TestCase, *paths: Path) -> None:
    for path in paths:
        res = subprocess.run(["bash", "-n", str(path)], text=True, capture_output=True)
        tc.assertEqual(res.returncode, 0, f"bash -n failed for {path}: {res.stderr}")


class TestBootstrapStarterPerLanguage(unittest.TestCase):
    def test_template_and_bootstrap_shell_syntax(self) -> None:
        assert_valid_shell(self, BOOTSTRAP, *TEMPLATE_SCRIPTS)

    def test_auto_detect_go_trims_agents_scripts_and_skills(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            init_git_repo(repo)
            (repo / "go.mod").write_text("module example.com/demo\n", encoding="utf-8")

            res = run_bootstrap(repo)
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertIn("[detect] Languages: go", res.stdout)

            assert_no_markers(self, repo)
            assert_valid_shell(
                self,
                repo / "scripts" / "post-edit-check.sh",
                repo / "scripts" / "verify-changed.sh",
            )

            # Executable bits & hooks/symlink preserved
            for rel in ["scripts/post-edit-check.sh", "scripts/verify-changed.sh", ".githooks/pre-commit"]:
                mode = (repo / rel).stat().st_mode
                self.assertTrue(mode & stat.S_IXUSR, f"{rel} should be executable")
            self.assertTrue((repo / ".claude" / "skills").is_symlink())
            hooks_path = subprocess.check_output(
                ["git", "config", "core.hooksPath"], cwd=repo, text=True
            ).strip()
            self.assertEqual(hooks_path, ".githooks")

            agents = read_text(repo / "AGENTS.md")
            self.assertIn("go test -race", agents)
            self.assertNotIn("clang-format", agents)
            self.assertNotIn("cmake --build", agents)
            self.assertNotIn("cargo clippy", agents)
            self.assertNotIn("ruff check", agents)
            self.assertNotIn("tsc --noEmit", agents)
            post_edit = read_text(repo / "scripts" / "post-edit-check.sh")
            self.assertIn("*.go)", post_edit)
            self.assertNotIn("go vet", post_edit)
            self.assertNotIn("find_node_bin", post_edit)
            self.assertNotIn("find_py_bin", post_edit)
            self.assertNotIn("clang-format", post_edit)
            self.assertNotIn("clang-tidy", post_edit)
            self.assertNotIn("rustfmt", post_edit)
            self.assertNotIn("ruff format", post_edit)
            verify = read_text(repo / "scripts" / "verify-changed.sh")
            self.assertIn("go test -race", verify)
            self.assertNotIn("find_node_bin", verify)
            self.assertNotIn("cmake --build", verify)
            self.assertNotIn("cargo clippy", verify)
            self.assertNotIn("pytest", verify)

            trace = read_text(repo / ".agents" / "skills" / "trace" / "SKILL.md")
            self.assertIn("Go: goroutine ownership", trace)
            self.assertNotIn("AVFrame", trace)
            self.assertNotIn("asyncio.CancelledError", trace)
            self.assertNotIn("AbortController", trace)

            spec = read_text(repo / ".agents" / "skills" / "spec-change" / "SKILL.md")
            self.assertIn("Go: `go test -race", spec)
            self.assertNotIn("C/C++:", spec)
            self.assertNotIn("Python:", spec)
            self.assertNotIn("Frontend:", spec)

            vdiff = read_text(repo / ".agents" / "skills" / "verify-diff" / "SKILL.md")
            self.assertIn("t.Skip", vdiff)
            self.assertNotIn("GTEST_SKIP", vdiff)
            self.assertNotIn("pytest.mark.skip", vdiff)
            self.assertNotIn("eslint-disable", vdiff)
            self.assertNotIn("#[ignore]", vdiff)

    def test_auto_detect_monorepo_subdirs_and_ignores_vendor(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            init_git_repo(repo)
            (repo / "backend").mkdir()
            (repo / "backend" / "go.mod").write_text("module example.com/be\n", encoding="utf-8")
            (repo / "web").mkdir()
            (repo / "web" / "package.json").write_text("{}\n", encoding="utf-8")
            (repo / "web" / "tsconfig.json").write_text("{}\n", encoding="utf-8")
            # Decoy manifests inside ignored dirs must not trigger detection
            (repo / "node_modules" / "pkg").mkdir(parents=True)
            (repo / "node_modules" / "pkg" / "Cargo.toml").write_text("", encoding="utf-8")
            (repo / "vendor").mkdir()
            (repo / "vendor" / "pyproject.toml").write_text("", encoding="utf-8")

            res = run_bootstrap(repo)
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertIn("[detect] Languages: go,frontend", res.stdout)
            assert_no_markers(self, repo)

            post_edit = read_text(repo / "scripts" / "post-edit-check.sh")
            self.assertIn("find_node_bin", post_edit)
            self.assertIn("*.go)", post_edit)
            self.assertIn("*.ts|*.tsx", post_edit)
            self.assertNotIn("*.rs)", post_edit)
            self.assertNotIn("*.py)", post_edit)
            self.assertNotIn("*.cpp", post_edit)

    def test_explicit_lang_aliases_repeated_and_all(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            init_git_repo(repo)
            res = run_bootstrap(repo, "--lang=py,C++")
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertIn("[lang]   Languages: cpp,python", res.stdout)
            assert_no_markers(self, repo)
            assert_valid_shell(
                self,
                repo / "scripts" / "post-edit-check.sh",
                repo / "scripts" / "verify-changed.sh",
            )
            verify = read_text(repo / "scripts" / "verify-changed.sh")
            self.assertIn("cmake --build", verify)
            self.assertIn("pytest", verify)
            self.assertNotIn("go test -race", verify)
            self.assertNotIn("cargo clippy", verify)
            self.assertNotIn("find_node_bin", verify)

        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            init_git_repo(repo)
            res = run_bootstrap(repo, "--lang", "rs", "--lang", "ts")
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertIn("[lang]   Languages: rust,frontend", res.stdout)
            assert_no_markers(self, repo)
            assert_valid_shell(
                self,
                repo / "scripts" / "post-edit-check.sh",
                repo / "scripts" / "verify-changed.sh",
            )
            vdiff = read_text(repo / ".agents" / "skills" / "verify-diff" / "SKILL.md")
            self.assertIn("#[ignore]", vdiff)
            self.assertIn("eslint-disable", vdiff)
            self.assertNotIn("t.Skip", vdiff)
            self.assertNotIn("GTEST_SKIP", vdiff)
            self.assertNotIn("pytest.mark.skip", vdiff)

        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            init_git_repo(repo)
            res = run_bootstrap(repo, "--lang=all")
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertIn("[lang]   Languages: go,cpp,rust,python,frontend,android", res.stdout)
            assert_no_markers(self, repo)
            assert_valid_shell(
                self,
                repo / "scripts" / "post-edit-check.sh",
                repo / "scripts" / "verify-changed.sh",
            )

    def test_empty_repo_falls_back_to_all_languages(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            init_git_repo(repo)
            res = run_bootstrap(repo)
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertIn("No language manifest found; installing all languages", res.stdout)
            assert_no_markers(self, repo)
            assert_valid_shell(
                self,
                repo / "scripts" / "post-edit-check.sh",
                repo / "scripts" / "verify-changed.sh",
            )
            agents = read_text(repo / "AGENTS.md")
            for token in ["go test -race", "cmake --build", "cargo clippy", "ruff check", "tsc --noEmit", "testDebugUnitTest"]:
                self.assertIn(token, agents)

    def test_agents_md_specializations_gn_and_pnpm(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            init_git_repo(repo)
            (repo / "BUILD.gn").write_text("", encoding="utf-8")
            (repo / "package.json").write_text("{}\n", encoding="utf-8")
            (repo / "pnpm-lock.yaml").write_text("", encoding="utf-8")

            res = run_bootstrap(repo)
            self.assertEqual(res.returncode, 0, res.stderr)
            agents = read_text(repo / "AGENTS.md")
            self.assertIn("ninja -C out/Default", agents)
            self.assertNotIn("cmake --build build-asan", agents)
            self.assertIn("`pnpm lint` / `pnpm test`", agents)
            self.assertNotIn("tsc --noEmit", agents)

    def test_skip_existing_without_force_and_retrim_with_force(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            init_git_repo(repo)
            res1 = run_bootstrap(repo, "--lang=go")
            self.assertEqual(res1.returncode, 0, res1.stderr)

            custom_marker = "\n# custom user note\n"
            (repo / "AGENTS.md").write_text(read_text(repo / "AGENTS.md") + custom_marker, encoding="utf-8")

            # Without --force: existing files untouched
            res2 = run_bootstrap(repo, "--lang=python")
            self.assertEqual(res2.returncode, 0, res2.stderr)
            self.assertIn("[skip] AGENTS.md", res2.stdout)
            self.assertIn("# custom user note", read_text(repo / "AGENTS.md"))
            self.assertIn("*.go)", read_text(repo / "scripts" / "post-edit-check.sh"))

            # With --force: overwritten and trimmed to python
            res3 = run_bootstrap(repo, "--lang=python", "--force")
            self.assertEqual(res3.returncode, 0, res3.stderr)
            assert_no_markers(self, repo)
            self.assertNotIn("# custom user note", read_text(repo / "AGENTS.md"))
            self.assertIn("ruff check", read_text(repo / "AGENTS.md"))
            self.assertNotIn("go test -race", read_text(repo / "AGENTS.md"))
            self.assertIn("*.py)", read_text(repo / "scripts" / "post-edit-check.sh"))
            self.assertNotIn("*.go)", read_text(repo / "scripts" / "post-edit-check.sh"))

    def test_invalid_cli_args_fail_fast_without_side_effects(self) -> None:
        for bad_args in [
            ("--lang=java",),
            ("--lang",),
            ("--lang=",),
            ("--lang", "--force"),
            ("--unknown-flag",),
        ]:
            with tempfile.TemporaryDirectory() as tmp:
                repo = Path(tmp)
                res = run_bootstrap(repo, *bad_args)
                self.assertEqual(res.returncode, 2, f"Expected exit 2 for {bad_args}, got {res.returncode}")
                self.assertTrue(res.stderr.strip(), f"Expected error message on stderr for {bad_args}")
                self.assertEqual(list(repo.iterdir()), [], f"Should not create files on error for {bad_args}")

    def test_install_skill_bundles_self_contained_init_and_works_offline(self) -> None:
        with tempfile.TemporaryDirectory() as home_tmp, tempfile.TemporaryDirectory() as repo_tmp:
            fake_home = Path(home_tmp)
            env = {**os.environ, "HOME": str(fake_home)}

            res = subprocess.run(
                ["bash", str(BOOTSTRAP), "--install-skill", "--no-community"],
                cwd=fake_home,
                env=env,
                text=True,
                capture_output=True,
            )
            self.assertEqual(res.returncode, 0, res.stderr)

            skill_dir = fake_home / ".agents" / "skills" / "init-solo-starter"
            skill_md = skill_dir / "SKILL.md"
            bundled_bootstrap = skill_dir / "assets" / "scripts" / "bootstrap-starter.sh"
            bundled_tpl = skill_dir / "assets" / "templates" / "solo-starter"

            self.assertTrue(skill_md.is_file())
            self.assertNotIn("/Users/fx", read_text(skill_md))
            self.assertNotIn("/Users/fx", read_text(BOOTSTRAP))
            self.assertTrue(bundled_bootstrap.is_file())
            self.assertTrue(bundled_bootstrap.stat().st_mode & stat.S_IXUSR)
            self.assertTrue((bundled_tpl / "AGENTS.md").is_file())
            self.assertTrue((bundled_tpl / ".claude" / "skills").is_symlink())
            self.assertTrue((fake_home / ".claude" / "skills").is_symlink())

            # Initialize a brand-new Rust repo using ONLY the bundled skill script (offline, no 10x clone needed)
            repo = Path(repo_tmp)
            init_git_repo(repo)
            (repo / "Cargo.toml").write_text("[package]\nname = \"demo\"\n", encoding="utf-8")

            init_res = subprocess.run(
                ["bash", str(bundled_bootstrap)],
                cwd=repo,
                env=env,
                text=True,
                capture_output=True,
            )
            self.assertEqual(init_res.returncode, 0, init_res.stderr)
            self.assertIn("[detect] Languages: rust", init_res.stdout)
            self.assertNotIn("Downloading 10x templates", init_res.stderr)
            assert_no_markers(self, repo)
            assert_valid_shell(
                self,
                repo / "scripts" / "post-edit-check.sh",
                repo / "scripts" / "verify-changed.sh",
            )
            self.assertIn("cargo clippy", read_text(repo / "AGENTS.md"))
            self.assertNotIn("go test -race", read_text(repo / "AGENTS.md"))
            self.assertIn("*.rs)", read_text(repo / "scripts" / "post-edit-check.sh"))
            self.assertNotIn("*.go)", read_text(repo / "scripts" / "post-edit-check.sh"))

    def test_auto_detect_android_trims_specializes_and_scopes_gradle(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            init_git_repo(repo)
            (repo / "app" / "src" / "main" / "kotlin").mkdir(parents=True)
            (repo / "app" / "build.gradle.kts").write_text(
                'plugins { id("com.android.application") }\n', encoding="utf-8"
            )
            (repo / "app" / "src" / "main" / "AndroidManifest.xml").write_text(
                "<manifest/>\n", encoding="utf-8"
            )

            res = run_bootstrap(repo)
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertIn("[detect] Languages: android", res.stdout)
            assert_no_markers(self, repo)
            assert_valid_shell(
                self,
                repo / "scripts" / "post-edit-check.sh",
                repo / "scripts" / "verify-changed.sh",
            )

            agents = read_text(repo / "AGENTS.md")
            self.assertIn("./gradlew :app:testDebugUnitTest", agents)
            self.assertIn("./gradlew :app:lintDebug", agents)
            self.assertIn("Dispatchers.IO", agents)
            self.assertNotIn("go test -race", agents)
            self.assertNotIn("tsc --noEmit", agents)

            post_edit = read_text(repo / "scripts" / "post-edit-check.sh")
            self.assertIn("*.kt|*.kts)", post_edit)
            self.assertIn("ktlint", post_edit)
            self.assertNotIn("*.go)", post_edit)
            self.assertNotIn("find_node_bin", post_edit)

            verify = read_text(repo / "scripts" / "verify-changed.sh")
            self.assertIn("testDebugUnitTest", verify)
            self.assertNotIn("go test -race", verify)
            self.assertNotIn("find_node_bin", verify)

            vdiff = read_text(repo / ".agents" / "skills" / "verify-diff" / "SKILL.md")
            self.assertIn("@SuppressLint", vdiff)
            self.assertIn("GlobalScope", vdiff)
            self.assertNotIn("t.Skip", vdiff)
            self.assertNotIn("eslint-disable", vdiff)

            # Smoke-test generated verify-changed.sh module scoping with a stub ./gradlew
            log_file = repo / "gradlew.args"
            gradlew = repo / "gradlew"
            gradlew.write_text(
                f'#!/usr/bin/env bash\nprintf "%s\\n" "$*" > "{log_file}"\n',
                encoding="utf-8",
            )
            gradlew.chmod(0o755)
            (repo / "app" / "src" / "main" / "kotlin" / "Main.kt").write_text(
                "fun main() {}\n", encoding="utf-8"
            )
            subprocess.run(["git", "add", "app/src/main/kotlin/Main.kt"], cwd=repo, check=True)
            v_staged = subprocess.run(
                ["bash", "./scripts/verify-changed.sh", "--staged"],
                cwd=repo,
                text=True,
                capture_output=True,
            )
            self.assertEqual(v_staged.returncode, 0, v_staged.stderr)
            self.assertEqual(read_text(log_file).strip(), ":app:testDebugUnitTest")

            v_lint = subprocess.run(
                ["bash", "./scripts/verify-changed.sh", "--staged"],
                cwd=repo,
                env={**os.environ, "VERIFY_ANDROID_LINT": "1"},
                text=True,
                capture_output=True,
            )
            self.assertEqual(v_lint.returncode, 0, v_lint.stderr)
            self.assertEqual(read_text(log_file).strip(), ":app:testDebugUnitTest :app:lintDebug")

    def test_android_ndk_detection_alias_and_non_android_gradle_ignored(self) -> None:
        # Android + NDK C++
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            init_git_repo(repo)
            (repo / "app" / "src" / "main" / "cpp").mkdir(parents=True)
            (repo / "app" / "src" / "main" / "AndroidManifest.xml").write_text("<manifest/>\n", encoding="utf-8")
            (repo / "app" / "src" / "main" / "cpp" / "CMakeLists.txt").write_text("cmake_minimum_required(VERSION 3.22)\n", encoding="utf-8")
            res = run_bootstrap(repo)
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertIn("[detect] Languages: cpp,android", res.stdout)

        # Non-Android JVM Gradle must not be misclassified as Android
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            init_git_repo(repo)
            (repo / "build.gradle.kts").write_text('plugins { kotlin("jvm") version "2.0.0" }\n', encoding="utf-8")
            res = run_bootstrap(repo)
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertIn("No language manifest found; installing all languages", res.stdout)

        # Explicit --lang=kt,ts selects frontend (TS-first) and android
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            init_git_repo(repo)
            res = run_bootstrap(repo, "--lang=kt,ts")
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertIn("[lang]   Languages: frontend,android", res.stdout)
            agents = read_text(repo / "AGENTS.md")
            self.assertIn("Frontend (TypeScript)", agents)
            self.assertIn("npx tsc --noEmit", agents)
            self.assertIn("Android (Kotlin/Java)", agents)
            self.assertNotIn("go test -race", agents)


if __name__ == "__main__":
    unittest.main()
