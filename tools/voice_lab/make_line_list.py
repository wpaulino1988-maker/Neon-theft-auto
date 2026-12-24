"""Regenerate the actors' recording list from the game's actual dialogue arrays."""
import json
from pathlib import Path
import re
from collections import Counter

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "data/voice/spoken_lines.json"
NPC = "modules/voice_npc/"
CAST = "core/ai/people_cast.gd"
PLAYER = NPC + "spoken_lines.gd"


def constant(path, name):
    # The source tables are JSON literals with StringName keys, comments and trailing commas.
    source = (ROOT / path).read_text(encoding="utf8")
    match = re.search(rf"^const {name}\b[^=]*= (.*)$", source, re.M)
    value = match[1]
    if value in ("[", "{"):
        end = "]" if value == "[" else "}"
        value += source[match.end():].split("\n" + end, 1)[0] + end
    if name == "ROADSIDE_STOPS":
        value = re.sub(r"0x[\dA-Fa-f]+", "0", value)
    value = re.sub(r"(?m)^\s*#.*$|(?<=,)\s+#.*$", "", value)
    return json.loads(re.sub(r",\s*([}\]])", r"\1", value.replace('&"', '"')))


def spoken(text):
    # Only the performance changes. Keep the HUD's substitution in the original arrays.
    return (text.replace(" in %s", "").replace(" to %s", "")
            .replace("this one's {track}", "this one's for you")
            .replace("on {track}", "on that one")
            .replace("from {track}", "from that one")
            .replace("Shoutout {track}", "Shoutout to the artist")
            .replace("—{track}—", " ")
            .replace("—{track}!", "!")
            .replace("—{track}.", ".")
            .replace("—{track}, ", "—")
            .replace("—{track} on", " right here on")
            .replace("that was {track}", "that was a good one")
            .replace("That was {track}", "That was a good one")
            .replace("{track}", "a Neon City classic"))


def pools():
    hosts = constant(PLAYER, "HOSTS")
    stations = json.loads((ROOT / "tools/voice_sidecar/radio_lines.json").read_text(encoding="utf8"))
    for station in stations["stations"].values():
        for host in station["hosts"].values():
            voice = hosts[host["id"]]
            for field, event in {"handover_lines": "radio_handover", "track_intros": "radio_intro",
                                 "track_outros": "radio_outro", "spoof_ads": "radio_ad",
                                 "podcast_cutins": "radio_podcast_cutin"}.items():
                yield voice, event, host.get(field, [])
            for mode, lines in host["chase_commentary"].items():
                yield voice, "radio_escaped" if mode == "escaped" else "radio_chase_" + mode, lines
    for host, lines in constant(NPC + "vehicle_radio_module.gd", "OFFLINE_LINES").items():
        yield hosts[host], "radio_offline", lines

    for event, lines in constant(NPC + "voice_npc_module.gd", "FALLBACK_BARKS").items():
        for voice in constant(CAST, "COPS"):
            yield voice, event, lines
        if event != "close_taunt":
            for voice in constant(PLAYER, "DISPATCH"):
                yield voice, event, lines

    actions = constant(NPC + "voice_role_catalog.gd", "ACTION_FALLBACK_BARKS")
    aliases = constant(PLAYER, "SHOPS")
    # Each counter's actual interactions. Wash attendants have no StaffManager post.
    for shop in constant(CAST, "SHOPS"):
        if shop.startswith(("speed_shop_", "stop_pit_")):
            events = ["shop_mod"]
        elif shop.startswith(("stop_store_", "stop_gas_")) or shop == "hero_boat_shop":
            events = ["robbery_alarm"]
        elif shop == "hero_corner_market":
            events = ["store_browse", "robbery_alarm"]
        elif shop.startswith("hero_gun_store_"):
            events = ["store_browse"]
        elif shop == "hero_city_diner":
            events = ["diner_order"]
        else:
            raise ValueError(f"Unmapped shop {shop}")
        for event in events:
            yield aliases.get(shop, shop), event, actions[event]
    for shop, _, kind, *_ in constant("core/world/base_island_world.gd", "ROADSIDE_STOPS"):
        if kind == 1:
            yield shop, "car_wash", actions["car_wash"]
    yield constant(CAST, "SERGEANT"), "precinct_clear", actions["precinct_clear"]
    # flight_ops has no cast member. The job contact also owns the action fallback lines.
    for voice in ("job_contact", "job_contact_man"):
        for event in ("job_pickup", "job_dropoff"):
            yield voice, event, actions[event]
        for event in ("cargo_start", "cargo_drop"):
            yield voice, event, constant("core/ai/staff_manager.gd", event.upper() + "_LINES")
    walkers = constant("core/ai/ped_barks.gd", "LINES")
    for person, info in constant(CAST, "WHO").items():
        if info.get("walks"):
            for event, lines in walkers.items():
                yield person, event, lines


def main():
    rows = []
    changed = {}
    for voice, event, lines in pools():
        for index, raw in enumerate(lines):
            key = f"{event}_{index:02d}"
            text = spoken(raw)
            if text != raw:
                changed[(voice if "{track}" in raw else "police", key)] = text
            assert text and "%s" not in text and "{track}" not in text
            rows.append(dict(voice=voice, line_id=key, text=text,
                             file=f"res://assets/audio/voices/{voice}/{key}_01.ogg"))
    rows.sort(key=lambda row: row["file"])
    assert len({row["file"] for row in rows}) == len(rows)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text("[\n" + ",\n".join("  " + json.dumps(r, ensure_ascii=False) for r in rows)
                   + "\n]\n", encoding="utf8")
    print(Counter(r["voice"] for r in rows), len(rows))
    for (voice, key), line in changed.items():
        print(voice, key, line)


if __name__ == "__main__":
    main()
