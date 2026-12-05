"""0.66: the squad game's mission checks, every one, two at a time (each on its own co-op port), with a summary.

    python -I tools/run_mission_suite.py                  # all of them
    python -I tools/run_mission_suite.py escape jumps     # only those whose name contains one of the words

Logs to work/v67/suite/<name>.log (SLEEP_SUITE_LOGS); SLEEP_SUITE_GAME runs another copy of game/ (0.67: a frozen
snapshot, so scripts can be edited while the suite runs); a test passes when Godot exits 0 and no script error was printed.
"""
import concurrent.futures, os, re, subprocess, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GODOT = os.path.join(ROOT, '.local', 'tools', 'Godot_v4.7.2-stable_win64_console.exe')
GAME = os.environ.get('SLEEP_SUITE_GAME') or os.path.join(ROOT, 'game')
LOGS = os.environ.get('SLEEP_SUITE_LOGS') or os.path.join(ROOT, 'work', 'v71', 'suite')
# 0.75: the first co-op port (two suites, or a suite beside other tests, each on its own range).
PORT_BASE = int(os.environ.get('SLEEP_SUITE_PORT') or 25160)
# 0.75: every row watches where the infected come into the world (scripts/coop/spawn_director.gd `--spawn-audit`):
# one seen coming, or made close by, is a failure (SLEEP_SUITE_NO_AUDIT=1 to leave it out).
AUDIT = not os.environ.get('SLEEP_SUITE_NO_AUDIT')

