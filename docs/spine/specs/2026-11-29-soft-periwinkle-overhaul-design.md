# Soft Periwinkle overhaul — design

Date: 2026-11-29
Status: awaiting approval of this spec and the preview gallery
Preview gallery (private): https://claude.ai/artifact/6E1AJY9uxaRgYL7NK55ukE

## 1. Why

The user dislikes the current Material 3 Expressive look and the two-step plan
creation flow (create an empty plan, then open it to add days and exercises).
They supplied three reference UIs and asked for a mix that feels unique, a
whole-app overhaul, better onboarding, and exercise cover images with an
in-app play button showing an anatomy-style model with muscles highlighted.

## 2. Decisions taken in framing (2026-11-29)

| # | Question | Decision |
|---|----------|----------|
| 1 | Relation to the M3 Expressive / Nuvetrix rules | **Replace fully.** The M3 Expressive vision, the Nuvetrix house system and the deviation register no longer govern Lockout's look. |
| 2 | Onboarding problems | Looks bad, too many steps, no welcome. |
| 3 | Palette | **Periwinkle + sunset**: periwinkle canvas and blue primary, pastel yellow/peach/blue/lilac tiles, an orange-to-violet glow on hero surfaces. |
| 4 | Plan creation | **One builder screen**, nothing saved until "Save plan". |
| 5 | Exercise media | Free **Everkinetic** drawings (CC BY-SA 4.0) + a code-drawn muscle map, played in-app; keep a YouTube link as a secondary option. No paid or AI-generated pack. |
| 6 | Theme settings | Light + dark, user picks System/Light/Dark. Accent and scheme-style pickers removed. |
| 7 | Typography | **Plus Jakarta Sans** (OFL), bundled, one family. |
| 8 | Preview process | HTML preview gallery approved before any app code changes. |

## 3. Scope

### In scope

1. **Visual system** (new token layer, new widget catalog):
   - Light: canvas `#E9EDFB`, card `#FFFFFF`, ink `#161A33`, muted `#5E6488`,
     primary `#4664D6`, primary-soft `#DCE4FB`, track `#EEF1FC`, tiles
     yellow `#F5ECB0`, peach `#F8D5C4`, blue `#D3DFFB`, lilac `#E5DCFB`,
     warm accent `#E8662C`, success `#1E7A4C`.
   - Dark: canvas `#0F1330`, card `#1A1F42`, ink `#EEF0FF`, muted `#A3A9D1`,
     primary `#8EA6FF` (dark text on it), track `#252B55`, deep tiles,
     success `#7ED3A4`.
   - Sunset glow: radial orange `#FF6B2C` → `#FF9B5E` → violet `#B9A3F5` →
     transparent, used only on hero surfaces (Today workout card, active plan,
     welcome, targets, rest timer, profile card).
   - Large radii (cards 24–28, tiles 24, pills fully round), soft diffuse
     shadows, no borders on cards.
   - Floating pill navigation: white rounded bar inset from the edges; inactive
     tabs are icon circles, the active tab expands into a filled primary pill
     with icon + label. Four tabs unchanged: Today, Training, Progress, Food
     (Food stays user-disableable).
   - Capsule bar charts (track pill with filled bottom and a top dot), half-ring
     calorie gauge, ring progress.
   - Text meets 4.5:1; sentence case stays.
2. **Every screen restyled**: Today ("Hi, name" header, hero workout card,
   bento stat tiles, Saturday-first week capsules, recent workout), Training
   (active plan hero with Sat–Fri day chips, selected-day exercise list with
   covers), Progress, Food, Settings (profile card, System/Light/Dark segmented
   control, grouped rows), live workout (rest timer card, set table, up next),
   workout summary, history, exercise library and picker, About.
3. **Plan builder** — a single full-screen editor used for both new and edit:
   name field; "Start from" chips (Blank + existing templates); Sat–Fri weekday
   toggles, where each selected weekday becomes a day card; each day card has
   an editable day name, its exercises with cover thumbnail and sets stepper,
   and "+ Add exercises" (existing multi-select picker). Day cards collapse to
   a one-line summary. Everything lives in an in-memory draft; "Save plan"
   writes the routine, days and exercises in one transaction; closing asks to
   discard if the draft changed. Rotating (non-weekday) plans keep working via
   an "Any order" option that replaces weekday toggles with "Add day".
