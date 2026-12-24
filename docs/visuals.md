# How the lakeside is drawn

This guide follows one frame from the window down to the pixels. Each section says what a system does, where it lives and how to change it. Milestone 1 built the style frame. Milestone 2 added painted textures and the rock kit. Phase 2 added the trees, flowers, grass, wind, petals and the garden simulation that grows them.

## The path of one frame

`game/main.tscn` holds three things. `Lab` is the root and owns the controls. `Landscape` is a `SubViewportContainer` that shows the world. `View` is a small `SubViewport` with `world/world.tscn` inside it.

Godot renders the world into `View` at a low resolution, 960×540 on a 1080p screen with the default quality. `Landscape` then draws that small image scaled up by a whole number with nearest-neighbor filtering, so every world pixel becomes a crisp square block. The controls are drawn afterwards at the window's full resolution, which keeps their text sharp.

## Even pixels on any screen

`game/world/pixel_view.gd` picks the scale. `pixel_size()` uses the smaller of the screen height and two thirds of its width, divides by `target_rows` and rounds to a whole number. `view_size()` then sizes `View` to cover the screen. The standalone window aims for 360 rows. The wallpaper aims for 720 (Sharp), 360 (Classic) or one row per screen row (Native), see `ROWS` in `desktop.gd`. With Sharp, each world pixel is 2×2 screen pixels at 1920×1080 and at 2560×1440. The container cancels the UI stretch independently on each axis to avoid rounding errors at odd widths. At narrow aspect ratios the camera opens its vertical field of view and reframes the horizon, keeping the falls and both banks visible. Wider displays reveal additional pines and extended terrain on both sides.

To change the pixel size, select `Landscape` in `main.tscn` and edit **Target Rows** in the Inspector. Fewer rows give chunkier pixels.

## Colors come from one palette

`game/art/palette.png` is 8×10 pixels. Each row is one ramp, darkest on the left: water, sky, grass, earth, rock, forest, bark, blossom, haze and accent. `game/world/shaders/palette.gdshaderinc` reads it with `pal(ramp, shade)`, so `pal(WATER, 5)` is the shallow turquoise.

To recolor the world, open `art_src/aseprite/palette.aseprite` in Aseprite, change a color, and export it over `game/art/palette.png`. Or edit the hex values in `art_src/aseprite/make_palette.lua` and rerun it, as its header shows. Every shader picks up the change. Load `art_src/aseprite/commit_grove.gpl` as the palette when you paint textures, so they use the same colors.

This renderer writes shader colors straight to the screen. Converting them to linear color first, the usual step in other renderers, made the whole scene darker than the palette. That is why `pal()` returns the PNG values unchanged.

## Light in flat steps

`game/world/shaders/pixel_light.gdshaderinc` replaces Godot's smooth lighting for every lit material. It measures how directly a surface faces the sun, multiplies by the shadow, and rounds the result to a few levels with a narrow soft edge between them. That gives the flat bands of light that hand-shaded pixel art has. The number of levels is the shader global `light_bands`, in **Project Settings > Globals > Shader Globals**.

`game/world/sky/daylight.gd` moves the sun and the moon through the day, tints the ambient light and the haze, and sets the bloom. Late in the afternoon the sun stays low over the viewer's right shoulder for a while, so the cliff turns gold. The moon's shadows are thinner than the sun's. `clouds.gdshaderinc` lets the shade of drifting clouds pass over the ground, the plants and the animals alike.

Crowns are no lids. While the sun's own picture is drawn, `plant.gdshader` leaves the same few gaps open through all the leaves of a tree (`sunward`), so flecks of light lie on the grass below and shift as the boughs rock.

The last pass is `world/grade.gdshader`, a material on the enlarged picture. It sets contrast and saturation and darkens the corners a little.

## The land

`game/world/terrain/heightmap.png` is a 193×161 grayscale image covering 96×80 m, so each pixel is 0.5 m. Black is 5 m below the water and white is 15 m above it. `terrain.gd` reads it once at startup, smooths it, builds the ground mesh, and answers `height_at(x, z)` and `steepness_at(x, z)`. The lake shader, the forest and the tests all ask it about the ground.

