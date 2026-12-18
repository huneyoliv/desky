# Removes every Theme Studio key line inserted by apply_studio_keys.py and
# restores each file to its pre-insertion state (last entry without a trailing
# comma before the closing brace). Safe to run repeatedly: only lines whose
# KEY matches the Studio key set are removed, and a trailing comma is stripped
# only when the entry is the last one before the closing brace.

import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from studio_keys import KEYS

STUDIO_KEYS = {key for key, _, _ in KEYS} | {"undo", "redo"}
TRANSLATIONS_DIR = Path(__file__).resolve().parents[2] / "assets" / "translations"


def reset_file(path: Path) -> bool:
    lines = path.read_text(encoding="utf-8").splitlines(keepends=True)
    kept = [line for line in lines
            if not (line.lstrip().startswith('"')
                    and line.split('"', 2)[1] in STUDIO_KEYS)]
    # If the file still parses and nothing was removed, it was already clean.
    if kept == lines:
        json.loads("".join(kept))
        return False
    # The last entry before the closing brace must not carry a trailing comma.
    close_idx = max(i for i, line in enumerate(kept) if line.strip() == "}")
    last_entry = max(i for i, line in enumerate(kept[:close_idx]) if line.strip())
    stripped = kept[last_entry].rstrip("\r\n")
    if stripped.rstrip().endswith(","):
        kept[last_entry] = stripped.rstrip()[:-1] + "\n"
    text = "".join(kept)
    json.loads(text)  # must be valid again
    path.write_text(text, encoding="utf-8")
    return True


def main() -> None:
    changed = []
    for path in sorted(TRANSLATIONS_DIR.glob("*.json")):
        try:
            if reset_file(path):
                changed.append(path.name)
        except Exception as error:  # noqa: BLE001 - report and continue
            print(f"{path.name}: FAILED ({error})", file=sys.stderr)
    print(f"reset: {changed if changed else 'nothing to do'}")


if __name__ == "__main__":
    main()
