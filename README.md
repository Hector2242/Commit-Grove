# Commit Grove

An animated woodland that grows on active coding days. Run it as a Windows wallpaper or open the Godot window to explore and configure the grove. Practice is offline. Connecting a public GitHub repository is optional.

## Windows wallpaper

1. Close any open instance of the grove. Use 64-bit Windows with Explorer, .NET Framework 4.8 and standard Godot 4.7. The launcher checks `GODOT_EXE`, the project folder, your desktop and then `godot.exe` on PATH. Set `GODOT_EXE` to the absolute path of your Godot executable if you have multiple versions.
2. Double-click `Start-Wallpaper.cmd` from a writable checkout. It builds the tray app locally using the Windows .NET Framework compiler. The first launch imports the art. Run it as your normal Windows user.
3. Press **Win+D** to view the grove. Right-click the pine tree in the notification area for a small control window. Click outside it, press Escape or use the X to dismiss it. **Open grove settings** temporarily stops the wallpaper and opens the interactive window. Set up GitHub or try a practice day. Close that window to return to the wallpaper. Keep one instance per profile.

**Preview day** in the tray shows a temporary simulation on the wallpaper. Pick a day or type a number from 0 to 9999 in the box at the bottom of **Preview day** and press Enter. Choose **Saved grove** to return to your current progress. Day 0 shows dry land. Frogs arrive at 70, the bear at 160 and deer at 200. The active flower bed grows from a sprout to its stage for the selected day. Try days 1 through 5 to see the sequence, or use day 200 to see a mature bank and the daytime animals. With the optional local pack installed, try day 280 at night. Preview days never write to the save or count as commits. GitHub can still update the real grove in the background. Opening grove settings or quitting the tray ends the preview. The Practice buttons in the interactive window do save their changes.

**Lighting** follows **Local time** by default, including clock changes after sleep. Dawn brings pink light, low fog and dew from 5–7 AM. Morning warms to clear midday light, shadows lengthen after 4 PM, and the sunset fades from orange to violet between 7 and 9 PM. The moon, stars and fireflies follow the same clock. These are stylized hours on the computer's clock and require no location access.

In **Lighting**, select a time range to hold a scene at the hour below.

| Preset | Local time range | Preview time |
| --- | --- | --- |
| Sunrise | 5–7 AM | 6 AM |
| Morning | 7–11 AM | 8:45 AM |
| Midday | 11 AM–4 PM | 1 PM |
| Golden hour | 4–7 PM | 5:45 PM |
| Sunset | 7–9 PM | 7:30 PM |
| Night | 9 PM–5 AM | Midnight |

Choose **Local time** to follow the clock again. **Full cycle in 2 minutes** starts at 5 AM and pauses with the wallpaper. It only accelerates the light. Animals, growth and GitHub dates keep their usual timing. All displays share the same sky clock. The tray remembers the mode across restarts.

**Displays** repeats the scene by default. Matching pixel resolutions share a render. Portrait and landscape views can have different framing. One profile handles GitHub and saves across all screens. You can also span the desktop or choose one monitor. A missing selected display falls back to primary. Display changes restart the renderer.

**Image quality** switches the camera resolution while the wallpaper runs. **Sharp** is the default. It renders at 1280×800 on a 2560×1600 desktop, using a 2×2 square for each pixel. **Native resolution** gives one scene pixel per screen pixel and costs more GPU time. **Classic** keeps the original large pixels. The wallpaper chooses a whole-number scale independently for each monitor and crops any partial pixel at the edge. The standalone preview keeps its original scale.

**Frame limit** offers 60 (default), 90 or 120 FPS. Older limits migrate to 60. **Limit to 15 FPS on battery** is on by default and can be turned off in that menu. The limit is a ceiling. Display refresh and available GPU time determine how many frames you see. **Pause for fullscreen apps** pauses all displays when a foreground client covers any monitor or Windows signals an exclusive fullscreen app. **Pause wallpaper**, session lock and sleep also pause the simulation and stop frame rendering. While paused, the renderer wakes twice a second for commands. GitHub polling resumes with the scene.