`terrain.gdshader` paints each spot by height and steepness. The hill behind the falls is seen almost edge on, where flat paint would smear into stripes, so it is painted the way it is seen (`as_seen()`). Steep ground is stone, painted by `stone_paint()` in `shaders/stone.gdshaderinc`: tall fitted blocks, each with its own tone, a lit edge toward the sky, a dark joint below it, and moss in the damp ones. Ground under the water is sand and pebbles. The beach is wet up to where the last wave reached. Everything else is turf, where `grass_cover` and a noise value agree that it has grown. The banks stay damp, so they are green from day 0. `turf()` in `shaders/turf.gdshaderinc` gives the ground and the blades on it the same color.

`game/tools/make_heightmap.gd` made the first heightmap from hand-placed shapes: the lake ovals, the cliff with its notch, the tree's knoll and the far hills. After that the PNG is the source. Paint it in Aseprite to reshape the land. Godot reads an imported copy of the PNG, so run `--import` (see the README) or open the editor after you save it. `tests/scene_check.gd` will tell you if your edit floods the tree or drains the waterfall pool.

## Pixel textures

The ground, the turf, the stone, the bark and the moss are painted by shaders in world space, so no tile ever repeats. Their noise is cut into cells about as large as a world pixel, which keeps the hand-set look.

Earlier versions used tiles for this. `art_src/aseprite/make_textures.lua` paints six 32×32 textures in Aseprite, and `game/tools/make_rock.gd` a 128×128 rock tile. They are still in `game/art/textures/` for comparison captures, but the running game only takes the color of the seed mound from there. The leaves, blossoms, needles and seeds are still sprites, and `scene_check.gd` fails if one of them uses a color outside the palette. The one exception is `leaf_puffs.png`: it holds only light and dark, and `plant.gdshader` gives it the greens or pinks of its tree.

## Rocks

`art_src/blender/make_rocks.py` builds the rock kit in Blender and exports `game/art/models/rocks.glb`. It has five boulders, two flat slabs, three pebbles and four cliff columns. Each rock is the convex hull of a seeded cloud of points: the smallest shape that wraps around all of them. Flat cuts then chip off corners. That gives every rock flat faces, which the stepped lighting turns into clean planes of color. The same seed always gives the same rock, so you can change one number and regenerate.

`game/world/rocks/rocks.gd` places the kit in three ways.
- Columns line the cliff. The script walks along the cliff, finds where the ground climbs steepest, and stands a column there, scaled from the cliff's foot to just past its top. It leaves a 3 m gap on each side of the waterfall.
- Boulders come from the `PLACED` list, which is hand-written: mesh, position, size and turn.
- Pebbles scatter in small clusters on the dry side of the waterline and at the foot of the cliff.

Rocks never move, so all 96 of them are merged into one mesh and drawn with one draw call. `rock.gdshader` paints them with the same `stone_paint()` as the cliff and grows cushions of moss on boulders. The goats' ledges are built in `world/ecology/crag.gd`: it feels for the wall behind each one and stacks a few broken layers of rock against it, each leaning its own way. In winter icicles hang from them and snow piles up against the wall. The dwarf firs in the cracks come from `cling()` in `plants/forest.gd`.

`scene_check.gd` checks every rock. None may float above the ground, show less than a quarter of its height above ground or water, stand in front of the falling water, or crowd the tree.

## Water

`game/world/water/lake.gdshader` colors the lake by depth. It subtracts the ground height, read from the terrain's height texture, from the water surface. It adds the light net on the shallow bed, a waterline that laps, and the reflection: `mirror.gd` draws the banks and the animals a second time from below the water at half size. It leaves out whatever the pond could not show anyway (`could_show()`): animals in the front meadow and most of the firs. It has a sun of its own without shadows, because shadows would have to be drawn all over again for it.

Rings and wakes are real ones. `ripples.gd` keeps a small picture of the pond in which every splash, paddle stroke, fish back, muzzle and raindrop adds a ring. The rings spread, cross and fade there, and the lake shader bends the light and the reflection by their slope. A ring bulges and breaks up as it grows. Whoever swims fast drops them close together and keeps only the parts that spread to its sides, so that they join into the two open arms of a wake. `spray.gd` throws drops, each on its own arc, and `boil.gd` the white water that leaps back up under the falls.

