# Original sound pack

These seven PCM WAVs are generated locally by `synthesize.py`. No vehicle, game, branded, or third-party recording is included. `EngineLow`, `EngineHigh`, `Traffic`, `Wind`, and `Tyre` are periodic 3-second loop sources. `Bump` and `Gate` are one-shots.

Roblox place files reference audio asset IDs; they do not embed these PCM files in `SoundId`. The seven approved uploads are baked into `src/shared/AudioAssets.luau` and therefore into the shipped `.rbxl`. `tests/audio-ids.luau` asserts the packaged place carries all seven.

If the samples are ever re-uploaded, run `python tools/apply-audio-ids.py <Name>=<id> ...` and rebuild. A `0` means that sound is silent. Seven numeric attributes with the same names on `ReplicatedStorage.Afterlight` override the compiled IDs at run time.