# [name, script, user args, rendered?, timeout s]
# (1.00: the renderer draws on its own thread on Windows by default; rows on OpenGL (the phone path) ask for the old
# way, `--render-thread safe`, as phones and boot.gd's guard do: Godot 4.7.2 can crash with OpenGL on its own thread.)
SUITE = [
    # 0.79: the roll and the hang on their own course; every edge the hands can hold in every place, with and without
    # the hang (no hole, no fence, no trap: tests/coop_hole_audit.gd); and a few of them at each place done for real.
    ['moves', 'moves_course', [], False, 600],
    ['grab_scan', 'coop_hole_audit', [], False, 3000],
    ['grab_live', 'grab_live', ['--per=3'], False, 3000],
    # 0.78: every jump out of the Rip Room (the 4.7 s freeze), and the inventory / weapons screen drawn and used.
    ['rip_jumps_out', 'rip_jumps_out', [], False, 1800],
    ['inventory_views', 'inventory_views', [], True, 900],
    ['dodong_escort', 'dodong_escort_walk', [], False, 900],
    ['dodong_escort_fight', 'dodong_escort_walk', ['--fight'], False, 900],
    ['road_seal', 'road_seal_check', [], False, 600],
    ['coop_integration', 'coop_integration', [], False, 1200],
    ['coop_jumps_each', 'coop_jumps', ['--each'], False, 2700],
    ['coop_jumps_outer', 'coop_jumps', ['--each=outerstreet,outerbus,outerplaza,outerterrace,outerstation,outerplatform,outertunnel,outerriver,outermart,outerbridge,outerbank'], False, 1500],
    ['coop_jumps_go', 'coop_jumps', ['--go'], False, 1500],
    ['coop_jumps_hospital', 'coop_jumps', ['--each=hospital,hosplobby,hospstairs,hosp2f,berido,kitchen,records,hosp3f,labdoor,lab,lucky,hosproof'], False, 1800],
    ['hospital', 'hospital_check', [], False, 1500],
    # 0.73: Doctor Louie's door, its board and the Rip Room: every floor climbed from its door to its way out, the
    # runners, the key and the doors, the shutters, the end; and every Rip Room jump.
    ['riproom', 'riproom_check', [], False, 1800],
    # 0.74: the Berserker (floors 3 to 5): its clips, on all fours, walls, leaps, dodges, the usual health, its spawns.
    ['berserker', 'berserker_check', [], False, 900],
    ['rip_holes', 'coop_hole_audit', ['--only=louie,ripdoor,riproom,ripstack,ripgallery,rip2,ripkey,riphall,rip3,ripmez,rip4,ripdive,rip5,riptop'], False, 1800],
    ['coop_jumps_rip', 'coop_jumps', ['--each=louie,ripdoor,riproom,ripstack,ripgallery,rip2,ripkey,riphall,rip3,ripmez,rip4,ripdive,rip5,riptop'], False, 2400],
    # 0.69: the hospital's holes and the ways round its triggers (fences) at every hospital jump.
    ['hospital_holes', 'coop_hole_audit', ['--only=hospital,hosplobby,hospstairs,hosp2f,berido,kitchen,records,hosp3f,labdoor,lab,lucky,hosproof'], False, 1500],
    # 0.70: the long bridge's far bank: down off the deck through the checkpoint's gate (it shuts behind, then the
    # board), its edges holding; its holes and the deck's end.
    ['bridge_bank', 'bridge_probe', ['--mode=walk'], False, 900],
    ['bridge_holes', 'coop_hole_audit', ['--only=outerbridge,outerbank,bridgespan'], False, 1500],
    ['coop_chapters', 'coop_chapters', [], False, 1200],
    ['coop_store_survival', 'coop_store_survival', [], False, 900],
    ['coop_siege_end', 'coop_siege_end', [], False, 900],
    ['coop_office_entry', 'coop_office_entry', [], False, 900],
    ['coop_backstreets', 'coop_backstreets_integration', [], False, 900],
    ['coop_school', 'coop_school', [], False, 1500],
    ['coop_escape', 'coop_escape', [], False, 1500],
    ['coop_heavyarm', 'coop_heavyarm', [], False, 1200],
    ['coop_kits_modes', 'coop_kits_modes', [], False, 900],
    ['coop_squad', 'coop_squad_integration', [], False, 900],
    ['outer_walk', 'outer_street_walk', [], False, 1800],
    ['outer_walk_mart', 'outer_street_walk', ['--from=mart'], False, 1800],
    ['phone_coop', 'phone_coop', ['--mobile-test'], True, 900, ['--rendering-method', 'gl_compatibility', '--render-thread', 'safe']],
    ['debug_menu', 'debug_menu_integration', [], False, 900],
    # 0.80: the debug menu's Equipment page in a squad game (drops on the ground, the bag's overflow), Infinite grenades.
    ['debug_equipment', 'debug_equipment', [], False, 900],
    # 0.71: debug jumps back and forth: bosses revived in place, the world rebuilt for a jump back, a map jump keeping a
    # dead boss dead.
    ['coop_rewind', 'coop_rewind', [], False, 1500],
    ['seals', 'seals_integration', [], False, 900],
    ['pause_options', 'coop_pause_options', [], False, 600],
    ['siege', 'siege_integration', [], False, 900],
    # 0.75: where the infected come from: held while seen, out of hidden spawn points, waves on the waypoint graph.
    ['spawns', 'spawn_director_check', [], False, 900],
    ['spawns_hospital', 'spawn_director_check', ['--place=hosplobby'], False, 900],
    ['spawns_rip', 'spawn_director_check', ['--place=rip3'], False, 900],
    # 0.76.0 (owner: "play the game as if you play as the player ... ACTUALLY PATHABLE"): the real player on the keys
    # from the ambulances outside the hospital to the Rip Room's last door, every step walked, climbed, crawled.
    ['playthrough', 'playthrough', [], False, 2700],
    # 0.84: every weapon as a squadmate holds it: the gun hand on the grip, the support hand on the gun, the butt in the
    # shoulder and the eye on the sights (tests/squad_holds_views.gd --check, all 54).
    ['squad_holds', 'squad_holds_views', ['--check'], False, 900],
    # 0.85: Survive the Night: the loop with four squad AI (daylight open until the vote, building rules, gates, climbs,
    # the chest, crafting, two nights and their dawns), and the infected against shut, doubled and open walls.
    ['survive_play', 'survive_play', ['--bots=4', '--quick', '--nights=2'], True, 1500],
    ['survive_siege', 'survive_siege', [], True, 900],
    ['survive_ladder', 'survive_bot_ladder', [], True, 600],
    # 0.86: the nonstop night from every side, the kinds by the night, the Titan, the armored, the leaps, the sentry
    # gun and the spike trap, the supply drop, the items' last minute and the mess swept after a wave.
    ['survive_waves', 'survive_waves', [], True, 1200],
    # 0.88: score, cards, omens, the forge, call-ins, the new infected, tasks, the career; a PvP match of three a side;
    # rounds in flight and what they do to what they hit; the multiplayer screens.
    ['survive_extras', 'survive_extras', [], True, 600],
    # 0.93: the five new specials (Iron Helmet, Climber, Charger, Burrower, Breaker): the mix, their looks, the helmet
    # stopping rounds, climbing two-high walls, the charge and its slam, digging in under the walls, a floodlight broken.
    ['survive_hunters', 'survive_hunters', [], True, 900],
    # 0.93: a floodlight is never left shining into a wall (kept as aimed over a single wall, turned from a double one).
    ['survive_lamp_facing', 'survive_lamp_facing', [], True, 600],
    # 0.95: the Flyer, the Shade and the Hurler: the mix from night two, their looks, the Flyer's dives and climbs from
    # different sides, raking a wall a survivor hides behind, the Shade driven off by a flashlight and coming in the
    # dark, a floodlight going out near it, the Hurler throwing a body and a stone.
    ['survive_stalkers', 'survive_stalkers', [], True, 900],
    # (and as a second game that dropped in sees them: the Flyer's wings, no legs, up in the air and leaning.)
    ['survive_stalkers_net', 'survive_stalkers_net', [], False, 900],
    # 0.97: hit boxes told where they are when asked (Survive, PvP) meet every line exactly as boxes moved with every
    # step and pose do; awake ones follow their figure, asleep ones wait under the world with the simulator resting
    # (not a wounded one's); one shot down while asleep falls where it stood.
    ['lazy_hits', 'lazy_hits', ['--rounds=10'], False, 600],
    # 0.98: the horde drawn from baked clips (scripts/crowd/): the same body as one drawn whole (poses, hit boxes,
    # pictures, a round's line, leaving), and 0.97's line check with every figure drawn from the bake.
    ['crowd_check', 'crowd_check', [], True, 600],
    ['crowd_check_phone', 'crowd_check', ['--no-shadow', '--crowd'], True, 600, ['--rendering-method', 'gl_compatibility', '--render-thread', 'safe']],
    ['lazy_hits_crowd', 'lazy_hits', ['--rounds=10', '--crowd'], False, 600],
    # 0.95: Jump on a ladder (off it, or up and over at the top) in Survive the Night and on a story map's ladder.
    ['survive_ladder_jump', 'survive_ladder_jump', ['--no-shots'], True, 600],
    ['story_ladder_jump', 'story_ladder_jump', [], False, 600],
    # 0.95: no tree, log, rock, stump or root a body can get into (the forest and the PvP arena), and walking into
    # each kind on the keys stops at the bark.
    ['survive_tree_scan', 'survive_tree_scan', ['--check'], False, 900],
    ['survive_tree_scan_arena', 'survive_tree_scan', ['--arena', '--check'], False, 900],
    ['survive_tree_walk', 'survive_tree_walk', ['--no-shots'], True, 600],
    # 0.95: every floodlight switched on reads as lit at night, from above and from the yard.
    ['survive_lamp_count', 'survive_lamp_count', ['--no-shots'], True, 900],
    # 0.94: the Profile reached by the mouse from the home card, the Multiplayer screen and inside a room (over the
    # room, kept open), Customize and the Sleepy Store from the room, a changed look reaching the room at once.
    ['profile_access', 'profile_access', [], True, 600],
    # 0.94: rewards as they are earned (a local accounts server the suite starts, never the live one): kills, a
    # headshot, a revive and a heal paid during the game, an achievement live, the win's lines, the awards, the Coin
    # Rewards screen at the end, at the next start and after leaving, the debug menu stopping a game's rewards.
    ['live_rewards', 'live_rewards', [], False, 600],
    ['match_report', 'match_report', [], False, 600],
    # 0.94: drop-in and rejoin (two games): a player comes into a Survive the Night game already going in an AI's place,
    # its connection drops, and it rejoins from the results.
    ['dropin', 'dropin', [], False, 900],
    ['dropin_pvp', 'dropin', ['--kind=pvp'], False, 900],
    # 0.94: down, watching a teammate (and home again); titles and Ping on the boards and tags; PvP hits checked
    # against where their target stood over the last second.
    ['squad_extras', 'squad_extras', ['--kind=survive'], False, 600],
    ['squad_extras_pvp', 'squad_extras', ['--kind=pvp'], False, 600],
    ['squad_extras_results', 'squad_extras', ['--kind=mission'], False, 600],
    ['pvp_play', 'pvp_play', ['--size=3', '--rounds=1', '--time=120'], True, 900],
    ['gunfx_views', 'gunfx_views', [], True, 600],
    ['lobby_views', 'lobby_views', [], True, 600],
    # 1.00: the infected's native step (native/horde, a GDExtension) answers as the GDScript it stands in for, to the
    # bit: the way-search, the way-in field and the lamps' lure on a built base, worn, and through a real night's siege.
    ['native_same', 'native_same', [], False, 1200],
    # 1.01: gore that makes less (voices, splats and spots kept and used again) and the drops in C++ leave the same
    # blood as before, to the bit: every mark, the counts every step, the drops as drawn.
    ['gore_same', 'gore_same', ['--steps=600'], True, 900],
]


