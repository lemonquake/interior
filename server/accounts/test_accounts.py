"""End-to-end check of the accounts service on this PC (a fresh database in a temporary folder).

    python -I server/accounts/test_accounts.py
"""
import json
import os
import socket
import struct
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.request
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
CATALOG = os.path.join(ROOT, "game", "assets", "store", "catalog.json")
PROGRESS = os.path.join(ROOT, "game", "assets", "progress", "progress.json")
checks, failures = 0, []


def check(ok, what):
    global checks
    checks += 1
    if not ok:
        failures.append(what)
        print("FAIL", what, flush=True)


def free_port():
    s = socket.socket()
    s.bind(("127.0.0.1", 0))
    p = s.getsockname()[1]
    s.close()
    return p


class Api:
    def __init__(self, base):
        self.base = base
        self.token = ""

    def call(self, method, path, body=None, raw=None, timeout=40):
        data = None
        headers = {}
        if raw is not None:
            data = raw
            headers["Content-Type"] = "image/png"
        elif body is not None:
            data = json.dumps(body).encode()
            headers["Content-Type"] = "application/json"
        if self.token:
            headers["Authorization"] = "Bearer " + self.token
        req = urllib.request.Request(self.base + path, data=data, method=method, headers=headers)
        try:
            with urllib.request.urlopen(req, timeout=timeout) as r:
                payload = r.read()
                if r.headers.get("Content-Type", "").startswith("image/"):
                    return r.status, payload
                return r.status, json.loads(payload)
        except urllib.error.HTTPError as e:
            return e.code, json.loads(e.read() or b"{}")

    def get(self, path, **kw):
        return self.call("GET", path, **kw)

    def post(self, path, body=None, **kw):
        return self.call("POST", path, body if body is not None else {}, **kw)


def png(w, h, rgb=(200, 40, 40)):
    raw = b"".join(b"\x00" + bytes(rgb) * w for _ in range(h))
    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + \
        chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b"")


