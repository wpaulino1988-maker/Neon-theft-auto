#!/usr/bin/env python3
"""Quick smoke test for Neon Theft Auto's local Voice NPC sidecar (/health, /converse, /bark)."""

import base64
import json
import sys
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
    ]:
        out = _post("/converse", payload)
        wav_len = len(base64.b64decode(out.get("wav_base64", "")))
        print(f"[{label}] intent={out['intent']} delta={out['patience_delta']} wav_bytes={wav_len} reply={out['reply']!r}")
        assert wav_len > 44, "Expected valid WAV payload"

    for label, payload in [
        (
            "Megaphone Smack-Talk",
            {
                "event_kind": "close_taunt",
                "channel": "megaphone",
                "voice_id": "am_adam",
                "district": "Downtown",
                "wanted_stars": 2,
                "in_vehicle": True,
            },
        ),
        (
            "Dispatch Flanker Callout",
            {
                "event_kind": "flanker_cutoff",
                "channel": "radio",
                "voice_id": "af_bella",
                "district": "Harbor",
                "wanted_stars": 3,
                "in_vehicle": True,
            },
        ),
        (
            "Speed Shop Mechanic Bark",
            {
                "event_kind": "shop_mod",
                "channel": "npc_3d",
                "role": "mechanic",
                "archetype": "mechanic",
                "npc_name": "Voltwerks Mechanic",
                "shop_name": "Voltwerks Underground Speed Shop",
                "voice_id": "am_michael",
                "district": "Downtown",
                "wanted_stars": 0,
                "in_vehicle": False,
            },
        ),
    ]:
        out = _post("/bark", payload)
        wav_len = len(base64.b64decode(out.get("wav_base64", "")))
        print(f"[{label}] wav_bytes={wav_len} line={out['line']!r}")
        assert out.get("line", "").strip(), "Expected non-empty bark line"
        assert wav_len > 44, "Expected valid WAV payload"

    print("ALL SIDECAR CHECKS PASSED")
    return 0


if __name__ == "__main__":
    sys.exit(main())
