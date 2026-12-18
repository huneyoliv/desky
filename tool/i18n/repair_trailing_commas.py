# Repairs locale JSON files broken by insertion mistakes:
# - "Expecting ',' delimiter" at a line start: the entry on the previous line
#   lacks a trailing comma -> append one.
# - "Expecting property name" at a line start: the previous line ends with a
#   comma right before a closing brace -> remove that comma.
# Loops until the file parses; only touches files that fail to parse.

import json
from pathlib import Path

TRANSLATIONS_DIR = Path(__file__).resolve().parents[2] / "assets" / "translations"


def repair_file(path: Path) -> bool:
    text = path.read_text(encoding="utf-8")
    try:
        json.loads(text)
        return False
    except json.JSONDecodeError:
        pass
    for _ in range(256):
        try:
            json.loads(text)
            break
        except json.JSONDecodeError as error:
            lines = text.splitlines(keepends=True)
            if error.msg == "Expecting ',' delimiter":
                target = error.lineno - 2  # line before the complaint
                offender = lines[target].rstrip("\r\n")
                if not offender.rstrip().endswith((",", "{", "[")):
                    lines[target] = offender.rstrip() + ",\n"
                else:
                    raise
            elif error.msg == "Expecting property name enclosed in double quotes":
                target = error.lineno - 2
                offender = lines[target].rstrip("\r\n")
                if offender.rstrip().endswith(","):
                    lines[target] = offender.rstrip()[:-1] + "\n"
                else:
                    raise
            else:
                raise
            text = "".join(lines)
    json.loads(text)  # final guarantee
    path.write_text(text, encoding="utf-8")
    return True


def main() -> None:
    fixed = []
    for path in sorted(TRANSLATIONS_DIR.glob("*.json")):
        if repair_file(path):
            fixed.append(path.name)
    print(f"repaired: {fixed if fixed else 'none needed'}")


if __name__ == "__main__":
    main()
