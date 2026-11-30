"""0.77: summarise tests/playthrough.gd --perf (perf_walk.jsonl): the walk from the hospital to the Rip Room's fifth
floor, frame by frame.

    python -I tools/walk_perf.py <perf_walk.jsonl> [--spike=25] [--json=<out.json>] [--compare=<other.jsonl>]

Per leg: frames, seconds, average fps (frames / time), median fps, 1% low, worst frame, frames over 16.7 / 25 /
33 ms, average draws and the stage split (physics scripts, physics engine, process, render). Frames the test itself
was busy in (its path flood) and frames under a chapter board are left out (counted apart). Then the spikes:
every frame over --spike ms or over 2.5x the median of the 60 frames round it, with where and what it went to.
"""
import json
import statistics
import sys


def load(path):
    with open(path, encoding='utf-8') as f:
        head = json.loads(f.readline())
        legs = head.get('legs', [])
        rows = []
        for line in f:
            if not line.strip():
                continue
            r = json.loads(line)
            if isinstance(r, dict):
                legs = r.get('legs', legs)
            else:
                rows.append(r)
    cols = head['cols']
    out = [dict(zip(cols, r)) for r in rows]
    # (0.77: the walker's own work in a frame (its steering and looks, not what it asks of the game) taken off it.)
    for f in out:
        if 'tool' in f:
            f['raw_ms'] = f['ms']
            f['ms'] = max(.05, f['ms'] - f['tool'])
    # (The frames just after the test's own long frame (its path flood, seconds at times) pay for it: physics owed,
    # buffers refilled. The 0.4 s after one are left out with it.)
    until = -1.0
    for f in out:
        if f['busy'] == 1 or f['ms'] > 1000.0:
            f['busy'] = 1
            until = f['t'] + 400.0
        elif f['t'] <= until and f['busy'] == 0:
            f['busy'] = 1
    return legs, out


def pct(sorted_ms, q):
    if not sorted_ms:
        return 0.0
    return sorted_ms[min(len(sorted_ms) - 1, int(len(sorted_ms) * q))]


def stats(frames):
    ms = sorted(f['ms'] for f in frames)
    total = sum(ms)
    n = len(ms)
    if n == 0:
        return None
    return {
        'frames': n, 'seconds': round(total / 1000.0, 1),
        'avg_fps': round(n / (total / 1000.0), 1) if total > 0 else 0,
        'median_fps': round(1000.0 / pct(ms, .5), 1),
        'low1_fps': round(1000.0 / pct(ms, .99), 1),
        'low01_fps': round(1000.0 / pct(ms, .999), 1),
        'worst_ms': round(ms[-1], 1),
        'over_16': sum(1 for x in ms if x > 16.7), 'over_25': sum(1 for x in ms if x > 25.0), 'over_33': sum(1 for x in ms if x > 33.3),
        'draws': round(statistics.mean(f['draws'] for f in frames)), 'draws_max': max(f['draws'] for f in frames),
        'objects': round(statistics.mean(f['objects'] for f in frames)),
        'prims_k': round(statistics.mean(f['prims_k'] for f in frames)),
        'phys_s': round(statistics.mean(f['phys_scripts'] for f in frames), 2),
        'phys_e': round(statistics.mean(f['phys_engine'] for f in frames), 2),
        'process': round(statistics.mean(f['process'] for f in frames), 2),
        'render': round(statistics.mean(f['render'] for f in frames), 2),
        'gpu': round(statistics.mean(f.get('gpu', 0.0) for f in frames), 2),
        'gpu_max': round(max(f.get('gpu', 0.0) for f in frames), 1),
        'compiles': sum(f['compiles'] for f in frames),
    }


def spikes(rows, legs, limit_ms):
    out = []
    for i, f in enumerate(rows):
        if f['busy']:
            continue
        around = [g['ms'] for g in rows[max(0, i - 30):i + 30] if not g['busy']]
        med = statistics.median(around) if around else f['ms']
        if f['ms'] > limit_ms or (f['ms'] > 2.5 * med and f['ms'] > 8.0):
            parts = {'phys_s': f['phys_scripts'], 'phys_e': f['phys_engine'], 'process': f['process'], 'render': f['render']}
            gpu = f.get('gpu', 0.0)
            out.append({'t': f['t'], 'leg': legs[f['leg']], 'ms': f['ms'], 'median_round': round(med, 2),
                        'at': [f['x'], f['y'], f['z']], 'steps': f['steps'], 'draws': f['draws'], 'compiles': f['compiles'],
                        'went_to': max(parts, key=parts.get), 'gpu': gpu, 'flush': f.get('flush', 0.0), 'draw': f.get('draw', 0.0), **parts})
    return out


