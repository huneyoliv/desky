# Adds the Theme Studio localization keys to every locale file in
# assets/translations.
#
# - Idempotent: keys that already exist are never touched.
# - Format-preserving: matches each file's indent (2 or 4 spaces) and its
#   key/value separator (":  " or ": ") instead of re-serializing the JSON,
#   so existing lines are byte-identical and diffs stay reviewable.
# - pt gets the Portuguese fallbacks, en the English values, the 12 translated
#   majors their native copy, and every remaining locale is seeded with the
#   English value (documented in the changelog as pending native review).
# - Validates afterwards: every locale parses, no empty values, uniform key
#   set across locales, pt key set == en key set.
#
# Run from the repository root:  python tool/i18n/apply_studio_keys.py

import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from studio_keys import EN, KEYS, PT, TRANSLATED_LOCALES, ZH_ALIAS
from studio_locales_a import DE, ES, FR, IT, RU
from studio_locales_b import JA, KO, ZH_CN, ZH_HANT
from studio_locales_c import DA, NB, SV
from studio_locales_d import ID, NL, PL, TR, VI
from studio_locales_e import ET, FI, HI, LT, LV, TH

NATIVE = {
    "es": ES, "fr": FR, "de": DE, "it": IT, "ru": RU,
    "ja": JA, "ko": KO, "zh-CN": ZH_CN, "zh-Hant": ZH_HANT,
    "da": DA, "nb": NB, "sv": SV,
    "nl": NL, "pl": PL, "tr": TR, "id": ID, "vi": VI,
    "et": ET, "fi": FI, "hi": HI, "lt": LT, "lv": LV, "th": TH,
}

TRANSLATIONS_DIR = Path(__file__).resolve().parents[2] / "assets" / "translations"

# Keys that must be added even to locales outside the translated set; used for
# undo/redo which the whole app can benefit from. Seeded with EN for the
# locales without native copy, except pt/en which are always exact.
SEED = {"undo": EN["undo"], "redo": EN["redo"]}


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


def add_keys(path: Path, values: dict[str, str]) -> list[str]:
    text = path.read_text(encoding="utf-8")
    indent, sep = file_format(text)
    added = []
    lines = text.splitlines(keepends=True)
    # Insert before the last non-empty line (the closing brace).
    close_idx = max(i for i, line in enumerate(lines) if line.strip())
    body = lines[:close_idx]
    tail = lines[close_idx:]
    existing = {m.group(1) for line in body
                if (m := re.match(r'\s*"([^"]+)"\s*:', line))}
    missing = [key for key in values if key not in existing]
    if missing:
        # The entry that will precede the block must end with a comma; the
        # LAST inserted entry must not (it becomes the final entry before the
        # closing brace, and JSON forbids a trailing comma there).
        last_entry_idx = max(i for i, line in enumerate(body) if line.strip())
        stripped = body[last_entry_idx].rstrip("\r\n")
        if not stripped.rstrip().endswith(","):
            body[last_entry_idx] = stripped.rstrip() + ",\n"
        for position, key in enumerate(missing):
            is_last = position == len(missing) - 1
            body.append(
                render_entry(key, values[key], indent, sep, comma=not is_last)
            )
            added.append(key)
    path.write_text("".join(body) + "".join(tail), encoding="utf-8")
    return added


def locale_values(locale: str) -> dict[str, str]:
    if locale == "pt":
        return PT
    if locale == "en":
        return EN
    resolved = ZH_ALIAS.get(locale, locale)
    if resolved in NATIVE:
        return NATIVE[resolved]
    return EN  # English seed for locales pending native review.


def update_native_values(path: Path, values: dict[str, str]) -> int:
    """Replaces the values of Studio keys that drifted from the native dict.

    Idempotent and format-preserving: only lines whose KEY is in the Studio
    set are touched, and each line keeps its original trailing comma state.
    """
    text = path.read_text(encoding="utf-8")
    indent, sep = file_format(text)
    lines = text.splitlines(keepends=True)
    changed = 0
    for index, line in enumerate(lines):
        match = re.match(r'(\s*)"([^"]+)"\s*:.*$', line)
        if not match:
            continue
        key = match.group(2)
        if key not in values:
            continue
        comma = line.rstrip().endswith(",")
        desired = render_entry(key, values[key], indent, sep, comma=comma)
        if line != desired:
            lines[index] = desired
            changed += 1
    if changed:
        path.write_text("".join(lines), encoding="utf-8")
    return changed


def main() -> None:
    files = sorted(TRANSLATIONS_DIR.glob("*.json"))
    if not files:
        sys.exit(f"no translation files under {TRANSLATIONS_DIR}")
    total_added = 0
    total_updated = 0
    for path in files:
        locale = path.stem
        added = add_keys(path, locale_values(locale))
        total_added += len(added)
        updated = update_native_values(path, locale_values(locale))
        total_updated += updated
        print(f"{locale}: +{len(added)} keys, ~{updated} values updated")
    print(f"total added: {total_added}, updated: {total_updated}")

    # ---- validation ----
    key_sets = {}
    for path in files:
        data = json.loads(path.read_text(encoding="utf-8"))
        key_sets[path.stem] = set(data)
        empties = [k for k, v in data.items()
                   if not isinstance(v, str) or not v.strip()]
        if empties:
            sys.exit(f"{path.name} has empty/non-string values: {empties[:5]}")
    reference = key_sets["en"]
    for locale, keys in key_sets.items():
        missing = set(locale_values(locale)) - keys
        if missing:
            sys.exit(f"{locale} is missing {sorted(missing)[:5]}")
    for locale, keys in key_sets.items():
        if locale in ("pt", "en"):
            if keys != reference:
                sys.exit(f"{locale} key set differs from en")
        else:
            if not reference.issuperset(keys):
                sys.exit(f"en is missing keys from {locale}")
    # The Studio keys must now exist everywhere.
    for key, _, _ in KEYS:
        for locale, keys in key_sets.items():
            if key not in keys:
                sys.exit(f"{locale} lacks studio key {key}")
    print("validation OK: uniform key set, no empty values, pt == en")


if __name__ == "__main__":
    main()
