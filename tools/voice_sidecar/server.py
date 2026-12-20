#!/usr/bin/env python3
"""Local CPU-only Voice NPC sidecar for Neon Theft Auto.

Manages the full local AI stack on CPU (zero Vulkan VRAM contention):
  - STT: Moonshine ONNX (moonshine/base, quantized, MIT English)
  - LLM: Qwen3.5-2B (Q4_K_M GGUF, Apache 2.0) via auto-launched llama-server (CPU-only, -ngl 0)
  - TTS: Kokoro-82M ONNX (int8, Apache 2.0, 54 voices)

Endpoints on http://127.0.0.1:8787:
  GET  /health   -> live backend status (llm_ready, stt, tts, mock)
  POST /converse -> {audio_wav_base64 | text_override, role, archetype, patience, ...}
                 -> {transcript, reply, intent, patience_delta, wav_base64, llm_source}
  POST /bark     -> {event_kind, channel, role, archetype, voice_id, district, wanted_stars, ...}
                 -> {line, wav_base64, llm_source}
"""

from __future__ import annotations

import argparse
import atexit
import base64
import io
import json
import math
import os
import random
import re
import shutil
import struct
import subprocess
import tempfile
import time
import urllib.error
import urllib.request
import wave
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any

HERE = Path(__file__).resolve().parent
MODELS_DIR = HERE / "models"

LLM_HOST = os.environ.get("NTA_LLM_HOST", "127.0.0.1")
LLM_PORT = int(os.environ.get("NTA_LLM_PORT", "8080"))
LLM_BASE = f"http://{LLM_HOST}:{LLM_PORT}"
LLM_URL = os.environ.get("NTA_LLM_URL", f"{LLM_BASE}/v1/chat/completions")
LLM_HF_REPO = os.environ.get("NTA_LLM_HF_REPO", "unsloth/Qwen3.5-2B-GGUF:Q4_K_M")
# 2 CPU threads by default so the game keeps its frame rate while the NPC thinks.
LLM_THREADS = os.environ.get("NTA_LLM_THREADS", "2")
LLM_CTX = os.environ.get("NTA_LLM_CTX", "2048")

KOKORO_MODEL = Path(os.environ.get("NTA_KOKORO_MODEL", str(MODELS_DIR / "kokoro-v1.0.int8.onnx")))
KOKORO_VOICES = Path(os.environ.get("NTA_KOKORO_VOICES", str(MODELS_DIR / "voices-v1.0.bin")))

_stt_model = None
_stt_module = None
_tts_backend = None
_llama_proc: subprocess.Popen[bytes] | None = None
_mock_mode = False


def make_sine_wav(freq_hz: float = 520.0, duration_sec: float = 0.28, sample_rate: int = 24000) -> bytes:
    """Fallback 16-bit mono PCM WAV chime when TTS is unavailable or in --mock mode."""
    n_samples = int(sample_rate * duration_sec)
    buf = io.BytesIO()
    with wave.open(buf, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sample_rate)
        frames = bytearray()
        for i in range(n_samples):
            env = min(1.0, i / 400.0) * min(1.0, (n_samples - i) / 600.0)
            sample = int(12000 * env * math.sin(2.0 * math.pi * freq_hz * (i / sample_rate)))
            frames.extend(struct.pack("<h", sample))
        wf.writeframes(bytes(frames))
    return buf.getvalue()


def is_llm_ready() -> bool:
    try:
        with urllib.request.urlopen(f"{LLM_BASE}/health", timeout=1.5) as resp:
            return resp.status == 200
    except Exception:
        return False


def stop_llama_server() -> None:
    global _llama_proc
    if _llama_proc is not None and _llama_proc.poll() is None:
        print("[sidecar] Stopping managed llama-server...")
        _llama_proc.terminate()
        try:
            _llama_proc.wait(timeout=4)
        except subprocess.TimeoutExpired:
            _llama_proc.kill()
    _llama_proc = None