`cascade.gd` builds a ribbon through the notch in the cliff. Its upstream rows sit between the banks. After the crest, the stream moves outward at constant speed while gravity accelerates the drop. `waterfall.gdshader` uses travel time along that curve to carry streaks over the lip. Gaps open between its ropes on the way down. `foam.gdshader` draws the churn and expanding wavelets, and a bow stands in the spray while the sun is high. The brook comes over the brow of the hill between a few boulders (`BROW` in `brook.gd`), and the pond drains through a gap at its right shore (`outlet.gd`). When reshaping the cliff, adjust `STREAM`, `Waterfall` and `Foam` together. The original seed placement sightline in `world.gd` stays fixed to preserve saved gardens.

## Wildlife

`game/world/wildlife/visitors.gd` reads the active day count after the garden has been restored or saved and moves in whoever that day has earned. No animal state is written to disk. The same milestone table drives the journal and the scene.

The large animals are split into what they want, how they move and what they look like.

- `land.gd` is one grid over the whole valley. It knows where there is room to walk, how well each spot can be seen from the viewer's place, and where a crown or a boulder would hide an animal. The viewer never moves, so every tree is drawn once into a few small pictures (`Shade`), and `showing()` and `towering()` can tell whether the face of a grazing deer or of a bear on its hind legs would be behind the leaves. It finds ways for three body widths, and burrows and hidden ground cost extra. When a new tree has grown, another thread draws a new grid.
- `mind.gd` is one animal's decisions: needs that grow with time, what it notices and from how far, and one short state machine per activity. To change behavior, start with `FEARS` at its top and the `choose_…` functions.
- `creature.gd` is the body: it follows a path, bends around others, turns with its feet, places each hoof and never ends up in a boulder or in deep water. If somebody lies across the way, it finds out before it sets off (`across()`).
- `valley.gd` holds them together: the clock they share, noises, the herd's alarm, bedtimes, dens.
- `walker.gd` (bear and hoofed animals) and `prowler.gd` (wolf and raccoon) turn a body's state into a pose. `fur.gd` grows short hair on any mesh, and `antlers.gd` grows antlers from a short table of branches.

The rest live in `world/ecology`: `crag.gd` the goats, `ridge.gd` the eagle, the swallows and the shape of a goose, `year.gd` the geese on their way south and the white stag, `run.gd` the salmon, `shore.gd` with `mallard.gd` and `brood.gd` the ducks, `squirrel.gd`, `understory.gd` the rabbits and the chipmunk, and `dragonflies.gd`. No two days in the valley are the same: `visitors.gd` rolls a new seed at every start, and the tests ask for a fixed one (`fixed_seed`). `tracks.gd` lays hoof prints and paw prints on lying snow, where they slowly fill up again.

`bedtime.gd` only names the moment an animal turns in or gets up. An animal may leave the scene only at a den, a roost or a hollow. `rest_check.gd` runs a whole night and fails if anyone appears, vanishes, jumps or turns transparent anywhere else. `valley_check.gd` runs several valleys and fails if anyone walks through anyone, paces, circles, stays in one corner or slides on a planted foot.

The animals use the same low-resolution 3D viewport as the plants and move on every frame. Reduce motion selects still poses.