def main():
    tmp = tempfile.mkdtemp(prefix="sleep_accounts_")
    port = free_port()
    proc = subprocess.Popen([sys.executable, "-I", os.path.join(HERE, "sleep_accounts.py"), "--port", str(port),
                             "--db", os.path.join(tmp, "a.db"), "--catalog", CATALOG, "--progress", PROGRESS, "--no-proxy",
                             "--backups", os.path.join(tmp, "backups")],
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    base = "http://127.0.0.1:%d/api/v1" % port
    try:
        for _ in range(50):
            try:
                urllib.request.urlopen(base + "/health", timeout=1)
                break
            except OSError:
                time.sleep(.1)
        a, b, c = Api(base), Api(base), Api(base)
        st, r = a.get("/health")
        check(st == 200 and r.get("ok"), "health")

        # accounts
        st, r = a.post("/register", {"username": "aljay", "password": "12345"})
        check(st == 400 and r.get("code") == "password", "5-character password refused")
        st, r = a.post("/register", {"username": "a!", "password": "123456"})
        check(st == 400 and r.get("code") == "username", "bad username refused")
        st, r = a.post("/register", {"username": "aljay", "password": "abcdef", "name": "Aljay L"})
        check(st == 200 and r.get("token"), "register with a plain 6-character password")
        a.token = r.get("token", "")
        me = r.get("me", {})
        check(me.get("profile", {}).get("name") == "Aljay L", "display name kept")
        check(me.get("profile", {}).get("coins") == 500, "starting coins")
        st, r = b.post("/register", {"username": "ALJAY", "password": "abcdef"})
        check(st == 409, "usernames are unique in any case")
        st, r = b.post("/register", {"username": "louie", "password": "louie1"})
        b.token = r.get("token", "")
        st, r = c.post("/register", {"username": "clyde", "password": "clyde1"})
        c.token = r.get("token", "")
        st, r = Api(base).post("/login", {"username": "aljay", "password": "wrong!"})
        check(st == 401, "wrong password refused")
        st, r = Api(base).post("/login", {"username": "AlJay", "password": "abcdef"})
        check(st == 200 and r.get("me", {}).get("account", {}).get("username") == "aljay", "sign in any case")
        st, r = Api(base).get("/me")
        check(st == 401, "/me needs a sign-in")

        # profile, look, settings
        st, r = a.post("/profile", {"look": {"outfit": "black_tactical", "hair": "buzz_fade", "hair_color": 9,
                                            "head": "cap_baseball", "frame": "gold"},
                                   "settings": {"voice": {"mode": "ptt"}, "fov": 80}})
        look = r.get("profile", {}).get("look", {})
        check(look.get("hair") == "buzz_fade" and look.get("head") == "cap_baseball", "free pieces worn")
        check("outfit" not in look and "frame" not in look and "hair_color" not in look, "unowned pieces refused")
        check(r.get("profile", {}).get("settings", {}).get("fov") == 80, "settings kept")
        st, r = a.post("/profile", {"name": "x"})
        check(st == 400, "one-letter name refused")

        # store
        st, r = a.get("/store")
        check(st == 200 and len(r.get("items", [])) > 50, "catalog served")
        st, r = a.post("/store/buy", {"item": "outfit.black_tactical"})
        check(st == 402, "not enough coins")
        st, r = a.post("/store/buy", {"item": "outfit.tactical"})
        check(st == 400, "free items aren't bought")
        st, r = a.post("/store/buy", {"item": "hair_color.9"})
        check(st == 200 and r.get("coins") == 225 and "hair_color.9" in r.get("owned", []), "bought a colour")
        check(r.get("unlocked") == ["owned_1"], "the first purchase unlocks its achievement (+25)")
        st, r = a.post("/store/buy", {"item": "hair_color.9"})
        check(st == 409, "bought once only")
        st, r = a.post("/profile", {"look": {"hair_color": 9}})
        check(r.get("profile", {}).get("look", {}).get("hair_color") == 9, "owned colour worn")

        # picture
        st, r = a.post("/picture", raw=b"not a png")
        check(st == 400, "non-PNG refused")
        st, r = a.post("/picture", raw=png(600, 600))
        check(st == 400, "too-large picture refused")
        pic = png(128, 128)
        st, r = a.post("/picture", raw=pic)
        check(st == 200 and r.get("picture") == 1, "picture stored")
        aid = me.get("account", {}).get("id")
        st, data = Api(base).get("/picture/%d" % aid)
        check(st == 200 and data == pic, "picture served to anyone")

        # games played
        st, r = a.post("/match", {"mode": "pvp", "run": "r1", "result": "win", "duration": 600,
                                  "stats": {"kills": 20, "headshots": 8, "revives": 2, "longest": 140}})
        check(st == 200 and r.get("xp", 0) > 0 and r.get("coins", 0) > 0, "match earned xp and coins")
        check(r.get("level", 0) >= 1, "levelled up")
        st, r2 = a.post("/match", {"mode": "pvp", "run": "r1", "result": "win", "duration": 600, "stats": {}})
        check(st == 409, "a game counts once")
        st, r = a.post("/match", {"mode": "mission", "run": "r2", "result": "quit", "duration": 10,
                                  "stats": {"kills": 99999}})
        check(st == 200 and r.get("xp") == 0, "a 10-second game earns nothing")
        st, r = a.get("/me")
        stats = r.get("stats", {})
        check(stats.get("kills") == 20 + 3000 and stats.get("pvp.kills") == 20, "kills counted and capped")
        check(stats.get("best.longest") == 140 and stats.get("wins") == 1, "bests and wins")
        check(len(r.get("matches", [])) == 2, "match history")
        st, r = a.post("/import", {"rank": 12, "xp": 300, "stats": {"nights": 4, "kills": 77}})
        check(r.get("profile", {}).get("imported") and r.get("stats", {}).get("survive.kills") == 77, "career import")
        st, r = a.post("/import", {"rank": 50, "xp": 0})
        check(r.get("profile", {}).get("level") != 50, "career imports once")

        # friends
        bid = b.get("/me")[1]["account"]["id"]
        cid = c.get("/me")[1]["account"]["id"]
        st, r = a.post("/friends/add", {"name": "louie"})
        check(st == 200 and any(p["id"] == bid for p in r.get("sent", [])), "friend request sent")
        st, r = b.get("/events?after=0&wait=0")
        check(any(e["t"] == "friend_request" for e in r.get("events", [])), "friend request event")
        seq_b = r.get("seq", 0)
        st, r = b.post("/friends/accept", {"id": aid})
        check(any(p["id"] == aid for p in r.get("friends", [])), "friends now")
        st, r = a.get("/social")
        check(any(p["id"] == bid and p.get("online") for p in r.get("friends", [])), "friend shown online")
        st, r = a.get("/search?name=lou")
        check(any(p["id"] == bid for p in r.get("players", [])), "search by name")

        # long poll: an invite wakes a waiting poll at once
        got = {}

        def poll():
            got["r"] = b.get("/events?after=%d&wait=20" % seq_b)

        t = threading.Thread(target=poll)
        t0 = time.time()
        t.start()
        time.sleep(.5)
        st, r = a.post("/party/invite", {"id": bid})
        check(st == 200 and r.get("party", {}).get("leader") == aid, "party made")
        t.join(10)
        evs = got.get("r", (0, {}))[1].get("events", [])
        inv = [e for e in evs if e["t"] == "party_invite"]
        check(inv and time.time() - t0 < 5, "long poll woke for the invite")
        pid = inv[0]["party"] if inv else ""
        st, r = c.post("/party/join", {"party": pid})
        check(st == 403, "uninvited can't join a party")
        st, r = b.post("/party/join", {"party": pid})
        check(st == 200 and len(r.get("party", {}).get("members", [])) == 2, "joined the party")

        # rooms, codes, quick play, invites
        listing = {"ip": "15.235.246.87", "port": 25111, "relay": True, "lan": ["192.168.1.5"], "lport": 25108}
        st, r = a.post("/rooms/open", {"kind": "pvp", "max": 24, "p": 1, "b": 0, "version": "0.89.0",
                                       "listing": listing, "privacy": "public"})
        room = r.get("room") or {}
        code = room.get("code", "")
        check(st == 200 and len(code) == 6 and room.get("max") == 24, "room opened with a code (24 places)")
        st, r = c.get("/rooms/" + code.lower())
        check(st == 200 and r.get("room", {}).get("listing", {}).get("port") == 25111, "room found by its code")
        st, r = c.post("/quickplay", {"kind": "pvp", "version": "0.89.0"})
        check((r.get("room") or {}).get("code") == code, "quick play finds it")
        st, r = c.post("/quickplay", {"kind": "pvp", "version": "0.80.0"})
        check(r.get("room") is None, "quick play skips other versions")
        st, r = a.post("/rooms/update", {"code": code, "privacy": "invite", "p": 3})
        st, r = c.post("/quickplay", {"kind": "pvp", "version": "0.89.0"})
        check(r.get("room") is None, "invite-only rooms aren't quick-played")
        st, r = c.get("/rooms?kind=pvp")
        check(not r.get("rooms"), "invite-only rooms aren't listed")
        st, r = c.get("/rooms/" + code)
        check(st == 200, "but the code still works")
        seq_c = c.get("/events?after=0&wait=0")[1].get("seq", 0)
        st, r = a.post("/invite", {"id": cid, "code": code})
        st, r = c.get("/events?after=%d&wait=0" % seq_c)
        check(any(e["t"] == "room_invite" and e["room"]["code"] == code for e in r.get("events", [])), "room invite")
        seq_b = b.get("/events?after=0&wait=0")[1].get("seq", 0)
        st, r = a.post("/party/room", {"code": code})
        st, r = b.get("/events?after=%d&wait=0" % seq_b)
        check(any(e["t"] == "party_room" for e in r.get("events", [])), "party told where to go")
        st, r = a.post("/met", {"ids": [bid, cid], "mode": "pvp"})
        st, r = a.get("/social")
        check(len(r.get("recent", [])) == 2, "recent players")
        st, r = a.post("/rooms/close", {})
        st, r = c.get("/rooms/" + code)
        check(st == 404, "closed rooms are gone")

        # 0.94: rewards as they are earned, the caps, levels and the road, achievements, contracts, the end of a
        # game, titles and leaderboards (account b).
        st, r = b.get("/me")
        check(st == 200 and len(r.get("contracts", [])) == 6, "three daily and three weekly contracts dealt")
        check(r.get("rerolls") == 1, "one contract change a day")
        coins0 = r["profile"]["coins"]
        st, r = b.post("/earn", {"run": "nope", "counts": {"kill": 5}})
        check(st == 409, "nothing is earned outside an open game")
        st, r = b.post("/play/start", {"run": "g1", "mode": "survive"})
        check(st == 200 and r.get("ok") and r.get("previous") == {}, "a game opened (no game before it)")
        st, r = b.post("/earn", {"run": "g1", "counts": {"kill": 3, "headshot": 1, "special": 1, "k.iron": 1,
                                                          "w.rifle": 3, "bogus": 9, "k.dragon": 2}})
        check(st == 200 and r["took"] == {"kill": 3, "headshot": 1, "special": 1, "k.iron": 1, "w.rifle": 3},
              "live events taken, unknown ones dropped (%s)" % r.get("took"))
        lines = {(l["kind"], l["ref"]): l for l in r.get("lines", [])}
        check(lines.get(("event", "kill"), {}).get("coins") == 3 and lines.get(("event", "special"), {}).get("coins") == 5,
              "a kill pays 1, a special 5")
        check(("achievement", "kills_1") in lines and ("achievement", "k_iron_1") in lines and
              ("achievement", "special_1") in lines, "achievements unlock as they are reached")
        check(r["profile"]["coins"] == coins0 + r["gained"]["coins"], "the balance follows at once")
        st, r = b.post("/earn", {"run": "g1", "counts": {"kill": 500}})
        check(r.get("took", {}).get("kill") == 57, "kills past the game's pace are refused (%s)" % r.get("took"))
        st, r = b.post("/earn", {"run": "g1", "counts": {"night": 1}})
        st2, r2 = b.post("/earn", {"run": "g1", "counts": {"night": 1}})
        check(r.get("took", {}).get("night") == 1 and not r2.get("took"), "a night at most every two minutes")
        check(any(l["kind"] == "event" and l["ref"] == "night" and l["coins"] == 20 for l in r.get("lines", [])),
              "night 1 pays 20")
        st, r = b.get("/me")
        check(r["stats"].get("kills") == 60 and r["stats"].get("survive.kills") == 60, "kills counted live")
        check(r["stats"].get("best.nights") == 1, "best night counted live")
        check("night_1" in r.get("achieved", {}), "Night 1 unlocked")
        level0 = r["profile"]["level"]
        st, r = b.post("/match", {"mode": "survive", "result": "win", "duration": 600, "run": "g1", "live": True,
                                  "stats": {"kills": 60, "headshots": 1, "damage": 900, "nights": 1},
                                  "accolades": ["mvp", "kills", "fake"]})
        check(st == 200 and r.get("rewards", {}).get("run") == "g1", "the game closed with its rewards")
        kinds = [l["kind"] for l in r["rewards"]["lines"]]
        check("win" in kinds and "first_win" in kinds and kinds.count("accolade") == 2 and "time" in kinds,
              "win, first win of the day, two awards, time played")
        st, r = b.get("/me")
        check(r["stats"].get("kills") == 60 and r["stats"].get("damage") == 900, "the end didn't count kills twice")
        check(r["stats"].get("wins") == 1 and r["stats"].get("survive.matches") == 1, "the game counted")
        check(r["profile"]["level"] > level0, "levels reached (%d -> %d)" % (level0, r["profile"]["level"]))
        st, r = b.post("/earn", {"run": "g1", "counts": {"kill": 1}})
        check(st == 409, "a closed game earns nothing more")
        st, r = b.get("/rewards")
        check(r.get("run") == "g1" and r.get("coins", 0) > 0, "the last game's rewards ({} coins)".format(r.get("coins")))
        st, r = b.post("/play/start", {"run": "g2", "mode": "pvp"})
        check(r.get("previous", {}).get("run") == "g1", "a new game shows the one before it")
        st, r = b.post("/earn", {"run": "g2", "counts": {"pk": 2, "pk_head": 1, "round": 1}})
        check(r.get("gained", {}).get("coins", 0) >= 2 * 10 + 5 + 15, "PvP kills pay 10, headshot 5, a round 15")
        # Levels: enough experience for the road's first item (level 5: frame.bone).
        b2 = b.post("/earn", {"run": "g2", "counts": {"boss": 3}})[1]
        st, r = b.get("/me")
        if r["profile"]["level"] >= 5:
            check("frame.bone" in r.get("owned", []), "the level road gives its item")
        # Contracts.
        st, r = b.get("/me")
        daily = [c for c in r["contracts"] if c["kind"] == "daily"]
        st, r = b.post("/contracts/reroll", {"kind": "daily", "slot": daily[0]["slot"]})
        check(st == 200 and len(r.get("contracts", [])) == 6, "a contract changed")
        st, r = b.post("/contracts/reroll", {"kind": "daily", "slot": daily[0]["slot"]})
        check(st == 429, "only once a day")
        # Titles.
        st, r = b.post("/title", {"title": "kills_25000"})
        check(st == 400, "a title not earned is refused")
        st, r = b.post("/title", {"title": "kills_1"})
        check(st == 400, "a bronze achievement gives no title")
        st, r = b.post("/title", {"title": "boss_1"})
        check(st == 400 or st == 200, "titles answer")
        # Leaderboards.
        st, r = b.get("/leaderboard?board=kills&period=all&scope=all")
        check(st == 200 and len(r["rows"]) == 2 and r["rows"][0]["value"] >= r["rows"][1]["value"] and
              r["me"] == {"rank": 2, "value": 60}, "all-time kills board, ranked, with my place")
        st, r = b.get("/leaderboard?board=kills&period=week&scope=friends")
        check(st == 200 and r["me"]["value"] == 60, "this week's kills among friends")
        st, r = b.get("/leaderboard?board=level")
        check(st == 200 and r["period"] == "all" and r["rows"], "level board")
        st, r = b.get("/leaderboard?board=nope")
        check(st == 404, "unknown board")

        # resume save
        st, r = a.post("/run", {"run": {"kind": "mission", "stage": 9, "seed": 5849}})
        st, r = a.get("/run")
        check(r.get("run", {}).get("stage") == 9, "run saved")

        # leaving a party, passwords, sign out, deleting
        st, r = b.post("/party/leave", {})
        check(r.get("party") is None, "left the party")
        st, r = a.post("/password", {"old": "nope!!", "new": "zzzzzz"})
        check(st == 401, "password change needs the old one")
        st, r = a.post("/password", {"old": "abcdef", "new": "qwerty"})
        check(st == 200, "password changed")
        st, r = Api(base).post("/login", {"username": "aljay", "password": "qwerty"})
        check(st == 200, "new password works")
        st, r = a.post("/logout", {})
        st, r = a.get("/me")
        check(st == 401, "signed out")
        a.token = Api(base).post("/login", {"username": "aljay", "password": "qwerty"})[1]["token"]
        st, r = c.post("/delete", {"password": "clyde1"})
        check(st == 200, "account deleted")
        st, r = Api(base).post("/login", {"username": "clyde", "password": "clyde1"})
        check(st == 401, "deleted account can't sign in")
        for _ in range(12):
            st, r = Api(base).post("/login", {"username": "louie", "password": "bad bad"})
        check(st == 429, "too many wrong passwords are slowed down")
    finally:
        proc.terminate()
        try:
            out = proc.communicate(timeout=5)[0]
        except subprocess.TimeoutExpired:
            proc.kill()
            out = ""
        errs = [l for l in out.splitlines() if l.startswith("error")]
        check(not errs, "no server errors: %s" % errs[:3])
    print("ACCOUNTS %s" % json.dumps({"passed": not failures, "checks": checks, "failures": failures}), flush=True)
    return 0 if not failures else 1


if __name__ == "__main__":
    sys.exit(main())