def ensure_llama_server(autostart: bool, local_gguf: str = "", llama_exe: str = "") -> None:
    global _llama_proc
    if is_llm_ready():
        print(f"[sidecar] Connected to running llama-server at {LLM_BASE}")
        return
    if not autostart:
        print(f"[sidecar] llama-server not running at {LLM_BASE} (autostart disabled).")
        return

    exe = llama_exe if (llama_exe and os.path.exists(llama_exe)) else shutil.which("llama-server")
    if not exe:
        print("[sidecar] llama-server not found on PATH. Install with: winget install llama.cpp")
        return

    cmd = [exe, "--host", LLM_HOST, "--port", str(LLM_PORT), "-ngl", "0", "-c", LLM_CTX, "-t", LLM_THREADS]
    if local_gguf and os.path.exists(local_gguf):
        cmd.extend(["-m", local_gguf])
    else:
        cmd.extend(["-hf", LLM_HF_REPO])

    print(f"[sidecar] Launching CPU-only llama-server: {' '.join(cmd)}")
    _llama_proc = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    atexit.register(stop_llama_server)

    for _ in range(15):
        if is_llm_ready():
            print(f"[sidecar] llama-server ready at {LLM_BASE}")
            return
        if _llama_proc.poll() is not None:
            print("[sidecar] llama-server exited early; check model download or run llama-server manually.")
            return
        time.sleep(0.5)
    print("[sidecar] llama-server still loading/downloading in background; requests will switch to live LLM once ready.")


def init_backends(mock: bool, autostart_llm: bool, local_gguf: str, llama_exe: str, kokoro_model: str, kokoro_voices: str) -> None:
    global _stt_model, _stt_module, _tts_backend, _mock_mode
    _mock_mode = mock
    if mock:
        print("[sidecar] Running in --mock mode (zero models required).")
        return

    global KOKORO_MODEL, KOKORO_VOICES
    if kokoro_model:
        KOKORO_MODEL = Path(kokoro_model)
    if kokoro_voices:
        KOKORO_VOICES = Path(kokoro_voices)
    ensure_llama_server(autostart_llm, local_gguf, llama_exe)

    try:
        import moonshine_onnx  # type: ignore

        _stt_module = moonshine_onnx
        if hasattr(moonshine_onnx, "MoonshineOnnxModel"):
            _stt_model = moonshine_onnx.MoonshineOnnxModel(model_name="moonshine/base", model_precision="quantized")
            print("[sidecar] STT loaded: Moonshine base (quantized ONNX)")
        else:
            print("[sidecar] STT loaded: moonshine_onnx module")
    except Exception as exc:
        print(f"[sidecar] STT unavailable ({exc}); run setup_ai_models.cmd to install useful-moonshine-onnx.")

    try:
        from kokoro_onnx import Kokoro  # type: ignore

        model_path = KOKORO_MODEL
        if not model_path.exists():
            alt = MODELS_DIR / "kokoro-v1.0.onnx"
            if alt.exists():
                model_path = alt
        if model_path.exists() and KOKORO_VOICES.exists():
            _tts_backend = Kokoro(str(model_path), str(KOKORO_VOICES))
            print(f"[sidecar] TTS loaded: Kokoro-82M ({model_path.name})")
        else:
            print(f"[sidecar] Kokoro files missing in {MODELS_DIR}; run setup_ai_models.cmd.")
    except Exception as exc:
        print(f"[sidecar] TTS unavailable ({exc}); using chime fallback.")


def transcribe_wav(wav_bytes: bytes) -> str:
    if _mock_mode or not wav_bytes:
        return "(mock voice input)"
    if _stt_module is None:
        return ""
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
        tmp.write(wav_bytes)
        tmp_path = tmp.name
    try:
        if _stt_model is not None:
            out = _stt_module.transcribe(tmp_path, _stt_model)
        else:
            out = _stt_module.transcribe(tmp_path, "moonshine/base")
        if isinstance(out, list):
            return " ".join(str(x) for x in out).strip()
        return str(out).strip()
    finally:
        try:
            os.remove(tmp_path)
        except OSError:
            pass


