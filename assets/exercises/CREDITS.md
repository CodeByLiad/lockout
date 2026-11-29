# Exercise drawings

The start and end drawings in this folder (`<id>-start.png`, `<id>-end.png`)
come from the Everkinetic open exercise data set:
https://github.com/everkinetic/data (files `dist/png/<id>-relaxation.png` and
`dist/png/<id>-tension.png`).

Licence: Creative Commons Attribution-ShareAlike 4.0 International
(CC BY-SA 4.0). The full licence text is in `LICENSE-everkinetic.txt`.

Changes made: the drawings were converted to 16-level grayscale PNGs and
renamed from `relaxation`/`tension` to `start`/`end`. Exercise steps and muscle
lists were taken from Everkinetic's `dist/exercises.json` and translated into
the app's muscle regions (`lib/data/exercise_media_generated.dart`). These
adapted drawings are shared under the same CC BY-SA 4.0 licence.

All bundled files are produced by `tool/fetch_everkinetic.py`.

## Mapped exercises without a drawing

These catalog exercises map to an Everkinetic id but have no bundled drawing.
They still use Everkinetic's muscle list and steps; the app shows the muscle
map instead.

Upstream lists the exercise but ships no PNG for it:

| Id | Everkinetic title | Catalog exercise |
|---|---|---|
| 0003 | Seated Shoulder Press Machine | Shoulder Press Machine |
| 0006 | Arnold Press | Arnold Press |
| 0010 | Front Raises | Front Raise |
| 0012 | Dumbbell Shoulder Press | Seated Dumbbell Shoulder Press, Dumbbell Shoulder Press |
| 0047 | Butterfly Machine | Pec Deck Machine |
| 0089 | Chin Ups | Chin-Up |
| 0097 | Pull Down: Wide Bar (Wide Grip) | Lat Pulldown |
| 0230 | Incline Biceps Curl with Dumbbell | Incline Dumbbell Curl |
| 0283 | Standing Calf Raise with Dumbbell | Dumbbell Calf Raise |
| 0298 | Bent Over Row with Barbell | Barbell Row |

Dropped after visual review (the drawing shows a different movement):

| Id | Everkinetic title | Catalog exercise | Reason |
|---|---|---|---|
| 0192 | Triceps Extension: Dumbbell (Seated, Two Arm) | Dumbbell Overhead Extension | Drawn as a seated bent-over kickback, not an overhead extension |

## Muscle map

The line-art body outlines in `lib/data/muscle_polygons.dart` come from
react-body-highlighter (https://github.com/giavinh79/react-body-highlighter),
MIT licence, Copyright (c) 2020 GV79. Licence text:
`assets/licenses/LICENSE-react-body-highlighter.txt`.
