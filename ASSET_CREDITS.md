# Asset credits

Commit Grove adapts two 3D packs. Both are licensed under Creative Commons Attribution 4.0 International (CC BY 4.0): https://creativecommons.org/licenses/by/4.0/. The author, license and source below are copied from each file's embedded glTF metadata.

The original files are not changed and not shipped. Copies sit in `art_src/packs/`, which git ignores; put the downloads there under the same names to rebuild. `art_src/blender/build_plants.py` builds the game's meshes and textures from them into `game/art/plants/`. Ship this file with any build of the game.

## Low poly trees, flowers and grass

- Author: Márcio Meireles, https://sketchfab.com/marciomeireles
- Source: https://sketchfab.com/3d-models/low-poly-trees-flowers-and-grass-442904f26b87407d98871b50b49c4169
- License: CC BY 4.0
- Used: `tree-stylized-01` (cherry trunk and branches), `tree-stylized-04-green` (oak wood and leaves), the bark texture of `tree-stylized-05-autumn-brown` (pines), `daisy-flower-diffuse-02`, `daffodil-flower-01`, `grass-bushes-02` and `plant-ground-green-01`.
- Changes: the cherry's wood was rescaled, its crown spread 30% wider, and three limbs and six twigs were added. Its leaf cards were replaced by new blossom sprays painted for this project. The oak was widened by 45% and its trunk base thickened, and a subset of its leaf cards became the young oak. Flowers and grass were rescaled. Every texture used was reduced to 64 or 128 pixels and snapped to the Commit Grove palette with hard-edged transparency. Normal maps and unused textures were left out.

## GAME READY PSX TREES ASSET PACK

- Author: Oxygen3D, https://sketchfab.com/oxygen3d
- Source: https://sketchfab.com/3d-models/game-ready-psx-trees-asset-pack-037b8a23c28044f0ab593a4f9f2e5f39
- License: CC BY 4.0
- Used: `SM_Spring_Tree_Type_3`, `SM_Spring_Tree_Type_4`, `SM_Spring_Tree_Type_5` and `SM_Bush_Type_5`, as flat trees on the distant hills.
- Changes: the atlas was reduced to 256 pixels and snapped to the palette's forest, grass, bark and haze colors. Each card is turned to face the camera once when the world loads and never turns at runtime. The autumn, winter and flowering variants are not used, because they do not fit the palette.

## Made for this project

The pines, the sprouts and stems, the rocks, the blossom, leaf and needle sprites, the ground textures and the palette were made for Commit Grove by the scripts in `art_src/`.

## Animated Low poly Fish

[Atlas](https://sketchfab.com/Atlasmodels) created [Animated Low poly Fish](https://sketchfab.com/3d-models/animated-low-poly-fish-64adc2e5a4be471e8279532b9610c878), licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The supplied model is renamed to `salmon.glb`. The renderer changes its proportions, color, speed and orientation and uses its rig and texture for swimming, leaping and capture.

## Wildlife models supplied for this prototype

| Source file | Credit from the supplied filename | Adaptation |
| --- | --- | --- |
| Black bear by Poly by Google - 56ym_pyVnel.glb | Poly by Google | Reshaped and smoothed mesh, fitted eyes, ears, muzzle and nose, directional fur, walking and sniffing motion. |
| Deer by Quaternius - T6Cs7tmMHJ.glb | Quaternius | Original rig with Walk, Eating and Idle. Enlarged eyes, new coat markings and fur coordinates and custom antlers for the buck. |
| frog-without-roc.stl | Creator unspecified | Reoriented and simplified for the pond, with new eyes, skin colors and jumping motion. |

The supplied wildlife model files came without distribution terms. Confirm source pages, permissions and credits for each before publishing the assets or a build. The two vegetation licenses above apply to their own packs.

## Optional wildlife models

The installer reads local downloads. The following credits and license labels come from their embedded metadata.

| Artist and model | License label | Local adaptations |
| --- | --- | --- |
| 3DHaupt, [Wolf with Animations](https://sketchfab.com/3d-models/wolf-with-animations-f3769a474a714ebbbaca0d97f9b0a5a0) | [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) | Ground removed, diffuse and guard hair materials converted, walk and idle retimed with head and tail movement. |
| avatrass, [Low-poly Racoon Run Animation](https://sketchfab.com/3d-models/low-poly-racoon-run-animation-ee040f4719fa4b449176f860921a7655) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | Recolored, combined foot contacts for standing, added sniffing and alert poses. |
| Denys Almaral, [LowPoly Owl](https://sketchfab.com/3d-models/lowpoly-owl-px-poly-paint-script-for-3ds-max-ef84d2600a5b4c648ac112b5423fafbf) | [Sketchfab Standard](https://sketchfab.com/licenses) | Reoriented and recolored with animated wings, head, perching and flight. |
| @sanyabeast, [LowPoly Bats Flying to Moon](https://sketchfab.com/3d-models/lowpoly-bats-flying-to-moon-ae7e67a6efc84864be3f8494e88f2a44) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | Isolated one bat, recolored and animated the wings, added three flight paths. |
| mayyye1152, [Low Poly 3D Squirrel](https://sketchfab.com/3d-models/low-poly-3d-squirrel-040e201ba2a645f1a5e46cf05016ea47) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | Mesh combined and recolored, with trunk movement and tail animation. |
| Piterus13, [Low Polly Ducks](https://sketchfab.com/3d-models/low-polly-ducks-6e85eb52400d47568ac6621fe5b59e17) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | Used in earlier versions. The pair on the pond is now built by `game/world/ecology/mallard.gd`. |
| WildPoly3D, [Seaturtle Animated Low Poly](https://sketchfab.com/3d-models/seaturtle-animated-low-poly-14e7719da5d54841b43b2ab76240345c) | [CC BY-NC 4.0](https://creativecommons.org/licenses/by-nc/4.0/) | Swim clip retimed and shell recolored. |
