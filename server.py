"""Local Kokoro TTS HTTP server.

POST   /speak    {"text": "...", "voice": "af_heart", "speed": 1.0}
POST   /stop
GET    /health
GET    /voices
GET    /config
POST   /config   {"voice": "...", "speed": 1.0}   (partial ok)
"""
from __future__ import annotations

import json
import logging
import subprocess
import tempfile
import threading
import uuid
from pathlib import Path

import soundfile as sf
from flask import Flask, jsonify, request
from kokoro_onnx import Kokoro

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
log = logging.getLogger("tts")

ROOT = Path.home() / ".local/tts"
MODEL_DIR = ROOT / "models"
MODEL_PATH = MODEL_DIR / "kokoro-v1.0.onnx"
VOICES_PATH = MODEL_DIR / "voices-v1.0.bin"
CONFIG_PATH = ROOT / "config.json"

DEFAULTS = {"voice": "af_heart", "speed": 1.0, "lang": "en-us"}

if not MODEL_PATH.exists() or not VOICES_PATH.exists():
    raise SystemExit(
        f"Missing model files. Expected:\n  {MODEL_PATH}\n  {VOICES_PATH}\n"
        "Run download_models.sh first."
    )


def load_config() -> dict:
    cfg = dict(DEFAULTS)
    if CONFIG_PATH.exists():
        try:
            cfg.update(json.loads(CONFIG_PATH.read_text()))
        except Exception as e:
            log.warning("config load failed: %s", e)
    return cfg


def save_config(cfg: dict) -> None:
    CONFIG_PATH.write_text(json.dumps(cfg, indent=2))


log.info("Loading Kokoro model...")
kokoro = Kokoro(str(MODEL_PATH), str(VOICES_PATH))
log.info("Kokoro ready.")

config = load_config()
log.info("Config: %s", config)

app = Flask(__name__)
_proc: subprocess.Popen | None = None
_lock = threading.Lock()
_cfg_lock = threading.Lock()


def _stop_current() -> bool:
    global _proc
    with _lock:
        if _proc is not None and _proc.poll() is None:
            _proc.terminate()
            try:
                _proc.wait(timeout=1.0)
            except subprocess.TimeoutExpired:
                _proc.kill()
            return True
    return False


@app.post("/speak")
def speak():
    global _proc
    data = request.get_json(force=True, silent=True) or {}
    text = (data.get("text") or "").strip()

    with _cfg_lock:
        voice = data.get("voice") or config["voice"]
        speed = float(data.get("speed") or config["speed"])
        lang = data.get("lang") or config["lang"]

    if not text:
        return jsonify({"error": "no text"}), 400

    _stop_current()
    log.info("speak voice=%s speed=%s len=%d", voice, speed, len(text))
    samples, sample_rate = kokoro.create(text, voice=voice, speed=speed, lang=lang)
    out = Path(tempfile.gettempdir()) / f"tts-{uuid.uuid4().hex}.wav"
    sf.write(str(out), samples, sample_rate)

    with _lock:
        _proc = subprocess.Popen(["afplay", str(out)])
    return jsonify({"ok": True, "file": str(out), "samples": len(samples)})


@app.post("/stop")
def stop():
    return jsonify({"ok": True, "stopped": _stop_current()})


@app.get("/health")
def health():
    return jsonify({"ok": True})


@app.get("/voices")
def voices():
    return jsonify({"voices": sorted(kokoro.get_voices())})


@app.get("/config")
def get_config():
    with _cfg_lock:
        return jsonify(config)


@app.post("/config")
def set_config():
    data = request.get_json(force=True, silent=True) or {}
    allowed = {"voice", "speed", "lang"}
    updates = {k: v for k, v in data.items() if k in allowed}
    if "speed" in updates:
        updates["speed"] = float(updates["speed"])
    if "voice" in updates and updates["voice"] not in kokoro.get_voices():
        return jsonify({"error": f"unknown voice: {updates['voice']}"}), 400

    with _cfg_lock:
        config.update(updates)
        save_config(config)
        snapshot = dict(config)
    log.info("config updated: %s", updates)
    return jsonify(snapshot)


if __name__ == "__main__":
    app.run(host="127.0.0.1", port=8765, threaded=True)