4. **Onboarding** — Welcome → 1 You (name, age, sex) → 2 Body & goal (height,
   weight with units, goal, target weight, timeframe, pace hint) → 3 Activity &
   review (activity level, training days, summary with Edit) → Your targets
   (calories + macros, "Build my training plan" or "Skip for now"). Keeps the
   existing rules: prefill existing data, isolated drafts, no invented
   defaults, atomic final save with the first measurement, backup restore
   reachable from Welcome.
5. **Exercise media**:
   - Bundle Everkinetic start/end PNGs for catalog exercises with a matching
     drawing, mapped by an explicit table (catalog name → Everkinetic id).
     Optimise to small WebP/PNG; target under 8 MB total.
   - Anatomical front/back muscle map in line-art style: per-muscle outline
     polygons from react-body-highlighter (MIT, vendored as Dart data with its
     licence), drawn by a `CustomPainter` with thin outlines; primary muscles
     filled in the warm accent, secondary muscles in a lighter tint, the rest
     pale. Muscle
     data comes from the mapping table (Everkinetic primary/secondary) and falls
     back to the catalog muscle group.
   - Cover: drawing on a pastel tile (light tile kept in dark theme so the black
     line art stays legible); exercises without a drawing show the muscle map.
   - Player screen: looping start/end poses with play/pause and pose progress,
     the muscle map with labels, sets/reps/rest, steps, and an explicit
     "Watch a real video on YouTube" button (opens externally only on tap, as
     today). Reduced motion stops the loop and shows both poses side by side.
   - Attribution in About and on the player: "Illustrations: Everkinetic,
     CC BY-SA 4.0", plus a licence file under `assets/`.
6. **Project rules updated**: AGENTS.md, `.spine/config.md` and the glossary
   drop the M3 Expressive / Nuvetrix mandates and record this system instead.
   `material_new_shapes` and the lobed-shape code are removed once nothing uses
   them. Bricolage Grotesque and Figtree are replaced by Plus Jakarta Sans
   (static weights 400–800); JetBrains Mono stays only if a numeric table still
   needs it.

### Out of scope

- Database schema changes (none needed; the draft lives in memory).
- New network calls; the YouTube link remains opt-in per tap.
- Paid, licensed or AI-generated 3D anatomy art.
- New tabs, social features, wearables.
- Notification behaviour changes.
- Publishing a release or pushing to GitHub (ask separately).

## 4. Approach

Chosen: **new token layer + new widget catalog, then rebuild each screen on
it** (same pattern that worked for the 2026-11-03 overhaul). Rejected: restyling
existing `Nv*` widgets in place (earlier attempts kept the old look), and a
parallel shell behind a flag (too heavy for a solo app).

Order of work: tokens/theme + fonts → navigation shell → Today → plan builder
(with draft model and transactional save) → exercise media (mapping, assets,
muscle map, cover, player) → Training → live workout + summary → Progress →
Food → Settings and sub-screens → onboarding → cleanup of retired widgets,
packages and rules.

## 5. Data and behaviour rules kept

- Offline only; no new runtime network access.
- Schema version 4 untouched; backup/restore format unchanged.
- Existing user data, active routine, history and settings preserved.
- `theme_key` migrates: any stored `brightness|accent|style` keeps only its
  brightness part; nothing is cleared.
- Saturday-first week reporting stays.

## 6. Testing and QA

- Test first for: plan draft (toggle days, add/remove/reorder exercises,
  discard prompt, transactional save, edit existing plan without losing order),
  Everkinetic mapping and fallback, muscle-map highlight selection, theme key
  migration, onboarding three-step flow and atomic completion.
- Contract tests replace the expressive guards: no hard-coded colours outside
  the token layer, sentence case, fonts bundled.
- Full serial suite (`flutter.bat test --concurrency=1`) and analyzer stay
  green.
- Device pass early on the `lockout_qa` emulator and the user's Pixel 10 Pro,
  including 360dp at 1.5× text, light and dark.

## 7. Risks

- Everkinetic (289 exercises) covers many but not all catalog entries; the
  exact count is measured when the mapping table is built, and the rest show
  the muscle map only. Line art is not a 3D model; this was accepted.
- CC BY-SA applies to the drawings; attribution and licence text must ship.
- Large rebuild; existing widget tests for removed widgets are retired with
  their widgets, not skipped.