**Start with Windows** is off initially. Enable it to add a shortcut in your account's Startup folder. Turn it off before moving or removing the checkout. **Quit wallpaper** closes the renderer and removes the tray icon without changing the saved Windows background. Tray preferences live in `%LOCALAPPDATA%\Commit Grove\wallpaper.ini`.

To rebuild while the wallpaper is running, use `.\Start-Wallpaper.cmd --restart` in PowerShell. The launcher asks the tray app in this folder and Windows session to exit. It cancels open menus in older builds. If the host is still stuck after 8.5 seconds, it ends that tray process. Its wallpaper renderer watches the host file lock and exits when the lock is released. Wait up to 12 seconds for recovery, then allow time for the grove to load.

The host depends on Explorer's undocumented desktop layers. Support varies by Windows build and desktop policy. If attachment fails, the tray reports the failure and offers **Retry desktop attachment**. If Windows reports error 5, check that you are using an ordinary interactive Explorer session. The standalone window remains available. Test that icons are clickable, Win+D leaves the grove in place and quitting reveals the original wallpaper before enabling startup.

## Interactive window

In Godot 4.7, choose **Import**, select `game/project.godot`, open the project and press **F5**. Standard Godot works. No external assets, plugins or packages are needed. On this Windows PC you can also open PowerShell in the folder containing this README and run the following.

```powershell
$godot = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Godot_v4.7.2-stable_win64.exe'
& $godot --path .\game
```

The first time, Godot has to import the palette, the textures, the rock models and the heightmap. Opening the project in the editor does that. From PowerShell, run this once, and again after you edit `heightmap.png` or `palette.png` outside the editor.

```powershell
& $godot --headless --path .\game --import
```

A fresh grove starts with **Oak**. Try **+1 day** five times, **+1 commit** for an extra visit, then **+30 days** to see a catch-up. Cherry and Pine are available immediately. Switching the main tree keeps ages, positions and descendants. Choosing green hides pink descendants while keeping their saved identities. **F11** toggles fullscreen. **H** hides and restores the controls. **L** cycles through all eight lighting modes for this window only. **Esc** closes an open panel or exits fullscreen.

The tree passes through six stages (seed, first leaves, stem, sapling, young, mature) and reaches full size on day 45. Flowers start by the bank and at the forest edge and spread by seed, and a grown tree now and then seeds a young tree. Earned days continue indefinitely.

## What you earn

One new active date grows one step. Skipped days have no penalty. Repeated commit IDs do nothing. A distinct extra commit on the same date adds to the journal and triggers a breeze or a visitor. A bulk import gets one response.

1. Leaves unfurl on a bank.
2. Stems lift their buds.
3. Flowers open.
4. A visitor scouts the patch.
5. Full bloom brings a resident and a dated record. A flower takes root beside the bed and stays there when the next planting begins.

Each bank has room for six or seven permanent flowers. Once the border is full, the planting cycle, visitor choices and dated records continue. The border grows from your completed projects, including those in older saves.

The default rotation pairs daisies with butterflies, clover with bumblebees and irises with dragonflies. In **Journal**, choose a different next project, select a previously earned appearance, replay a discovery, browse daily activity or reduce motion. Once committed to a project, the next choice waits for a boundary. Three beds and four appearances per bed keep the scene bounded. Returns are recorded even when all twelve looks are available. Every 30 active days adds a postcard drawn from the record.

## Wildlife and desktop sizes

| Active days | Wildlife |
| --- | --- |
| 20 | A bluebird lands on the pine branch to the right of the waterfall. |
| 21–26 | Each active day adds one woven layer of straw. |
| 27–31 | Two speckled eggs arrive one day apart. Cracks spread from day 29. |
| 32–33 | One chick hatches each day. |
| 34–37 | The chicks grow and beg for food. The parent returns with a grub. |
| 38-40 | The young can fledge from day 38 when light, weather and readiness allow. |
| 70 | Two frogs explore four lily pads each, with varied jump timing and landing ripples. |
| 160 | A bear explores the far bank and the woods, pausing to sniff or look toward a splash. |
| 200 | A buck and a doe share the meadow. They follow each other, separate to graze and look up when close. |
| 220 | An owl perches and hunts at night with the optional pack. |
| 240 | Bats follow fireflies and a raccoon searches the shore. |
| 280 | A wolf checks the meadow for fresh scent and may follow the herd. |

