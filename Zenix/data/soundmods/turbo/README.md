Nebula Turbo sound layer

These original synthetic WAVs are Nebula's optional generic turbocharged four-cylinder layer. It is not tied to a Golf or a specific vehicle model. Idle and loaded engine loops crossfade with estimated RPM and throttle; the softer turbo, shift and overrun details respond to boost and gear changes.

- engine_idle_loop.wav: low-load four-cylinder loop, tuned around idle speed.
- engine_loop.wav: loaded four-cylinder exhaust loop, tuned around 6,500 RPM.
- turbo_loop.wav: softer compressor whistle and filtered intake hiss.
- dsg_shift.wav: restrained transmission hand-over accent.
- overrun_burbles.wav: two quiet lift-off burbles, only triggered after a hard pull.
- turbo_preview_drive.wav: 11-second stereo preview.

The sound is synthesized, not a recording. Nebula adds it over the audio of whichever in-game vehicle you are driving; it does not replace the game's audio bank, so it remains an optional generic layer rather than a full vehicle-specific replacement.

Run `../../../tools/generate_turbo_sound.py` to regenerate the WAV files. The generator and WAVs are original Nebula content under CC BY 4.0; see `audio/LICENSE.txt`.
