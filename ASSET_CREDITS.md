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

## Wildlife models supplied for this prototype

| Source file | Credit from the supplied filename | Adaptation |
| --- | --- | --- |
| Black bear by Poly by Google - 56ym_pyVnel.glb | Poly by Google | Original mesh with larger eyes and ears, palette shading, walking and sniffing motion. |
| Deer by Quaternius - T6Cs7tmMHJ.glb | Quaternius | Original rig with Walk, Eating and Idle. Enlarged eyes, new coat markings and custom antlers for the buck. |
| frog-without-roc.stl | Creator unspecified | Reoriented and simplified for the pond, with new eyes, skin colors and jumping motion. |

The supplied wildlife model files came without distribution terms. Confirm source pages, permissions and credits for each before publishing the assets or a build. The two vegetation licenses above apply to their own packs.
