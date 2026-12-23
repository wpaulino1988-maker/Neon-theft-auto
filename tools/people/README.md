# The city's people

`core/ai/people_cast.gd` says who they are; this folder builds their bodies. They aren't in Git (about 310 MB), so
each machine builds them once, from Microsoft Rocketbox (MIT licence, notice in `assets/characters/people/LICENSE.md`).

**Build all that are missing** (needs git and Blender 5, about 8 minutes and 4 GB in a folder outside the game):

    blender -b --python-exit-code 1 --python tools/people/make_people.py -- C:/Dev/rocketbox-src

It ends with `PEOPLE 75 of 75 built` (7 with only the cops' patch in, 42 with the walkers'). Name somebody at the end to build them again.

Then import, put Git's records back, and test:

    godot --headless --path . --import
    git checkout -- assets/characters/people
    godot --headless --path . --import
    godot --headless --path . res://tests/people_cast_audit.tscn

**Changing somebody:** `cops.json`, `walkers.json`, `beach.json`, `workers.json`, `keepers.json` hold one recipe each:
whose body, whose head, height, girth, skin tone, grey hair, older face, other colours, a brand name to paint over. **Adding somebody:** a recipe, a row in `PeopleCast.WHO`, build, import, then
`python tools/people/pack_pictures.py assets/characters/people strip` and commit the new `.import` records. That step
matters: with a record as Godot writes it, a fresh copy loads the pictures unpacked, at eight times the memory. The
test catches it.

- `cop_uniform.py`: the one uniform. The word on the vest is painted straight from the front, so it can't tear when the
  engine simplifies the mesh. `police_emblem.png` (patch left, badge right) and `police_word.png` are ours.
- `swimwear.py`: swimsuits and trunks painted on the bare bodies.
- `shopkeeper.py`: Just Steve: vest, name tag, cap and braid. Also the skin tones, grey hair and older faces of the
  other workers. The four pictures are ours; `draw_steve.py` draws them again (needs Python with Pillow, not Blender).

**Shop workers** (`"post": true` in `PeopleCast.WHO`) are read from disk when the player comes within 85 m of their shop and
leave memory past 105 m. Who works where: `PeopleCast.SHOPS` and `CREWS`, test `shop_people_audit`.
