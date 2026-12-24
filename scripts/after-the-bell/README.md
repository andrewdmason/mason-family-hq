# After the Bell

This is the Blender source for the native Tuttles Math runner. The checked-in runtime exports live under `ios/Tuttles/Shared/Math/MathAssets/bell/`. XcodeGen includes that folder in both Tuttles apps, so playing offline requires no Blender installation or asset download.

## Playing on a Mac with Xcode

Open `Preview.command` to build a debug copy in the dedicated **Bell Preview** iPhone 17 simulator. Use the Run button to play. Swipe left and right for lanes, up to jump and down to roll. The script uses Xcode, XcodeGen, Python 3 and an available iOS simulator runtime. It uses the app's demo profile and opens Math without the daily Vocab gate.

Open **Crash.command** to replay a collision in the cafeteria. The vending machine is in the middle lane, so let the runner go straight. The demo uses the normal collision handler, with no autopilot or immunity. To reproduce the other two impacts, replace the level and seed in the launch arguments below.

| Obstacle | Level | Seed |
|---|---|---|
| Vending machine | 2 | 23 |
| Lockers | 5 | 44 |
| Backpacks | 0 | 157 |

To watch a hands-free run, pass a zero-based zone number. Run these from the repository root.

```sh
scripts/after-the-bell/Preview.command --watch 0
scripts/after-the-bell/Preview.command --watch 5
scripts/after-the-bell/Preview.command --watch 8
scripts/after-the-bell/Preview.command --watch 10
```

Autoplay uses `--math-auto --math-god`. Omit both to test collisions. In Xcode the other preview arguments are `--demo --math --math-open --math-run --math-level 0 --math-seed 157 --math-stats`. The frame logger reports the average callback rate and the 95th percentile and maximum raw interval every five seconds of running. These are SceneKit update timings. Check GPU frame time, memory and thermal stability on a phone before release.

## Editing the art

Use Blender 4.5 with metres, +Y forward and +Z up. The exports rotate to SceneKit's −Z forward and +Y up. The runner has its own model loader. The existing GLB path remains available to the rest of the app.

| Source | Contents | Re-export after editing |
|---|---|---|
| `school.blend` | Architecture, windows, fittings, moving props and gates | `school.py --from-blend` |
| `props.blend` | Obstacle collections, pickups, bus, ramp, jetpack and folded airplane | `props.py --from-blend` |
| `characters.blend` | Weighted cast, actions and simplified spectator meshes | `characters_export.py` |
| `radiograph.blend` | Articulated X-ray with matching cut surfaces on the forearms and shins | `radiograph.py --from-blend` |
| `worksheet.blend` | Loose page and hinged corner | `worksheet.py` regenerates this scene from code |

To install the authoring tools in an isolated environment, run the following from this directory.

```sh
uv venv --python 3.11 /tmp/bell-authoring
source /tmp/bell-authoring/bin/activate
uv pip install bpy==4.5.18 numpy==1.26.4 pillow==13.0.0
python school.py --from-blend
python props.py --from-blend
python fracture.py
python radiograph.py --from-blend
python characters_export.py
```

To rebuild the art from scratch, run the commands below. **These overwrite the editable scenes.** Save hand edits elsewhere first. The school artwork uses installed macOS fonts.

```sh
python surfaces.py
python school.py
python props.py
python fracture.py
python radiograph.py
python impacts.py
python characters.py
python worksheet.py
```

`bell.py` evaluates modifiers, bakes short-range ambient occlusion into corner colors, preserves split normals and the optional BellUV map, and packs each material into one indexed mesh. Use surface names such as `enamel_294753` to select a finish in `BellMesh.swift`. The normal and roughness maps come from procedural relief fields. Window projections, floor wear and pool illumination use separate architectural maps. Store grayscale maps as RGB JPEGs for simulator Metal compatibility.

`BellCharacter.swift` loads the separate weighted rig and action library. Blender also bakes the stationary and seated crowd poses to avoid animating a skeleton at every desk. Keep the action names, joint order and costume UV regions intact. Saved hair and outfit colors are applied at runtime.

## Crash sequence

After any prop export, run `python fracture.py` to regenerate `wreckage.bin`. It stores the triangles, new cut vertices and bounds for each breakable piece. The game reuses the prop's materials, current lettering, scale and transforms. The bus stays intact as a playable platform. A side strike sheds glass and trim. Gravity, spin and impacts against the ground and corridor walls run on the renderer's clock. The pieces do not collide with one another.

A normal catch lasts 1.42 seconds. In the slow-motion X-ray, the highlighted forearm or shin splits and the end flies free. The body reforms before the math card appears. Reduce Motion keeps the camera steady and omits the X-ray, tumble and sparks. The question timer only starts once the card is shown. A board or grace period still protects the player.

`python impacts.py` synthesizes three 44.1 kHz impact sounds. Keep the floor strike at 0.65 s in sync with `BellImpact.landing`.

## Verification

The Tuttles scheme includes `BellRunnerTests` for bundled mesh decoding, the starting tile behind the player, the reversed airplane trajectory and the real collision and answer flow. `MathTests` builds every zone and obstacle type. Test both hallway visits whenever changing the gate, camera or flight timing. Recheck the courtyard roof ramp, the pool and the seated crowd in Detention on a phone-size display.