The bluebird repeats its 21-day cycle starting on day 41. Each new active date advances the stage once. Skipped dates and extra commits on the same date leave the stage unchanged. **Lighting → Morning** and **Preview day → Day 38** show the first flight. Pick a different preview day and return to replay it. **Chick calls** enables short synthesized chirps during daytime feeding. This option is off by default and reloads the renderer when changed. Only the main view plays sound. Reduced motion shows still poses and silences calls.

The bear and both deer have a second mesh for their coats. The bear's longer tufts follow its shoulder and spine movement. The deer's shorter tufts share the body's skeleton. After replacing a source model, run `godot --headless --path game --script ../tools/bake_coats.gd` from the repository root to rebuild the two coat meshes. This step is unnecessary for normal use.

Click near an animal in the Godot window to get its attention. Deer look up, the bear pauses its sniff and resting frogs crouch. After a few seconds they settle back into their own routines. Reduce motion disables these reactions.

The Field Journal lists the active-day milestones and marks those a profile has earned. Opening an older grove or importing a batch of dates brings in every unlocked group. Reduce motion holds the animals still.

The standard landscape composition stays centered as the window expands. Wide screens reveal more woods, and tall screens show the mountains above the pond. The world uses square pixels and the controls use the full window resolution. F11 in the interactive window toggles fullscreen. The wallpaper hides controls and leaves mouse input to the desktop.

### Wildlife journal

Right-click the pine tree in the Windows tray and choose **Wildlife journal**. In the interactive window press **J** or choose **Journal** and then **Wildlife**. The seven entries record the first appearance of a shooting star, snowfall, a successful salmon catch, a hunting owl, a wolf, a doe with her fawn and the white stag under the aurora. A species unlock alone leaves the entry blank.

Each observation records the local date and active day. Practice and GitHub keep separate records. Return to **Saved grove** to collect observations. Paused scenes, extra displays and day previews cannot write entries. The owl and wolf require the optional wildlife pack.

### Connected habitats

Animals choose short movements as they observe the scene. The bear, deer and small mammals weigh hunger, thirst, fatigue, fear and the last places they visited. A companion's measured speed helps the deer keep together. A fawn can break off a bite when it spots danger before its mother. A tired wolf breaks off pursuit. Both deer reassess the clearing before going back to graze.

Fish school, scatter from a strike and make their own attempts at the rapids. A bear can only take a fish within reach of its mouth. Frogs and bats can compete for the same insect. Goats leave their neighbors room to move, and migrating birds wait for favorable flying conditions. Shorelines, rocks, dens, perches and nest sites define where each species can go.

Watch a squirrel take an acorn to the trunk, turn on its rear paws and come down headfirst. A hungry bear can return to a school of salmon after a catch. After two meals it seeks shade under the firs. Afternoon naps can last until evening in local time and accelerated lighting. Fixed lighting uses a shorter nap.

Select **Preview day → Day 365**, **Lighting → Midday** and **Weather → Clear** for the full daytime habitat. Watch the bear scan the shallows and follow the fish after a splash. The school may leave before it bites. Choose **Full cycle in 2 minutes** to watch daylight change, or **Night** for the Ancient Grove. Sightings, their order and their timing vary between sessions.

| First active day | Habitat activity |
| --- | --- |
| 1 | Grass starts to cover the soil. |
| 7 | A permanent flower bed sprouts. |
| 14 | Its first flowers open. |
| 30 | A second glade takes root. |
| 45 | Bees and butterflies visit the permanent beds alongside the existing five-day projects. |
| 60 | Birds cross the ridge. |
| 90 | Rabbits and chipmunks forage near their dens. The optional squirrel climbs the oak. |
| 110 | Fish school in the pond. The optional turtle surfaces to breathe. |
| 130 | New lily beds appear. The optional mallards paddle together and seek cover in rain. |
| 145 | Salmon swim up the western brook. Only survivors that reach its upper pool produce fry. A caught fish leaves the school. |
| 180 | Two adults and a kid graze above the waterfall. |
| 260 | An eagle circles the ridge. |
| 300 | An elk travels the distant tree line. |
| 320 | A calf follows the elk. With the mallard pack installed, three ducklings follow the hen. |
| 340 | Migrating birds cross the sky in formation. Flock size and direction vary with the season every 30 active days. |
| 365 | On clear nights a white stag crosses the meadow beneath an aurora. After a quiet interval it can return. |
| 370, 385, 400 | Irises, woodland daisies and clover establish new beds. The permanent beds change colors every 15 active days after day 365. On day 400 and every 30 active days after it, watch for a snowy owl at dusk if the owl model is installed. |

