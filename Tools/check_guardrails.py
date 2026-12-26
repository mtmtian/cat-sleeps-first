#!/usr/bin/env python3
"""Check repository policies using Python's standard library and Git."""

from __future__ import annotations

import argparse
import os
import re
import shutil
import stat
import subprocess
import sys
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


def git(*args: str) -> bytes:
    return subprocess.run(
        ["git", "-C", str(ROOT), *args], check=True, capture_output=True
    ).stdout


def tracked_files() -> list[Path]:
    return [ROOT / item.decode() for item in git("ls-files", "-z").split(b"\0") if item]


def is_text(data: bytes) -> bool:
    return b"\0" not in data and bool(data.decode("utf-8", errors="ignore"))


def public_content_problems(text: str) -> list[str]:
    problems: list[str] = []
    private_path = re.compile(r"/(?:Users|home)/[^/\s]+/")
    email = re.compile(
        r"[A-Z0-9._%+-]+@"
        r"(?![23]x(?:~(?:ipad|iphone))?\.(?:png|jpe?g|heic|pdf)(?![A-Z0-9_.-]))"
        r"[A-Z0-9.-]+\.[A-Z]{2,}",
        re.IGNORECASE,
    )
    internal_id = re.compile(r"(?<![A-Za-z0-9])O" + r"\d{2,}(?![A-Za-z0-9])")
    team_id = re.compile(r"\bDEVELOPMENT_TEAM\s*=\s*[A-Z0-9]{10}\b")
    if private_path.search(text):
        problems.append("local absolute path")
    if email.search(text):
        problems.append("personal email address")
    for label, pattern in (("internal ticket reference", internal_id), ("signing team identifier", team_id)):
        if pattern.search(text):
            problems.append(label)
    return problems


def check_public_content(files: list[Path]) -> list[str]:
    problems: list[str] = []
    process_suffixes = {".md", ".txt", ".log", ".html", ".pdf", ".docx", ".zip"}
    target_dirs = {"App", "Resources", "Tests", "UITests"}

    for path in files:
        relative = path.relative_to(ROOT)
        parts = relative.parts
        relative_text = relative.as_posix()
        if public_content_problems(relative_text):
            problems.append("public repository rule violation in tracked path")
        if parts and parts[0] in target_dirs and path.suffix.lower() in process_suffixes:
            problems.append("process document in app target directory")
        if path.is_symlink():
            problems.append("tracked symlink is not inspected")
            continue
        try:
            data = path.read_bytes()
        except OSError:
            problems.append("cannot read tracked file")
            continue
        if not is_text(data):
            continue
        text = data.decode("utf-8")
        problems.extend(f"{label} found in tracked file" for label in public_content_problems(text))
    return problems


def check_commit_range(commit_range: str) -> list[str]:
    if not re.fullmatch(r"[0-9a-fA-F]{40,64}\.\.[0-9a-fA-F]{40,64}", commit_range):
        return ["commit range must contain two full hexadecimal object IDs"]
    try:
        messages = git("log", "--format=%B", commit_range).decode("utf-8")
    except subprocess.CalledProcessError:
        return ["commit range is unavailable; fetch its base commit before checking"]
    return [f"{label} found in a new commit message" for label in public_content_problems(messages)]


def without_comments(source: str) -> str:
    source = re.sub(r"/\*.*?\*/", "", source, flags=re.DOTALL)
    return re.sub(r"//[^\n]*", "", source)


def in_branch(source: str, position: int, condition: str) -> bool:
    directives = [
        " ".join(line.split())
        for line in source[:position].splitlines()
        if re.match(r"\s*#(?:if|else|elseif|endif)\b", line)
    ]
    return bool(directives) and directives[-1] == " ".join(f"#if {condition}".split())


VOLUME_WRITE = re.compile(
    r"\b(?P<receiver>\w+)(?P<accessor>[!?]?)\s*\.\s*volume\s*"
    r"(?P<operator>\+=|-=|\*=|/=|%=|(?<![=!<>])=(?!=))\s*(?P<value>[^\n;]+)"
)


