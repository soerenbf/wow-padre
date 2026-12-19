# Padre

Padre is a World of Warcraft addon for controller click-casting in WoW: Forever. Hold a stick-click and a D-pad direction to select a group member, then press a face button to cast a configured spell without changing your current target.

The first version is scoped to at most two populated subgroups (up to 10 players). Raid casting is available automatically; subgroup casts are blocked until the addon can safely resolve the raid layout and complete any setup outside combat.

Padre and Padre_UnitFrames only activate when WoW's **Options → Gamepad → Enable Gamepad UI** setting is on. Reload the UI after changing it. Your addon settings are kept while the Gamepad UI is off.

## Controller binding conflicts

Padre reserves L3 and R3 for casting chords. If R3 + A still jumps, check for another addon overriding R3. In live testing, disabling ImprovedForever_Wheel restored Padre's R3 input without disabling ImprovedForever itself.
