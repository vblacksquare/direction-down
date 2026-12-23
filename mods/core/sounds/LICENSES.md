# Sound licences

- **From recordings**: the files of the sounds in `tools/sounds/recorded.py` (weapons, hits, enemies, both bosses, most
  effects, steps, jumps, landings, chests, barrels, crates, weather and thunder). Edited and layered from the Sonniss "Game Audio GDC
  Bundle 2024", https://sonniss.com/gameaudiogdc, licence https://sonniss.com/gdc-bundle-license: royalty-free,
  commercial use allowed, no credit required. **Not CC0**: they may be used in the game, but not passed on or
  sold as sounds, and not used to train AI. Which recording is in which sound: the names at the top of
  `recorded.py`.
- **Own work, CC0** (public domain, no credit required): all other effects, synthesized by
  `tools/sounds/make_sounds.py`.
- **The music** (`music/*.ogg`): own compositions (`tools/music/compose.py`), played on the sampled instruments and
  impulse responses that come with Apple's Logic Pro. Its licence (section 2C, Sample Content) lets them be used
  royalty-free in one's own soundtracks, which may be distributed. **Not CC0**: single samples may not be taken
  out of the music and passed on, and the samples may not be used to train AI. No sample is in this repository.

Effects are mono 16-bit 44.1 kHz (`amb_planet` and the weather stereo), music is stereo 44.1 kHz Ogg Vorbis.

A file that comes from anywhere else gets a line here: file, source, author, licence.
