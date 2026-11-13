#!/usr/bin/env python3
"""Which areas carry the view along by themselves.

$D924 asks $2E first.  Zero means the view follows the hero, as everywhere
else.  Anything else means the area moves it on its own: $2E picks how often
($D941 -- three, four and five every fourth picture, seven and two every
eighth, the rest every sixteenth) and which way (odd goes back, even goes on),
and $5E holds it still for that many pictures first.

Nobody writes these down in the level data in one place, so the game is asked:
each area is opened and the two bytes read back out.

QAI-04: they are read on the first picture the area is played ($1A = 5 with
the hero put down), like $29 in pb2_area_kind.py (QAI-01).  The area's own
little routine under $D816 sets $5E to $80 every time the area opens (p1.0:
$D888 writes $29 = $2F, $20 = 1, $5E = $80); read sixty pictures past
IN_LEVEL the hold had long run out and came back as nought, so the engine let
the line and the view go at once instead of 128 pictures later.
"""
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))
sys.path.insert(0, os.path.join(ROOT, 'work', 'tools'))
import pb2_probe as P                                            # noqa: E402
import pb2_trace as T                                            # noqa: E402

DATA = os.path.join(ROOT, 'game', 'data', 'pb2', 'levels')
# Far enough in that the area's own opening has finished setting them.
AFTER = 60


def read(stage, area):
    """$2E and $5E on the first picture the area is played."""
    first = P.PICK_LEVEL + 1
    rows = T.trace([(0, '-')], P.IN_LEVEL - first + 3, first=first,
                   stage=stage, area=area)
    for r in rows:
        if r['w_live'] == 5 and (r['xp'] or r['yp']) \
                and (r['stage'], r['area']) == (stage, area):
            return r['w_auto'], r['w_still']
    return read_late(stage, area)


def read_late(stage, area):
    """Fallback for an area never played when opened out of turn."""
    os.makedirs(P.SCRATCH, exist_ok=True)
    state = os.path.join(P.SCRATCH, 'auto_%d_%d.st' % (stage, area))
    P.make_state(state, stage=stage, area=area)
    d = P.scratch('auto')
    try:
        ram = os.path.join(d, 'r.ram')
        subprocess.run([P.EMU, P.ROM, '-loadstate', state,
                        '-frames', str(P.IN_LEVEL + AFTER), '-ramdump', ram],
                       check=True, capture_output=True)
        m = open(ram, 'rb').read()
        return m[0x2E], m[0x5E]
    finally:
        P.sweep(d)


def main():
    index = json.load(open(os.path.join(DATA, 'index.json')))
    for st in index['stages']:
        stage = st['stage']
        path = os.path.join(DATA, 'stage%d.json' % stage)
        doc = json.load(open(path))
        for area in range(st['areas']):
            auto, wait = read(stage, area)
            doc['areas'][area]['auto'] = auto
            doc['areas'][area]['auto_wait'] = wait
            if auto or wait:
                print('%d:%-2d $2E=%02X $5E=%02X' % (stage, area, auto, wait))
                sys.stdout.flush()
        json.dump(doc, open(path, 'w'), separators=(',', ':'))


if __name__ == '__main__':
    main()
