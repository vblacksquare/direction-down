# Sound licences

- **From recordings**: the files of the sounds in `tools/sounds/recorded.py` (weapons, hits, enemies, boss, most
  effects, steps, jumps, landings, chests, barrels, crates). Edited and layered from the Sonniss "Game Audio GDC
  Bundle 2024", https://sonniss.com/gameaudiogdc, licence https://sonniss.com/gdc-bundle-license: royalty-free,
  commercial use allowed, no credit required. **Not CC0**: they may be used in the game, but not passed on or
  sold as sounds, and not used to train AI. Which recording is in which sound: the names at the top of
  `recorded.py`.
- **Own work, CC0** (public domain, no credit required): all other effects, synthesized by
  `tools/sounds/make_sounds.py`, and the music (`music/*.ogg`), composed and synthesized by
  `tools/music/compose.py`.

Effects are mono 16-bit 44.1 kHz (`amb_planet` stereo), music is stereo 32 kHz Ogg Vorbis.

A file that comes from anywhere else gets a line here: file, source, author, licence.
