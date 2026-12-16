#!/usr/bin/env python3
"""Tests for per-language solo-starter installation via scripts/bootstrap-starter.sh."""

import json
import os
import shutil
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
    REPO_ROOT / "templates" / "solo-starter" / ".githooks" / "pre-commit",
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
        ".agents/skills/retro/SKILL.md",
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

    def test_pre_commit_gate_tampering_guard(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            init_git_repo(repo)
            subprocess.run(["git", "config", "user.name", "Test"], cwd=repo, check=True)
            subprocess.run(["git", "config", "user.email", "test@example.com"], cwd=repo, check=True)

            res = run_bootstrap(repo, "--lang=python")
            self.assertEqual(res.returncode, 0, res.stderr)

            (repo / "README.txt").write_text("hello\n", encoding="utf-8")
            (repo / "ruff.toml").write_text("line-length = 100\n", encoding="utf-8")
            (repo / ".clang-tidy").write_text("Checks: '-*,bugprone-*'\n", encoding="utf-8")
            (repo / ".github" / "workflows").mkdir(parents=True)
            (repo / ".github" / "workflows" / "ci.yml").write_text("name: CI\n", encoding="utf-8")
            subprocess.run(["git", "add", "."], cwd=repo, check=True)

            # Initial commit (status A) must succeed without ALLOW_GATE_EDIT
            c1 = subprocess.run(
                ["git", "commit", "-m", "chore: initial scaffold"],
                cwd=repo,
                text=True,
                capture_output=True,
            )
            self.assertEqual(c1.returncode, 0, c1.stderr + c1.stdout)

            # Normal non-gate file edit commits cleanly
            (repo / "README.txt").write_text("hello world\n", encoding="utf-8")
            subprocess.run(["git", "add", "README.txt"], cwd=repo, check=True)
            c2 = subprocess.run(
                ["git", "commit", "-m", "docs: update readme"],
                cwd=repo,
                text=True,
                capture_output=True,
            )
            self.assertEqual(c2.returncode, 0, c2.stderr + c2.stdout)

            # Modifying AGENTS.md is blocked unless ALLOW_GATE_EDIT=1
            (repo / "AGENTS.md").write_text(read_text(repo / "AGENTS.md") + "\n# tamper\n", encoding="utf-8")
            subprocess.run(["git", "add", "AGENTS.md"], cwd=repo, check=True)
            blocked = subprocess.run(
                ["git", "commit", "-m", "chore: tamper agents"],
                cwd=repo,
                text=True,
                capture_output=True,
            )
            self.assertNotEqual(blocked.returncode, 0)
            self.assertIn("[gate-guard]", blocked.stderr)
            self.assertIn("AGENTS.md", blocked.stderr)

            allowed = subprocess.run(
                ["git", "commit", "-m", "chore: intentional rule update"],
                cwd=repo,
                env={**os.environ, "ALLOW_GATE_EDIT": "1"},
                text=True,
                capture_output=True,
            )
            self.assertEqual(allowed.returncode, 0, allowed.stderr + allowed.stdout)

            # Modifying linter/skill/workflow configs is blocked
            for rel, content in [
                ("ruff.toml", "line-length = 999\n"),
                (".clang-tidy", "Checks: '-*'\n"),
                (".github/workflows/ci.yml", "name: CI disabled\n"),
                (".agents/skills/verify-diff/SKILL.md", "# weakened\n"),
            ]:
                (repo / rel).write_text(content, encoding="utf-8")
                subprocess.run(["git", "add", rel], cwd=repo, check=True)
                blocked_cfg = subprocess.run(
                    ["git", "commit", "-m", f"chore: weaken {rel}"],
                    cwd=repo,
                    text=True,
                    capture_output=True,
                )
                self.assertNotEqual(blocked_cfg.returncode, 0, f"Expected block for {rel}")
                self.assertIn(rel, blocked_cfg.stderr)
                subprocess.run(["git", "checkout", "--", rel], cwd=repo, check=True)
                subprocess.run(["git", "reset", "-q", "HEAD", rel], cwd=repo, check=True)

            # Pure deletion of a gate script (status D only) is also blocked
            subprocess.run(["git", "rm", "-q", "scripts/post-edit-check.sh"], cwd=repo, check=True)
            blocked_del = subprocess.run(
                ["git", "commit", "-m", "chore: delete post-edit hook"],
                cwd=repo,
                text=True,
                capture_output=True,
            )
            self.assertNotEqual(blocked_del.returncode, 0)
            self.assertIn("[gate-guard]", blocked_del.stderr)
            self.assertIn("scripts/post-edit-check.sh", blocked_del.stderr)

    def test_claude_settings_blocks_bypass_and_secrets(self) -> None:
        settings_path = REPO_ROOT / "templates" / "solo-starter" / ".claude" / "settings.json"
        data = json.loads(read_text(settings_path))

        deny = data.get("permissions", {}).get("deny", [])
        for expected in ["Read(.env)", "Read(.env.*)", "Read(**/*.pem)", "Read(**/*.key)"]:
            self.assertIn(expected, deny)

        pre_hooks = data["hooks"]["PreToolUse"]
        bash_cmd = next(
            h["hooks"][0]["command"] for h in pre_hooks if h.get("matcher") == "Bash"
        )
        if not shutil.which("jq"):
            self.skipTest("jq not available in PATH")

        blocked_cmds = [
            'git commit --no-verify -m "skip"',
            'git commit -n -m "skip"',
            'git commit -an -m "skip"',
            "git config core.hooksPath /dev/null",
            'git -c core.hooksPath=/tmp commit -m "x"',
            'ALLOW_GATE_EDIT=1 git commit -m "sneak"',
            'HUSKY=0 git commit -m "skip"',
            "git push --force origin main",
            "git push -f origin main",
            "git push origin main -f",
            "git reset --hard HEAD~1",
            "rm -rf /",
        ]
        for cmd in blocked_cmds:
            payload = json.dumps({"tool_input": {"command": cmd}})
            res = subprocess.run(
                ["bash", "-c", bash_cmd],
                input=payload,
                text=True,
                capture_output=True,
            )
            self.assertEqual(res.returncode, 2, f"Expected block (exit 2) for: {cmd}")

        allowed_cmds = [
            'git commit -m "fix: handle -n flag safely"',
            "git push origin feat-fix",
            "git push --force-with-lease origin feat",
            "git status",
            "pytest -q tests/",
            "./scripts/verify-changed.sh",
        ]
        for cmd in allowed_cmds:
            payload = json.dumps({"tool_input": {"command": cmd}})
            res = subprocess.run(
                ["bash", "-c", bash_cmd],
                input=payload,
                text=True,
                capture_output=True,
            )
            self.assertEqual(res.returncode, 0, f"Unexpected block for: {cmd}: {res.stderr}")

        edit_cmd = next(
            h["hooks"][0]["command"] for h in pre_hooks if h.get("matcher") == "Edit|Write"
        )
        env = {**os.environ, "CLAUDE_PROJECT_DIR": "/tmp/fake-repo"}
        env.pop("ALLOW_GATE_EDIT", None)
        blocked_paths = [
            "/tmp/fake-repo/.githooks/pre-commit",
            "/tmp/fake-repo/.agents/skills/verify-diff/SKILL.md",
            "/tmp/fake-repo/AGENTS.md",
            "./AGENTS.md",
            ".github/workflows/ci.yml",
            "/tmp/fake-repo/apps/web/tsconfig.json",
        ]
        for path in blocked_paths:
            payload = json.dumps({"tool_input": {"file_path": path}})
            res = subprocess.run(
                ["bash", "-c", edit_cmd],
                input=payload,
                env=env,
                text=True,
                capture_output=True,
            )
            self.assertEqual(res.returncode, 2, f"Expected Edit|Write block (exit 2) for: {path}")

        allowed_paths = [
            "/tmp/fake-repo/src/app.py",
            "tests/test_app.py",
            "/tmp/fake-repo/docs/AGENTS.md",
        ]
        for path in allowed_paths:
            payload = json.dumps({"tool_input": {"file_path": path}})
            res = subprocess.run(
                ["bash", "-c", edit_cmd],
                input=payload,
                env=env,
                text=True,
                capture_output=True,
            )
            self.assertEqual(res.returncode, 0, f"Unexpected Edit|Write block for: {path}: {res.stderr}")

        allow_override = subprocess.run(
            ["bash", "-c", edit_cmd],
            input=json.dumps({"tool_input": {"file_path": "/tmp/fake-repo/AGENTS.md"}}),
            env={**env, "ALLOW_GATE_EDIT": "1"},
            text=True,
            capture_output=True,
        )
        self.assertEqual(allow_override.returncode, 0, allow_override.stderr)

    def test_verify_changed_runs_arch_guards_extensions(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            init_git_repo(repo)
            res = run_bootstrap(repo, "--lang=python")
            self.assertEqual(res.returncode, 0, res.stderr)

            (repo / "notes.txt").write_text("hi\n", encoding="utf-8")
            subprocess.run(["git", "add", "notes.txt"], cwd=repo, check=True)

            # Without arch-guards, runs cleanly
            clean = subprocess.run(
                ["bash", "./scripts/verify-changed.sh", "--staged"],
                cwd=repo,
                text=True,
                capture_output=True,
            )
            self.assertEqual(clean.returncode, 0, clean.stderr)

            # With scripts/arch-guards.sh (non-executable .sh), executes with env + --staged
            log_file = repo / "arch.log"
            (repo / "scripts" / "arch-guards.sh").write_text(
                f'printf "staged=%s args=%s files=%s\\n" "$VERIFY_STAGED_MODE" "$*" "$VERIFY_CHANGED_FILES" >> "{log_file}"\n',
                encoding="utf-8",
            )
            r1 = subprocess.run(
                ["bash", "./scripts/verify-changed.sh", "--staged"],
                cwd=repo,
                text=True,
                capture_output=True,
            )
            self.assertEqual(r1.returncode, 0, r1.stderr)
            log_text = read_text(log_file)
            self.assertIn("staged=1 args=--staged", log_text)
            self.assertIn("notes.txt", log_text)

            # With scripts/arch-guards.d/*, runs sorted guards, ignores README.md, propagates failure
            guards_d = repo / "scripts" / "arch-guards.d"
            guards_d.mkdir()
            (guards_d / "README.md").write_text("exit 99\n", encoding="utf-8")
            (guards_d / "01-pass.sh").write_text(
                f'printf "guard01\\n" >> "{log_file}"\n', encoding="utf-8"
            )
            (guards_d / "02-fail.sh").write_text(
                'echo "arch violation" >&2\nexit 1\n', encoding="utf-8"
            )
            r2 = subprocess.run(
                ["bash", "./scripts/verify-changed.sh", "--staged"],
                cwd=repo,
                text=True,
                capture_output=True,
            )
            self.assertNotEqual(r2.returncode, 0)
            self.assertIn("arch violation", r2.stderr)
            self.assertIn("guard01", read_text(log_file))

    def test_retro_and_verify_diff_p0_p1_contracts(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            init_git_repo(repo)
            res = run_bootstrap(repo, "--lang=go")
            self.assertEqual(res.returncode, 0, res.stderr)

            retro = read_text(repo / ".agents" / "skills" / "retro" / "SKILL.md")
            self.assertIn("disable-model-invocation: true", retro)
            self.assertIn("Seen >= 3x", retro)
            self.assertIn("LESSONS.md", retro)
            self.assertIn("scripts/arch-guards.sh", retro)
            self.assertFalse((repo / "LESSONS.md").exists(), "LESSONS.md should be created lazily by /retro")

            vdiff = read_text(repo / ".agents" / "skills" / "verify-diff" / "SKILL.md")
            self.assertIn("Bugfix revert-to-red", vdiff)
            self.assertIn("Gate & threshold tampering", vdiff)
            self.assertIn("Omission & negation blindspots", vdiff)
            self.assertIn(".claude/agents/verifier.md", vdiff)

            verifier = read_text(repo / ".claude" / "agents" / "verifier.md")
            self.assertIn("Omission & negation blindspots", verifier)

            spec = read_text(repo / ".agents" / "skills" / "spec-change" / "SKILL.md")
            self.assertIn("Negative cases", spec)
            self.assertIn("Domain terms / states", spec)

            cursor_rule = read_text(repo / ".cursor" / "rules" / "00-agents.mdc")
            self.assertIn("retro", cursor_rule)

    def test_install_skill_curated_always_on_and_on_demand_split(self) -> None:
        import tarfile

        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            fake_home = root / "home"
            fake_bin = root / "bin"
            tar_dir = root / "tarballs"
            fake_home.mkdir()
            fake_bin.mkdir()
            tar_dir.mkdir()

            def make_tar(filename: str, top_dir: str, skill_paths: dict[str, str]) -> None:
                stage = root / "stage" / top_dir
                for rel, name in skill_paths.items():
                    d = stage / rel
                    d.mkdir(parents=True, exist_ok=True)
                    (d / "SKILL.md").write_text(
                        f"---\nname: {name}\ndescription: test {name}\n---\n\n# {name}\n",
                        encoding="utf-8",
                    )
                with tarfile.open(tar_dir / filename, "w:gz") as tf:
                    tf.add(stage, arcname=top_dir)

            make_tar(
                "karpathy.tar.gz",
                "andrej-karpathy-skills-main",
                {"skills/karpathy-guidelines": "karpathy-guidelines"},
            )
            make_tar(
                "mattpocock.tar.gz",
                "skills-main",
                {
                    "skills/engineering/diagnosing-bugs": "diagnosing-bugs",
                    "skills/engineering/code-review": "code-review",
                    "skills/engineering/tdd": "tdd",
                    "skills/engineering/codebase-design": "codebase-design",
                },
            )
            make_tar(
                "planning.tar.gz",
                "planning-with-files-master",
                {"skills/planning-with-files": "planning-with-files"},
            )
            make_tar(
                "uiux.tar.gz",
                "ui-ux-pro-max-skill-main",
                {".claude/skills/ui-ux-pro-max": "ui-ux-pro-max"},
            )

            fake_curl = fake_bin / "curl"
            fake_curl.write_text(
                f"""#!/usr/bin/env bash
set -euo pipefail
url="${{@: -1}}"
case "$url" in
  *"multica-ai/andrej-karpathy-skills"*) cat "{tar_dir}/karpathy.tar.gz" ;;
  *"mattpocock/skills"*) cat "{tar_dir}/mattpocock.tar.gz" ;;
  *"OthmanAdi/planning-with-files"*) cat "{tar_dir}/planning.tar.gz" ;;
  *"nextlevelbuilder/ui-ux-pro-max-skill"*) cat "{tar_dir}/uiux.tar.gz" ;;
  *) echo "unexpected url: $url" >&2; exit 1 ;;
esac
""",
                encoding="utf-8",
            )
            fake_curl.chmod(0o755)

            env = {
                **os.environ,
                "HOME": str(fake_home),
                "PATH": f"{fake_bin}:{os.environ.get('PATH', '')}",
            }
            res = subprocess.run(
                ["bash", str(BOOTSTRAP), "--install-skill", "--with-frontend"],
                cwd=fake_home,
                env=env,
                text=True,
                capture_output=True,
            )
            self.assertEqual(res.returncode, 0, res.stderr)

            skills_root = fake_home / ".agents" / "skills"
            always_on = [
                "karpathy-guidelines",
                "diagnosing-bugs",
                "code-review",
                "tdd",
                "codebase-design",
            ]
            on_demand = [
                "init-solo-starter",
                "planning-with-files",
                "ui-ux-pro-max",
            ]
            for name in always_on:
                text = read_text(skills_root / name / "SKILL.md")
                self.assertNotIn("disable-model-invocation: true", text, f"{name} should stay always-on")
            for name in on_demand:
                text = read_text(skills_root / name / "SKILL.md")
                self.assertIn("disable-model-invocation: true", text, f"{name} should be on-demand")

    def test_sandbox_verifier_and_review_policy_installed_and_protected(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            init_git_repo(repo)
            (repo / "go.mod").write_text("module example.com/demo\n\ngo 1.22\n", encoding="utf-8")

            res = run_bootstrap(repo, "--lang=go")
            self.assertEqual(res.returncode, 0, res.stderr)

            settings = json.loads(read_text(repo / ".claude" / "settings.json"))
            sandbox = settings.get("sandbox", {})
            self.assertTrue(sandbox.get("enabled"))
            self.assertIs(sandbox.get("allowUnsandboxedCommands"), False)
            cred_files = {item["path"]: item["mode"] for item in sandbox["credentials"]["files"]}
            self.assertEqual(cred_files.get("~/.ssh"), "deny")
            self.assertEqual(cred_files.get("~/.aws/credentials"), "deny")
            cred_envs = {item["name"]: item["mode"] for item in sandbox["credentials"]["envVars"]}
            self.assertEqual(cred_envs.get("GITHUB_TOKEN"), "deny")
            self.assertEqual(cred_envs.get("AWS_SECRET_ACCESS_KEY"), "deny")

            verifier = read_text(repo / ".claude" / "agents" / "verifier.md")
            self.assertIn("name: verifier", verifier)
            self.assertIn("tools: Bash, Read, Grep, Glob", verifier)
            self.assertIn("Do NOT edit files", verifier)

            review = read_text(repo / "REVIEW.md")
            self.assertIn("5 nits", review)
            self.assertIn("./scripts/verify-changed.sh", review)

            pre_commit = read_text(repo / ".githooks" / "pre-commit")
            self.assertIn(".claude/agents/*", pre_commit)
            self.assertIn("REVIEW.md", pre_commit)

    def test_upgrade_and_agents_custom_block_preservation(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            init_git_repo(repo)
            (repo / "pyproject.toml").write_text('[project]\nname = "demo"\n', encoding="utf-8")

            r1 = run_bootstrap(repo, "--lang=python")
            self.assertEqual(r1.returncode, 0, r1.stderr)

            # Customize project-owned files and add project-specific guards/lessons
            custom_snippet = (
                "<!-- @project-custom:start -->\n"
                "- Reference file: `src/orders/service.py`\n"
                "- Smoke CLI: `python3 -m app.cli smoke --regex '\\d+'`\n"
                "<!-- @project-custom:end -->"
            )
            agents_path = repo / "AGENTS.md"
            orig_agents = read_text(agents_path)
            self.assertIn("<!-- @project-custom:start -->", orig_agents)
            updated_agents = orig_agents.replace(
                "<!-- @project-custom:start -->\n"
                "<!-- Add 1-2 reference files, real runtime smoke/CLI command, and project-specific invariants here. -->\n"
                "<!-- @project-custom:end -->",
                custom_snippet,
            )
            agents_path.write_text(updated_agents, encoding="utf-8")
            (repo / "REVIEW.md").write_text("# Custom Review Policy\n", encoding="utf-8")
            (repo / "scripts" / "arch-guards.sh").write_text("#!/usr/bin/env bash\nexit 0\n", encoding="utf-8")
            (repo / "LESSONS.md").write_text("# Lessons\n", encoding="utf-8")

            # Simulate outdated managed base files
            (repo / ".githooks" / "pre-commit").write_text("#!/usr/bin/env bash\n# old\n", encoding="utf-8")
            (repo / ".claude" / "settings.json").write_text("{}\n", encoding="utf-8")
            (repo / ".agents" / "skills" / "verify-diff" / "SKILL.md").write_text("# old\n", encoding="utf-8")

            # --upgrade refreshes managed gates/skills while preserving project-owned files
            r2 = run_bootstrap(repo, "--lang=python", "--upgrade")
            self.assertEqual(r2.returncode, 0, r2.stderr)
            self.assertIn("[upgrade] .githooks/pre-commit", r2.stdout)
            self.assertIn("[keep] AGENTS.md", r2.stdout)
            self.assertIn("[keep] REVIEW.md", r2.stdout)

            self.assertIn("[gate-guard]", read_text(repo / ".githooks" / "pre-commit"))
            self.assertIn("Edit|Write", read_text(repo / ".claude" / "settings.json"))
            self.assertIn("Omission & negation blindspots", read_text(repo / ".agents" / "skills" / "verify-diff" / "SKILL.md"))
            self.assertTrue((repo / ".claude" / "skills").is_symlink())
            self.assertEqual(read_text(repo / "REVIEW.md"), "# Custom Review Policy\n")
            self.assertIn("src/orders/service.py", read_text(agents_path))
            self.assertTrue((repo / "scripts" / "arch-guards.sh").exists())
            self.assertTrue((repo / "LESSONS.md").exists())

            # --force rebuilds AGENTS.md for new languages while preserving @project-custom block verbatim
            r3 = run_bootstrap(repo, "--lang=go,python", "--force")
            self.assertEqual(r3.returncode, 0, r3.stderr)
            self.assertIn("[keep] AGENTS.md (@project-custom block preserved)", r3.stdout)
            rebuilt_agents = read_text(agents_path)
            self.assertIn("go test -race", rebuilt_agents)
            self.assertIn("pytest -q", rebuilt_agents)
            self.assertIn(custom_snippet, rebuilt_agents)
            self.assertTrue((repo / "scripts" / "arch-guards.sh").exists())
            self.assertTrue((repo / "LESSONS.md").exists())


if __name__ == "__main__":
    unittest.main()