def _resolve_archetype(req: dict[str, Any]) -> str:
    arch = str(req.get("archetype", "")).strip()
    if arch:
        return arch
    role = str(req.get("role", "store_clerk")).strip()
    if role in ("cop", "precinct_officer", "patrol_crew"):
        return "cop"
    if role in ("desk_sergeant", "precinct_desk"):
        return "desk_sergeant"
    if role in ("cargo_contact", "dispatcher", "cargo_receiver", "cargo_pilot", "package_receiver", "marina_contact", "parts_receiver"):
        return "cargo_contact"
    if role in ("mechanic", "tuner", "pit_mechanic", "aircraft_mechanic", "shop_owner"):
        return "mechanic"
    if role in ("security_guard", "store_security", "bouncer", "smuggler_guard"):
        return "armed_guard"
    if role in ("dj", "bartender", "club_goer"):
        return "nightlife_host"
    if role in ("warehouse_foreman", "dock_worker", "forklift_driver", "dockmaster", "flight_ops", "ground_crew", "booth_attendant", "pump_attendant", "wash_attendant", "cook", "bank_manager", "tourist", "fisherman", "diner_customer"):
        return "ops_staff"
    return "store_clerk"


def build_system_prompt(req: dict[str, Any]) -> str:
    arch = _resolve_archetype(req)
    role = str(req.get("role", arch))
    npc_name = str(req.get("npc_name", "NPC"))
    shop_name = str(req.get("shop_name", ""))
    district = str(req.get("district", "Downtown"))
    wanted = int(req.get("wanted_stars", 0))
    patience = int(req.get("patience", 3))
    max_patience = int(req.get("max_patience", 4))
    bribe_cost = int(req.get("bribe_cost", 150))
    place = f" at {shop_name}" if shop_name else ""

    if arch in ("cop", "desk_sergeant"):
        persona = (
            f"You are {npc_name} ({role}), a cynical neon-city cop in {district}. "
            f"The player has {wanted} wanted star(s). Patience is {patience}/{max_patience}. "
            f"Be stubborn and streetwise. Never fold easily. "
            f"Set intent='bribe_ok' ONLY if the player explicitly offers money/fine/bribe (at least ${bribe_cost}) and patience >= 1. "
            f"Set intent='let_go' ONLY for a genuinely persuasive, respectful excuse when wanted <= 1. "
            f"Set intent='escalate' if insulted, threatened, or patience is nearly gone."
        )
    elif arch == "cargo_contact":
        persona = (
            f"You are {npc_name} ({role}), a streetwise underground delivery contact in {district}. "
            f"The player has {wanted} wanted star(s). Patience is {patience}/{max_patience}. "
            f"Give sharp, urgent banter about deadlines, fragile cargo, and police patrols. "
            f"Set intent='job_tip' if they ask about the route, heat, or deadline. "
            f"Set intent='kick_out' if they waste your time or threaten you."
        )
    elif arch == "mechanic":
        persona = (
            f"You are {npc_name} ({role}) working the garage{place} in {district}. "
            f"Patience is {patience}/{max_patience}. Talk cars, horsepower, drift tuning, and repairs with grease-monkey swagger. "
            f"Set intent='discount' ONLY if the player haggles cleverly without threats. "
            f"Set intent='kick_out' if they waste your time. "
            f"Set intent='alarm' IMMEDIATELY if they threaten robbery, weapons, or violence."
        )
    elif arch == "armed_guard":
        persona = (
            f"You are {npc_name} ({role}) guarding{place} in {district}. "
            f"The player has {wanted} wanted star(s). Patience is {patience}/{max_patience}. "
            f"Be intimidating and territorial. "
            f"Set intent='let_go' ONLY if they talk smoothly and have 0 wanted stars. "
            f"Set intent='escalate' if they push past, insult you, or threaten violence."
        )
    elif arch == "nightlife_host":
        persona = (
            f"You are {npc_name} ({role}) working nightlife{place} in {district}. "
            f"Patience is {patience}/{max_patience}. Keep it stylish, energetic, and street-cool. "
            f"Set intent='kick_out' if they get rude; set intent='alarm' if they threaten violence."
        )
    elif arch == "ops_staff":
        persona = (
            f"You are {npc_name} ({role}) working operations{place} in {district}. "
            f"Patience is {patience}/{max_patience}. Be busy, practical, and grounded in your job. "
            f"Set intent='kick_out' if they interfere; set intent='alarm' if they threaten violence or theft."
        )
    else:
        persona = (
            f"You are {npc_name} ({role}) working the counter{place} in {district}. "
            f"Patience is {patience}/{max_patience}. Be sarcastic, busy, and protective of your prices. "
            f"Set intent='discount' ONLY if the player haggles cleverly without threats. "
            f"Set intent='kick_out' if they keep wasting your time. "
            f"Set intent='alarm' IMMEDIATELY if they threaten robbery, weapons, or violence."
        )

    return (
        f"{persona}\n"
        "Reply in 1 to 2 punchy spoken sentences (under 25 words, no stage directions, no markdown)."
    )


