#!/usr/bin/env python3
"""Quick smoke test for the local Voice NPC sidecar (/health, /converse, /bark + cache, 6-station radio)."""

import base64
import json
import sys
import time
import urllib.request

BASE = "http://127.0.0.1:8787"


def _post(path: str, payload: dict) -> dict:
    req = urllib.request.Request(
        f"{BASE}{path}",
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=10.0) as resp:
        return json.loads(resp.read().decode("utf-8"))


def main() -> int:
    with urllib.request.urlopen(f"{BASE}/health", timeout=5.0) as resp:
        health = json.loads(resp.read().decode("utf-8"))
    print("Health:", json.dumps(health))

    with urllib.request.urlopen(f"{BASE}/radio/config", timeout=5.0) as resp:
        rcfg = json.loads(resp.read().decode("utf-8"))
    stations = rcfg.get("stations", {})
    assert len(stations) == 6, f"Expected 6 radio stations, got {len(stations)}"
    print("Radio stations loaded:", ", ".join(stations.keys()))

    for label, payload in [
        (
            "Cop Bribe",
            {
                "role": "cop",
                "archetype": "cop",
                "npc_name": "NCPD Officer",
                "voice_id": "am_adam",
                "wanted_stars": 1,
                "patience": 3,
                "max_patience": 3,
                "text_override": "Come on officer, how about 150 bucks to forget this?",
            },
        ),
        (
            "Shop Haggle",
            {
                "role": "gun_dealer",
                "archetype": "store_clerk",
                "npc_name": "Armory Dealer",
                "shop_name": "Ironclad Armory",
                "voice_id": "am_eric",
                "patience": 4,
                "max_patience": 4,
                "text_override": "That price is wild, give me a discount!",
            },
        ),
        (
            "Cargo Contact",
            {
                "role": "cargo_contact",
                "archetype": "cargo_contact",
                "npc_name": "Downtown Dispatcher",
                "voice_id": "am_liam",
                "wanted_stars": 0,
                "patience": 4,
                "max_patience": 4,
                "text_override": "How hot is the route and how much time do I have?",
            },
        ),
        (
            "Radio Call-In: Honey B (Day)",
            {
                "role": "radio_dj",
                "archetype": "radio_dj",
                "station_id": "neon_fm",
                "is_night": False,
                "npc_name": "Honey B",
                "voice_id": "af_heart",
                "text_override": "Honey B, where's the fast money at today?",
            },
        ),
        (
            "Radio Call-In: DJ Zonk (Night)",
            {
                "role": "radio_dj",
                "archetype": "radio_dj",
                "station_id": "neon_fm",
                "is_night": True,
                "npc_name": "DJ Zonk",
                "voice_id": "am_adam",
                "text_override": "Yo Zonk, I'm running from the cops right now!",
            },
        ),
        (
            "Radio Call-In: Rex Calder (Podcast Cut)",
            {
                "role": "radio_dj",
                "archetype": "radio_dj",
                "station_id": "metro_talk",
                "is_night": False,
                "npc_name": "Rex Calder",
                "voice_id": "am_onyx",
                "podcast_tail": "and that's why I never trust a seagull at a taco truck",
                "text_override": "Wait, what's actually going on at Harbor Freight?",
            },
        ),
        (
            "Radio Call-In: Don Paco (Spanglish)",
            {
                "role": "radio_dj",
                "archetype": "radio_dj",
                "station_id": "calor_caribe",
                "is_night": False,
                "npc_name": "Don Paco",
                "voice_id": "am_michael",
                "text_override": "Don Paco, where's the big prize money tonight?",
            },
        ),
        (
            "Radio Call-In: Ras Judah (Rastafarian)",
            {
                "role": "radio_dj",
                "archetype": "radio_dj",
                "station_id": "zion_reggae",
                "is_night": False,
                "npc_name": "Ras Judah",
                "voice_id": "bm_george",
                "text_override": "Ras Judah, Babylon is right behind me, where do I hide?",
            },
        ),
    ]:
        out = _post("/converse", payload)
        wav_len = len(base64.b64decode(out.get("wav_base64", "")))
        print(f"[{label}] intent={out['intent']} delta={out['patience_delta']} wav_bytes={wav_len} reply={out['reply']!r}")
        assert wav_len > 44, "Expected valid WAV payload"

    # Chase channels never use the model: always an empty line (the game plays its own).
    for channel in ("megaphone", "radio"):
        out = _post("/bark", {"event_kind": "close_taunt", "channel": channel, "voice_id": "am_adam",
                              "wanted_stars": 2, "in_vehicle": True, "refill_allowed": True})
        print(f"[Chase {channel}] cached={out.get('cached')} line={out['line']!r}")
        assert out.get("line", "") == "" and out.get("llm_source") == "offline", "chase barks must stay offline"

    # Refill paused (driving / chased): a miss answers at once and queues nothing.
    _post("/bark/state", {"refill_allowed": False})
    staff = {"event_kind": "store_browse", "channel": "npc_3d", "role": "store_clerk",
             "archetype": "store_clerk", "voice_id": "am_liam", "district": "Downtown"}
    out = _post("/bark", staff)
    assert out.get("line", "") == "" and out.get("cached") is False, "a miss must answer at once with no line"
    time.sleep(0.6)
    out = _post("/bark", staff)
    assert out.get("line", "") == "", "no refill may run while refills are paused"
    print("[Paused] miss stays empty while driving or chased")

    # On foot, voice on: the miss queues a refill and the next bark is served from the cache.
    walker = dict(staff, event_kind="close_taunt", role="tourist", archetype="ops_staff",
                  voice_id="af_bella", refill_allowed=True)
    _post("/bark/state", {"refill_allowed": True})
    out = _post("/bark", walker)
    assert out.get("line", "") == "", "the first bark is a miss"
    deadline = time.time() + 8.0
    while time.time() < deadline:
        out = _post("/bark", dict(walker, refill_allowed=True))
        if out.get("cached"):
            break
        time.sleep(0.2)
    wav_len = len(base64.b64decode(out.get("wav_base64", "")))
    print(f"[On foot] cached={out.get('cached')} wav_bytes={wav_len} line={out['line']!r}")
    assert out.get("cached") is True and out.get("line", "").strip() and wav_len > 44, "the cache should serve on-foot NPCs"
    _post("/bark/state", {"refill_allowed": False})

    # Radio DJ talk is written live (voice chat on), also while driving.
    for label, payload in [
        (
            "FM Radio Bark: Don Paco Chase",
            {
                "event_kind": "radio_chase_ground",
                "channel": "fm_radio",
                "station_id": "calor_caribe",
                "is_night": False,
                "voice_id": "am_michael",
                "district": "Downtown",
                "wanted_stars": 2,
            },
        ),
        (
            "FM Radio Bark: Ras Judah Chase",
            {
                "event_kind": "radio_chase_water",
                "channel": "fm_radio",
                "station_id": "zion_reggae",
                "is_night": False,
                "voice_id": "bm_george",
                "district": "Marina",
                "wanted_stars": 2,
            },
        ),
        (
            "FM Radio Bark: Rex Podcast Cut-In",
            {
                "event_kind": "radio_podcast_cutin",
                "channel": "fm_radio",
                "station_id": "metro_talk",
                "is_night": False,
                "voice_id": "am_onyx",
                "podcast_tail": "and then he tried to pay his rent in arcade tokens",
                "district": "Downtown",
                "wanted_stars": 0,
            },
        ),
    ]:
        out = _post("/bark", payload)
        wav_len = len(base64.b64decode(out.get("wav_base64", "")))
        print(f"[{label}] wav_bytes={wav_len} line={out['line']!r}")
        assert out.get("line", "").strip(), "Expected a DJ line"
        assert wav_len > 44, "Expected valid WAV payload"

    print("ALL SIDECAR + 6-STATION RADIO CHECKS PASSED")
    return 0


if __name__ == "__main__":
    sys.exit(main())
