# Third-party images in the game

Will's choice (2026-12-21): the game is private for now, so the drift part icons use product
photos from Drift HQ's site (drifthq.com). Every one is listed here so it can be swapped for
our own art before anyone else sees the game. **Replace before any release.**

Image files are not in Git (`.gitignore` keeps `assets/**/*.png|jpg` out). Will's PC saves
them to `assets/ui/drift_parts/`, where the Drift HQ shop shows them next to each part.

| File (assets/ui/drift_parts/) | Part in game | Product photographed | Source page | Image address | Listed |
|---|---|---|---|---|---|
| drift_tyres.jpg | Drift Tyres | Zeknova RS606 R4 200TW | https://drifthq.com/products/zeknova-rs606-r4-200tw | https://drifthq.com/cdn/shop/files/image_af011850-56d9-41d5-a7f8-e9d136ddfd8a.png?v=1740398950 | 2026-12-21 |
| angle_kit.jpg | Steering Angle Kit | CNC71 Plug & Play Angle Kit (BMW E36/E46) | https://drifthq.com/products/cnc71-plug-play-angle-kit-bmw-e36-e46 | https://drifthq.com/cdn/shop/files/CNC71-ZS-E36M-FK-1.jpg?v=1782136693 | 2026-12-21 |
| hydro_handbrake.jpg | Hydraulic Handbrake | Drift HQ hydraulic handbrake kit V2 (PMC Motorsport) | https://drifthq.com/products/pmc-motorsport-hydraulic-handbrake-kit | https://drifthq.com/cdn/shop/products/PMC-Motorsport-hydro-BLK-NO-MASTER.jpg?v=1676523040 | 2026-12-21 |
| welded_diff.jpg | Welded Diff | Drift HQ Winters quick change rear differential | https://drifthq.com/products/drift-hq-850hp-winters-quick-change-rear-differential-spool | https://drifthq.com/cdn/shop/files/Screenshot2024-09-26at11.00.43AM.png?v=1727362849 | 2026-12-21 |
| drift_coilovers.jpg | Drift Coilovers | BC Racing BR Series coilovers (Nissan Silvia S15) | https://drifthq.com/products/bc-racing-coilovers-br-series-coilover-for-98-02-nissan-silvia-s15-d-27-br | https://drifthq.com/cdn/shop/products/bccoils__91136.1480366339_d37317de-a5a0-4f2e-9092-a4d2b37f2d3c.jpg?v=1751244571 | 2026-12-21 |

## Getting them onto the PC

The cloud sessions can't reach drifthq.com, so the download happens on Will's PC. In PowerShell
from the repo folder, for each row: `Invoke-WebRequest -Uri "<Image address>" -OutFile "assets\ui\drift_parts\<File>"`
(make the folder first with `mkdir assets\ui\drift_parts`). Then open the project once so Godot imports them.