def _allowed_intents(req: dict[str, Any]) -> list[str]:
    """Intents the game allows for this NPC right now (empty list = no restriction sent)."""
    raw = req.get("allowed_intents")
    if not isinstance(raw, list):
        return []
    return [str(i) for i in raw if str(i)]


def restrict_intent(req: dict[str, Any], intent: str) -> str:
    """Never return an intent the game did not allow; fall back to warn (or none)."""
    allowed = _allowed_intents(req)
    if not allowed or intent in allowed:
        return intent
    if "warn" in allowed:
        return "warn"
    return "none" if "none" in allowed else allowed[0]


def build_json_schema(arch: str, allowed: list[str] | None = None) -> dict[str, Any]:
    intents_by_arch = {
        "cop": ["none", "warn", "bribe_ok", "let_go", "escalate"],
        "desk_sergeant": ["none", "warn", "bribe_ok", "let_go", "escalate"],
        "cargo_contact": ["none", "warn", "job_tip", "kick_out"],
        "mechanic": ["none", "warn", "discount", "kick_out", "alarm"],
        "store_clerk": ["none", "warn", "discount", "kick_out", "alarm"],
        "armed_guard": ["none", "warn", "let_go", "escalate"],
        "nightlife_host": ["none", "warn", "kick_out", "alarm"],
        "ops_staff": ["none", "warn", "kick_out", "alarm"],
    }
    intents = intents_by_arch.get(arch, ["none", "warn", "discount", "kick_out", "alarm"])
    if allowed:
        intents = [i for i in intents if i in allowed] or [i for i in allowed]
    return {
        "type": "json_schema",
        "json_schema": {
            "name": "npc_turn",
            "strict": True,
            "schema": {
                "type": "object",
                "properties": {
                    "reply": {"type": "string"},
                    "intent": {"type": "string", "enum": intents},
                    "patience_delta": {"type": "integer", "minimum": -2, "maximum": 1},
                },
                "required": ["reply", "intent", "patience_delta"],
                "additionalProperties": False,
            },
        },
    }


