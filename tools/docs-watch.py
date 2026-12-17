#!/usr/bin/env python3
"""Build the Sphinx manual, watch docs/ for changes, and serve the result.

This is a development helper only.  It builds the HTML site into
docs/_build/html and serves that directory on a local port.  A polling loop
rebuilds the site when a source file under docs/ changes.  It never
regenerates the embedded Ada manual spec, so it needs no Ada build.

Run it with `just docs-watch` (or `make docs-watch`).
"""

import argparse
import functools
import http.server
import subprocess
import sys
import threading
import time
from pathlib import Path
from typing import Dict, List, Optional, Tuple

ROOT: Path = Path(__file__).resolve().parent.parent
DOCS: Path = ROOT / "docs"
DOCTREES: Path = DOCS / "_build" / "doctrees"
BUILD: Path = DOCS / "_build" / "html"
DEFAULT_PORT: int = 8000
WATCH_SUFFIXES = {".md", ".rst", ".py", ".css", ".js", ".svg", ".png",
                  ".html", ".txt", ".json"}


def snapshot() -> Dict[str, Tuple[int, int]]:
    """Return the mtime and size of every manual source file."""
    result: Dict[str, Tuple[int, int]] = {}
    if not DOCS.is_dir():
        return result
    for path in DOCS.rglob("*"):
        if "_build" in path.relative_to(DOCS).parts:
            continue
        if not path.is_file() or path.suffix not in WATCH_SUFFIXES:
            continue
        stat = path.stat()
        result[str(path.relative_to(DOCS))] = (stat.st_mtime_ns, stat.st_size)
    return result


def sphinx_python() -> Optional[str]:
    """Return a Python interpreter that imports sphinx, or None."""
    candidates: List[Path] = [
        Path(sys.executable),
        ROOT / ".venv" / "bin" / "python",
        ROOT / ".venv" / "Scripts" / "python.exe",
    ]
    for candidate in candidates:
        if not candidate.exists():
            continue
        probe = subprocess.run(
            [str(candidate), "-c", "import sphinx"],
            cwd=str(ROOT), capture_output=True,
        )
        if probe.returncode == 0:
            return str(candidate)
    return None


def build(python: str) -> int:
    """Build the HTML manual with Sphinx and return its exit code."""
    print("docs-watch: building the manual ...", flush=True)
    proc = subprocess.run(
        [python, "-m", "sphinx", "-b", "html", "-d", str(DOCTREES),
         str(DOCS), str(BUILD)],
        cwd=str(ROOT),
    )
    if proc.returncode == 0:
        print("docs-watch: build complete", flush=True)
    else:
        print(f"docs-watch: build failed (exit {proc.returncode})",
              file=sys.stderr, flush=True)
    return proc.returncode


def watch(python: str, interval: float) -> None:
    """Poll the manual sources and rebuild the HTML site on each change."""
    last = snapshot()
    while True:
        time.sleep(interval)
        current = snapshot()
        if current == last:
            continue
        last = current
        build(python)


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=DEFAULT_PORT,
                        help=f"local port to serve on (default: {DEFAULT_PORT})")
    parser.add_argument("--interval", type=float, default=1.0,
                        help="poll interval in seconds (default: 1.0)")
    args = parser.parse_args(argv)

    python = sphinx_python()
    if python is None:
        print("error: Sphinx is not installed. Run `just docs-venv` first.",
              file=sys.stderr)
        return 1

    rc = build(python)
    if rc != 0:
        return rc

    thread = threading.Thread(target=watch, args=(python, args.interval),
                              daemon=True)
    thread.start()

    handler = functools.partial(http.server.SimpleHTTPRequestHandler,
                                directory=str(BUILD))
    server = http.server.ThreadingHTTPServer(("127.0.0.1", args.port), handler)
    print(f"docs-watch: serving http://127.0.0.1:{args.port}/ "
          "(press Ctrl+C to stop)", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\ndocs-watch: stopped", flush=True)
    finally:
        server.server_close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
