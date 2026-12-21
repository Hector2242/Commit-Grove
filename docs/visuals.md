# How the lakeside is drawn

This guide follows one frame from the window down to the pixels. Each section says what a system does, where it lives and how to change it. Milestone 1 built the style frame. Milestone 2 added painted textures and the rock kit. Phase 2 added the trees, flowers, grass, wind, petals and the garden simulation that grows them.

## The path of one frame

`game/main.tscn` holds three things. `Lab` is the root and owns the controls. `Landscape` is a `SubViewportContainer` that shows the world. `View` is a small `SubViewport` with `world/world.tscn` inside it.

Godot renders the world into `View` at a low resolution, 480×270 on a 1080p screen. `Landscape` then draws that small image scaled up by a whole number with nearest-neighbor filtering, so every world pixel becomes a crisp square block. The controls are drawn afterwards at the window's full resolution, which keeps their text sharp.

## Even pixels on any screen

`game/world/pixel_view.gd` picks the scale. `pixel_size()` uses the smaller of the screen height and two thirds of its width, divides by `target_rows` and rounds to a whole number. `view_size()` then sizes `View` to cover the screen. The project aims for 270 rows. At 1920×1080 each world pixel is then 4×4 screen pixels, and at 2560×1440 it is 5×5, with 512×288 world pixels. The container cancels the UI stretch independently on each axis to avoid rounding errors at odd widths. At narrow aspect ratios the camera opens its vertical field of view and reframes the horizon, keeping the falls and both banks visible. Wider displays reveal additional pines and extended terrain on both sides.

To change the pixel size, select `Landscape` in `main.tscn` and edit **Target Rows** in the Inspector. Fewer rows give chunkier pixels.

## Colors come from one palette

`game/art/palette.png` is 8×10 pixels. Each row is one ramp, darkest on the left: water, sky, grass, earth, rock, forest, bark, blossom, haze and accent. `game/world/shaders/palette.gdshaderinc` reads it with `pal(ramp, shade)`, so `pal(WATER, 5)` is the shallow turquoise.

To recolor the world, open `art_src/aseprite/palette.aseprite` in Aseprite, change a color, and export it over `game/art/palette.png`. Or edit the hex values in `art_src/aseprite/make_palette.lua` and rerun it, as its header shows. Every shader picks up the change. Load `art_src/aseprite/commit_grove.gpl` as the palette when you paint textures, so they use the same colors.

This renderer writes shader colors straight to the screen. Converting them to linear color first, the usual step in other renderers, made the whole scene darker than the palette. That is why `pal()` returns the PNG values unchanged.

## Light in flat steps

`game/world/shaders/pixel_light.gdshaderinc` replaces Godot's smooth lighting for every lit material. It measures how directly a surface faces the sun, multiplies by the shadow, and rounds the result to a few levels. That gives the flat bands of light that hand-shaded pixel art has.

The number of levels is the shader global `light_bands`, in **Project Settings > Globals > Shader Globals**. The sun and the ambient light are the `Sun` and `Environment` nodes in `world/world.tscn`. The sun is warm and high on the left. The ambient light is cool and blue, so shadows lean blue and lit ground leans warm.

## The land

`game/world/terrain/heightmap.png` is a 193×161 grayscale image covering 96×80 m, so each pixel is 0.5 m. Black is 5 m below the water and white is 15 m above it. `terrain.gd` reads it once at startup, smooths it, builds the ground mesh, and answers `height_at(x, z)` and `steepness_at(x, z)`. The lake shader, the forest and the tests all ask it about the ground.

`terrain.gdshader` picks a texture for each spot by rules. Steep ground is rock. Ground under the water is lake bed. A thin band above the water is sand. Steep banks are moss. Flat ground is grass or dry ground, depending on `grass_cover`. Flowers grow in drifts, depending on `flowers`. The choice only changes from one texture pixel to the next, so borders between materials are stepped like hand-drawn pixel art.

`game/tools/make_heightmap.gd` made the first heightmap from hand-placed shapes: the lake ovals, the cliff with its notch, the tree's knoll and the far hills. After that the PNG is the source. Paint it in Aseprite to reshape the land. Godot reads an imported copy of the PNG, so run `--import` (see the README) or open the editor after you save it. `tests/scene_check.gd` will tell you if your edit floods the tree or drains the waterfall pool.

## Pixel textures

