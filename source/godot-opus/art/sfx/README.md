# Sound (V6)
Rule: sounds and cues only. No AI voice, no dialogue.

- All placeholder sounds here are **generated from code** (`tools/make_sfx.py`, numpy + scipy), so there's no licence to worry about.
  To regenerate them: `python3 tools/make_sfx.py art/sfx`
- **To upgrade a sound**, drop a real CC0 recording into this folder under the **same file name**. Good free sources are freesound.org (CC0 filter), Sonniss GDC bundles, OpenGameArt and Kenney audio. Nothing else needs to change.
  Hero sounds worth replacing first: `water_loop`, `alarm_loop`, `pipe_burst`, `groan`, `door_grind`.
- `scripts/audio.gd` (autoload `Audio`):
  - SFX, Ambience and UI buses; M mutes everything.
  - Bracketed captions ("[ELEVATOR DING]") play their sound through `Audio.CUES`.
  - Ambient loops, footsteps, breathing and the last-30-seconds clock are handled in `game.gd`'s `_sound()`.
