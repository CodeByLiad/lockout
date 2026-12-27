# 3D exercise clips

The `<id>.webp` files in this folder are looping renders of the 3D exercises in
TalktoFit 3D Exercises: https://github.com/cihataykas/talktofit-3d-exercises
(MIT). Each clip is the male body with the working muscles tinted, drawn by that
project's web player, captured at 360 px and 15 fps, and encoded as an animated
WebP with a transparent background.

Licence text: `assets/licenses/LICENSE-talktofit-3d-exercises.txt`. The gym
machine and bench meshes in some clips come from gym3d (MIT, devteamdrew); its
licence is in the same file.

Rebuild: see `tool/talktofit_3d/render.mjs` and `gen_dart.mjs`. `map.json` maps
app exercise names to clip ids. Exercises without a clip keep the Everkinetic
drawings or the muscle map.
