# Sound licences

- **From recordings, CC0**: the files of the sounds in `tools/sounds/recorded.py` (weapons, the Walker, hits, enemies, the
  bosses with their calls and warnings, the tide's horn, most effects, steps, jumps, landings, splashes, chests, barrels,
  crates, weather and thunder), of the later cues in `tools/sounds/cues.py` marked `from_recordings`, and of the sound of
  the place in `tools/sounds/ambience.py` marked the same. Cut, edited and layered from two libraries, both given to
  the public domain (CC0 1.0): use, change and pass on, no credit required. Thanks all the same:
  - the optical effects library of the USC School of Cinematic Arts, "Red, Gold and Sunset Editorial", restored and
    published by Craig Smith, https://archive.org/details/sound-effect-libraries-red-gold-sunset-editorial;
  - the CC0 packs of rubberduck, https://opengameart.org/content/cc0-audio-uploader-rubberduck.

  Every recording with its address and SHA-256 is in `tools/sounds/recordings.tsv`, and which one is in which sound in
  `tools/sounds/recordings.py`.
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