`art_src/aseprite/make_textures.lua` paints seven 32×32 textures in Aseprite: grass, shaded grass, dry ground, sand, lake bed, moss and rock. It reads its colors from `palette.png`, so every texture pixel is a palette color, and `scene_check.gd` fails if one is not. Every shape wraps around the edges, so the textures tile without seams. It writes an `.aseprite` file for each texture into `art_src/aseprite/textures/` and the PNG Godot uses into `game/art/textures/`.

One copy of a ground texture covers 2.5 m from left to right. The camera looks down at a low angle, which squashes the ground on screen, so `ground_stretch` makes each tile twice as long toward the viewer. That keeps ground pixels roughly square on screen. A repeating tile is easy to spot on a big meadow. The shader breaks the pattern by switching to shaded grass in large patches and shifting the dry texture by half a tile there.

To change a texture by hand, open its `.aseprite` file, paint with the Commit Grove palette, and export over the PNG. Rerunning the script overwrites hand edits.

## Rocks

`art_src/blender/make_rocks.py` builds the rock kit in Blender and exports `game/art/models/rocks.glb`. It has five boulders, two flat slabs, three pebbles and four cliff columns. Each rock is the convex hull of a seeded cloud of points: the smallest shape that wraps around all of them. Flat cuts then chip off corners. That gives every rock flat faces, which the stepped lighting turns into clean planes of color. The same seed always gives the same rock, so you can change one number and regenerate.

`game/world/rocks/rocks.gd` places the kit in three ways.
- Columns line the cliff. The script walks along the cliff, finds where the ground climbs steepest, and stands a column there, scaled from the cliff's foot to just past its top. It leaves a 3 m gap on each side of the waterfall.
- Boulders come from the `PLACED` list, which is hand-written: mesh, position, size and turn.
- Pebbles scatter in small clusters on the dry side of the waterline and at the foot of the cliff.

Rocks never move, so all 96 of them are merged into one mesh and drawn with one draw call. `rock.gdshader` projects the rock texture onto each face from the side it faces most, and grows moss on faces that point almost straight up.

`scene_check.gd` checks every rock. None may float above the ground, show less than a quarter of its height above ground or water, stand in front of the falling water, or crowd the tree.

## Water

`game/world/water/lake.gdshader` colors the lake by depth. It subtracts the ground height, read from the terrain's height texture, from the water surface. Shallow water is pale turquoise and deep water is darker. A foam line sits where the depth drops below a few centimeters. The ripples and sparkles advance in steps six times a second, like frames of a pixel animation.

`cascade.gd` builds a ribbon through the notch in the cliff. Its upstream rows sit between the banks. After the crest, the stream moves outward at constant speed while gravity accelerates the drop. `waterfall.gdshader` uses travel time along that curve to carry streaks over the lip. A few airborne drops scatter at impact. `foam.gdshader` draws the churn and expanding wavelets. When reshaping the cliff, adjust `STREAM`, `Waterfall` and `Foam` together. The original seed placement sightline in `world.gd` stays fixed to preserve saved gardens.

## Wildlife

`game/world/wildlife/visitors.gd` reads the active day count after the garden has been restored or saved. No animal state is written to disk. The same milestone table drives the journal and the scene. The frogs move between pairs of floating pads, while the larger animals follow short paths tied to terrain height. Their footsteps track the distance traveled. At the ends of the paths, each animal pauses and pivots through a front view.

The animals use the same low-resolution 3D viewport as the plants. The world clock drives them at 16 steps per second. Reduce motion selects still poses. Each model instance can be reused after a profile switch.

- `pond.gd` moves a frog between two pads. Its shader extends the hind legs and compresses the body at takeoff and landing. Each landing sends a ripple across the water.
- `walker.gd` measures the terrain under the front and rear feet. Walk distance drives each stride. The bear shader bends the legs and lowers the head using the original mesh coordinates.
- Both deer share a rigged asset. Each instance blends its walking, eating and idle tracks independently. The buck has antlers attached to the head bone. The coat shader uses vertex markings so the pale patches follow the neck as it moves.

