#!/usr/bin/env python3
"""Build the Sphinx manual, watch docs/ for changes, and serve the result.

This is a development helper only.  It builds the HTML site into
docs/_build/html and serves that directory on a local port.  A polling loop
rebuilds the site when a source file under docs/ changes.  Each served page
carries a small script that polls the server and reloads the browser after a
rebuild, so a docs edit needs no manual refresh.  The embedded Ada manual
spec is never regenerated, so no Ada build is needed.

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
from typing import Any, Dict, List, Optional, Tuple

ROOT: Path = Path(__file__).resolve().parent.parent
DOCS: Path = ROOT / "docs"
DOCTREES: Path = DOCS / "_build" / "doctrees"
BUILD: Path = DOCS / "_build" / "html"
DEFAULT_PORT: int = 8000
WATCH_SUFFIXES = {".md", ".rst", ".py", ".css", ".js", ".svg", ".png",
                  ".html", ".txt", ".json"}
RELOAD_ENDPOINT: str = "/__docs-watch-version"
RELOAD_MARKER: str = "<!-- docs-watch-live-reload -->"
RELOAD_SCRIPT: str = f"""{RELOAD_MARKER}
<script>
(function () {{
  var seen = null;
  function poll() {{
    fetch("{RELOAD_ENDPOINT}", {{cache: "no-store"}})
      .then(function (response) {{ return response.text(); }})
      .then(function (version) {{
        version = version.trim();
        if (seen === null) {{
          seen = version;
        }} else if (version !== seen) {{
          window.location.reload();
        }}
      }})
      .catch(function () {{}});
  }}
  setInterval(poll, 1000);
  poll();
}})();
</script>"""
BUILD_VERSION: List[int] = [0]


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


def inject_reload(root: Path = BUILD) -> int:
    """Add the reload script to each built page; return the number changed."""
    if not root.is_dir():
        return 0
    count = 0
    for path in root.rglob("*.html"):
        try:
            text = path.read_text(encoding="utf-8")
        except (OSError, UnicodeError):
            continue
        if RELOAD_MARKER in text or "</body>" not in text:
            continue
        path.write_text(
            text.replace("</body>", RELOAD_SCRIPT + "\n</body>", 1),
            encoding="utf-8",
        )
        count += 1
    return count


def build(python: str) -> int:
    """Build the manual, inject the reload script, and bump the version."""
    print("docs-watch: building the manual ...", flush=True)
    proc = subprocess.run(
        [python, "-m", "sphinx", "-b", "html", "-d", str(DOCTREES),
         str(DOCS), str(BUILD)],
        cwd=str(ROOT),
    )
    if proc.returncode == 0:
        inject_reload()
        BUILD_VERSION[0] += 1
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


class WatchHandler(http.server.SimpleHTTPRequestHandler):
    """Serve the built site and a no-cache endpoint for the build version."""

    def do_GET(self) -> None:
        if self.path.split("?", 1)[0] == RELOAD_ENDPOINT:
            body = str(BUILD_VERSION[0]).encode("ascii")
            self.send_response(200)
            self.send_header("Content-Type", "text/plain; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            self.wfile.write(body)
            return
        super().do_GET()

    def end_headers(self) -> None:
        path = self.path.split("?", 1)[0]
        if path != RELOAD_ENDPOINT and path.endswith(".html"):
            self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def log_message(self, fmt: str, *args: Any) -> None:
        if self.path.split("?", 1)[0] == RELOAD_ENDPOINT:
            return
        super().log_message(fmt, *args)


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

    handler = functools.partial(WatchHandler, directory=str(BUILD))
    server = http.server.ThreadingHTTPServer(("127.0.0.1", args.port), handler)
    print(f"docs-watch: serving http://127.0.0.1:{args.port}/ "
          "(pages reload after each rebuild; press Ctrl+C to stop)",
          flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\ndocs-watch: stopped", flush=True)
    finally:
        server.server_close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
