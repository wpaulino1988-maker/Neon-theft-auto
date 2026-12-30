# Assets guide (Godot 4.8, Jolt 3D)

Look things up in the index files first. The rules for axes, wheels, weapons and new imports are in [asset-import.md](../.agents/rules/asset-import.md). Everything listed here is already wired into the game.

| Library | Index | Where the files are |
| :--- | :--- | :--- |
| Vehicles | `assets/vehicles/INDEX.tsv` | `assets/vehicles/{cars,bikes,aircraft,boats}/`, exact path in the index |
| Wheel positions, one vehicle | `tools\lookup.cmd vehicle <id>` | `assets/vehicles/vehicle_catalog.json`, don't read it whole |
| Wheel pack | `assets/vehicles/wheels/pack/INDEX.tsv` | `assets/vehicles/wheels/pack/` |
| Stock wheels | the vehicle's `wheel_sockets` | `assets/vehicles/wheels/stock/<id>/` |
| Weapons, merged stats and sounds | `assets/weapons/ARSENAL_INDEX.tsv` | `assets/weapons/guns/models/<cat>/` |
| Weapon extras | `assets/weapons/INDEX.tsv` | `assets/weapons/extras/` |
| Sounds | `assets/audio/INDEX.tsv` | `assets/audio/` |
| Downtown and Lido preview | `assets/downtown/INDEX.tsv` | `assets/downtown/`, see [the handoff](HANDOFF_DUET.md) |

Models, pictures and recordings are private and not in Git, only their import settings are. See [recovery](../tools/TOOLKIT.md#asset-and-repository-recovery).
