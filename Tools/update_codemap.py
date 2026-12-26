#!/usr/bin/env python3
"""Render the checked-in source map from an isolated temporary CodeGraph index."""

from __future__ import annotations

import argparse
import os
import shutil
import sqlite3
import subprocess
import sys
import tempfile
from contextlib import contextmanager
from pathlib import Path
from typing import Iterator


ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "docs" / "codemap.md"


def tracked_sources() -> list[str]:
    result = subprocess.run(
        ["git", "-C", str(ROOT), "ls-files", "-z", "--", "*.swift", "*.c"],
        check=True,
        capture_output=True,
    )
    return sorted(path.decode() for path in result.stdout.split(b"\0") if path)


@contextmanager
def indexed_sources() -> Iterator[Path]:
    codegraph = shutil.which("codegraph")
    if codegraph is None:
        raise RuntimeError("CodeGraph is required to check the code map.")
    with tempfile.TemporaryDirectory(prefix="sleepcat-codemap-") as directory:
        temporary = Path(directory)
        for relative in tracked_sources():
            source = ROOT / relative
            if source.is_symlink():
                raise RuntimeError(f"Refusing symlink source file: {relative}")
            destination = temporary / relative
            destination.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(source, destination)
        environment = os.environ.copy()
        environment.pop("CODEGRAPH_DIR", None)
        environment["CODEGRAPH_TELEMETRY"] = "0"
        environment["CODEGRAPH_NO_DOWNLOAD"] = "1"
        subprocess.run([codegraph, "init", str(temporary), "--yes"], check=True, env=environment)
        yield temporary / ".codegraph" / "codegraph.db"


def render(database: Path) -> str:
    if not database.is_file():
        raise RuntimeError("Temporary CodeGraph index was not created.")
    db = sqlite3.connect(f"file:{database}?mode=ro", uri=True)
    try:
        files = db.execute(
            "SELECT path, language FROM files WHERE generated = 0 ORDER BY path"
        ).fetchall()
        symbols = db.execute(
            "SELECT file_path, kind, qualified_name, start_line FROM nodes "
            "WHERE kind IN ('class', 'struct', 'enum', 'function') "
            "ORDER BY file_path, start_line, kind, qualified_name"
        ).fetchall()
        calls = db.execute(
            "SELECT DISTINCT s.file_path, s.qualified_name, t.file_path, t.qualified_name "
            "FROM edges e JOIN nodes s ON s.id=e.source "
            "JOIN nodes t ON t.id=e.target WHERE e.kind='calls' "
            "AND s.kind IN ('function', 'method') AND t.kind IN ('function', 'method') "
            "AND s.file_path <> t.file_path "
            "ORDER BY s.file_path, s.start_line, s.qualified_name, "
            "t.file_path, t.start_line, t.qualified_name"
        ).fetchall()
    finally:
        db.close()

    lines = [
        "# 代码地图",
        "",
        "由 `Tools/update_codemap.py` 从当前已跟踪 Swift/C 源码建立的独立临时 CodeGraph 索引生成。",
        "提交前需更新此文件；GitHub Actions 会检查它与代码一致。",
        "CodeGraph 的调用关系由静态分析得出，动态派发和 SwiftUI 声明式绑定可能未完整呈现。",
        "",
        "## 源文件与主要类型",
        "",
    ]
    by_file: dict[str, list[tuple[str, str, int]]] = {}
    for path, kind, qualified, line in symbols:
        by_file.setdefault(path, []).append((kind, qualified, line))
    for path, language in files:
        lines.append(f"### `{path}` ({language})")
        lines.append("")
        entries = by_file.get(path, [])
        if entries:
            for kind, qualified, line in entries:
                lines.append(f"- {kind} `{qualified}` (L{line})")
        else:
            lines.append("- 无已识别的主要类型或顶层函数")
        lines.append("")

    lines.extend(("## 已识别的调用关系", ""))
    if calls:
        for source_file, source, target_file, target in calls:
            lines.append(f"- `{source_file}` `{source}` → `{target_file}` `{target}`")
    else:
        lines.append("- 当前索引没有解析出调用关系。")
    lines.append("")
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true", help="fail when the checked-in map is stale")
    args = parser.parse_args()
    try:
        with indexed_sources() as database:
            content = render(database)
    except (OSError, sqlite3.Error, RuntimeError, subprocess.CalledProcessError) as error:
        print(f"codemap: {error}", file=sys.stderr)
        return 1
    if args.check:
        if not OUTPUT.is_file() or OUTPUT.read_text(encoding="utf-8") != content:
            print("docs/codemap.md is stale. Run python3 Tools/update_codemap.py.", file=sys.stderr)
            return 1
        print("docs/codemap.md is current.")
        return 0
    OUTPUT.write_text(content, encoding="utf-8")
    print("Updated docs/codemap.md.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
