# Commit Grove

An animated Godot 4.7 woodland that grows on active coding days. It runs in its own window. The default Practice profile is offline. Connecting a public GitHub repository is optional. Neither mode changes the Windows desktop.

## Run it

In Godot 4.7, choose **Import**, select `game/project.godot`, open the project and press **F5**. Standard Godot works. No external assets, plugins or packages are needed. On this Windows PC you can also open PowerShell in the folder containing this README and run the following.

```powershell
$godot = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Godot_v4.7.2-stable_win64.exe'
& $godot --path .\game
```

The first time, Godot has to import the palette, the textures, the rock models and the heightmap. Opening the project in the editor does that. From PowerShell, run this once, and again after you edit `heightmap.png` or `palette.png` outside the editor.

```powershell
& $godot --headless --path .\game --import
```

A fresh grove starts with **Oak**. Try **+1 day** five times, **+1 commit** for an extra visit, then **+30 days** to see a catch-up. Cherry and Pine are available immediately. Switching the main tree keeps ages, positions and descendants. Choosing green hides pink descendants while keeping their saved identities. **F11** toggles fullscreen. **H** hides and restores the controls. **Esc** closes an open panel or exits fullscreen.

The tree passes through six stages (seed, first leaves, stem, sapling, young, mature) and reaches full size on day 45. Flowers start by the bank and at the forest edge and spread by seed, and a grown tree now and then seeds a young tree. Earned days continue indefinitely.

## What you earn

One new active date grows one step. Skipped days have no penalty. Repeated commit IDs do nothing. A distinct extra commit on the same date adds to the journal and triggers a breeze or a visitor. A bulk import gets one response.

1. Leaves unfurl on a bank.
2. Stems lift their buds.
3. Flowers open.
4. A visitor scouts the patch.
5. Full bloom brings a resident and a dated record.

The default rotation pairs daisies with butterflies, clover with bumblebees and irises with dragonflies. In **Journal**, choose a different next project, select a previously earned appearance, replay a discovery, browse daily activity or reduce motion. Once committed to a project, the next choice waits for a boundary. Three beds and four appearances per bed keep the scene bounded. Returns are recorded even when all twelve looks are available. Every 30 active days adds a postcard drawn from the record.

## Wildlife and desktop sizes

| Active days | Wildlife |
| --- | --- |
| 70 | Two frogs explore four lily pads each, with varied jump timing and landing ripples. |
| 160 | A bear explores the far bank and the woods, pausing to sniff or look toward a splash. |
| 200 | A buck and a doe share the meadow. They follow each other, separate to graze and look up when close. |

Click near an animal in the Godot window to get its attention. Deer look up, the bear pauses its sniff and resting frogs crouch. After a few seconds they settle back into their own routines. Reduce motion disables these reactions.

The Field Journal shows earned wildlife in gold. Each profile uses its own active dates, so opening an older grove or importing a batch of dates brings in every group already earned. Reduce motion holds the animals still. To preview all three groups in a fresh Practice grove, press **+30 days** seven times.

The standard landscape composition stays centered as the window expands. Wide screens reveal more woods, and tall screens show the mountains above the pond. The world uses square pixels and the controls use the full window resolution. Fullscreen runs in Godot. Desktop hosting behind Windows icons remains a separate task.

## Optional GitHub mode

Select **GitHub**, enter a single public owner/repository, username and inclusive UTC start date, then **Sync GitHub**. Each combination has its own local save. Only commits returned for the author on the default branch count. Unpushed or unmerged work does not. The app stores the selected source for startup, checks every ten minutes, and offers **Refresh**. Choose **Use offline Practice** to stop polling. Old progress remains in each profile.

