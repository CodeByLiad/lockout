"""Build-time helper: bundle Everkinetic drawings and muscle data.

Run once from the repo root:  python -I tool/fetch_everkinetic.py

Downloads the start (relaxation) and end (tension) PNG for every mapped
exercise into assets/exercises/<id>-start.png / <id>-end.png, shrinks them to
16-level grayscale when Pillow is installed, writes
lib/data/exercise_media_generated.dart and copies the licence. Not shipped.

Keep MAPPING in sync with ExerciseMedia.everkineticIdByName in
lib/data/exercise_media.dart.
"""

import concurrent.futures
import json
import os
import sys
import urllib.error
import urllib.request

MAPPING = {
    'Barbell Bench Press': '0042', 'Incline Barbell Bench Press': '0043',
    'Decline Barbell Bench Press': '0051', 'Dumbbell Bench Press': '0055',
    'Incline Dumbbell Press': '0080', 'Dumbbell Fly': '0056', 'Incline Dumbbell Fly': '0062',
    'Cable Crossover': '0048', 'Low Cable Fly': '0060', 'Pec Deck Machine': '0047',
    'Chest Press Machine': '0066', 'Push-Up': '0077', 'Decline Push-Up': '0075',
    'Diamond Push-Up': '0188', 'Chest Dip': '0054', 'Deadlift': '0099',
    'Barbell Row': '0298', 'T-Bar Row': '0029', 'Lat Pulldown': '0097',
    'Close-Grip Lat Pulldown': '0096', 'Straight-Arm Pulldown': '0092',
    'Seated Cable Row': '0025', 'Pull-Up': '0087', 'Chin-Up': '0089',
    'Neutral-Grip Pull-Up': '0090', 'Inverted Row': '0086', 'Back Extension': '0103',
    'Good Morning': '0101', 'Barbell Shrug': '0030', 'Dumbbell Shrug': '0005',
    'Overhead Press': '0004', 'Seated Dumbbell Shoulder Press': '0012',
    'Arnold Press': '0006', 'Dumbbell Shoulder Press': '0012',
    'Single-Arm Dumbbell Shoulder Press': '0038', 'Lateral Raise': '0018',
    'Front Raise': '0010', 'Rear Delt Fly': '0032', 'Upright Row': '0016',
    'Shoulder Press Machine': '0003', 'Barbell Curl': '0211', 'EZ-Bar Curl': '0226',
    'Dumbbell Curl': '0224', 'Alternating Dumbbell Curl': '0223', 'Hammer Curl': '0227',
    'Incline Dumbbell Curl': '0230', 'Preacher Curl': '0239', 'Concentration Curl': '0220',
    'Cable Curl': '0212', 'Spider Curl': '0245', 'Close-Grip Bench Press': '0049',
    'Triceps Pushdown': '0205', 'Rope Triceps Pushdown': '0206', 'Skull Crusher': '0183',
    'Dumbbell Overhead Extension': '0192', 'Triceps Kickback': '0204',
    'Triceps Dip': '0172', 'Bench Dip': '0162', 'Back Squat': '0122',
    'Front Squat': '0138', 'Leg Press': '0127', 'Hack Squat': '0123',
    'Walking Lunge': '0121', 'Reverse Lunge': '0129', 'Step-Up': '0137',
    'Leg Extension': '0142', 'Seated Leg Extension': '0142', 'Lying Leg Curl': '0117',
    'Seated Leg Curl': '0119', 'Romanian Deadlift': '0118', 'Glute Bridge': '0109',
    'Cable Kickback': '0112', 'Hip Abduction Machine': '0156',
    'Standing Calf Raise': '0281', 'Seated Calf Raise': '0279',
    'Dumbbell Calf Raise': '0283', 'Side Plank': '0113', 'Crunch': '0291',
    'Bicycle Crunch': '0289', 'Cable Crunch': '0288', 'Ab Wheel Rollout': '0285',
    'Lying Leg Raise': '0021', 'Superman': '0105', 'Reverse Curl': '0257',
    'Ankle Circles': '0270',
}

# Everkinetic muscle name -> MuscleRegion name. Includes the upstream typos.
REGION = {
    'pectoralis major': 'chest',
    'deltoid': 'frontDeltoids',
    'deltoideus (clavicula)': 'frontDeltoids',
    'should': 'frontDeltoids',
    'triceps brachii': 'triceps',
    'biceps brachii': 'biceps',
    'bicpes': 'biceps',
    'forearm': 'forearm',
    'forerm': 'forearm',
    'latissimus dorsi': 'upperBack',
    'trapezius': 'trapezius',
    'upper back': 'upperBack',
    'back': 'upperBack',
    'erector spinae': 'lowerBack',
    'quadriceps': 'quadriceps',
    'ischiocrural muscles': 'hamstring',
    'glutaeus maximus': 'gluteal',
    'gastrocnemius': 'calves',
    'soleus': 'calves',
    'abdominals': 'abs',
    'obliques': 'obliques',
    'hip abductors': 'abductors',
    'core': 'abs',
}

BASE = 'https://raw.githubusercontent.com/everkinetic/data/master/'
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, 'assets', 'exercises')
LOCAL_JSON = os.path.join(ROOT, 'docs', 'design', 'soft-periwinkle-preview',
                          'everkinetic-exercises.json')