# 0.94: rows that talk to an accounts server get their own, on this port with a fresh database (main starts it).
ACCOUNT_ROWS = {'live_rewards', 'match_report'}
ACCOUNTS_PORT = int(os.environ.get('SLEEP_SUITE_ACCOUNTS_PORT') or 18490)


def start_accounts():
    import tempfile
    d = tempfile.mkdtemp(prefix='sleep_suite_accounts_')
    log = open(os.path.join(LOGS, 'accounts_server.log'), 'w', encoding='utf-8')
    proc = subprocess.Popen([sys.executable, '-I', os.path.join(ROOT, 'server', 'accounts', 'sleep_accounts.py'),
                             '--port', str(ACCOUNTS_PORT), '--db', os.path.join(d, 'a.db'),
                             '--catalog', os.path.join(GAME, 'assets', 'store', 'catalog.json'),
                             '--progress', os.path.join(GAME, 'assets', 'progress', 'progress.json'), '--no-proxy'],
                            stdout=log, stderr=subprocess.STDOUT)
    time.sleep(1.5)
    return proc


def run(item, port):
    name, script, extra, rendered, timeout = item[:5]
    engine = item[5] if len(item) > 5 else []
    args = [GODOT] + ([] if rendered else ['--headless']) + ['--fixed-fps', '60', '--path', GAME] + engine + ['--script', 'res://tests/%s.gd' % script]
    extra = list(extra) + (['--spawn-audit'] if AUDIT else [])
    if name in ACCOUNT_ROWS: extra.append('--api=http://127.0.0.1:%d/api/v1' % ACCOUNTS_PORT)
    if extra: args += ['--'] + extra
    env = dict(os.environ, SLEEP_COOP_PORT=str(port))
    t = time.time()
    try:
        out = subprocess.run(args, capture_output=True, text=True, encoding='utf-8', errors='replace', timeout=timeout, env=env)
        text, code = out.stdout + out.stderr, out.returncode
    except subprocess.TimeoutExpired as e:
        text, code = ((e.stdout or b'').decode('utf-8', 'replace') if isinstance(e.stdout, bytes) else (e.stdout or '')) + '\nTIMEOUT', -9
    with open(os.path.join(LOGS, name + '.log'), 'w', encoding='utf-8') as f:
        f.write(text)
    errors = [l for l in text.splitlines() if 'SCRIPT ERROR' in l or 'Parse Error' in l]
    fails = [l.strip() for l in text.splitlines() if re.search(r'\bFAIL\b|CHECK .* false$|TIMEOUT|INTERIOR_SPAWN_VIOLATION', l)]
    ok = code == 0 and not errors and not any('TIMEOUT' in l or 'INTERIOR_SPAWN_VIOLATION' in l for l in fails)
    return name, ok, code, time.time() - t, errors[:3], fails[:8]


def main():
    os.makedirs(LOGS, exist_ok=True)
    words = sys.argv[1:]
    items = [s for s in SUITE if not words or any(w in s[0] for w in words)]
    results = []
    server = start_accounts() if any(it[0] in ACCOUNT_ROWS for it in items) else None
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        futures = [pool.submit(run, it, PORT_BASE + i) for i, it in enumerate(items)]
        for fu in concurrent.futures.as_completed(futures):
            name, ok, code, secs, errors, fails = fu.result()
            results.append((name, ok))
            print('%-22s %s  (exit %s, %.0f s)' % (name, 'ok  ' if ok else 'FAIL', code, secs), flush=True)
            for l in errors + fails: print('    ' + l[:220], flush=True)
    if server is not None: server.terminate()
    bad = [n for n, ok in results if not ok]
    print('SUITE %d/%d ok%s' % (len(results) - len(bad), len(results), (' — failed: ' + ', '.join(bad)) if bad else ''))


if __name__ == '__main__':
    main()
