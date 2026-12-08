#!/usr/bin/env python3
"""Erzeugt assets/content/search_index.json für die Themensuche der App.

Für jede Lektion des Lehrplans: Titel, Kurzbeschreibung und ein kompakter
Suchtext (Überschriften-/Erklärtext der Abschnitte, ohne Code). Die App
lädt nur diese eine Datei, statt hunderte Lektionen zu öffnen.

    python3 tool/build_search_index.py          # Index neu schreiben
    python3 tool/build_search_index.py --check  # nur prüfen (CI)
"""
import json
import os
import re
import sys

BASE = os.path.join(os.path.dirname(__file__), "..", "assets", "content")
OUT = os.path.join(BASE, "search_index.json")
MAX_TEXT = 1500  # Zeichen Erklärtext pro Lektion


def words(text):
    # Kleinschreibung, Satzzeichen raus, doppelte Wörter weg (Reihenfolge bleibt)
    seen, out = set(), []
    for w in re.findall(r"[\wäöüß#+]+", text.lower()):
        if len(w) > 2 and w not in seen:
            seen.add(w)
            out.append(w)
    return " ".join(out)


def build():
    cur = json.load(open(os.path.join(BASE, "curriculum.json"), encoding="utf-8"))
    entries = []
    for m in cur["modules"]:
        parts = [(lang, v) for lang, v in m.get("variants", {}).items()] or [("", m)]
        for lang, v in parts:
            for path in v.get("lessons", []):
                lesson = json.load(open(os.path.join(BASE, path), encoding="utf-8"))
                text = " ".join(s["content"] for s in lesson["sections"]
                                if s["type"] == "text")
                entries.append({
                    "path": path,
                    "module": m["id"],
                    **({"language": lang} if lang else {}),
                    "title": lesson["title"],
                    "summary": lesson["summary"],
                    "text": words(text)[:MAX_TEXT],
                })
    return {"lessons": entries}


def main():
    data = json.dumps(build(), ensure_ascii=False, separators=(",", ":")) + "\n"
    if "--check" in sys.argv:
        old = open(OUT, encoding="utf-8").read() if os.path.exists(OUT) else ""
        if old != data:
            print("search_index.json ist veraltet – bitte "
                  "`python3 tool/build_search_index.py` ausführen.")
            sys.exit(1)
        print("search_index.json ist aktuell.")
        return
    open(OUT, "w", encoding="utf-8").write(data)
    print(f"{len(json.loads(data)['lessons'])} Lektionen, {len(data) // 1024} KB")


if __name__ == "__main__":
    main()