OUT_DART = os.path.join(ROOT, 'lib', 'data', 'exercise_media_generated.dart')

# Ids whose drawings were dropped after visual review (see CREDITS.md).
# Their muscle data and steps are kept; only the drawings are left out.
DROPPED = {
    '0192',  # drawn as a seated bent-over kickback, not an overhead extension
}


def fetch(url):
    with urllib.request.urlopen(url, timeout=60) as r:
        return r.read()


def shrink(path):
    try:
        from PIL import Image
    except ImportError:
        return
    with Image.open(path) as im:
        im.load()
        if im.mode in ('RGBA', 'LA', 'P'):
            im = im.convert('RGBA')
            bg = Image.new('RGBA', im.size, (255, 255, 255, 255))
            bg.alpha_composite(im)
            im = bg
        grey = im.convert('L')
    # Black ink on transparent: the app shows the art over pastel tiles and
    # highlights, so a white background would show as a pale rectangle.
    small = Image.new('LA', grey.size, 0)
    small.putalpha(grey.point(lambda v: 255 - v))
    small.save(path, optimize=True)


def download_pair(eid):
    """Returns eid when both drawings are bundled, None when upstream has none."""
    if eid in DROPPED:
        for pose in ('start', 'end'):
            p = os.path.join(ASSETS, '%s-%s.png' % (eid, pose))
            if os.path.exists(p):
                os.remove(p)
        return None
    for pose, src in (('start', 'relaxation'), ('end', 'tension')):
        dest = os.path.join(ASSETS, '%s-%s.png' % (eid, pose))
        if os.path.exists(dest):
            continue
        try:
            data = fetch('%sdist/png/%s-%s.png' % (BASE, eid, src))
        except urllib.error.HTTPError as e:
            if e.code != 404:
                raise
            # Upstream lists the exercise but ships no PNG for it.
            for pose2 in ('start', 'end'):
                p = os.path.join(ASSETS, '%s-%s.png' % (eid, pose2))
                if os.path.exists(p):
                    os.remove(p)
            return None
        with open(dest, 'wb') as f:
            f.write(data)
        shrink(dest)
    return eid


def dart_list(items):
    return '[' + ', '.join(json.dumps(s, ensure_ascii=False).replace('$', r'\$')
                                 for s in items) + ']'


def regions(names):
    out = []
    for n in names or []:
        r = REGION.get(n.strip().lower())
        if r is None:
            sys.exit('unmapped Everkinetic muscle: %r' % n)
        if r not in out:
            out.append(r)
    return out


def main():
    os.makedirs(ASSETS, exist_ok=True)
    try:
        exercises = json.loads(fetch(BASE + 'dist/exercises.json').decode('utf-8'))
    except Exception as e:  # offline: fall back to the committed copy
        print('exercises.json download failed (%s); using local copy' % e)
        with open(LOCAL_JSON, encoding='utf-8') as f:
            exercises = json.load(f)
    by_id = {x['id']: x for x in exercises}

    ids = sorted(set(MAPPING.values()))
    with concurrent.futures.ThreadPoolExecutor(8) as pool:
        drawn = sorted(i for i in pool.map(download_pair, ids) if i)
    missing = sorted(set(ids) - set(drawn) - DROPPED)
    if missing:
        print('no upstream PNG for: %s' % ', '.join(missing))

    lic = fetch(BASE + 'LICENSE.md').decode('utf-8')
    with open(os.path.join(ASSETS, 'LICENSE-everkinetic.txt'), 'w',
              encoding='utf-8', newline='\n') as f:
        f.write(lic)

    lines = [
        '// GENERATED by tool/fetch_everkinetic.py. Do not edit by hand.',
        '// Source: Everkinetic (CC BY-SA 4.0), see assets/exercises/CREDITS.md.',
        '',
        '/// Everkinetic id -> (primary regions, secondary regions, steps).',
        '/// Region names match `MuscleRegion` values.',
        'const Map<String, (List<String>, List<String>, List<String>)> kEverkineticData = {',
    ]
    for eid in ids:
        x = by_id[eid]
        primary = regions(x.get('primary'))
        secondary = [r for r in regions(x.get('secondary')) if r not in primary]
        lines.append("  '%s': (" % eid)
        lines.append('    %s,' % dart_list(primary))
        lines.append('    %s,' % dart_list(secondary))
        lines.append('    %s,' % dart_list([s.strip() for s in x.get('steps') or []]))
        lines.append('  ),')
    lines.append('};')
    lines.append('')
    lines.append('/// Ids whose start and end drawings are bundled under assets/exercises/.')
    lines.append('const Set<String> kEverkineticDrawingIds = {')
    for i in range(0, len(drawn), 8):
        lines.append('  ' + ', '.join("'%s'" % d for d in drawn[i:i + 8]) + ',')
    lines.append('};')
    with open(OUT_DART, 'w', encoding='utf-8', newline='\n') as f:
        f.write('\n'.join(lines) + '\n')

    total = sum(os.path.getsize(os.path.join(ASSETS, n))
                for n in os.listdir(ASSETS) if n.endswith('.png'))
    print('%d ids, %d png bytes (%.2f MB)' % (len(ids), total, total / 1e6))
    if total > 8_000_000:
        print('WARNING: over the 8 MB target')


if __name__ == '__main__':
    main()