The optimized GLBs live in `game/art/wildlife`. To regenerate them, put the three originals listed in the asset credits in `art_src/packs`. Run the following command from the repository root and reimport in Godot. Append `--` and an input folder to use another directory.

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" --background --factory-startup --disable-autoexec --python-exit-code 1 --python art_src/blender/build_wildlife.py
```

## Sky, haze and the clock

`game/world/sky/sky.gdshader` maps the small downhill opening to a banded peach sky and two ridges. On a landscape screen the top ray points about one degree below horizontal. A taller frame reveals layered peaks, clouds and the sun through the `high_sky` shader parameter. The clouds are single heaps with a level base and a soft rim (`cumulus()`), and an overcast sky swallows them. `world/shaders/woodland.gdshaderinc` cools distant trees and admits warm light on the high slope. The oak material enables a crown highlight in `plant.gdshader`. The lake and waterfall share the world clock. The `Environment` resource adds depth fog that starts 36 m from the camera, so the far hills fade toward the haze color.

Every animated shader reads the global `world_time`. `world.gd` advances it in `_process()`, and setting `paused` stops it. Graphics cards count in 32-bit floats, which lose the time between two frames after half a day, so the clock starts over while the wallpaper is hidden, or after four hours at the latest. If somebody is looking, the last picture melts into the new one (`dissolve()` in `pixel_view.gd`). The global `grove_weather` holds cloud, wetness, lying snow and the lightning flash, so the ground, the rocks, the water, the plants and the coats answer the same storm. Rain, snow, mist, pollen and falling leaves are in `world/ecology/air.gd`. Each raindrop rolls a new place, speed and length from a hash every time it falls, in three layers from right in front to far off, and every splash looks different, so no pattern repeats. The fireflies are one layer of points in `world/sky/swarm.gd`.

## Even pictures on any screen

A screen changes its picture only on a refresh. `game/desktop.gd` turns the chosen frame rate into a whole number of refreshes per picture (`refreshes_per_frame`). With one refresh per picture, vertical sync alone sets the pace. With more, `gate()` lets the valley stand still in between while the finished picture is shown again, because sleeping would drift against the screen and make some pictures last longer than others. It goes by the clock and not by counting refreshes, so a picture that took two refreshes to draw is not made to wait for more. Only when more than three refreshes lie between two pictures does it sleep through part of the wait. `watch_pace()` notices when pictures keep coming late and drops to an even lower rate until the computer can keep up again. It also notices when the driver follows a slower second screen, by the evenness of the beat, and counts its refreshes from then on. The first rain, the first snow and every new resident are drawn once out of sight, so the graphics driver has them ready.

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
- When a day is earned, a plant that changed stage grows over about four seconds, leaves last, and the grass creeps outward, and a new seed flies from its parent to where it landed. A jump of many days plays one short catch-up instead.
- `plants/meadow.gd` gives each grass clump the meadow cover at which it appears, so the meadow fills in without any clump moving.
- `plants/snag.gd` builds the dead trunk behind the pond. The bear scratches its back on it and the owl sits on its broken top.
- `plants/forest.gd` grows pines in 24 stands: older spreading pines in the middle of a stand, young narrow ones at its edge, the odd leaning one. The hill behind the main tree is kept clear, so the main tree stands against grass. A few PSX cards fill the far edge, each turned to face the camera once.
- `PlantKit` in `plants/plant_kit.gd` maps each species and stage to its meshes and to the materials in `plants/materials/`.

## Habitats and visitors

The default tree is `Grove.species`. The five-day cycle and thirty-day keepsakes are `PROJECT_DAYS` and `POSTCARD_DAYS` in `game/grove.gd`. Stage art follows the five steps in `game/world/habitats/patch.gd`. Change the mapping too if you change the number of steps. `SCOUT_PERIOD` and `RESIDENT_PERIOD` control visitor timing in seconds. `BANKS` in `habitats.gd` places each habitat on the terrain. Each anchor is projected into the low-resolution viewport, keeping sprite edges on whole pixels. Visitors use 16 ticks a second. Their art is in `sprites.gd`.

The three beds reuse fixed locations and never consume the simulated flower budget. The UI and the illustrated field card live outside the world. A replay temporarily chooses the record's saved style, then restores the current display without writing. A daily gust propagates through grass, while the garden view chooses up to three visible flights on the latest day.

## Wind and petals

`plants/wind.gdshaderinc` bends every plant along the shared `wind_direction`, with gusts that roll across the land. A plant bends by the square of its height share, so roots never move. Each material sets how far it bends (`sway`) and how late it follows (`lag`). Leaves and branches on one tree share the same sway, so leaves stay on their branches, and every spray of leaves trembles on its own. The meadow is one layer of real blades (`plants/turf.gd`). They make way for whoever stands in them and are a little darker close to a body. A gust crosses the meadow as a front (`gusts()`): it lays the blades over and shows their pale side, and `air.gd` lets petals, straw and leaves, or loose snow, run along behind it.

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