The grove keeps growing beyond a year. Dates count once, missed days have no penalty, and the preview menu can always return to **Saved grove**.

**Weather** can cycle automatically or hold clear skies, gusts, rain, a thunderstorm or snow. The weather is simulated locally. Storms send exposed wildlife to cover. Footprints fade in snow. Encounters, tracks and fish cohorts live only in the running scene. The active-day history stays in the existing save.

### Optional wildlife models

On a fresh checkout, the grove runs without the extra models. With the original GLBs in Downloads, run the following from the project root in PowerShell. Set `$godot` to your Godot executable first.

```powershell
python tools/install_night.py "$HOME\Downloads" --godot $godot
```

The installer recognizes the seven filenames in `tools/install_night.py`, including duplicate downloads ending in `(1)`. It skips missing files and puts the converted models and their import settings in the ignored folder `game/art/night_local/`. The optional Godot step caps the two largest wolf maps at 1024 pixels on their long edge. Source downloads are unchanged. See [asset credits](ASSET_CREDITS.md) for the original artists and terms. Check the assets included in a packaged build separately from Git.

A wolf may pick up the scent of a grazing deer during daylight or at dusk. The herd retreats in sequence. The wolf follows the abandoned trail and investigates the feeding spot. At twilight the owl leaves its hollow, watches for movement and swoops across the grass. Bats dive through the firefly clusters and the raccoon explores the near shore. **Night** with **Day 280** shows the nocturnal wildlife. Earlier gardens keep their daytime animals until the first installed night visitor unlocks.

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

On Windows, run the following from the project root after importing assets. The desktop tests create a temporary shortcut, simulate both Explorer layouts with hidden windows and check native attachment, display bounds, pause and resume. The graphical test compares every pixel in three monitor tiles, checks all three quality settings at 2560×1600 and verifies that only one view owns progress.

```powershell
.\Start-Wallpaper.cmd --build-only
.\desktop\tests\check.ps1 -Godot $godot
& $godot --path .\game --script res://tests/desktop_check.gd
```

These isolated tests leave Explorer and your login folder alone. For a live check, confirm tray status during a fullscreen app, change monitor layout, lock and unlock, then verify startup after signing out and back in if enabled.

Run these from the project root in PowerShell after assigning the Godot path above. The tests use disposable save names.

```powershell
& $godot --headless --path .\game --script res://tests/check.gd
& $godot --headless --path .\game --script res://tests/scene_check.gd
& $godot --headless --path .\game --script res://tests/rewards_check.gd
& $godot --headless --path .\game --script res://tests/github_check.gd
& $godot --headless --path .\game --script res://tests/integration_check.gd
& $godot --headless --path .\game --script res://tests/wildlife_check.gd
& $godot --headless --path .\game --script res://tests/night_check.gd
& $godot --headless --path .\game --script res://tests/ecology_check.gd
& $godot --headless --path .\game --script res://tests/water_check.gd
& $godot --headless --path .\game --script res://tests/ridge_nest_check.gd
& $godot --headless --path .\game --script res://tests/year_check.gd
& $godot --headless --path .\game --script res://tests/living_check.gd
```

The suites cover plant growth and recovery, scene setup, journal migration, GitHub fixtures, the flow from source callback through presentation, wildlife interactions, weather, year-one milestones and framing at 16 sizes. For six additional pixel comparisons, run the wildlife suite without `--headless` and append `-- --window`. This resizes the test window. Tests run offline. Append `-- --public` to the GitHub test for an optional live request to octocat/Hello-World. Exit code 2 means live verification was unavailable.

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
- Verify live Explorer hosting, sign-in and physical monitor hot-plugging on each supported Windows build.
