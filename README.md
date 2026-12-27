# Lockout

<img src="assets/branding/exports/rounded-square/192.png" width="96" alt="Lockout's angled dumbbell app icon">

An offline strength training tracker for Android, redesigned in a soft periwinkle look.

Plan your training, log sets, track food and follow your progress. Your routines,
workouts, meals, measurements and settings stay in a local SQLite database.
No account, ads, analytics or server.

**[Download the latest APK](https://github.com/CodeByLiad/lockout/releases/latest)** ·
[All releases](https://github.com/CodeByLiad/lockout/releases) · [License](LICENSE)

## Screenshots

Real captures of v1.7.3 from a fresh install on the Android emulator. Android's status bar and system
navigation bar are cropped out; the app's own floating navigation stays.
These are screenshots of the running app, not design mockups.

| Today | Training | Plan builder | Exercise player |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/today.png" width="200" alt="Today with the day's workout, calories left, weight and the Saturday to Friday week"> | <img src="docs/screenshots/training.png" width="200" alt="Training with the active plan, day chips and exercise covers"> | <img src="docs/screenshots/builder.png" width="200" alt="One-screen plan builder with name, weekday toggles and day cards"> | <img src="docs/screenshots/player.png" width="200" alt="In-app exercise player with a looping drawing, muscle map and steps"> |

| Live workout | Progress | Food | Settings |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/workout.png" width="200" alt="Live workout with rest timer and set table"> | <img src="docs/screenshots/progress.png" width="200" alt="Training volume by day, consistency ring and totals"> | <img src="docs/screenshots/food.png" width="200" alt="Calories left gauge, macro targets and meals"> | <img src="docs/screenshots/settings.png" width="200" alt="Settings with profile card, theme choice and grouped rows"> |

| Welcome | About you | Body and goal | Activity and review | Your targets |
|:---:|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/welcome.png" width="160" alt="Welcome screen"> | <img src="docs/screenshots/onboarding-you.png" width="160" alt="Setup step 1: name, age and sex"> | <img src="docs/screenshots/onboarding-body.png" width="160" alt="Setup step 2: height, weight, goal and pace"> | <img src="docs/screenshots/onboarding-activity.png" width="160" alt="Setup step 3: activity, training days and review"> | <img src="docs/screenshots/onboarding-targets.png" width="160" alt="Daily calorie and macro targets"> |

| Today in dark mode | Training in dark mode |
|:---:|:---:|
| <img src="docs/screenshots/today-dark.png" width="200" alt="Today in the dark theme"> | <img src="docs/screenshots/training-dark.png" width="200" alt="Training in the dark theme"> |

## What's new in v1.7.3

- **One accent everywhere.** Save plan, New plan, selected chips and segmented
  controls, the add-food buttons, the player's play button and the Workout saved
  screen all use the periwinkle accent instead of near-black or green.
- **Cleaner Training card.** The active-plan card no longer has a shadow.
- **Readable targets.** Workout targets read "4 × 8–10" instead of "4 × 4x8-10".
- **Typing a weight replaces it.** Tapping the kg or reps field selects the
  value, so you no longer end up with "045".

## What's new in v1.7.2

- **Reminders bell opens Reminders.** On Today, the bell no longer opens the
  settings hub; it goes straight to the reminder settings. The profile circle
  still opens Settings.
- **3D thumbnails.** Exercise covers in Training, the plan builder and the live
  workout show the first frame of the 3D demo, matching the player.
- **Cards stand out.** Cards and tiles have clearer outlines, a darker light
  background and lighter dark-mode surfaces, so they separate from the page.
- **Calmer palette.** One periwinkle accent on neutral surfaces, no glows, and
  no clipped labels at large text sizes.

## What's new in v1.6.0

- **A whole new look.** Soft periwinkle backgrounds, white floating cards,
  pastel tiles and a warm sunset glow, with a floating pill navigation bar and
  the Plus Jakarta Sans typeface (bundled, works offline). Choose System, Light
  or Dark in Settings. The accent and scheme-style pickers are gone.
- **Build a plan on one screen.** Name it, start from a template if you like,
  tap the weekdays you train, add exercises to each day and set the sets, then
  save. Nothing is written until you tap **Save plan**, and closing asks before
  discarding. Editing a plan opens the same screen and keeps exercise order.
- **See every exercise move.** Exercises show a cover drawing. Tap play for an
  in-app player that loops the start and end pose, highlights the main and
  secondary muscles on a body map, and lists the steps. A **Watch a real video
  on YouTube** button stays available when you are online.
- **New first-launch setup.** A welcome screen, three steps instead of five
  (You, Body and goal, Activity and review) and a screen with your daily
  calorie and macro targets.
- **Deleting a plan removes its days and exercises too.** Your completed
  workouts stay in history.
- Redesigned Today, Training, Progress, Food, Settings and the live workout.

Upgrading from v1.5.1 keeps all your data and your light, dark or system
choice. The old accent colour and scheme style are no longer used; if you
restore a v1.6.0 backup into an older version, it opens with the default
accent. Plans started from a template in the new builder begin without
warm-ups and finishers; add them from the Training tab.

## What's new in v1.5.1

[Download v1.5.1](https://github.com/CodeByLiad/lockout/releases/tag/v1.5.1).

- Changing sets or editing an exercise no longer moves it to the end of
  a day in plans made with older versions.
- The burn and rename sheets release their text fields when they close.

## What's new in v1.5.0

[Download v1.5.0](https://github.com/CodeByLiad/lockout/releases/tag/v1.5.0).

- **Workout burn now counts.** When you finish a workout, its estimated burn
  appears on Today and Food, and it is added to your calories left for the day.
  For example, a 2,000 kcal target with a ~300 kcal workout leaves 2,300 kcal to
  eat. Turn this off in **Settings > Nutrition targets > Count workout burn in
  daily budget** if you prefer a fixed target.
- **Burn totals in Settings.** Nutrition targets shows burn today, this week
  (Saturday to Friday), all time and the number of workouts counted.
- **Correct the estimate.** The workout saved screen shows "Your workout burned"
  with an edit button, so you can replace the estimate with a number from your
  watch or another source.
- **New routine builder.** Creating or opening a plan now lands on one page that
  shows the whole week: every day with its exercises inline, sets adjustable
  with − and +, and an estimated time and burn for each day and the week.
  Day settings, warm-ups and exercise details open from the same page. The flow
  follows the MyFitnessPal and Hevy builders studied on Mobbin.

No schema change. Install over v1.4.1 without uninstalling or clearing data.

## What's new in v1.4.1

[Download v1.4.1](https://github.com/CodeByLiad/lockout/releases/tag/v1.4.1).

Progress now counts weeks from **Saturday to Friday**, with the chart in the same
order and the exact date range shown below the workout count. For example, a
workout on Sunday 8 November is included in the week of 7–13 November. Saved
workouts are preserved; this corrects the reporting boundary without rewriting
history. Install over v1.4.0 without uninstalling or clearing data.

## What's new in v1.4.0

[Download v1.4.0](https://github.com/CodeByLiad/lockout/releases/tag/v1.4.0).

- Required five-step profile setup: About you, Measurements, Goal, Activity and Review.
- Existing details prefill; interrupted setup resumes. Finish saves the profile and first weigh-in together without duplicates.
- Edit weight, height and goals together in Profile & goals. Units contains display preferences.
- Exercise labels stay inside filled fields. Embedded-video resource errors no longer falsely replace a usable page; an explicit external-video fallback is available.
- Existing data, offline operation and backup/restore are preserved. Notification popup behavior is unchanged.

## What's new in v1.3.1

**v1.3.1** adds the user-approved **The last rep** dumbbell icon, including round,
square, adaptive and monochrome formats, and permanent release signing for
future updates. [Logo assets](assets/branding) include vector masters and PNG exports.

- A whole-app Expressive rebuild: Today, Training, Progress and optional Food destinations, with focused settings and editors.
- Seed-generated color throughout. Choose light, dark or system brightness, one of five accents, and a tonal, vibrant or expressive scheme style.
- Distinct Material icon shapes, animated press/focus states, connected lists and filled inputs. Reduced-motion preferences are respected.
- Focused workouts with editable sets, automatic rest, minimize/resume, finish review and a saved summary. Only completed sets are archived.
- Clear setup, empty-plan, recovery-day and scheduled-training states. Custom routines always have a path to add their first day and exercise.
- Real period-based Progress charts, date-preserving food entry and kg/lb body inputs and displays.
- Labels grow for larger text instead of scaling down. Device checks include 360dp width at 1.5× text.

## Features

### Plan and train

Build a weekday schedule or rotating training cycle. Start from Push/Pull/Legs,
Upper/Lower, Full Body or a five-day body-part split, or create a custom routine.
Configure warm-ups, exercises, sets, rep ranges, working weights, rest intervals,
cues, finishers and explicit rest days.

Search the bundled exercise catalog by name, muscle or equipment. Add multiple
exercises to a day or create your own. Tap an exercise's cover to open the
in-app player: a looping start and end pose drawing, a muscle map and steps.
A YouTube link is there for a real video when you are online.

Today resolves the active plan's next action. Enter weight and reps directly,
mark sets complete, check previous performance and use the automatic rest timer.
Minimize a workout to visit another destination and resume without losing the
session. Review completed work before saving.

### Food, body and progress

Log meals from the bundled food catalog or enter custom food. Adjust portions
and review calories and macros by date. Edit without creating a duplicate and
undo deletion.

Track weight and waist, review measurement history and set a body goal. BMI
shows its calculation using stored height and weight. Calorie and macro targets
use BMR/TDEE and goal-planning calculations, with explanations and pace limits.
Display units convert at the input and presentation boundaries; weights remain
stored in kilograms.

Review workout history, completed sets, volume and time. Week, month and all-time
charts aggregate real local workouts. Missing data is explained rather than
filled with sample activity.

### Personalize and protect your data

Choose **System, Light or Dark**. Both themes use the same periwinkle and
sunset palette. There is no wallpaper-derived color.

Plus Jakarta Sans is bundled for offline use.
Training reminders and optional streak warnings are scheduled locally, after
notification permission is granted.

Export your data to a JSON backup. Import validates the entire document before
restoring it in a transaction; malformed input leaves existing data untouched.
Database upgrades migrate in place.

## Privacy and permissions

The tracker works offline, with no background network requests. Exercise
drawings and muscle maps are bundled in the app. YouTube videos and the About
source-code link are explicit external actions that need internet access. Backups leave the app only when you export/share them.

| Permission | Purpose |
|---|---|
| `INTERNET` | YouTube exercise videos, only when you tap the link |
| `POST_NOTIFICATIONS` | Optional local training reminders |
| `RECEIVE_BOOT_COMPLETED` | Re-arm local reminders after a restart |

## Build

### Updating an existing installation

v1.3.1 starts the permanent release-signing identity. Older published and local
debug-signed builds use different certificates, so Android will reject an
in-place update from those builds. **Do not uninstall before exporting a backup.**
Keep the exported JSON outside the app and confirm the file exists before
removing the old installation. Uninstalling removes its local data. Install the
new APK, then import your backup. A fresh installation needs no migration.

### Build from source

Validated with Flutter 3.47.2 / Dart 3.13.2 and the Android SDK.

```sh
flutter pub get
flutter run
flutter build apk --debug
# Configure private signing first; see docs/releasing.md
flutter build apk --release
```

The APK is written to `build/app/outputs/flutter-apk/app-release.apk`.
Prebuilt APKs are attached to [GitHub releases](https://github.com/CodeByLiad/lockout/releases).
This project's Windows setup uses `C:\src\flutter\bin\flutter.bat` by absolute path.
Release builds require private signing configuration and fail if it is missing;
they never silently use a debug key locally. The existing GitHub Actions
workflow produces disposable debug-signed test APKs without private keys;
those artifacts cannot update official releases. Official release APKs use
the permanent signing key.

## Tests and verification

Run tests serially because database suites share one SQLite file:

```sh
flutter test --concurrency=1
flutter analyze
```

v1.7.3 passed **997 tests**, including launcher masks, backup round trips, migrations,
storage, units, theme persistence, contrast, navigation and new screen flows.
Analysis has no errors or warnings; two pre-existing test information notices
remain. Release-version checks also run before publication.

Native emulator checks cover representative light/dark flows, keyboards and
360dp width with enlarged text. All seven independent finish-review findings
were resolved. This does not certify every state on every device or a TalkBack
listening session. See the [release verification](docs/spine/qa/overhaul/release-v1.3.1.md)
and [UI verification record](docs/spine/qa/overhaul/verification.md).

## Architecture

```text
lib/
├── data/           # Bundled exercise, food and routine catalogs
├── models/         # Entities and SQLite row mapping
├── screens/        # Task destinations and focused routes
├── services/       # Local storage, scheduling, goals, units, backup and reminders
├── theme/          # Colour tokens, light and dark themes, typography
└── widgets/pv/     # Soft periwinkle component catalog (cards, tiles, nav, player parts)
```

Colours resolve through `LockoutColors` and the theme; screens compose from
`lib/widgets/pv/`. The approved design is in
[docs/design/soft-periwinkle-preview](docs/design/soft-periwinkle-preview) and the
[design specification](docs/spine/specs/2026-11-29-soft-periwinkle-overhaul-design.md).

## Credits

- Exercise drawings: [Everkinetic](https://github.com/everkinetic/data),
  licensed [CC BY-SA 4.0](assets/exercises/LICENSE-everkinetic.txt).
- Muscle map outlines: [react-body-highlighter](https://github.com/giavinh79/react-body-highlighter),
  [MIT](assets/licenses/LICENSE-react-body-highlighter.txt).
- Typeface: [Plus Jakarta Sans](https://github.com/tokotype/PlusJakartaSans),
  [SIL Open Font License](assets/fonts/OFL-PlusJakartaSans.txt).

## License

GPL-3.0-or-later. Published by Jinatra Ltd.
