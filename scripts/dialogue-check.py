#!/usr/bin/env python3
"""DC-0147: second half of the spoken-dialogue check.

Reads a folder written by the DialogueLiveCheck test (manifest.json and the
takes), transcribes every take back to text on this Mac, compares it with the
script line, measures length and pace, and writes report.html to listen from.

    uv run --with mlx-whisper scripts/dialogue-check.py "<results folder>"

A take counts as accurate when the words heard match the words written.
Transcription of Malayalam is much less reliable than English, so a low score
there is a reason to listen, not proof of a fault.
"""
import difflib, html, json, re, sys, unicodedata, wave
from pathlib import Path

MODEL = "mlx-community/whisper-large-v3-turbo"
NUMBERS = {"zero": "0", "one": "1", "two": "2", "three": "3", "four": "4", "five": "5", "six": "6", "seven": "7",
           "eight": "8", "nine": "9", "ten": "10", "twenty": "20", "thirty": "30", "forty": "40", "fifty": "50",
           "sixty": "60", "seventy": "70", "eighty": "80", "ninety": "90", "hundred": "100"}
LANGUAGES = {"english": "en", "malayalam": "ml", "hindi": "hi", "tamil": "ta"}


def words(text):
    text = unicodedata.normalize("NFC", text).lower()
    for word, digits in NUMBERS.items():
        text = re.sub(rf"\b{word}\b", digits, text)
    return re.findall(r"[^\W_]+(?:['’][^\W_]+)?", text)


def match(written, heard):
    a, b = words(written), words(heard)
    if not a:
        return 0.0
    return round(difflib.SequenceMatcher(None, a, b).ratio(), 2)


def seconds(path):
    try:
        with wave.open(str(path)) as w:
            return round(w.getnframes() / w.getframerate(), 2)
    except Exception:
        return None


def language_of(text, project_languages):
    if re.search(r"[ഀ-ൿ]", text):
        return "ml"
    if re.search(r"[ऀ-ॿ]", text):
        return "hi"
    if re.search(r"[஀-௿]", text):
        return "ta"
    return "en"


def main(folder):
    folder = Path(folder)
    manifest = json.loads((folder / "manifest.json").read_text())
    import mlx_whisper

    def hear(name, language):
        if not name:
            return None
        path = folder / name
        try:
            result = mlx_whisper.transcribe(str(path), path_or_hf_repo=MODEL, language=language)
            heard = result["text"].strip()
        except Exception:
            return {"file": name, "heard": "(not audio: " + path.read_bytes()[:120].decode("utf-8", "replace") + ")",
                    "seconds": None}
        return {"file": name, "heard": heard, "seconds": seconds(path)}

    rows = []
    for take in manifest["takes"]:
        language = language_of(take["text"], manifest.get("languages", []))
        row = dict(take, language=language)
        for kind in ("plain", "directed"):
            result = hear(take.get(kind + "File"), language)
            if result:
                result["match"] = match(take["text"], result["heard"])
                count = len(words(take["text"]))
                if result["seconds"]:
                    result["wordsPerSecond"] = round(count / result["seconds"], 2)
                # The instruction must never be spoken aloud.
                instruction = take.get(kind + "Instruction") or ""
                lead = " ".join(words(instruction)[:3])
                result["instructionSpoken"] = bool(lead) and lead in " ".join(words(result["heard"]))
            row[kind] = result
        rows.append(row)

    (folder / "results.json").write_text(json.dumps(rows, ensure_ascii=False, indent=2))

    def cell(result):
        if not result:
            return "<td class=none>no take</td>"
        flag = ""
        if result["match"] < 0.9:
            flag += " <b class=bad>words differ</b>"
        if result.get("instructionSpoken"):
            flag += " <b class=bad>instruction spoken aloud</b>"
        pace = f' · {result["wordsPerSecond"]} words/s' if result.get("wordsPerSecond") else ""
        return (f'<td><audio controls preload=none src="{html.escape(result["file"])}"></audio>'
                f'<div class=meta>{result["seconds"]} s{pace} · match {result["match"]}{flag}</div>'
                f'<div class=heard>heard: {html.escape(result["heard"])}</div></td>')

    body = []
    for row in rows:
        tags = f' <span class=tags>({html.escape(", ".join(row["tags"]))})</span>' if row["tags"] else ""
        body.append(
            f'<tr><td><b>{html.escape(row["label"])} · {html.escape(row["character"])}</b>'
            f' <span class=tags>voice {html.escape(row["voice"])}</span>{tags}'
            f'<div class=line>{html.escape(row["text"])}</div>'
            f'<div class=direction>direction: {html.escape(row.get("direction") or "none")}</div></td>'
            f'{cell(row.get("plain"))}{cell(row.get("directed"))}</tr>')
    page = f"""<!doctype html><meta charset=utf-8><title>Dialogue voice check</title>
<style>
body{{font:14px -apple-system,sans-serif;background:#1a1a1a;color:#ddd;margin:24px}}
table{{border-collapse:collapse;width:100%}} td,th{{border-top:1px solid #3a3a3a;padding:10px;vertical-align:top;text-align:left}}
.line{{font-size:16px;margin:6px 0}} .direction{{color:#6cc}} .meta,.heard,.tags{{color:#999;font-size:12px}}
.bad{{color:#f77}} .none{{color:#777}} audio{{width:260px}}
</style>
<h2>{html.escape(manifest["project"])} — {html.escape(manifest["scene"])}</h2>
<p class=meta>text service {html.escape(manifest["textService"])} · voice service {html.escape(manifest["voiceService"])} ·
director rules v{manifest["directorVersion"]} · heard-back text by Whisper on this Mac</p>
<table><tr><th>Line</th><th>Script only</th><th>With the scene's direction</th></tr>{"".join(body)}</table>"""
    (folder / "report.html").write_text(page)
    low = [r["label"] for r in rows for k in ("plain", "directed") if r.get(k) and r[k]["match"] < 0.9]
    print(f"{len(rows)} lines, takes with differing words: {low or 'none'}; report: {folder / 'report.html'}")


if __name__ == "__main__":
    main(sys.argv[1])