The [List commits API](https://docs.github.com/en/rest/commits/commits#list-commits) supplies the default tip. A changed tip triggers a scan of the configured interval pinned to that revision, with [pagination](https://docs.github.com/en/rest/using-the-rest-api/using-pagination-in-the-rest-api). Only complete scans reach the ledger. The API time filter bounds the query and the app checks each returned author timestamp in UTC. The app only stores IDs and dates from the results. It never requests a token, reads local source or pushes changes. Partial pages can resume during the session. Network errors preserve saved rewards. Large histories may need more than one rate-limit window.

## Where to look

| Question | Open |
| --- | --- |
| What counts as one day? | game/grove.gd |
| How do the buttons supply dates? | game/practice.gd and game/main.gd |
| How is one frame drawn, start to finish? | docs/visuals.md |
| How do plants grow and spread by seed? | game/garden.gd |
| Where do I tune growth stages and density? | The constants at the top of game/garden.gd |
| Where are the age and species drawn? | game/world/plants/garden_view.gd and tree_view.gd |
| Where do the tree and flower meshes come from? | art_src/blender/build_plants.py and ASSET_CREDITS.md |
| How does wind work? | game/world/plants/wind.gdshaderinc and the materials in game/world/plants/materials |
| Where do the colors come from? | game/art/palette.png, made by art_src/aseprite/make_palette.lua |
| How is the land shaped? | game/world/terrain/heightmap.png and terrain.gd |
| Where do the ground and rock textures come from? | art_src/aseprite/make_textures.lua, which writes game/art/textures |
| How are the rocks made and placed? | art_src/blender/make_rocks.py and game/world/rocks/rocks.gd |
| How does water move? | game/world/water/cascade.gd plus the lake, waterfall and foam shaders |
| How do I change the wildlife? | game/world/wildlife/visitors.gd for milestones and reactions, trail.gd for routes and foot contacts, walker.gd and deer_leg.gd for walkers, pond.gd and frog_legs.gd for jumps |
| How does the grass spread? | game/world/terrain/terrain.gdshader (grass_cover) and game/world/plants/meadow.gd |
| Why are the pixels even on any screen? | game/world/pixel_view.gd |
| How does a GitHub commit reach a flower bed? | game/github_source.gd, game/main.gd and game/world/habitats/habitats.gd |
| How do I change the journal and postcards? | game/controls.gd and game/field_card.gd |
| What survives restart? | game/save_store.gd |
| How do I verify a change? | game/tests/check.gd, game/tests/scene_check.gd and tools/capture.ps1 |

## Tests

Run these from the project root in PowerShell after assigning the Godot path above. The tests use disposable save names.

```powershell
& $godot --headless --path .\game --script res://tests/check.gd
& $godot --headless --path .\game --script res://tests/scene_check.gd
& $godot --headless --path .\game --script res://tests/rewards_check.gd
& $godot --headless --path .\game --script res://tests/github_check.gd
& $godot --headless --path .\game --script res://tests/integration_check.gd
& $godot --headless --path .\game --script res://tests/wildlife_check.gd
```

The six suites cover plant growth and recovery, scene setup, journal migration, GitHub fixtures, the flow from source callback through presentation, wildlife unlocks and framing at 16 sizes. For six additional pixel comparisons, run the wildlife suite without `--headless` and append `-- --window`. This resizes the test window. Tests run offline. Append `-- --public` to the GitHub test for an optional live request to octocat/Hello-World. Exit code 2 means live verification was unavailable.

## Capture and measure

`tools\capture.ps1` renders fixed practice days into `captures\<label>\`, which git ignores. With `-Perf` it also measures CPU, GPU and memory while the last state stays on screen. It points Godot's user folder at the output folder, so your practice save is never touched.

```powershell
.\tools\capture.ps1 -Label before -Perf
```

`-Rows` sets how many rows of world pixels a 1080p screen shows (270 by default).

Pass `-States '0:Oak,58:Oak,59:Oak,60:Oak,186:Oak'` to capture fixed days. For recordings, use `tools\record_clip.ps1 compare`, `single` or `late` with `-Ffmpeg` set to the ffmpeg executable. Results go to `review\phase-2-5`. The compare clip holds 58 for two seconds, then holds 59 and 60 for five seconds each. For an A/B run, extract a clean archive of 27037bc to `captures\baseline`, import its game once, and pass `-Baseline` to the compare or capture script. These tools never need your actual profile.

Run `tools\record_clip.ps1 wildlife` for a 42-second recording at day 200. The script scales the 480×270 pixel view to 1920×1080 and saves `review\phase-6-ecosystem\wildlife.mp4`.

For the side-by-side review, use `tools\capture.ps1 -Baseline -Label oakbase -States '0:Oak,58:Oak,60:Oak,186:Oak'` and repeat without `-Baseline` using `-Label reviewed`. Then run the two compare recordings with and without `-Baseline`, followed by `tools\compare.ps1 -Ffmpeg <path>`. The compositor expects Windows with Segoe UI. Read `docs/review.md` for results.

## Save limits

Windows saves are in `%APPDATA%\Godot\app_userdata\Commit Grove`. To bring progress over from an earlier build, close both versions and back up the old folder. Copy its `practice*.json` files and `source.cfg` (if present) into the empty new folder. Keep the originals until you verify your progress.

Each profile alternates two JSON files. Version 3 stores the garden, ordered dates, immutable IDs, choices and discovery history together. Loading version 1 or 2 preserves available data, reconstructs prior milestones and creates a verified backup before writing. Legacy Cherry stays selected until you choose. An unreadable latest snapshot can cost one action. Unknown versions or a pair with no usable snapshot disable writes. Back up the complete directory with the app closed. Run one instance per save. There is no cloud backup or cross-device synchronization.

## Next steps

- Verify the public connection on a network that can reach GitHub. Review the failure status in the GitHub panel.
- Add a portable backup export with restore preview before relying on the wallpaper across devices.
- Test Windows wallpaper hosting separately. The current project is a Godot window.
