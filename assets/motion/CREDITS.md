# Where the body motions come from

`body_motions.json` holds 58 short moves for swimming, beach life and walking. All are recorded or hand-made
motion that is free to use in a game, turned into one small file by `tools/motion/bake_body_motions.py`
from the list in `tools/motion/clips.json` (which file, which seconds of it).

| Source | Licence | Moves |
|---|---|---|
| Carnegie Mellon University motion capture database, mocap.cs.cmu.edu (files 33_01, 34_01, 82_05, 111_21, 111_38, 111_39, 113_08, 114_10, 114_12, 126_01, 140_01; BVH copies from github.com/una-dinosauria/cmu-mocap) | Free for research and commercial projects, no restrictions on use | lying down and getting up, lying in the sun, sitting down, stretching, yoga, backstroke, throwing and catching a ball |
| Mesh2Motion, github.com/Mesh2Motion/mesh2motion-app | CC0 | crawl, breaststroke, treading water, climbing out, sitting on the ground, dozing, folded arms, shivering |
| Microsoft Rocketbox, github.com/microsoft/Microsoft-Rocketbox | MIT, text below | talking, listening, laughing, looking round, phone, photo, drinking, waving, cheering, dancing, sitting on a chair, walking, setting off, stopping, turning round and standing (`step_*`) |

The data used in this project was obtained from mocap.cs.cmu.edu. The database was created with
funding from NSF EIA-0196217.

## Microsoft Rocketbox

MIT License

Copyright (c) 2020 Microsoft

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and
associated documentation files (the "Software"), to deal in the Software without restriction,
including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense,
and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so,
subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial
portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT
LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.
IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION
WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