The optimized GLBs live in `game/art/wildlife`. To regenerate them, put the three originals listed in the asset credits in `art_src/packs`. Run the following command from the repository root and reimport in Godot. Append `--` and an input folder to use another directory.

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" --background --factory-startup --disable-autoexec --python-exit-code 1 --python art_src/blender/build_wildlife.py
```

## Sky, haze and the clock

`game/world/sky/sky.gdshader` maps the small downhill opening to a banded peach sky and two ridges. On a landscape screen the top ray points about one degree below horizontal. A taller frame reveals layered peaks, clouds and the sun through the `high_sky` shader parameter. `world/shaders/woodland.gdshaderinc` cools distant trees and admits warm light on the high slope. The oak material enables a crown highlight in `plant.gdshader`. The lake and waterfall share the world clock. The `Environment` resource adds depth fog that starts 36 m from the camera, so the far hills fade toward the haze color.

Every animated shader reads the global `world_time`. `world.gd` advances it in `_process()`. Setting `paused` stops it. The capture tool pauses it so every screenshot matches.

## Where the plants come from

`art_src/blender/build_plants.py` builds every plant in Blender and exports meshes into `game/art/plants/`. Two packs licensed under CC BY 4.0 supply part of the art; `ASSET_CREDITS.md` names them and lists every change.

- The cherry starts from the trunk and real forks of the pack's `tree-stylized-01`. The script spreads its crown wider, adds a long limb toward the lake, one toward the viewer and one reaching back, and thickens the twigs so they stay visible. It then picks about 130 points spread over the actual branches and places two or three blossom sprays on each, leaving holes where a smooth noise value is low.
- The oak is the pack's `tree-stylized-04-green`, widened and given a heavier trunk.
- The pack has no pine, so `pine_shape()` builds one: a leader to the top, tiers of drooping branches that shorten upward, a few missing tiers, and needle clumps on each branch. The same function makes the four forest outlines: narrow, spreading, leaning and standard.
- Daisies, daffodils, grass clumps and rosettes come from the pack, rescaled. The seed mound, sprouts and stems are small cards made by the script.
- Every pack texture is reduced to 64 or 128 pixels and snapped to the palette rows that suit it, so leaves stay green and bark stays brown. `scene_check.gd` fails if any plant texture uses a color outside the palette.

The blossom, leaf, needle and seed sprites are painted by `art_src/aseprite/make_plant_textures.lua`.

Each sprite card in a crown carries a lighting normal that points away from the middle of the crown. The crown then shades like one rounded mass, with a lit top and a rose underside, instead of each card catching light on its own. `plant.gdshader` keeps that normal on the back of a card, where Godot would normally flip it.

## The garden simulation

`game/garden.gd` holds every plant as a record: an id, a kind, a species, a spot on the ground, the earned day it was planted, and its parent. It has no graphics and no files. A plant's age is how many days have been earned since it was planted, so days off cost nothing.

`grow_to()` simulates each earned day once, in order. `simulate_day()` draws that day's random numbers from a generator seeded by the day's number. That is why earning 30 days at once grows exactly what 30 single days grow, and why reloading a save changes nothing.

On each day:
- Founder flowers appear on their days: daisies by the near bank, daffodils at the forest edge across the lake.
- Each blooming flower may drop a seed. `scatter()` throws it downwind and tries up to four landing spots.
- `fits_flower()` turns down water, sand, rock, steep ground, the open meadow, the main tree's roots, a spot too close to another flower and a crowded spot. `flower_liking()` then gives places near water or in the forest's shade a better chance.
- A grown tree may drop a seed in any direction. `fits_tree()` only accepts the framing zones at the far right edge and on the far shore, and keeps the lines of sight to the waterfall and the main tree clear.
- A seed that lands gets planted on the next earned day. Until then its age is -1 and it shows as a seed on the ground.

Tune the timeline in `TREE_STAGES` and `FLOWER_STAGES`, and the density in the settings below them: `MAX_FLOWERS`, `FLOWER_SEED_CHANCE`, `FLOWER_SPACING`, `FLOWER_CROWD`, `MAX_TREES`, `TREE_SEED_CHANCE`, `TREE_SPACING`, `OPEN_GROUND` and `TREE_AREAS`.

Save version 3 keeps the plants, award history, visitor choices and commit IDs together. The store backs up the last good version 1 or 2 snapshot before writing a migration. Early records use their saved dates and are marked reconstructed.

## Drawing the garden

`main.gd` calls `world.show_growth()` after every change, and `world.gd` hands the garden to `plants/garden_view.gd`.

- Every tree gets a `tree_view.gd`. From the sapling stage on, it shows the same wood from the Blender build, scaled down, with the stage's buds or a share of the full crown. A young tree therefore already has the bend and forks of the grown one.
- Flowers are drawn in layers, one MultiMesh for each mesh and material. 240 flowers cost a handful of draw calls.
- When a day is earned, a plant that changed stage grows over a moment, and a new seed flies from its parent to where it landed. A jump of many days plays one short catch-up instead.
- `plants/meadow.gd` gives each grass clump the meadow cover at which it appears, so the meadow fills in without any clump moving.
- `plants/forest.gd` grows pines in 24 stands: older spreading pines in the middle of a stand, young narrow ones at its edge, the odd leaning one. The hill behind the main tree is kept clear, so the main tree stands against grass. A few PSX cards fill the far edge, each turned to face the camera once.
- `PlantKit` in `plants/plant_kit.gd` maps each species and stage to its meshes and to the materials in `plants/materials/`.

## Habitats and visitors

The default tree is `Grove.species`. The five-day cycle and thirty-day keepsakes are `PROJECT_DAYS` and `POSTCARD_DAYS` in `game/grove.gd`. Stage art follows the five steps in `game/world/habitats/patch.gd`. Change the mapping too if you change the number of steps. `SCOUT_PERIOD` and `RESIDENT_PERIOD` control visitor timing in seconds. `BANKS` in `habitats.gd` places each habitat on the terrain. Each anchor is projected into the low-resolution viewport, keeping sprite edges on whole pixels. Visitors use 16 ticks a second. Their art is in `sprites.gd`.

The three beds reuse fixed locations and never consume the simulated flower budget. The UI and the illustrated field card live outside the world. A replay temporarily chooses the record's saved style, then restores the current display without writing. A daily gust propagates through grass, while the garden view chooses up to three visible flights on the latest day.

## Wind and petals

`plants/wind.gdshaderinc` bends every plant along the shared `wind_direction`, with gusts that roll across the land. A plant bends by the square of its height share, so roots never move. Each material sets how far it bends (`sway`) and how late it follows (`lag`). Grass has no lag, so it moves first. Leaves and branches on one tree share the same sway, so leaves stay on their branches. The motion advances 12 times a second, like the water.

`plants/petals.gd` lets a few pink petals go from real blossom positions every 6 to 12 seconds. They drift downwind and shrink away before they reach the ground. Seeds are brown with a white tuft, so the two never look alike.

## Tools and measurements

`tools\capture.ps1` renders fixed days into `captures\<label>\` with a throwaway save, and `-Perf` measures CPU, GPU and memory. Measurements on this laptop (RTX 4060, 30 fps cap, day 186 with Cherry, two runs each, 2026-12-20):

| Version | Draw calls | CPU, % of one core | GPU | Memory |
| --- | --- | --- | --- | --- |
| Placeholder art (milestone 0) | 1,403 | 9.3–10.0 | 1.7% | 191 MB |
| Style frame, 216 rows | 52 | 6.4–6.6 | 2.3–2.6% | 191 MB |
| Style frame, 270 rows | 52 | 6.8–7.5 | 2.4–2.8% | 191 MB |

Phase 2, measured against milestone 2 in alternating runs, two each (day 186 with Cherry, 270 rows, controls hidden):

| Version | Draw calls | Triangles | CPU, % of one core | GPU | Memory | World render, CPU / GPU |
| --- | --- | --- | --- | --- | --- | --- |
| Milestone 2 | 42 | 166,276 | 5.6–7.5 | 3.5% | 191 MB | 0.44–0.47 / 0.24 ms |
| Phase 2 | 42 | 144,364 | 5.4–6.4 | 5.1–5.2% | 204 MB | 0.52–0.56 / 0.41–0.42 ms |

The GPU timer here also tracks the laptop's changing clock speed. With most layers hidden, it reported more time, not less. Read its numbers as rough.

Milestone 2, measured in a later session at 270 rows against milestone 1 in alternating runs, two each:

| Version | Draw calls | CPU, % of one core | GPU | Memory |
| --- | --- | --- | --- | --- |
| Style frame (milestone 1) | 52 | 5.0–5.2 | 6.1% | 191 MB |
| Textures and rocks (milestone 2) | 54 | 5.8–6.0 | 5.0–6.4% | 195–196 MB |

GPU readings moved between sessions on this laptop (2.4–2.8% for the same scene earlier), so compare versions only within one session. Merging the rocks matters. While each of the 14 rock shapes was its own MultiMesh, the scene needed 80 draw calls and 6.8–8.1% of a core.

The CPU dropped because the old scene made one node and one draw call for every leaf puff, blade and rock. The GPU rose slightly because the terrain mesh has about 61,000 triangles and is drawn twice, once for the shadow map. A coarser mesh for the far hills would win that back.