def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    opts = dict(a[2:].split('=', 1) for a in sys.argv[1:] if a.startswith('--') and '=' in a)
    limit = float(opts.get('spike', 25))
    legs, rows = load(args[0])
    play = [f for f in rows if f['busy'] == 0]
    report = {'all': stats(play), 'legs': {}, 'busy_frames': sum(1 for f in rows if f['busy'] == 1),
              'board_frames': sum(1 for f in rows if f['busy'] == 2), 'board': stats([f for f in rows if f['busy'] == 2])}
    print('%-12s %7s %6s %8s %8s %7s %7s %6s %5s %5s %5s %6s %6s %6s %6s %6s %5s %6s %6s' % (
        'leg', 'frames', 'sec', 'avg_fps', 'med_fps', '1%low', '.1%low', 'worst', '>16', '>25', '>33', 'draws', 'physS', 'physE', 'proc', 'rend', 'comp', 'gpu', 'gpuMx'))
    for i, name in enumerate(legs):
        st = stats([f for f in play if f['leg'] == i])
        if st is None:
            continue
        report['legs'][name] = st
        print('%-12s %7d %6.1f %8.1f %8.1f %7.1f %7.1f %6.1f %5d %5d %5d %6d %6.2f %6.2f %6.2f %6.2f %5d %6.2f %6.1f' % (
            name, st['frames'], st['seconds'], st['avg_fps'], st['median_fps'], st['low1_fps'], st['low01_fps'], st['worst_ms'],
            st['over_16'], st['over_25'], st['over_33'], st['draws'], st['phys_s'], st['phys_e'], st['process'], st['render'], st['compiles'], st['gpu'], st['gpu_max']))
    a = report['all']
    if a:
        print('%-12s %7d %6.1f %8.1f %8.1f %7.1f %7.1f %6.1f %5d %5d %5d %6d %6.2f %6.2f %6.2f %6.2f %5d %6.2f %6.1f' % (
            'ALL', a['frames'], a['seconds'], a['avg_fps'], a['median_fps'], a['low1_fps'], a['low01_fps'], a['worst_ms'],
            a['over_16'], a['over_25'], a['over_33'], a['draws'], a['phys_s'], a['phys_e'], a['process'], a['render'], a['compiles'], a['gpu'], a['gpu_max']))
    print('(left out: %d frames of the test\'s own work, %d under a chapter board)' % (report['busy_frames'], report['board_frames']))
    sp = spikes(rows, legs, limit)
    report['spikes'] = sp
    print('\nspikes (> %.0f ms or > 2.5x the frames round them): %d' % (limit, len(sp)))
    for s in sorted(sp, key=lambda s: -s['ms'])[:40]:
        print('  %7.1f ms  t %8.1f  %-10s at %-22s med %5.2f  -> %-8s (phS %.1f phE %.1f proc %.1f rend %.1f [flush %.1f draw %.1f] gpu %.1f) steps %d draws %d comp %d' % (
            s['ms'], s['t'] / 1000.0, s['leg'], str(s['at']), s['median_round'], s['went_to'], s['phys_s'], s['phys_e'],
            s['process'], s['render'], s['flush'], s['draw'], s['gpu'], s['steps'], s['draws'], s['compiles']))
    if 'json' in opts:
        with open(opts['json'], 'w', encoding='utf-8') as f:
            json.dump(report, f, indent=1)
    if 'compare' in opts:
        legs_b, rows_b = load(opts['compare'])
        play_b = [f for f in rows_b if f['busy'] == 0]
        print('\ncompare (this vs %s):' % opts['compare'])
        for i, name in enumerate(legs):
            sa = report['legs'].get(name)
            if name not in legs_b or sa is None:
                continue
            sb = stats([f for f in play_b if f['leg'] == legs_b.index(name)])
            if sb is None:
                continue
            print('  %-12s avg %7.1f vs %7.1f   1%%low %6.1f vs %6.1f   worst %6.1f vs %6.1f   draws %5d vs %5d' % (
                name, sa['avg_fps'], sb['avg_fps'], sa['low1_fps'], sb['low1_fps'], sa['worst_ms'], sb['worst_ms'], sa['draws'], sb['draws']))


if __name__ == '__main__':
    main()