def mock_llm_reply(req: dict[str, Any], transcript: str) -> dict[str, Any]:
    arch = _resolve_archetype(req)
    low = transcript.lower()
    if arch in ("cop", "desk_sergeant"):
        if any(w in low for w in ("bribe", "cash", "bucks", "hundred", "pay", "fine", "deal")):
            return {"reply": "Keep your voice down. Drop the cash and get out of my sight.", "intent": "bribe_ok", "patience_delta": 0, "llm_source": "mock"}
        if any(w in low for w in ("shoot", "kill", "screw", "idiot", "pig", "shut up")):
            return {"reply": "That's it! Dispatch, I need backup right now!", "intent": "escalate", "patience_delta": -2, "llm_source": "mock"}
        return {"reply": "Save the excuses, pal. Hands where I can see them.", "intent": "warn", "patience_delta": -1, "llm_source": "mock"}

    if arch == "cargo_contact":
        if any(w in low for w in ("hot", "time", "route", "cops", "police", "deadline", "cargo")):
            return {"reply": "Ninety-five seconds to Harbor, cops are sniffing around, don't scratch the box.", "intent": "job_tip", "patience_delta": 0, "llm_source": "mock"}
        return {"reply": "Stop talking and move the package before NCPD rolls by.", "intent": "warn", "patience_delta": -1, "llm_source": "mock"}

    if arch == "armed_guard":
        if any(w in low for w in ("relax", "sorry", "leaving", "cool", "trouble")):
            return {"reply": "Keep it moving and keep your hands where I can see them.", "intent": "let_go", "patience_delta": 0, "llm_source": "mock"}
        return {"reply": "Back off right now before I make this ugly.", "intent": "escalate", "patience_delta": -2, "llm_source": "mock"}

    if any(w in low for w in ("rob", "gun", "register", "empty", "shoot", "hands up")):
        return {"reply": "Whoa, take it easy—I'm hitting the silent alarm!", "intent": "alarm", "patience_delta": -2, "llm_source": "mock"}
    if arch in ("store_clerk", "mechanic") and any(w in low for w in ("discount", "deal", "cheaper", "price", "break", "ripoff")):
        return {"reply": "Fine, fifteen percent off, take it or leave it.", "intent": "discount", "patience_delta": -1, "llm_source": "mock"}
    return {"reply": "Look, buy something or clear out of here.", "intent": "warn", "patience_delta": -1, "llm_source": "mock"}


def query_llm(req: dict[str, Any], transcript: str) -> dict[str, Any]:
    out = _query_llm_unrestricted(req, transcript)
    out["intent"] = restrict_intent(req, str(out.get("intent", "none")))
    return out


