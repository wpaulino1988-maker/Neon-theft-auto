# SND7: the swimming is heard where the arms make it

**What Will notices:** in the front crawl each hand is heard as it goes into the water, in the breaststroke each pull, softer. Treading water stays slow and quiet. No look or speed changes.

**Goes in after** SND6 and SWIM1 (it reads SWIM1's recorded strokes; the moments are the Beach builder's, the breaststroke's pull measured on the hands). Files: `modules/audio/foley_audio.gd`, `tests/foley_audit.gd`. Fits on main 903c6cf with the pile.

**Test:** `foley_audit` 55 checks (was 51); six deliberate breaks, all caught. `swim_audit` still passes.
