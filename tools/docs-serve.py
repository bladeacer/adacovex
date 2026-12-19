#!/usr/bin/env python3
"""Build the Sphinx manual and serve the rendered site on a local port.

This is the local counterpart of the offline manual the adacovex serve
command bundles into the binary.  The site is built from docs/ with the Furo
theme and the MyST parser, then served from docs/_build/html.  The embedded
Ada manual spec is never regenerated, so no Ada build is needed.  The server
stops cleanly on Ctrl+C, Ctrl+D, or SIGTERM.

Run it with `just docs-serve` (or `make docs-serve`).
"""

import argparse
import functools
import http.server
import signal
import subprocess
import sys
import threading
from pathlib import Path
from typing import Callable, List, Optional

ROOT: Path = Path(__file__).resolve().parent.parent
DOCS: Path = ROOT / "docs"
DOCTREES: Path = DOCS / "_build" / "doctrees"
BUILD: Path = DOCS / "_build" / "html"
DEFAULT_PORT: int = 8000
Stop = Callable[[int, Optional[object]], None]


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
    """Build the rendered HTML manual with Sphinx and return its exit code."""
    print("docs-serve: building the manual ...", flush=True)
    proc = subprocess.run(
        [python, "-m", "sphinx", "-b", "html", "-d", str(DOCTREES),
         str(DOCS), str(BUILD)],
        cwd=str(ROOT),
    )
    if proc.returncode == 0:
        print("docs-serve: build complete", flush=True)
    else:
        print(f"docs-serve: build failed (exit {proc.returncode})",
              file=sys.stderr, flush=True)
    return proc.returncode


def watch_stdin(stop: Stop) -> None:
    """Call stop when stdin reaches its end, so Ctrl+D stops the server."""
    try:
        sys.stdin.read()
    except (OSError, ValueError, KeyboardInterrupt):
        return
    stop(signal.SIGINT, None)


def serve(port: int) -> int:
    """Serve the rendered site and shut down cleanly on an interrupt."""
    handler = functools.partial(http.server.SimpleHTTPRequestHandler,
                                directory=str(BUILD))
    server = http.server.ThreadingHTTPServer(("127.0.0.1", port), handler)

    def stop(_signum: int, _frame: Optional[object]) -> None:
        # shutdown() must run in a thread other than serve_forever()'s thread.
        threading.Thread(target=server.shutdown, daemon=True).start()

    signal.signal(signal.SIGINT, stop)
    signal.signal(signal.SIGTERM, stop)
    if sys.stdin.isatty():
        threading.Thread(target=watch_stdin, args=(stop,), daemon=True).start()

    print(f"docs-serve: serving http://127.0.0.1:{port}/ "
          "(Ctrl+C or Ctrl+D to stop)", flush=True)
    try:
        server.serve_forever()
    finally:
        server.server_close()
        print("\ndocs-serve: stopped", flush=True)
    return 0


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=DEFAULT_PORT,
                        help=f"local port to serve on (default: {DEFAULT_PORT})")
    args = parser.parse_args(argv)

    python = sphinx_python()
    if python is None:
        print("error: Sphinx is not installed. Run `just docs-venv` first.",
              file=sys.stderr)
        return 1

    try:
        rc = build(python)
    except KeyboardInterrupt:
        print("\ndocs-serve: stopped", flush=True)
        return 0
    if rc != 0:
        return rc

    return serve(args.port)


if __name__ == "__main__":
    sys.exit(main())
