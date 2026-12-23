# Sign art and fonts

- `core/world/signs/fonts/TiltNeon-Static.ttf`: Tilt Neon (SIL OFL) at XROT 0, YROT 0 with its overlapping shapes joined, because Godot's TextMesh leaves holes where shapes overlap. Made with fontTools:
  `instancer.instantiateVariableFont(font, {"XROT": 0, "YROT": 0})`, then `removeOverlaps(font)`.
- The art sheets in `assets/textures/signs/` are drawn from the HTML files beside this note (`node shot.mjs`, headless Chromium). Alpha 1.0 is plain paint, 0.5 glows at night, never 0.