def is_silent_volume_initialization(match: re.Match[str], player_name: str) -> bool:
    return (
        match.group("receiver") == player_name
        and not match.group("accessor")
        and match.group("operator") == "="
        and re.fullmatch(r"\s*0(?:\.0+)?\s*", match.group("value")) is not None
    )


def check_simulator_audio() -> list[str]:
    purr = without_comments((ROOT / "App" / "Purr.swift").read_text(encoding="utf-8"))
    scheduler = without_comments((ROOT / "App" / "BedtimeScheduler.swift").read_text(encoding="utf-8"))
    app = without_comments((ROOT / "App" / "SleepCatApp.swift").read_text(encoding="utf-8"))
    problems: list[str] = []

    player = re.search(r"\b(?:let|var)\s+(\w+)\s*=\s*try\s+AVAudioPlayer\s*\(", purr)
    if player is None:
        problems.append("audio player initialization is not recognized by simulator-silence check")
    else:
        name = re.escape(player.group(1))
        play = re.search(rf"\b{name}\s*\.\s*play\s*\(", purr[player.end() :])
        writes = list(VOLUME_WRITE.finditer(purr))
        simulator_volume = [
            match for match in writes
            if in_branch(purr, match.start(), "targetEnvironment(simulator)")
            and purr.find("#endif", match.end()) >= 0
        ]
        valid_zero = [
            match for match in simulator_volume
            if is_silent_volume_initialization(match, player.group(1))
        ]
        if (len(writes) != 1 or len(valid_zero) != 1 or play is None
                or re.search(r"\.\s*setVolume\s*\(", purr)
                or valid_zero[0].start() >= player.end() + play.start()):
            problems.append("simulator playback must set zero volume exactly once before starting")

    sound_writes = list(re.finditer(r"\b\w+[!?]?\s*\.\s*sound\s*(?<![=!<>])=(?!=)", scheduler))
    if any(
        not in_branch(scheduler, match.start(), "!targetEnvironment(simulator)")
        or scheduler.find("#endif", match.end()) < 0
        for match in sound_writes
    ):
        problems.append("notification sound must be excluded on simulators")

    presentations = list(re.finditer(r"completionHandler\s*\(\s*\[([^\]]*)\]\s*\)", app))
    simulator_presentations = [
        match for match in presentations
        if in_branch(app, match.start(), "targetEnvironment(simulator)")
        and app.find("#endif", match.end()) >= 0
    ]
    if len(simulator_presentations) != 1 or "sound" in simulator_presentations[0].group(1):
        problems.append("simulator notification presentation must omit sound")
    return problems


def self_check_content_rules() -> list[str]:
    prohibited = (
        "/Users/" + "example" + "/project",
        "owner" + "@" + "example.invalid",
        "x" + "@2x.example.com",
        "cat" + "@2x.png.example.com",
        "(O" + "73" + ")",
        "DEVELOPMENT_TEAM = " + "A1B2C3D4E5",
    )
    allowed_images = (
        "cat" + "@2x.png", "cat" + "@3x.png", "" + "@2x~ipad.png",
        "猫.图" + "@2x~iphone.jpeg", "icon" + "@3x.heic", "preview" + "@2x.pdf",
    )
    problems = [
        "public text patterns did not recognize a synthetic prohibited value"
        for sample in prohibited
        if not public_content_problems(sample)
    ]
    problems.extend(
        "standard image resource name was mistaken for an email address"
        for sample in allowed_images
        if "personal email address" in public_content_problems(sample)
    )
    volume_samples = {
        "direct_zero": "track.volume = 0",
        "increment": "track.volume += 0.1",
        "forced_unwrap": "player!.volume = 1",
        "optional_chain": "player?.volume = 1",
        "comparison": "track.volume == 0",
    }
    matches = {name: list(VOLUME_WRITE.finditer(source)) for name, source in volume_samples.items()}
    if not (len(matches["direct_zero"]) == 1
            and is_silent_volume_initialization(matches["direct_zero"][0], "track")):
        problems.append("direct zero volume initialization was rejected by its self-check")
    for name in ("increment", "forced_unwrap", "optional_chain"):
        if len(matches[name]) != 1 or is_silent_volume_initialization(matches[name][0], "track"):
            problems.append("volume mutation self-check missed an unsafe write form")
    if matches["comparison"]:
        problems.append("volume comparison was misclassified as an assignment")
    return problems


