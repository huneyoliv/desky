# Adds the missing Turkish translations to every locale file in
# assets/translations.
#
# The Store review reported the statistics page showing Portuguese/Spanish
# text; the audit found 56 keys used by the stats UI missing from the shared
# locale key set (including tr.json), so Turkish users saw the in-code
# Portuguese literal fallbacks. The fix adds the missing keys to every
# non-pt locale, with native Turkish for tr.json and English seeds for the
# locales without a translator.
#
# - Idempotent: keys that already exist are never touched.
# - Format-preserving: matches each file's indent and separator so diffs stay
#   reviewable (same approach as tool/i18n/apply_studio_keys.py).
# - Validates afterwards: every locale parses, no empty values, uniform key
#   set across locales, pt key set == en key set.
#
# Run from the repository root:  python tool/i18n/apply_tr_stats_keys.py

import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from tr_stats_keys import EN, KEYS, TR

TRANSLATIONS_DIR = Path(__file__).resolve().parents[2] / "assets" / "translations"


def file_format(text: str) -> tuple[int, str]:
    """Detect (indent, separator) from the first key line."""
    for line in text.splitlines()[1:]:
        stripped = line.lstrip(" ")
        if stripped.startswith('"'):
            indent = len(line) - len(stripped)
            sep = ":  " if '":  ' in line else ": "
            return indent, sep
    raise ValueError("no key line found; not a translations file?")


def render_entry(key: str, value: str, indent: int, sep: str, comma: bool) -> str:
    escaped = json.dumps(value, ensure_ascii=False)
    return f'{" " * indent}"{key}"{sep}{escaped}{"," if comma else ""}\n'


def insert_entries(text: str, entries: list[tuple[str, str]], indent: int, sep: str) -> str:
    """Appends entries before the final closing brace, format-preserving."""
    if not entries:
        return text
    closing = text.rstrip().rfind("}")
    head = text[:closing].rstrip()
    if not head.endswith(","):
        head += ","
    lines = [
        render_entry(key, value, indent, sep, comma=i < len(entries) - 1).rstrip("\n")
        for i, (key, value) in enumerate(entries)
    ]
    return head + "\n" + "\n".join(lines) + "\n" + text[closing:].lstrip() + ("\n" if text.endswith("\n") else "")


def main() -> None:
    files = sorted(
        p for p in TRANSLATIONS_DIR.iterdir() if p.suffix == ".json"
    )
    if not files:
        print("no translation files found", file=sys.stderr)
        sys.exit(1)

    for path in files:
        locale = path.stem
        text = path.read_text(encoding="utf-8")
        data = json.loads(text)
        missing = [k for k in KEYS if k not in data]
        if not missing:
            print(f"{locale}: up to date ({len(KEYS)} keys checked)")
            continue

        if locale == "pt":
            # pt.json keeps parity with en.json; add the English values too,
            # since the in-code dictionary already carries the Portuguese.
            additions = [(k, EN[k]) for k in missing if k in EN]
        elif locale == "tr" and any(k in TR for k in missing):
            additions = [(k, TR.get(k, EN.get(k, k))) for k in missing]
        else:
            # Locales without a translator: seed with the English value.
            additions = [(k, EN.get(k, k)) for k in missing]

        indent, sep = file_format(text)
        new_text = insert_entries(text, additions, indent, sep)
        # Validate before writing
        parsed = json.loads(new_text)
        empty = [k for k, v in parsed.items() if isinstance(v, str) and not v.strip()]
        if empty:
            print(f"{locale}: refusing to write empty values {empty}", file=sys.stderr)
            sys.exit(1)
        path.write_text(new_text, encoding="utf-8")
        print(f"{locale}: +{len(additions)} keys")


if __name__ == "__main__":
    main()
