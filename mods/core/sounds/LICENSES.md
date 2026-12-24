# Sound licences

- **From recordings**: the files of the sounds in `tools/sounds/recorded.py` (weapons, the Walker, hits, enemies,
  both bosses with their calls and warnings, the tide's horn, most effects, steps, jumps, landings, splashes, chests, barrels,
  crates, weather and thunder). Edited and layered from the Sonniss "Game Audio GDC
  Bundle 2024", https://sonniss.com/gameaudiogdc, licence https://sonniss.com/gdc-bundle-license: royalty-free,
  commercial use allowed, no credit required. **Not CC0**: they may be used in the game, but not passed on or
  sold as sounds, and not used to train AI. Which recording is in which sound: the names at the top of
  `recorded.py`.
- **From recordings, the sound of the place** (`ambience/*.ogg`, `tools/sounds/ambience.py`), same bundle and
  licence: `amb_field` (Field Wheat Dry Sizzle), `amb_growth` (Wind - Aspen - Gusts), `amb_water` (Babbling Brook,
  Snow Melt; Lake Small Sandy Beach Loop), `amb_underwater` (Evolving Underwater Bubbles, with synthesis),
  `amb_height` (Soft Wind Howling, with synthesis), `call_bird` (Red Kite Call), `call_stone` (Screeching Metal Rub,
  stone impacts), `call_collapse` (rock_collapse_earthquake, Large Tree Heavy Fall), `call_metal` (Haunted Metal
  Vol 2 and 3).
- **From recordings, the later cues** (`tools/sounds/cues.py`), same bundle and licence: `voice_terminal`,
  `voice_exchanger`, `voice_stone`, `ship_strike`, `ship_liftoff`, `watch_hold`, `watch_lose`, `call_window`,
  `mine_lay`, `blood_debt`. Which recording is in which: the names at the top of `cues.py`.
- **Own work, CC0** (public domain, no credit required): `amb_ruins`, `amb_border`, `amb_insects`, `call_beast`,
  `call_water`, `call_howl`, and all other effects, synthesized by
  `tools/sounds/make_sounds.py`.
- **The music** (`music/*.ogg`): own compositions (`tools/music/compose.py`), played on the sampled instruments and
  impulse responses that come with Apple's Logic Pro. Its licence (section 2C, Sample Content) lets them be used
  royalty-free in one's own soundtracks, which may be distributed. **Not CC0**: single samples may not be taken
  out of the music and passed on, and the samples may not be used to train AI. No sample is in this repository.

Effects are mono 16-bit 44.1 kHz (`amb_planet` and the weather stereo), the other loops of the place stereo and its
calls mono Ogg Vorbis, music is stereo 44.1 kHz Ogg Vorbis.

A file that comes from anywhere else gets a line here: file, source, author, licence.