def check_hook_environment() -> list[str]:
    """Exercise the shipped Git hooks with a recording fake CLI in a temp tree."""
    problems: list[str] = []
    with tempfile.TemporaryDirectory(prefix="sleepcat-hooks-") as directory:
        temporary = Path(directory)
        hook_dir = temporary / ".githooks"
        fake_bin = temporary / "bin"
        external_index = temporary / "external-index"
        hook_dir.mkdir()
        fake_bin.mkdir()
        external_index.mkdir()
        for name in ("post-checkout", "post-commit", "post-merge", "update-codegraph"):
            shutil.copy2(ROOT / ".githooks" / name, hook_dir / name)
        log = temporary / "hook-calls"
        fake = fake_bin / "codegraph"
        fake.write_text(
            "#!/bin/sh\n"
            "printf '%s|%s|%s|%s\\n' \"$*\" \"$CODEGRAPH_TELEMETRY\" \"$CODEGRAPH_NO_DOWNLOAD\" \"${CODEGRAPH_DIR-}\" >> \"$STATE_LOG\"\n"
            "if [ \"$1\" = init ]; then mkdir -p \"$2/.codegraph\"; : > \"$2/.codegraph/codegraph.db\"; fi\n",
            encoding="utf-8",
        )
        fake.chmod(fake.stat().st_mode | stat.S_IXUSR)
        environment = os.environ.copy()
        environment.update(
            {
                "PATH": f"{fake_bin}{os.pathsep}{environment['PATH']}",
                "CODEGRAPH_DIR": str(external_index),
                "CODEGRAPH_TELEMETRY": "1",
                "STATE_LOG": str(log),
            }
        )
        environment.pop("CODEGRAPH_NO_DOWNLOAD", None)
        for name in ("post-checkout", "post-commit", "post-merge"):
            result = subprocess.run(
                [str(hook_dir / name)], cwd=temporary, env=environment,
                capture_output=True, check=False,
            )
            if result.returncode:
                problems.append("CodeGraph Git hook entry point returned a failure")
        generator = subprocess.run(
            [
                "python3", "-B", "-c",
                "from update_codemap import indexed_sources\nwith indexed_sources(): pass",
            ],
            cwd=ROOT / "Tools", env=environment, capture_output=True, check=False,
        )
        if generator.returncode:
            problems.append("CodeGraph map generator environment probe failed")
        calls = log.read_text(encoding="utf-8").splitlines() if log.exists() else []
        if len(calls) != 4 or not calls[0].startswith("init ") or any(
            not call.startswith("sync ") for call in calls[1:3]
        ):
            problems.append("CodeGraph Git hooks did not select the expected init and sync paths")
        if len(calls) != 4 or not calls[3].startswith("init "):
            problems.append("CodeGraph map generator did not initialize an isolated index")
        if any(not call.endswith("|0|1|") for call in calls):
            problems.append("CodeGraph Git hooks did not disable telemetry and fallback downloads")
        if list(external_index.iterdir()):
            problems.append("CodeGraph Git hook passed through the caller's external index directory")
        if not (temporary / ".codegraph" / "codegraph.db").is_file():
            problems.append("CodeGraph Git hook did not keep its index under the repository directory")
    return problems


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--commits", help="also check complete messages in a full-object-ID range such as BASE..HEAD")
    args = parser.parse_args()
    files = tracked_files()
    problems = check_public_content(files)
    problems.extend(self_check_content_rules())
    problems.extend(check_simulator_audio())
    problems.extend(check_hook_environment())
    if args.commits:
        problems.extend(check_commit_range(args.commits))
    if problems:
        for problem in problems:
            print(f"guardrails: {problem}", file=sys.stderr)
        return 1
    print(f"Repository guardrails passed for {len(files)} tracked files.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