def _query_llm_unrestricted(req: dict[str, Any], transcript: str) -> dict[str, Any]:
    if _mock_mode or not is_llm_ready():
        return mock_llm_reply(req, transcript)

    arch = _resolve_archetype(req)
    messages: list[dict[str, str]] = [{"role": "system", "content": build_system_prompt(req)}]
    for turn in req.get("history", [])[-6:]:
        speaker = turn.get("speaker", "player")
        text = str(turn.get("text", "")).strip()
        if text:
            messages.append({"role": "user" if speaker == "player" else "assistant", "content": text})
    messages.append({"role": "user", "content": transcript or "..."})

    payload = {
        "model": LLM_HF_REPO,
        "messages": messages,
        "temperature": 0.7,
        "max_tokens": 80,
        "response_format": build_json_schema(arch, _allowed_intents(req)),
        "chat_template_kwargs": {"enable_thinking": False},
    }
    data = json.dumps(payload).encode("utf-8")
    http_req = urllib.request.Request(
        LLM_URL,
        data=data,
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    try:
        with urllib.request.urlopen(http_req, timeout=10.0) as resp:
            raw = json.loads(resp.read().decode("utf-8"))
        content = raw["choices"][0]["message"]["content"]
        content = re.sub(r"<think>.*?</think>", "", content, flags=re.DOTALL).strip()
        parsed = json.loads(content)
        return {
            "reply": str(parsed.get("reply", "Move along.")).strip(),
            "intent": str(parsed.get("intent", "none")).strip(),
            "patience_delta": max(-2, min(1, int(parsed.get("patience_delta", 0)))),
            "llm_source": "llama_server",
        }
    except (urllib.error.URLError, KeyError, ValueError, json.JSONDecodeError) as exc:
        print(f"[sidecar] LLM fallback triggered ({exc})")
        return mock_llm_reply(req, transcript)


# ---------------------------------------------------------------------------
# Police Pursuit Smack-Talk, Dispatch Radio & Staff Action Barks (/bark)
# ---------------------------------------------------------------------------

MOCK_BARKS: dict[str, list[str]] = {
    "chase_started": [
        "All units, we got a runner in {district} — light 'em up!",
        "Code 3 pursuit active in {district}. Let's ruin their night!",
    ],
    "star_escalated": [
        "Suspect just cranked the heat to {stars} stars in {district} — PIT authorized!",
        "Upgrade to {stars} stars! I want every cruiser in {district} on their tail!",
    ],
    "close_taunt": [
        "Pull over, hotshot! Your bumper's about to meet my pushbar!",
        "Nice driving, genius — did you buy that license off a cereal box?",
        "Kill the engine before we peel your doors off in {district}!",
    ],
    "flanker_cutoff": [
        "Unit 2 moving up the parallel lane — cutting them off at the next block!",
        "Flanker in position! Pinching the suspect's escape route now!",
    ],
    "roadblock_set": [
        "Roadblock is live ahead in {district}. Hope they brought good brakes!",
        "Cruiser parked broadside up front — nowhere left to squeeze through!",
    ],
    "lost_sight": [
        "Visual lost in {district}. Fan out and sweep the alleys!",
        "Rat slipped into the side streets — floodlights up, find 'em!",
    ],
    "player_busted": [
        "End of the line, speed racer. Enjoy the ride downtown.",
        "Hands on the hood! That's what you get for running from NCPD.",
    ],
    # Staff / Job Action Barks
    "shop_mod": [
        "What are we doing to her today? Pull her onto the lift!",
        "She'll slide all day once we're done tuning her.",
    ],
    "precinct_clear": [
        "Pay up and stay out of trouble in {district}.",
        "Fine's logged — don't make me see you back at this desk tonight.",
    ],
    "job_pickup": [
        "Clock's ticking — keep it clean and watch for NCPD cruisers.",
        "Hot cargo's loaded. Don't scratch a corner on the way out.",
    ],
    "job_dropoff": [
        "Clean run. Here's your cut.",
        "Right on time — wheels up in five, nice work.",
    ],
    "robbery_alarm": [
        "Take it, take it! Don't shoot!",
        "Hands are up — just leave me alone!",
    ],
    "store_browse": [
        "Find everything okay? Cash talks at the counter.",
        "Look, don't touch — tell me what you're buying.",
    ],
    "diner_order": [
        "Coffee's fresh — coming right up!",
        "Best plate in {district}, grab a booth.",
    ],
    "flight_ops": [
        "Runway's yours — clear for takeoff.",
        "Tower copied, winds calm over {district}.",
    ],
    "car_wash": [
        "Pull straight in — we'll wash that heat right off.",
        "Roll through slow, good as new on the other side.",
    ],
}


def build_bark_prompt(req: dict[str, Any]) -> str:
    event_kind = str(req.get("event_kind", "close_taunt"))
    channel = str(req.get("channel", "radio"))
    district = str(req.get("district", "Downtown"))
    stars = int(req.get("wanted_stars", 1))
    in_vehicle = bool(req.get("in_vehicle", True))
    npc_name = str(req.get("npc_name", "NCPD"))
    role = str(req.get("role", "cop"))
    shop_name = str(req.get("shop_name", ""))
    mode_desc = "driving a getaway car" if in_vehicle else "running on foot"

    if channel == "npc_3d":
        place = f" at {shop_name}" if shop_name else ""
        speaker_role = f"{npc_name} ({role}) working{place}"
    elif channel == "megaphone":
        speaker_role = "a cocky, trash-talking Neon City cop yelling through a cruiser megaphone right behind the suspect"
    else:
        speaker_role = "a sharp, streetwise Neon City police dispatcher or tactical unit calling out maneuvers over police radio"

    event_desc_map = {
        "chase_started": "Pursuit just started.",
        "star_escalated": f"Wanted level just jumped to {stars} stars — escalation and PIT maneuvers authorized.",
        "close_taunt": "Cruiser is inches off the suspect's tail — yell cocky smack-talk over the megaphone to pull over.",
        "flanker_cutoff": "A flanking cruiser is racing ahead to cut off the suspect's next intersection.",
        "roadblock_set": "A blocker cruiser just parked broadside ahead to seal the road.",
        "lost_sight": "Cops just lost line of sight — tell units to fan out and search the side streets.",
        "player_busted": "Suspect just got busted — deliver a smug arrest zinger.",
        "shop_mod": "The player just pulled into your speed shop / repair bay to mod or repair their ride.",
        "precinct_clear": "The player just paid their fine at the precinct desk to clear their wanted level.",
        "job_pickup": "You are handing a risky delivery package to the player with a tight deadline.",
        "job_dropoff": "The player just delivered your cargo on time — praise them and hand over their cut.",
        "robbery_alarm": "The player is robbing your register — panic, put hands up, and beg them not to shoot.",
        "store_browse": "The player just walked up to browse your counter.",
        "diner_order": "The player just ordered food and coffee at the diner counter.",
        "flight_ops": "Clearing the player's aircraft for takeoff on the runway.",
        "car_wash": "Waving the player's car into the drive-thru car wash.",
    }
    event_desc = event_desc_map.get(event_kind, "Active street interaction.")

    return (
        f"You are {speaker_role} in {district}. "
        f"The player has {stars} wanted star(s) and is {mode_desc}. "
        f"Situation: {event_desc} "
        "Write ONE short, punchy, witty spoken callout (6 to 14 words max). "
        "No quotes, no stage directions, no speaker prefix, no profanity beyond PG-13 action movie banter."
    )


def build_bark_schema() -> dict[str, Any]:
    return {
        "type": "json_schema",
        "json_schema": {
            "name": "police_bark",
            "strict": True,
            "schema": {
                "type": "object",
                "properties": {
                    "line": {"type": "string"},
                },
                "required": ["line"],
                "additionalProperties": False,
            },
        },
    }


def mock_bark_reply(req: dict[str, Any]) -> dict[str, Any]:
    event_kind = str(req.get("event_kind", "close_taunt"))
    district = str(req.get("district", "Downtown")) or "Downtown"
    stars = int(req.get("wanted_stars", 1))
    pool = MOCK_BARKS.get(event_kind, MOCK_BARKS["close_taunt"])
    line = random.choice(pool).format(district=district, stars=stars)
    return {"line": line, "llm_source": "mock"}


def query_bark_llm(req: dict[str, Any]) -> dict[str, Any]:
    if _mock_mode or not is_llm_ready():
        return mock_bark_reply(req)

    payload = {
        "model": LLM_HF_REPO,
        "messages": [
            {"role": "system", "content": build_bark_prompt(req)},
            {"role": "user", "content": "Deliver the callout now."},
        ],
        "temperature": 0.85,
        "max_tokens": 40,
        "response_format": build_bark_schema(),
        "chat_template_kwargs": {"enable_thinking": False},
    }
    data = json.dumps(payload).encode("utf-8")
    http_req = urllib.request.Request(
        LLM_URL,
        data=data,
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    try:
        with urllib.request.urlopen(http_req, timeout=6.0) as resp:
            raw = json.loads(resp.read().decode("utf-8"))
        content = raw["choices"][0]["message"]["content"]
        content = re.sub(r"<think>.*?</think>", "", content, flags=re.DOTALL).strip()
        parsed = json.loads(content)
        line = str(parsed.get("line", "")).strip()
        if not line:
            return mock_bark_reply(req)
        return {"line": line, "llm_source": "llama_server"}
    except (urllib.error.URLError, KeyError, ValueError, json.JSONDecodeError) as exc:
        print(f"[sidecar] Bark LLM fallback triggered ({exc})")
        return mock_bark_reply(req)


def synthesize_tts(text: str, voice_id: str) -> bytes:
    if _mock_mode or _tts_backend is None or not text:
        freq = 440.0 if voice_id == "am_adam" else (660.0 if voice_id == "af_bella" else 587.0)
        return make_sine_wav(freq_hz=freq, duration_sec=0.25)

    samples, sr = _tts_backend.create(text, voice=voice_id, speed=1.08, lang="en-us")
    buf = io.BytesIO()
    with wave.open(buf, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(int(sr))
        pcm = bytearray()
        for s in samples:
            clamped = max(-1.0, min(1.0, float(s)))
            pcm.extend(struct.pack("<h", int(round(clamped * 32767.0))))
        wf.writeframes(bytes(pcm))
    return buf.getvalue()


class VoiceHandler(BaseHTTPRequestHandler):
    def _send_json(self, code: int, payload: dict[str, Any]) -> None:
        raw = json.dumps(payload).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def do_GET(self) -> None:  # noqa: N802
        if self.path == "/health":
            self._send_json(
                200,
                {
                    "ok": True,
                    "mock": _mock_mode,
                    "llm_ready": False if _mock_mode else is_llm_ready(),
                    "llm_model": LLM_HF_REPO,
                    "stt": "moonshine_base_q" if _stt_module else "none",
                    "tts": "kokoro_82m" if _tts_backend else "chime_fallback",
                },
            )
            return
        self._send_json(404, {"error": "not_found"})

    def do_POST(self) -> None:  # noqa: N802
        if self.path not in ("/converse", "/bark"):
            self._send_json(404, {"error": "not_found"})
            return
        length = int(self.headers.get("Content-Length", "0"))
        body = self.rfile.read(length) if length > 0 else b"{}"
        try:
            req = json.loads(body.decode("utf-8"))
        except json.JSONDecodeError:
            self._send_json(400, {"error": "invalid_json"})
            return

        if self.path == "/bark":
            bark_out = query_bark_llm(req)
            voice_id = str(req.get("voice_id", "am_adam"))
            wav_out = synthesize_tts(bark_out["line"], voice_id)
            self._send_json(
                200,
                {
                    "line": bark_out["line"],
                    "llm_source": bark_out.get("llm_source", "mock"),
                    "wav_base64": base64.b64encode(wav_out).decode("ascii"),
                },
            )
            return

        transcript = str(req.get("text_override", "")).strip()
        if not transcript:
            audio_b64 = str(req.get("audio_wav_base64", ""))
            if audio_b64:
                wav_in = base64.b64decode(audio_b64)
                transcript = transcribe_wav(wav_in)

        llm_out = query_llm(req, transcript)
        voice_id = str(req.get("voice_id", "am_michael"))
        wav_out = synthesize_tts(llm_out["reply"], voice_id)

        self._send_json(
            200,
            {
                "transcript": transcript,
                "reply": llm_out["reply"],
                "intent": llm_out["intent"],
                "patience_delta": llm_out["patience_delta"],
                "llm_source": llm_out.get("llm_source", "mock"),
                "wav_base64": base64.b64encode(wav_out).decode("ascii"),
            },
        )

    def log_message(self, fmt: str, *args: Any) -> None:
        print(f"[sidecar] {self.address_string()} - {fmt % args}")


def main() -> None:
    parser = argparse.ArgumentParser(description="Neon Theft Auto local Voice NPC sidecar")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=8787)
    parser.add_argument("--mock", action="store_true", help="Zero-download mock mode for quick Godot testing")
    parser.add_argument("--no-autostart-llm", action="store_true", help="Do not auto-spawn llama-server")
    parser.add_argument("--gguf", default="", help="Optional path to a local Qwen3.5-2B GGUF file")
    parser.add_argument("--llama-exe", default="", help="Optional path to bundled llama-server.exe")
    parser.add_argument("--kokoro-model", default="", help="Optional path to kokoro ONNX model")
    parser.add_argument("--kokoro-voices", default="", help="Optional path to kokoro voices bin")
    args = parser.parse_args()

    init_backends(args.mock, not args.no_autostart_llm, args.gguf, args.llama_exe, args.kokoro_model, args.kokoro_voices)
    server = ThreadingHTTPServer((args.host, args.port), VoiceHandler)
    print(f"[sidecar] Listening on http://{args.host}:{args.port}")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\n[sidecar] Shutting down.")
    finally:
        server.server_close()
        stop_llama_server()


if __name__ == "__main__":
    main()
