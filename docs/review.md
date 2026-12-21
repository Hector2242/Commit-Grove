# Commit Grove phase 2.5 review

The comparison starts from Git revision 27037bc. All recorded dates come from isolated Practice profiles. The same camera, seed, viewport and frame schedule are used for each pair. No remote writes or desktop changes were made.

## What to watch

- **Commit-Grove-Comparison.mp4** shows the initial defaults side by side. The original Cherry is on the left, the new Oak on the right. Watch the right side of the lake, near the bottom bank. The open irises at day 58 attract a scouting dragonfly at 2 seconds. The resident arrives at 7 seconds on day 60. The calendar advances in jumps. Animation plays at normal speed.
- **Commit-Grove-Oak.png** keeps the tree species the same and freezes both scenes at 12 seconds. In the first lighting trial the firs swallowed the crown. The revised version cools the firs, warms the far meadow and puts light on separate oak clusters. A mask restores the original cliff color behind the translucent waterfall.
- **single.mp4** shows a single Practice credit on day 5. Follow the daisy patch on the lower left. **late.mp4** shows the transition from day 184 to 185 and 186. A butterfly returns, then the next clover project begins.
- The unlabelled before and after videos, the optional Cherry, the first five stages, the early and late grove, and the field journal are in the review folder. Its contents are generated and excluded from Git.

## Review findings

The revised lighting separates the oak crown from the background pines and softens the blue ridgeline. Regression tests cover a stalled Practice calendar after a gap in older dates, conflicting events and a garden that could fall behind its saved ledger.

Day 60 is easier to read in motion. The small visitors remain subtle in a static thumbnail. Each five-day project regrows a bed at a fixed location. The previous style stays in the collection. After the first twelve appearances, visits repeat and the dated record continues. This is a finite set of art with open-ended progress.

## Checks

Godot 4.7.2, Compatibility renderer, Windows, RTX 4060 Laptop GPU. The 1152 × 648 window and the 480 × 270 world enlarged to 1920 × 1080 were captured from the running renderer. Matching day-60 Oak samples of the waterfall, foam and center of the lake have identical decoded pixels. The water materials and camera were left alone.

| Offline suite | Passing checks |
| --- | ---: |
| check | 28 |
| scene_check | 20 |
| rewards_check | 37 |
| github_check | 20 |
| integration_check | 24 |
| Total | 129 |

The future-save test now uses version 4 because version 3 is current. The recovery fixture supplies a garden grown to the correct date. Version 3 rejects mismatched state, while older saves still migrate. Integration testing reached 1,001 active days and included an unsuccessful write, repeated input, profile changes, day-60 replay and a late push.

The public octocat/Hello-World check failed to connect twice. The GitHub parser, retry path, pagination, rate handling and integration have offline coverage only. The default mode never requests GitHub. This is a windowed prototype with local snapshots. It has no cloud or Windows wallpaper integration.

## Cost of the change

The saved profile was isolated for every test. For performance, game/tools/benchmark.gd was run on each version in alternating order with controls hidden, day 186 Oak and a moving 480 × 270 world. Each run warmed up for 45 frames and sampled 120. The first two timing rows are ranges of medians across the three final runs. Static and video memory are engine counters, not total system usage.

| Metric | Original | Updated |
| --- | ---: | ---: |
| World CPU time in ms | 0.535–0.640 | 0.638–0.693 |
| World GPU time in ms | 1.387–1.840 | 0.744–1.772 |
| Average frame interval in ms | 33.30–33.40 | 33.35–34.31 |
| Draw calls | 42 | 54 |
| Static memory in MiB | 38.0 | 39.2 |
| Video memory in MiB | 16.1 | 16.2 |

The added sprites and controls cost memory and CPU. Grouping petals, leaves and stems by texture brought the day-60 scene with controls down from 141 draw calls in the first implementation to 73. The measured frame interval is near the 30 fps cap. The GPU numbers vary too much to claim a speedup. Windows utilization counters were intermittent, so these figures use Godot's renderer measurements. The project has not been profiled under a full-screen game.

## Tracing a commit

After opt-in, github_source.gd gathers all pages for a pinned default branch. grove.gd deduplicates IDs and credits author dates in UTC. garden.gd grows once for each newly earned date. save_store.gd writes the ledger and garden together. Only after success does main.gd show the changed plants, breeze and character. Replaying a record never calls the credit function.

| Adjustment | Location |
| --- | --- |
| Starting species | game/grove.gd, species |
| Sky and opening colors | game/world/sky/sky.gdshader |
| Light on the hill and firs | game/world/shaders/woodland.gdshaderinc |
| Project and postcard intervals | game/grove.gd, PROJECT_DAYS and POSTCARD_DAYS. Keep the five visual stages in sync. |
| Scout and return intervals | game/world/habitats/patch.gd, SCOUT_PERIOD and RESIDENT_PERIOD |
