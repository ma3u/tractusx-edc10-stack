#!/usr/bin/env python3
"""Narrate the Tractus-X Community Days deck in the presenter's voice, with captions.

Reads presentation/narration-source.json: one entry per visible slide, keyed by the slide's data-id-slide. Every
cue is one sentence: "text" is the caption, "say" (when present) is what the voice speaks instead, and "frag" is the
slide's build step to show when the sentence starts. "pronounce" rewrites acronyms in the spoken text only (EDC to
E-D-C), longest first, when a cue has no "say". Each slide goes to ElevenLabs' text-to-speech "with-timestamps"
endpoint, which returns the audio and the start time of every character. Writes:

    presentation/audio/<id>.mp3     the narration of one slide
    presentation/narration.json     cue times, captions and build steps, for the deck's player

A slide whose spoken text, model and voice settings did not change keeps its audio. The key comes from
ELEVENLABS_API_KEY in the environment, else from ~/projects/tractus-x/.env, and is never printed. The voice is the account voice named "voice_name" in
the source file, or NARRATION_VOICE_ID.

    python3 tools/narrate-deck.py                  # every slide not already spoken
    python3 tools/narrate-deck.py tx-ci tx-params  # only these, spoken again
"""
import base64, hashlib, json, os, pathlib, re, sys, urllib.error, urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
DECK = ROOT / "presentation"
SOURCE = DECK / "narration-source.json"
OUT_JSON = DECK / "narration.json"
FORMAT = "mp3_44100_128"

key = os.environ.get("ELEVENLABS_API_KEY")
ENV_FILE = pathlib.Path.home() / "projects/tractus-x/.env"  # local, outside the repository
if not key and ENV_FILE.exists():
    for line in ENV_FILE.read_text().splitlines():
        if line.startswith("ELEVENLABS_API_KEY="):
            key = line.split("=", 1)[1].strip().strip("\"'")
if not key:
    sys.exit(f"no ELEVENLABS_API_KEY in the environment or in {ENV_FILE}")
HEADERS = {"xi-api-key": key, "Content-Type": "application/json"}

src = json.loads(SOURCE.read_text())
ids = [s["id"] for s in src["slides"]]
only = set(sys.argv[1:])
unknown = only - set(ids)
if unknown:
    sys.exit(f"unknown slide ids: {', '.join(sorted(unknown))}")

# Acronyms and versions, longest first, as whole words: "EDC 0.x" before "EDC", "BPNs" before "BPN".
RULES = [(re.compile(r"(?<![\w-])" + re.escape(k) + r"(?![\w-])"), v)
         for k, v in sorted(src.get("pronounce", {}).items(), key=lambda kv: -len(kv[0]))]


def spoken(cue: dict) -> str:
    if "say" in cue:
        return cue["say"]
    text = cue["text"]
    for rx, repl in RULES:
        text = rx.sub(repl, text)
    return text


def spoken_key(cues: list) -> str:
    """What the audio depends on: the spoken sentences, where they break, the model, the voice and its settings."""
    what = [[spoken(c) for c in cues], src["model"], src["voice_settings"], src["voice_name"]]
    return hashlib.sha256(json.dumps(what, ensure_ascii=False, sort_keys=True).encode()).hexdigest()[:16]


def timed(cues: list, times: list) -> list:
    """The source cues with their start and end; captions and build steps always come from the source."""
    out = []
    for cue, t in zip(cues, times):
        c = {"start": t["start"], "end": t["end"], "text": cue["text"]}
        if "frag" in cue:
            c["frag"] = cue["frag"]
        out.append(c)
    return out


voice = os.environ.get("NARRATION_VOICE_ID")
if not voice:
    req = urllib.request.Request("https://api.elevenlabs.io/v1/voices", headers=HEADERS)
    with urllib.request.urlopen(req, timeout=60) as r:
        voices = json.load(r)["voices"]
    match = [v for v in voices if v["name"].strip().lower() == src["voice_name"].lower()]
    if not match:
        sys.exit(f"no voice named {src['voice_name']!r}; the account has: " + ", ".join(v["name"] for v in voices))
    voice = match[0]["voice_id"]
    print(f"voice: {match[0]['name']}")

previous = {}
if OUT_JSON.is_file():
    previous = {s["id"]: s for s in json.loads(OUT_JSON.read_text())["slides"]}
(DECK / "audio").mkdir(exist_ok=True)

def save(by_id):
    slides = [by_id[i] for i in ids if i in by_id]
    OUT_JSON.write_text(json.dumps({"language": src["language"], "slides": slides}, ensure_ascii=False, indent=1) + "\n")
    return slides


result = {}
for slide in src["slides"]:
    sid, cues = slide["id"], slide["cues"]
    audio = f"audio/{sid}.mp3"
    k = spoken_key(cues)
    old = previous.get(sid)
    if only and sid not in only:
        if old:  # not asked for this time: keep what was there
            result[sid] = old
        continue
    if old and not only and old.get("spoken") == k and (DECK / old["audio"]).is_file():
        result[sid] = {**old, "cues": timed(cues, old["cues"])}
        print(f"{sid:14s} audio kept, cues refreshed")
        continue
    # One request per slide; remember where each sentence starts in the spoken text.
    text, spans = "", []
    for cue in cues:
        if text:
            text += " "
        spans.append((len(text), len(text) + len(spoken(cue))))
        text += spoken(cue)
    req = urllib.request.Request(
        f"https://api.elevenlabs.io/v1/text-to-speech/{voice}/with-timestamps?output_format={FORMAT}",
        data=json.dumps({"text": text, "model_id": src["model"], "language_code": src["language"],
                         "voice_settings": src["voice_settings"]}).encode(),
        headers=HEADERS,
    )
    try:
        with urllib.request.urlopen(req, timeout=180) as r:
            body = json.load(r)
    except urllib.error.HTTPError as e:
        # Keep what is spoken already (its audio is written), and the old entries of the slides not reached:
        # a quota error then costs nothing twice, and the next run speaks only what is still missing.
        save({**previous, **result})
        sys.exit(f"{sid}: HTTP {e.code} {e.read()[:300]!r}")
    (DECK / audio).write_bytes(base64.b64decode(body["audio_base64"]))
    al = body["alignment"]
    starts, ends = al["character_start_times_seconds"], al["character_end_times_seconds"]
    if len(al["characters"]) != len(text):
        sys.exit(f"{sid}: alignment has {len(al['characters'])} characters for {len(text)} sent")
    duration = round(ends[-1], 3)
    times = []
    for i, (a, _b) in enumerate(spans):
        # A caption stays up until the next sentence starts, so it never flickers off between them.
        end = starts[spans[i + 1][0]] if i + 1 < len(spans) else duration
        times.append({"start": round(starts[a], 3), "end": round(end, 3)})
    result[sid] = {"id": sid, "audio": audio, "duration": duration, "spoken": k, "cues": timed(cues, times)}
    print(f"{sid:14s} {duration:6.1f}s  {len(text)} characters")

slides = save(result)
total = sum(s["duration"] for s in slides)
print(f"{len(slides)} slides, {int(total // 60)}:{int(total % 60):02d} of narration; {OUT_JSON.relative_to(ROOT)}")
