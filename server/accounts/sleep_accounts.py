#!/usr/bin/env python3
"""Sleep's accounts service (0.89): logins, the player database, the store, friends, parties, rooms and Quick Play.
0.94: rewards as they are earned (coins and experience for every kill, night, chapter, round ... while the game is
played, checked against how fast play can earn them), 161 achievements, daily and weekly contracts, the level road
(an item at milestone levels), titles, leaderboards, and every game's rewards kept line by line for the game's
Coin Rewards screen. What pays what lives in progress.json (game/assets/progress/, written by
tools/progress/build_progress.py), read by the game too.

Runs on the VPS beside the relay, behind Caddy (which gives it HTTPS at https://sleep.15-235-246-87.sslip.io/api/v1/).
Python's standard library only: an HTTP/1.1 server, SQLite (WAL) and scrypt.

    python3 -I sleep_accounts.py --db /var/lib/sleep-accounts/accounts.db --catalog catalog.json --port 8481

The database (one file) holds, for every account:
    accounts   username (unique, any case), the scrypt hash of the password, when made, last sign-in
    sessions   the sign-in tokens (only their SHA-256 is kept), one per device
    profiles   in-game name, look (outfit, hair, colour, headwear, face piece, banner, frame), settings, profile
               picture (PNG), level, experience, coins
    stats      every counted number (kills, headshots, revives, wins, ... per mode and over all modes, and bests)
    owned      what was bought in the Sleepy Store
    matches    every finished game reported (mode, result, stats, what it earned)
    friends    friends and friend requests
    recent     who you last played with
    runs       the last run each player can resume (a copy of the game's own save)
What lives only in memory: who is online and what they do, parties, open rooms, the events waiting for each player.

Passwords: at least 6 characters, nothing else asked. Stored as scrypt (n=2^14, r=8, p=1) with a random salt.
"""
import argparse
import collections
import datetime
import hashlib
import hmac
import json
import os
import random
import re
import secrets
import sqlite3
import struct
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

VERSION = "0.94.0"
API = "/api/v1"
MAX_BODY = 400_000
PICTURE_MAX = 300_000
PICTURE_SIDE = 512
USERNAME = re.compile(r"^[A-Za-z0-9_.\-]{3,16}$")
PW_MIN, PW_MAX = 6, 128
NAME_MIN, NAME_MAX = 2, 18
SCRYPT_N, SCRYPT_R, SCRYPT_P = 2 ** 14, 8, 1
TOKEN_DAYS = 90
EVENT_WAIT = 25.0
PRESENCE_TTL = 70.0
ROOM_TTL = 75.0
PARTY_MAX = 12
STARTING_COINS = 500
MAX_LEVEL = 100
CODE_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
SETTINGS_MAX = 16_000
LOOK_SLOTS = ("character", "outfit", "hair", "hair_color", "head", "face", "banner", "frame")
STAT_LIMITS = {"kills": 3000, "headshots": 3000, "revives": 200, "downs": 200, "deaths": 200, "damage": 500000,
               "taken": 500000, "shots": 50000, "hits": 50000, "longest": 3000, "grenade_kills": 1000,
               "heals": 400, "built": 2000, "nights": 60, "rounds": 60, "chapters": 30, "boss": 20, "assists": 2000}
BEST_KEYS = ("kills", "headshots", "longest", "revives", "damage", "nights")
MODES = ("mission", "survive", "pvp")


def now() -> float:
    return time.time()


def need(level: int) -> int:
    """Experience from `level` to the next (the 0.88 career's curve, carried on)."""
    return 400 + level * 160


# ---------------------------------------------------------------------------------------------------------- store

class Catalog:
    """game/assets/store/catalog.json: every look piece. Price 0 is free to everyone; above it, bought once."""

    def __init__(self, path: str):
        self.path = path
        self.items = {}
        self.mtime = 0.0
        self.load()

    def load(self):
        try:
            st = os.stat(self.path)
        except OSError:
            return
        if st.st_mtime == self.mtime:
            return
        with open(self.path, "r", encoding="utf-8") as f:
            data = json.load(f)
        items = {}
        for it in data.get("items", []):
            items[str(it["id"])] = it
        self.items = items
        self.mtime = st.st_mtime

    def price(self, item_id: str) -> int:
        self.load()
        it = self.items.get(item_id)
        return -1 if it is None else int(it.get("price", 0))

    def exists(self, item_id: str) -> bool:
        self.load()
        return item_id in self.items


def look_item(slot: str, value) -> str:
    """The catalog id a look slot's value stands for ("" when the slot holds nothing)."""
    v = str(value)
    if v in ("", "none", "default") and slot not in ("hair_color",):
        return ""
    return "%s.%s" % (slot, v)


# ---------------------------------------------------------------------------------------------------------- 0.94 rewards

KEY_RE = re.compile(r"^[a-z_0-9]{1,16}(\.[a-z0-9_]{1,24})?$")
PLAY_HOURS = 6                      # a game left open longer than this earns nothing more
LIVE_STATS = ("kills", "headshots", "revives", "heals", "built", "nights", "chapters", "boss", "rounds",
              "grenade_kills")   # counted as they happen (0.94 games); the end of the game doesn't add them again
WEEK_BOARD = ("kills", "headshots", "pk", "wins")


def day_key(t=None) -> str:
    return time.strftime("%Y-%m-%d", time.gmtime(now() if t is None else t))


def week_key(t=None) -> str:
    y, w, _ = datetime.datetime.fromtimestamp(now() if t is None else t, datetime.timezone.utc).isocalendar()
    return "%d-W%02d" % (y, w)


class Progress:
    """progress.json: what every live event pays and how fast it may come, the end of a game, the achievements, the
    contract pools, the level road and the leaderboards. Read again when the file changes."""

    def __init__(self, path: str):
        self.path = path
        self.mtime = 0.0
        self.data = {}
        self.events, self.prefixed, self.end, self.accolades = {}, {}, {}, {}
        self.ach, self.ach_by, self.daily, self.weekly, self.road, self.boards = [], {}, [], [], {}, {}
        self.load()

    def load(self):
        try:
            st = os.stat(self.path)
        except OSError:
            return
        if st.st_mtime == self.mtime:
            return
        with open(self.path, "r", encoding="utf-8") as f:
            data = json.load(f)
        self.data = data
        self.events = data.get("events", {})
        self.prefixed = data.get("prefixed", {})
        self.end = data.get("end", {})
        self.accolades = data.get("accolades", {})
        self.ach = data.get("achievements", [])
        self.ach_by = {a["id"]: a for a in self.ach}
        self.daily = data.get("daily", [])
        self.weekly = data.get("weekly", [])
        self.road = {int(k): v for k, v in data.get("road", {}).items()}
        self.boards = {b["id"]: b for b in data.get("boards", [])}
        self.mtime = st.st_mtime

    def rule(self, key: str):
        """What a live event key pays and how fast it may come ({coins, xp, stat, per_min, burst}), or None."""
        self.load()
        if not KEY_RE.match(key):
            return None
        e = self.events.get(key)
        if e is not None:
            return e
        for pre, p in self.prefixed.items():
            if key.startswith(pre) and key[len(pre):] in p.get("keys", []):
                return {"coins": 0, "xp": 0, "stat": key, "per_min": p["per_min"], "burst": p["burst"]}
        return None

    def contract(self, cid: str):
        for d in self.daily + self.weekly:
            if d["id"] == cid:
                return d
        return None


# ---------------------------------------------------------------------------------------------------------- database

SCHEMA = """
CREATE TABLE IF NOT EXISTS accounts(id INTEGER PRIMARY KEY, username TEXT NOT NULL UNIQUE COLLATE NOCASE,
    pw TEXT NOT NULL, created REAL NOT NULL, last_login REAL, banned INTEGER NOT NULL DEFAULT 0);
CREATE TABLE IF NOT EXISTS sessions(token TEXT PRIMARY KEY, account INTEGER NOT NULL, created REAL NOT NULL,
    seen REAL NOT NULL, device TEXT);
CREATE INDEX IF NOT EXISTS sessions_by ON sessions(account);
CREATE TABLE IF NOT EXISTS profiles(account INTEGER PRIMARY KEY, name TEXT NOT NULL, look TEXT NOT NULL DEFAULT '{}',
    settings TEXT NOT NULL DEFAULT '{}', picture BLOB, picture_ver INTEGER NOT NULL DEFAULT 0,
    xp INTEGER NOT NULL DEFAULT 0, level INTEGER NOT NULL DEFAULT 0, coins INTEGER NOT NULL DEFAULT 0,
    imported INTEGER NOT NULL DEFAULT 0, updated REAL);
CREATE TABLE IF NOT EXISTS stats(account INTEGER NOT NULL, key TEXT NOT NULL, value INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY(account, key));
CREATE TABLE IF NOT EXISTS owned(account INTEGER NOT NULL, item TEXT NOT NULL, at REAL NOT NULL, price INTEGER,
    PRIMARY KEY(account, item));
CREATE TABLE IF NOT EXISTS matches(id INTEGER PRIMARY KEY, account INTEGER NOT NULL, run TEXT, mode TEXT,
    result TEXT, data TEXT, xp INTEGER, coins INTEGER, at REAL);
CREATE INDEX IF NOT EXISTS matches_by ON matches(account, at);
CREATE UNIQUE INDEX IF NOT EXISTS matches_once ON matches(account, run);
CREATE TABLE IF NOT EXISTS friends(a INTEGER NOT NULL, b INTEGER NOT NULL, state TEXT NOT NULL, at REAL,
    PRIMARY KEY(a, b));
CREATE TABLE IF NOT EXISTS recent(account INTEGER NOT NULL, other INTEGER NOT NULL, at REAL NOT NULL, mode TEXT,
    PRIMARY KEY(account, other));
CREATE TABLE IF NOT EXISTS runs(account INTEGER PRIMARY KEY, data TEXT, at REAL);
CREATE TABLE IF NOT EXISTS meta(k TEXT PRIMARY KEY, v TEXT);
CREATE TABLE IF NOT EXISTS plays(account INTEGER NOT NULL, run TEXT NOT NULL, mode TEXT, started REAL NOT NULL,
    last REAL NOT NULL, counts TEXT NOT NULL DEFAULT '{}', coins INTEGER NOT NULL DEFAULT 0,
    xp INTEGER NOT NULL DEFAULT 0, bonus INTEGER NOT NULL DEFAULT 0, party INTEGER NOT NULL DEFAULT 0, result TEXT,
    closed REAL, PRIMARY KEY(account, run));
CREATE INDEX IF NOT EXISTS plays_by ON plays(account, last);
CREATE TABLE IF NOT EXISTS rewards(account INTEGER NOT NULL, run TEXT NOT NULL, kind TEXT NOT NULL, ref TEXT NOT NULL,
    count INTEGER NOT NULL DEFAULT 0, coins INTEGER NOT NULL DEFAULT 0, xp INTEGER NOT NULL DEFAULT 0, at REAL,
    PRIMARY KEY(account, run, kind, ref));
CREATE TABLE IF NOT EXISTS achieved(account INTEGER NOT NULL, id TEXT NOT NULL, at REAL NOT NULL,
    PRIMARY KEY(account, id));
CREATE TABLE IF NOT EXISTS contracts(account INTEGER NOT NULL, period TEXT NOT NULL, slot INTEGER NOT NULL,
    cid TEXT NOT NULL, progress INTEGER NOT NULL DEFAULT 0, done REAL, PRIMARY KEY(account, period, slot));
CREATE TABLE IF NOT EXISTS periodic(account INTEGER NOT NULL, period TEXT NOT NULL, key TEXT NOT NULL,
    value INTEGER NOT NULL DEFAULT 0, PRIMARY KEY(account, period, key));
CREATE INDEX IF NOT EXISTS periodic_board ON periodic(period, key, value);
CREATE INDEX IF NOT EXISTS stats_board ON stats(key, value);
"""


class Db:
    def __init__(self, path: str):
        self.path = path
        d = os.path.dirname(os.path.abspath(path))
        os.makedirs(d, exist_ok=True)
        self.conn = sqlite3.connect(path, check_same_thread=False, isolation_level=None, timeout=10)
        self.conn.row_factory = sqlite3.Row
        self.lock = threading.RLock()
        with self.lock:
            self.conn.execute("PRAGMA journal_mode=WAL")
            self.conn.execute("PRAGMA synchronous=NORMAL")
            self.conn.execute("PRAGMA foreign_keys=ON")
            self.conn.executescript(SCHEMA)
            self.conn.execute("INSERT OR IGNORE INTO meta(k, v) VALUES('schema', '1')")
            # 0.94: the title a player shows (an achievement's id), added to databases made before it.
            cols = [r[1] for r in self.conn.execute("PRAGMA table_info(profiles)").fetchall()]
            if "title" not in cols:
                self.conn.execute("ALTER TABLE profiles ADD COLUMN title TEXT NOT NULL DEFAULT ''")
            self.conn.execute("INSERT OR REPLACE INTO meta(k, v) VALUES('schema', '2')")

    def one(self, sql, args=()):
        with self.lock:
            return self.conn.execute(sql, args).fetchone()

    def all(self, sql, args=()):
        with self.lock:
            return self.conn.execute(sql, args).fetchall()

    def run(self, sql, args=()):
        with self.lock:
            return self.conn.execute(sql, args)

    def tx(self):
        return _Tx(self)

    def backup(self, folder: str, keep: int = 7):
        os.makedirs(folder, exist_ok=True)
        out = os.path.join(folder, "accounts-%s.db" % time.strftime("%Y%m%d-%H%M"))
        with self.lock:
            dest = sqlite3.connect(out)
            try:
                self.conn.backup(dest)
            finally:
                dest.close()
        old = sorted(f for f in os.listdir(folder) if f.startswith("accounts-") and f.endswith(".db"))
        for f in old[:-keep]:
            try:
                os.remove(os.path.join(folder, f))
            except OSError:
                pass
        return out


class _Tx:
    def __init__(self, db):
        self.db = db

    def __enter__(self):
        self.db.lock.acquire()
        self.db.conn.execute("BEGIN IMMEDIATE")
        return self.db.conn

    def __exit__(self, kind, value, tb):
        try:
            self.db.conn.execute("COMMIT" if kind is None else "ROLLBACK")
        finally:
            self.db.lock.release()
        return False


def hash_password(pw: str) -> str:
    salt = secrets.token_bytes(16)
    dk = hashlib.scrypt(pw.encode("utf-8"), salt=salt, n=SCRYPT_N, r=SCRYPT_R, p=SCRYPT_P, dklen=32, maxmem=64 << 20)
    return "scrypt$%d$%d$%d$%s$%s" % (SCRYPT_N, SCRYPT_R, SCRYPT_P, salt.hex(), dk.hex())


def check_password(pw: str, stored: str) -> bool:
    try:
        kind, n, r, p, salt, want = stored.split("$")
        if kind != "scrypt":
            return False
        dk = hashlib.scrypt(pw.encode("utf-8"), salt=bytes.fromhex(salt), n=int(n), r=int(r), p=int(p), dklen=32,
                            maxmem=64 << 20)
        return hmac.compare_digest(dk.hex(), want)
    except (ValueError, TypeError):
        return False


def token_key(token: str) -> str:
    return hashlib.sha256(token.encode("utf-8")).hexdigest()


def clean_name(v) -> str:
    out = "".join(c for c in str(v).strip() if ord(c) >= 32 and c not in "[]{}<>\\\"")
    return out[:NAME_MAX].strip()


def png_size(data: bytes):
    if len(data) < 24 or data[:8] != b"\x89PNG\r\n\x1a\n" or data[12:16] != b"IHDR":
        return None
    return struct.unpack(">II", data[16:24])


# ---------------------------------------------------------------------------------------------------------- live state

class Live:
    """Who is online, parties, rooms and every player's waiting events (memory only)."""

    def __init__(self):
        self.lock = threading.Condition(threading.RLock())
        self.seq = 0
        self.events = collections.defaultdict(lambda: collections.deque(maxlen=120))
        self.presence = {}      # account -> {state, kind, detail, room, at}
        self.parties = {}       # party id -> {id, leader, members[], invited{}}
        self.party_of = {}      # account -> party id
        self.rooms = {}         # code -> room
        self.room_of = {}       # host account -> code

    def push(self, account: int, event: dict):
        with self.lock:
            self.seq += 1
            e = dict(event)
            e["seq"] = self.seq
            e["at"] = now()
            self.events[account].append(e)
            self.lock.notify_all()

    def wait(self, account: int, after: int, timeout: float):
        end = now() + timeout
        with self.lock:
            while True:
                got = [e for e in self.events[account] if e["seq"] > after]
                if got:
                    return got, self.seq
                left = end - now()
                if left <= 0:
                    return [], self.seq
                self.lock.wait(min(left, 5.0))

    def touch(self, account: int, **fields):
        with self.lock:
            p = self.presence.get(account) or {"state": "menu", "kind": "", "detail": "", "room": ""}
            changed = any(str(p.get(k, "")) != str(v) for k, v in fields.items())
            was_online = account in self.presence and now() - p.get("at", 0) < PRESENCE_TTL
            p.update(fields)
            p["at"] = now()
            self.presence[account] = p
            return changed or not was_online

    def online(self, account: int) -> bool:
        p = self.presence.get(account)
        return p is not None and now() - p.get("at", 0) < PRESENCE_TTL

    def status(self, account: int) -> dict:
        p = self.presence.get(account)
        if p is None or now() - p.get("at", 0) >= PRESENCE_TTL:
            return {"online": False, "state": "offline", "kind": "", "detail": "", "room": ""}
        return {"online": True, "state": p.get("state", "menu"), "kind": p.get("kind", ""),
                "detail": p.get("detail", ""), "room": p.get("room", "")}

    def sweep(self):
        t = now()
        with self.lock:
            for code in [c for c, r in self.rooms.items() if t - r["at"] > ROOM_TTL]:
                self.close_room(code)

    def close_room(self, code: str):
        r = self.rooms.pop(code, None)
        if r is not None and self.room_of.get(r["host"]) == code:
            self.room_of.pop(r["host"], None)


# ---------------------------------------------------------------------------------------------------------- service

class Fail(Exception):
    def __init__(self, status: int, message: str, code: str = "error"):
        super().__init__(message)
        self.status = status
        self.message = message
        self.code = code


class Service:
    def __init__(self, db: Db, catalog: Catalog, progress: Progress = None):
        self.db = db
        self.catalog = catalog
        self.progress = progress if progress is not None else Progress("")
        self.live = Live()
        self.tries = collections.defaultdict(collections.deque)   # rate limits: key -> times

    # ------------------------------------------------------------------ helpers
    def limit(self, key: str, count: int, window: float):
        q = self.tries[key]
        t = now()
        while q and t - q[0] > window:
            q.popleft()
        if len(q) >= count:
            raise Fail(429, "Too many tries. Wait a few minutes and try again.", "rate")
        q.append(t)

    def account_of(self, token: str):
        if not token:
            raise Fail(401, "Sign in first.", "auth")
        row = self.db.one("SELECT s.account, s.seen, a.banned FROM sessions s JOIN accounts a ON a.id = s.account "
                          "WHERE s.token = ?", (token_key(token),))
        if row is None or row["banned"]:
            raise Fail(401, "Your sign-in has ended. Sign in again.", "auth")
        if now() - row["seen"] > TOKEN_DAYS * 86400:
            self.db.run("DELETE FROM sessions WHERE token = ?", (token_key(token),))
            raise Fail(401, "Your sign-in has ended. Sign in again.", "auth")
        if now() - row["seen"] > 3600:
            self.db.run("UPDATE sessions SET seen = ? WHERE token = ?", (now(), token_key(token)))
        return int(row["account"])

    def stats_of(self, account: int) -> dict:
        return {r["key"]: r["value"] for r in self.db.all("SELECT key, value FROM stats WHERE account = ?", (account,))}

    def owned_of(self, account: int) -> list:
        return [r["item"] for r in self.db.all("SELECT item FROM owned WHERE account = ? ORDER BY at", (account,))]

    def public(self, account: int, row=None) -> dict:
        """What anyone may see of a player."""
        if row is None:
            row = self.db.one("SELECT * FROM profiles WHERE account = ?", (account,))
        if row is None:
            return {}
        look = json.loads(row["look"] or "{}")
        out = {"id": account, "name": row["name"], "level": row["level"], "picture": row["picture_ver"],
               "look": look, "title": row["title"] if "title" in row.keys() else ""}
        out.update(self.live.status(account))
        return out

    def me(self, account: int) -> dict:
        # 0.94: anything the account's numbers already reach unlocks here too (the first sign-in after 0.94 gives
        # what 0.89-0.93 games earned), and this day's and week's contracts are dealt.
        with self.db.tx() as c:
            fresh = self._achieve(c, account, "")
            if fresh:
                self._ledger(c, account, "", fresh)
            contracts = self._contracts(c, account)
            rerolls = max(0, int(self.progress.data.get("rerolls_a_day", 1))
                          - self._periodic(c, account, "D:" + day_key(), "rerolls"))
        acc = self.db.one("SELECT id, username, created FROM accounts WHERE id = ?", (account,))
        row = self.db.one("SELECT * FROM profiles WHERE account = ?", (account,))
        stats = self.stats_of(account)
        return {"account": {"id": account, "username": acc["username"], "created": acc["created"]},
                "profile": {"name": row["name"], "look": json.loads(row["look"] or "{}"),
                            "settings": json.loads(row["settings"] or "{}"), "picture": row["picture_ver"],
                            "level": row["level"], "xp": row["xp"], "need": need(row["level"]),
                            "coins": row["coins"], "imported": bool(row["imported"]), "title": row["title"]},
                "stats": stats, "owned": self.owned_of(account),
                "matches": self.recent_matches(account, 12), "server": VERSION,
                "achieved": {r["id"]: r["at"] for r in self.db.all("SELECT id, at FROM achieved WHERE account = ?",
                                                                    (account,))},
                "contracts": contracts, "rerolls": rerolls,
                "unlocked": [line[1] for line in fresh if line[0] == "achievement"]}

    def recent_matches(self, account: int, n: int) -> list:
        out = []
        for r in self.db.all("SELECT mode, result, data, xp, coins, at FROM matches WHERE account = ? "
                             "ORDER BY at DESC LIMIT ?", (account, n)):
            d = json.loads(r["data"] or "{}")
            out.append({"mode": r["mode"], "result": r["result"], "xp": r["xp"], "coins": r["coins"], "at": r["at"],
                        "stats": d.get("stats", {}), "duration": d.get("duration", 0)})
        return out

    def new_session(self, account: int, device: str) -> str:
        token = secrets.token_urlsafe(32)
        self.db.run("INSERT INTO sessions(token, account, created, seen, device) VALUES(?, ?, ?, ?, ?)",
                    (token_key(token), account, now(), now(), str(device)[:60]))
        # A player keeps at most 8 devices signed in: the oldest go.
        self.db.run("DELETE FROM sessions WHERE account = ? AND token NOT IN (SELECT token FROM sessions "
                    "WHERE account = ? ORDER BY seen DESC LIMIT 8)", (account, account))
        return token

    # ------------------------------------------------------------------ accounts
    def register(self, body: dict, ip: str) -> dict:
        self.limit("reg:" + ip, 6, 3600)
        user = str(body.get("username", "")).strip()
        pw = str(body.get("password", ""))
        if not USERNAME.match(user):
            raise Fail(400, "Usernames are 3 to 16 letters, numbers, dots, dashes or underscores.", "username")
        if len(pw) < PW_MIN:
            raise Fail(400, "The password needs at least 6 characters.", "password")
        if len(pw) > PW_MAX:
            raise Fail(400, "That password is too long.", "password")
        name = clean_name(body.get("name", "") or user)
        if len(name) < NAME_MIN:
            name = user
        if self.db.one("SELECT 1 FROM accounts WHERE username = ?", (user,)):
            raise Fail(409, "That username is taken.", "taken")
        h = hash_password(pw)
        look = body.get("look") if isinstance(body.get("look"), dict) else {}
        with self.db.tx() as c:
            if c.execute("SELECT 1 FROM accounts WHERE username = ?", (user,)).fetchone():
                raise Fail(409, "That username is taken.", "taken")
            cur = c.execute("INSERT INTO accounts(username, pw, created, last_login) VALUES(?, ?, ?, ?)",
                            (user, h, now(), now()))
            account = cur.lastrowid
            c.execute("INSERT INTO profiles(account, name, look, coins, updated) VALUES(?, ?, ?, ?, ?)",
                      (account, name, json.dumps(self.clean_look(account, look, c)), STARTING_COINS, now()))
        token = self.new_session(account, body.get("device", ""))
        self.live.touch(account)
        return {"token": token, "me": self.me(account)}

    def login(self, body: dict, ip: str) -> dict:
        user = str(body.get("username", "")).strip()
        pw = str(body.get("password", ""))
        self.limit("login:" + ip, 30, 600)
        self.limit("user:" + user.lower(), 10, 300)
        row = self.db.one("SELECT id, pw, banned FROM accounts WHERE username = ?", (user,))
        if row is None or not check_password(pw, row["pw"]):
            raise Fail(401, "Wrong username or password.", "wrong")
        if row["banned"]:
            raise Fail(403, "This account can't sign in.", "banned")
        self.db.run("UPDATE accounts SET last_login = ? WHERE id = ?", (now(), row["id"]))
        token = self.new_session(row["id"], body.get("device", ""))
        self.live.touch(int(row["id"]))
        return {"token": token, "me": self.me(int(row["id"]))}

    def logout(self, token: str) -> dict:
        self.db.run("DELETE FROM sessions WHERE token = ?", (token_key(token),))
        return {"ok": True}

    def password(self, account: int, body: dict) -> dict:
        row = self.db.one("SELECT pw FROM accounts WHERE id = ?", (account,))
        self.limit("pw:%d" % account, 8, 600)
        if not check_password(str(body.get("old", "")), row["pw"]):
            raise Fail(401, "Your current password is wrong.", "wrong")
        new = str(body.get("new", ""))
        if len(new) < PW_MIN:
            raise Fail(400, "The password needs at least 6 characters.", "password")
        if len(new) > PW_MAX:
            raise Fail(400, "That password is too long.", "password")
        self.db.run("UPDATE accounts SET pw = ? WHERE id = ?", (hash_password(new), account))
        return {"ok": True}

    def delete(self, account: int, body: dict) -> dict:
        row = self.db.one("SELECT pw FROM accounts WHERE id = ?", (account,))
        if not check_password(str(body.get("password", "")), row["pw"]):
            raise Fail(401, "Your password is wrong.", "wrong")
        self.party_leave(account)
        with self.db.tx() as c:
            for table, col in (("sessions", "account"), ("profiles", "account"), ("stats", "account"),
                               ("owned", "account"), ("matches", "account"), ("recent", "account"),
                               ("recent", "other"), ("friends", "a"), ("friends", "b"), ("runs", "account"),
                               ("plays", "account"), ("rewards", "account"), ("achieved", "account"),
                               ("contracts", "account"), ("periodic", "account"), ("accounts", "id")):
                c.execute("DELETE FROM %s WHERE %s = ?" % (table, col), (account,))
        return {"ok": True}

    # ------------------------------------------------------------------ profile
    def clean_look(self, account: int, look: dict, c=None) -> dict:
        """Only the slots the game knows, and only what is free or owned."""
        sql = "SELECT item FROM owned WHERE account = ?"
        owned = set(r[0] for r in (c.execute(sql, (account,)).fetchall() if c is not None else self.db.all(sql, (account,))))
        out = {}
        for slot in LOOK_SLOTS:
            if slot not in look:
                continue
            v = look[slot]
            if slot in ("character", "hair_color"):
                try:
                    v = max(0, min(int(v), 99))
                except (TypeError, ValueError):
                    continue
                if slot == "hair_color":
                    item = look_item(slot, v)
                    price = self.catalog.price(item)
                    if price > 0 and item not in owned:
                        continue
                out[slot] = v
                continue
            v = str(v)[:40]
            item = look_item(slot, v)
            if item == "":
                out[slot] = ""
                continue
            price = self.catalog.price(item)
            if price < 0 or (price > 0 and item not in owned):
                continue
            out[slot] = v
        return out

    def set_profile(self, account: int, body: dict) -> dict:
        row = self.db.one("SELECT look, settings, name FROM profiles WHERE account = ?", (account,))
        name = row["name"]
        if "name" in body:
            n = clean_name(body["name"])
            if len(n) < NAME_MIN:
                raise Fail(400, "A name needs at least two letters.", "name")
            name = n
        look = json.loads(row["look"] or "{}")
        if isinstance(body.get("look"), dict):
            look.update(self.clean_look(account, body["look"]))
        settings = json.loads(row["settings"] or "{}")
        if isinstance(body.get("settings"), dict):
            settings.update(body["settings"])
            if len(json.dumps(settings)) > SETTINGS_MAX:
                raise Fail(400, "Too many settings.", "settings")
        self.db.run("UPDATE profiles SET name = ?, look = ?, settings = ?, updated = ? WHERE account = ?",
                    (name, json.dumps(look), json.dumps(settings), now(), account))
        self.tell_friends(account, {"t": "presence"})
        return self.me(account)

    def set_picture(self, account: int, data: bytes) -> dict:
        if len(data) > PICTURE_MAX:
            raise Fail(413, "That picture is too large.", "picture")
        size = png_size(data)
        if size is None:
            raise Fail(400, "Profile pictures must be PNG images.", "picture")
        if size[0] > PICTURE_SIDE or size[1] > PICTURE_SIDE or size[0] < 16 or size[1] < 16:
            raise Fail(400, "Profile pictures are 16 to 512 pixels a side.", "picture")
        self.limit("pic:%d" % account, 20, 3600)
        self.db.run("UPDATE profiles SET picture = ?, picture_ver = picture_ver + 1, updated = ? WHERE account = ?",
                    (sqlite3.Binary(data), now(), account))
        ver = self.db.one("SELECT picture_ver FROM profiles WHERE account = ?", (account,))[0]
        self.tell_friends(account, {"t": "presence"})
        return {"picture": ver}

    def picture(self, account: int):
        row = self.db.one("SELECT picture FROM profiles WHERE account = ?", (account,))
        return None if row is None or row["picture"] is None else bytes(row["picture"])

    def players(self, ids) -> list:
        out = []
        for i in ids[:64]:
            try:
                p = self.public(int(i))
            except (TypeError, ValueError):
                continue
            if p:
                out.append(p)
        return out

    def player(self, account: int) -> dict:
        p = self.public(account)
        if not p:
            raise Fail(404, "No such player.", "missing")
        stats = self.stats_of(account)
        p["stats"] = {k: v for k, v in stats.items() if not k.startswith("_")}
        p["matches"] = self.recent_matches(account, 6)
        return p

    def search(self, account: int, name: str) -> list:
        q = clean_name(name)
        if len(q) < 2:
            return []
        rows = self.db.all("SELECT p.account FROM profiles p JOIN accounts a ON a.id = p.account "
                           "WHERE (p.name LIKE ? OR a.username LIKE ?) AND p.account != ? LIMIT 12",
                           ("%" + q + "%", q + "%", account))
        return [self.public(r[0]) for r in rows]

    def import_career(self, account: int, body: dict) -> dict:
        """Once per account: the 0.88 career kept on this computer joins the account."""
        row = self.db.one("SELECT imported, level FROM profiles WHERE account = ?", (account,))
        if row["imported"]:
            return self.me(account)
        rank = max(0, min(int(body.get("rank", 0) or 0), 50))
        xp = max(0, min(int(body.get("xp", 0) or 0), need(rank)))
        stats = body.get("stats") if isinstance(body.get("stats"), dict) else {}
        with self.db.tx() as c:
            if rank > row["level"]:
                c.execute("UPDATE profiles SET level = ?, xp = ? WHERE account = ?", (rank, xp, account))
            c.execute("UPDATE profiles SET imported = 1 WHERE account = ?", (account,))
            for k, v in list(stats.items())[:80]:
                try:
                    v = max(0, min(int(v), 10_000_000))
                except (TypeError, ValueError):
                    continue
                key = "survive." + re.sub(r"[^a-z0-9_]", "", str(k).lower())[:30]
                c.execute("INSERT INTO stats(account, key, value) VALUES(?, ?, ?) ON CONFLICT(account, key) "
                          "DO UPDATE SET value = MAX(value, excluded.value)", (account, key, v))
        return self.me(account)

    # ------------------------------------------------------------------ games played
    def match(self, account: int, body: dict) -> dict:
        mode = str(body.get("mode", ""))
        if mode not in MODES:
            raise Fail(400, "Unknown game.", "mode")
        run = str(body.get("run", ""))[:64] or secrets.token_hex(8)
        if self.db.one("SELECT 1 FROM matches WHERE account = ? AND run = ?", (account, run)):
            raise Fail(409, "That game was already counted.", "counted")
        self.limit("match:%d" % account, 30, 3600)
        result = str(body.get("result", "done"))
        if result not in ("win", "loss", "done", "quit", "draw"):
            result = "done"
        duration = max(0, min(int(body.get("duration", 0) or 0), 6 * 3600))
        raw = body.get("stats") if isinstance(body.get("stats"), dict) else {}
        stats = {}
        for k, cap in STAT_LIMITS.items():
            try:
                v = int(raw.get(k, 0) or 0)
            except (TypeError, ValueError):
                v = 0
            if v > 0:
                stats[k] = min(v, cap)
        # 0.94: a game that earned as it went (`live`, opened with /play/start): the end adds being there, the win,
        # the first win of the day, the awards, and the numbers not counted live; it closes the game's record.
        if body.get("live"):
            play = self.db.one("SELECT * FROM plays WHERE account = ? AND run = ?", (account, run))
            if play is not None and play["closed"] is None:
                return self._match_live(account, run, mode, result, duration, stats, play, body)
        # What it is worth: being there, what was done, and how it ended. Short games earn little.
        minutes = duration / 60.0
        xp = 0
        if duration >= 45:
            xp = int(60 + minutes * 12 + stats.get("kills", 0) * 8 + stats.get("headshots", 0) * 4
                     + stats.get("revives", 0) * 30 + stats.get("chapters", 0) * 150 + stats.get("nights", 0) * 120
                     + stats.get("rounds", 0) * 40 + stats.get("boss", 0) * 200 + stats.get("built", 0)
                     + (250 if result == "win" else 0))
            if result == "quit":
                xp //= 3
        xp = max(0, min(xp, 6000))
        coins = xp // 8 + (40 if result == "win" else 0) if xp > 0 else 0
        with self.db.tx() as c:
            prof = c.execute("SELECT level, xp, coins FROM profiles WHERE account = ?", (account,)).fetchone()
            level, have = int(prof["level"]), int(prof["xp"]) + xp
            before = level
            while level < MAX_LEVEL and have >= need(level):
                have -= need(level)
                level += 1
            if level >= MAX_LEVEL:
                have = min(have, need(level))
            coins += 100 * (level - before)    # every level reached gives coins too
            c.execute("UPDATE profiles SET level = ?, xp = ?, coins = coins + ?, updated = ? WHERE account = ?",
                      (level, have, coins, now(), account))
            bump = {"matches": 1, "time": duration, mode + ".matches": 1, mode + ".time": duration}
            if result in ("win", "loss", "draw"):
                bump[result + "s"] = 1
                bump[mode + "." + result + "s"] = 1
            for k, v in stats.items():
                if k == "longest":
                    continue
                bump[k] = bump.get(k, 0) + v
                bump[mode + "." + k] = bump.get(mode + "." + k, 0) + v
            for k, v in bump.items():
                c.execute("INSERT INTO stats(account, key, value) VALUES(?, ?, ?) ON CONFLICT(account, key) "
                          "DO UPDATE SET value = value + excluded.value", (account, k, int(v)))
            bests = []
            for k in BEST_KEYS:
                v = stats.get(k, 0)
                if v <= 0:
                    continue
                key = "best." + k
                old = c.execute("SELECT value FROM stats WHERE account = ? AND key = ?", (account, key)).fetchone()
                if old is None or v > old[0]:
                    c.execute("INSERT INTO stats(account, key, value) VALUES(?, ?, ?) ON CONFLICT(account, key) "
                              "DO UPDATE SET value = excluded.value", (account, key, v))
                    bests.append(k)
            c.execute("INSERT INTO matches(account, run, mode, result, data, xp, coins, at) VALUES(?,?,?,?,?,?,?,?)",
                      (account, run, mode, result, json.dumps({"stats": stats, "duration": duration}), xp, coins,
                       now()))
            total = c.execute("SELECT coins FROM profiles WHERE account = ?", (account,)).fetchone()[0]
        return {"xp": xp, "coins": coins, "level_before": before, "level": level, "into": have, "need": need(level),
                "total_coins": total, "bests": bests}

    def _match_live(self, account: int, run: str, mode: str, result: str, duration: int, stats: dict, play,
                    body: dict) -> dict:
        end = self.progress.end
        lines, coins, xp = [], 0, 0
        if duration >= int(end.get("min_seconds", 45)):
            t = int(end.get("base_xp", 60) + duration / 60.0 * float(end.get("minute_xp", 12)))
            if result == "quit":
                t //= 3
            xp += t
            lines.append(("time", "", duration, 0, t))
        took = {}
        with self.db.tx() as c:
            if result == "win" and duration >= int(end.get("min_seconds", 45)):
                w = end.get("win", {})
                coins += int(w.get("coins", 75))
                xp += int(w.get("xp", 250))
                lines.append(("win", "", 1, int(w.get("coins", 75)), int(w.get("xp", 250))))
                took["win"] = 1
                day = "D:" + day_key()
                if self._periodic(c, account, day, "first_win") == 0:
                    self._periodic_add(c, account, day, "first_win", 1)
                    fw = end.get("first_win", {})
                    coins += int(fw.get("coins", 75))
                    lines.append(("first_win", "", 1, int(fw.get("coins", 75)), int(fw.get("xp", 0))))
                self._periodic_add(c, account, "W:" + week_key(), "wins", 1)
            acc = end.get("accolade", {})
            given = []
            for a in (body.get("accolades") if isinstance(body.get("accolades"), list) else [])[:3]:
                a = str(a)
                if a in self.progress.accolades and a not in given:
                    given.append(a)
                    coins += int(acc.get("coins", 25))
                    xp += int(acc.get("xp", 50))
                    lines.append(("accolade", a, 1, int(acc.get("coins", 25)), int(acc.get("xp", 50))))
            if play["party"]:
                self._bump(c, account, "x.party", 1)
                owed = int((int(play["coins"]) + coins) * float(end.get("party_share", .1))) - int(play["bonus"])
                if owed > 0:
                    coins += owed
                    lines.append(("party", "", 1, owed, 0))
                    c.execute("UPDATE plays SET bonus = bonus + ? WHERE account = ? AND run = ?", (owed, account, run))
            bump = {"matches": 1, "time": duration, mode + ".matches": 1, mode + ".time": duration}
            if result in ("win", "loss", "draw"):
                bump[result + "s"] = 1
                bump[mode + "." + result + "s"] = 1
            for k, v in stats.items():
                if k == "longest" or k in LIVE_STATS:
                    continue
                bump[k] = bump.get(k, 0) + v
                bump[mode + "." + k] = bump.get(mode + "." + k, 0) + v
            for k, v in bump.items():
                self._bump(c, account, k, v)
            bests = []
            for k in BEST_KEYS:
                v = stats.get(k, 0)
                if v <= 0:
                    continue
                old = c.execute("SELECT value FROM stats WHERE account = ? AND key = ?", (account, "best." + k)).fetchone()
                if old is None or v > old[0]:
                    self._bump(c, account, "best." + k, v, best=True)
                    bests.append(k)
            before = int(c.execute("SELECT level FROM profiles WHERE account = ?", (account,)).fetchone()[0])
            out = self._settle(c, account, run, play, lines, coins, xp, took)
            c.execute("UPDATE plays SET result = ?, closed = ? WHERE account = ? AND run = ?", (result, now(), account, run))
            total = c.execute("SELECT coins, xp FROM plays WHERE account = ? AND run = ?", (account, run)).fetchone()
            c.execute("INSERT OR IGNORE INTO matches(account, run, mode, result, data, xp, coins, at) "
                      "VALUES(?,?,?,?,?,?,?,?)", (account, run, mode, result,
                                                  json.dumps({"stats": stats, "duration": duration}),
                                                  int(total["xp"]), int(total["coins"]), now()))
        prof = out["profile"]
        return {"xp": int(total["xp"]), "coins": int(total["coins"]), "level_before": before, "level": prof["level"],
                "into": prof["xp"], "need": prof["need"], "total_coins": prof["coins"], "bests": bests,
                "end": out, "rewards": self.rewards_of(account, run)}

    def met(self, account: int, body: dict) -> dict:
        ids = body.get("ids") if isinstance(body.get("ids"), list) else []
        mode = str(body.get("mode", ""))[:12]
        for other in ids[:30]:
            try:
                other = int(other)
            except (TypeError, ValueError):
                continue
            if other == account or not self.db.one("SELECT 1 FROM accounts WHERE id = ?", (other,)):
                continue
            self.db.run("INSERT INTO recent(account, other, at, mode) VALUES(?, ?, ?, ?) ON CONFLICT(account, other) "
                        "DO UPDATE SET at = excluded.at, mode = excluded.mode", (account, other, now(), mode))
        self.db.run("DELETE FROM recent WHERE account = ? AND other NOT IN (SELECT other FROM recent WHERE account = ? "
                    "ORDER BY at DESC LIMIT 40)", (account, account))
        return {"ok": True}

    def save_run(self, account: int, body: dict) -> dict:
        data = body.get("run")
        if data is None:
            self.db.run("DELETE FROM runs WHERE account = ?", (account,))
            return {"ok": True}
        text = json.dumps(data)
        if len(text) > 60_000:
            raise Fail(400, "That save is too large.", "run")
        self.db.run("INSERT INTO runs(account, data, at) VALUES(?, ?, ?) ON CONFLICT(account) DO UPDATE SET "
                    "data = excluded.data, at = excluded.at", (account, text, now()))
        return {"ok": True}

    def load_run(self, account: int) -> dict:
        row = self.db.one("SELECT data, at FROM runs WHERE account = ?", (account,))
        return {"run": None if row is None else json.loads(row["data"]), "at": 0 if row is None else row["at"]}

    # ------------------------------------------------------------------ 0.94: rewards as they are earned
    def in_party(self, account: int) -> bool:
        with self.live.lock:
            pid = self.live.party_of.get(account)
            p = self.live.parties.get(pid) if pid else None
            return p is not None and len(p.get("members", [])) >= 2

    @staticmethod
    def _periodic(c, account: int, period: str, key: str) -> int:
        r = c.execute("SELECT value FROM periodic WHERE account = ? AND period = ? AND key = ?",
                      (account, period, key)).fetchone()
        return 0 if r is None else int(r[0])

    @staticmethod
    def _periodic_add(c, account: int, period: str, key: str, n: int, best=False):
        if best:
            c.execute("INSERT INTO periodic(account, period, key, value) VALUES(?, ?, ?, ?) ON CONFLICT(account, "
                      "period, key) DO UPDATE SET value = MAX(value, excluded.value)", (account, period, key, n))
        else:
            c.execute("INSERT INTO periodic(account, period, key, value) VALUES(?, ?, ?, ?) ON CONFLICT(account, "
                      "period, key) DO UPDATE SET value = value + excluded.value", (account, period, key, n))

    @staticmethod
    def _bump(c, account: int, key: str, n: int, best=False):
        if best:
            c.execute("INSERT INTO stats(account, key, value) VALUES(?, ?, ?) ON CONFLICT(account, key) "
                      "DO UPDATE SET value = MAX(value, excluded.value)", (account, key, int(n)))
        else:
            c.execute("INSERT INTO stats(account, key, value) VALUES(?, ?, ?) ON CONFLICT(account, key) "
                      "DO UPDATE SET value = value + excluded.value", (account, key, int(n)))

    @staticmethod
    def _ledger(c, account: int, run: str, lines: list):
        """Every reward line of a game (or of the account, run ""): what, how many, the coins and experience."""
        t = now()
        for kind, ref, count, coins, xp in lines:
            c.execute("INSERT INTO rewards(account, run, kind, ref, count, coins, xp, at) VALUES(?,?,?,?,?,?,?,?) "
                      "ON CONFLICT(account, run, kind, ref) DO UPDATE SET count = count + excluded.count, "
                      "coins = coins + excluded.coins, xp = xp + excluded.xp, at = excluded.at",
                      (account, run, kind, str(ref), int(count), int(coins), int(xp), t))

    def _grow(self, c, account: int, coins: int, xp: int) -> list:
        """Coins and experience into the profile; every level reached pays its coins and, on the road, an item."""
        prof = c.execute("SELECT level, xp FROM profiles WHERE account = ?", (account,)).fetchone()
        level, have = int(prof["level"]), int(prof["xp"]) + max(0, xp)
        lines = []
        per = int(self.progress.end.get("level_coins", 100))
        while level < MAX_LEVEL and have >= need(level):
            have -= need(level)
            level += 1
            coins += per
            lines.append(("level", str(level), 1, per, 0))
            item = self.progress.road.get(level)
            if item and self.catalog.exists(item):
                c.execute("INSERT OR IGNORE INTO owned(account, item, at, price) VALUES(?, ?, ?, 0)",
                          (account, item, now()))
                lines.append(("item", item, 1, 0, 0))
        if level >= MAX_LEVEL:
            have = min(have, need(level))
        c.execute("UPDATE profiles SET level = ?, xp = ?, coins = coins + ?, updated = ? WHERE account = ?",
                  (level, have, coins, now(), account))
        return lines

    def _achieve(self, c, account: int, run: str) -> list:
        """Whatever the account's numbers now reach unlocks (its coins paid at once)."""
        self.progress.load()
        if not self.progress.ach:
            return []
        got = {r[0] for r in c.execute("SELECT id FROM achieved WHERE account = ?", (account,)).fetchall()}
        if len(got) >= len(self.progress.ach):
            return []
        stats = {r[0]: int(r[1]) for r in c.execute("SELECT key, value FROM stats WHERE account = ?",
                                                    (account,)).fetchall()}
        stats["level"] = int(c.execute("SELECT level FROM profiles WHERE account = ?", (account,)).fetchone()[0])
        stats["owned"] = int(c.execute("SELECT COUNT(*) FROM owned WHERE account = ? AND price > 0",
                                       (account,)).fetchone()[0])
        lines, coins = [], 0
        for a in self.progress.ach:
            if a["id"] in got or stats.get(a["stat"], 0) < int(a["goal"]):
                continue
            c.execute("INSERT OR IGNORE INTO achieved(account, id, at) VALUES(?, ?, ?)", (account, a["id"], now()))
            coins += int(a["coins"])
            lines.append(("achievement", a["id"], 1, int(a["coins"]), 0))
        if coins:
            c.execute("UPDATE profiles SET coins = coins + ? WHERE account = ?", (coins, account))
        return lines

    def _contracts(self, c, account: int) -> list:
        """This day's and this week's contracts (dealt the first time they're asked for, by the account and the day)."""
        self.progress.load()
        out = []
        n = int(self.progress.data.get("contracts_a_period", 3))
        for kind, period, pool in (("daily", "D:" + day_key(), self.progress.daily),
                                   ("weekly", "W:" + week_key(), self.progress.weekly)):
            if not pool:
                continue
            rows = c.execute("SELECT slot, cid, progress, done FROM contracts WHERE account = ? AND period = ? "
                             "ORDER BY slot", (account, period)).fetchall()
            if not rows:
                picks = random.Random("%d:%s" % (account, period)).sample(pool, min(n, len(pool)))
                for i, d in enumerate(picks):
                    c.execute("INSERT OR IGNORE INTO contracts(account, period, slot, cid) VALUES(?, ?, ?, ?)",
                              (account, period, i, d["id"]))
                rows = c.execute("SELECT slot, cid, progress, done FROM contracts WHERE account = ? AND period = ? "
                                 "ORDER BY slot", (account, period)).fetchall()
            for r in rows:
                d = self.progress.contract(r["cid"])
                if d is None:
                    continue
                out.append({"kind": kind, "slot": r["slot"], "id": d["id"], "text": d["text"], "key": d["key"],
                            "goal": d["goal"], "coins": d["coins"], "progress": min(int(r["progress"]), d["goal"]),
                            "done": r["done"] is not None})
        return out

    def _contracts_step(self, c, account: int, took: dict) -> list:
        """What was just done moves this day's and week's contracts on; a finished one pays."""
        lines = []
        for period in ("D:" + day_key(), "W:" + week_key()):
            for r in c.execute("SELECT slot, cid, progress FROM contracts WHERE account = ? AND period = ? AND "
                               "done IS NULL", (account, period)).fetchall():
                d = self.progress.contract(r["cid"])
                if d is None or d["key"] not in took:
                    continue
                v = int(r["progress"]) + int(took[d["key"]])
                done = now() if v >= int(d["goal"]) else None
                c.execute("UPDATE contracts SET progress = ?, done = ? WHERE account = ? AND period = ? AND slot = ?",
                          (v, done, account, period, r["slot"]))
                if done:
                    c.execute("UPDATE profiles SET coins = coins + ? WHERE account = ?", (int(d["coins"]), account))
                    self._bump(c, account, "x.contracts", 1)
                    lines.append(("contract", d["id"], 1, int(d["coins"]), 0))
        return lines

    def _settle(self, c, account: int, run: str, play, lines: list, coins: int, xp: int, took: dict) -> dict:
        """The common end of anything earned: contracts, coins and experience (levels), achievements, the ledger,
        the game's own totals. Returns what the game shows."""
        lines = list(lines)
        lines += self._contracts_step(c, account, took) if took else []
        lines += self._grow(c, account, coins, xp)
        lines += self._achieve(c, account, run)
        self._ledger(c, account, run, lines)
        gained_c = sum(int(l[3]) for l in lines)
        gained_x = sum(int(l[4]) for l in lines)
        if play is not None:
            c.execute("UPDATE plays SET coins = coins + ?, xp = xp + ?, last = ? WHERE account = ? AND run = ?",
                      (gained_c, gained_x, now(), account, run))
        prof = c.execute("SELECT level, xp, coins FROM profiles WHERE account = ?", (account,)).fetchone()
        return {"gained": {"coins": gained_c, "xp": gained_x},
                "lines": [{"kind": l[0], "ref": l[1], "count": l[2], "coins": l[3], "xp": l[4]} for l in lines],
                "profile": {"level": prof["level"], "xp": prof["xp"], "need": need(prof["level"]),
                            "coins": prof["coins"]}}

    def play_start(self, account: int, body: dict) -> dict:
        mode = str(body.get("mode", ""))
        if mode not in MODES:
            raise Fail(400, "Unknown game.", "mode")
        run = str(body.get("run", ""))[:64]
        if not run:
            raise Fail(400, "Bad request.", "run")
        self.limit("play:%d" % account, 60, 3600)
        party = 1 if self.in_party(account) else 0
        self.db.run("INSERT OR IGNORE INTO plays(account, run, mode, started, last, party) VALUES(?, ?, ?, ?, ?, ?)",
                    (account, run, mode, now(), now(), party))
        return {"ok": True, "run": run, "party": bool(party), "previous": self.last_rewards(account, run)}

    def earn(self, account: int, body: dict) -> dict:
        run = str(body.get("run", ""))[:64]
        raw = body.get("counts") if isinstance(body.get("counts"), dict) else {}
        if len(raw) > 48:
            raise Fail(400, "Bad request.", "size")
        self.limit("earn:%d" % account, 90, 60)
        self.progress.load()
        with self.db.tx() as c:
            play = c.execute("SELECT * FROM plays WHERE account = ? AND run = ?", (account, run)).fetchone()
            if play is None or play["closed"] is not None or now() - float(play["started"]) > PLAY_HOURS * 3600:
                raise Fail(409, "That game isn't open.", "closed")
            counts = json.loads(play["counts"] or "{}")
            minutes = max(0.0, (now() - float(play["started"])) / 60.0)
            mode = play["mode"]
            took, lines, coins, xp = {}, [], 0, 0
            for key, n in raw.items():
                key = str(key)
                try:
                    n = int(n)
                except (TypeError, ValueError):
                    continue
                rule = self.progress.rule(key)
                if n <= 0 or rule is None:
                    continue
                had = int(counts.get(key, 0))
                n = min(n, max(0, int(float(rule["per_min"]) * minutes + float(rule["burst"])) - had))
                if n <= 0:
                    continue
                counts[key] = had + n
                took[key] = n
                if rule.get("scale") == "run_count":
                    cc = sum(int(rule["coins"]) * (had + i + 1) for i in range(n))
                else:
                    cc = int(rule["coins"]) * n
                xx = int(rule["xp"]) * n
                coins += cc
                xp += xx
                lines.append(("event", key, n, cc, xx))
                stat = str(rule.get("stat", key))
                self._bump(c, account, stat, n)
                self._bump(c, account, mode + "." + stat, n)
                if stat in WEEK_BOARD:
                    self._periodic_add(c, account, "W:" + week_key(), stat, n)
            if "night" in took:
                self._bump(c, account, "best.nights", counts["night"], best=True)
                self._bump(c, account, mode + ".best.nights", counts["night"], best=True)
                self._periodic_add(c, account, "W:" + week_key(), "best.nights", counts["night"], best=True)
            # Played in a party: a share more of what the game earns, as it earns it.
            bonus = 0
            if play["party"]:
                owed = int((int(play["coins"]) + coins) * float(self.progress.end.get("party_share", .1))) - int(play["bonus"])
                if owed > 0:
                    bonus = owed
                    coins += owed
                    lines.append(("party", "", 1, owed, 0))
            c.execute("UPDATE plays SET counts = ?, bonus = bonus + ? WHERE account = ? AND run = ?",
                      (json.dumps(counts), bonus, account, run))
            out = self._settle(c, account, run, play, lines, coins, xp, took)
        out["took"] = took
        return out

    def rewards_of(self, account: int, run: str) -> dict:
        play = self.db.one("SELECT * FROM plays WHERE account = ? AND run = ?", (account, run))
        if play is None:
            return {}
        lines = [{"kind": r["kind"], "ref": r["ref"], "count": r["count"], "coins": r["coins"], "xp": r["xp"]}
                 for r in self.db.all("SELECT kind, ref, count, coins, xp FROM rewards WHERE account = ? AND run = ? "
                                      "ORDER BY at", (account, run))]
        prof = self.db.one("SELECT level, xp, coins FROM profiles WHERE account = ?", (account,))
        return {"run": run, "mode": play["mode"], "result": play["result"], "started": play["started"],
                "closed": play["closed"], "coins": sum(l["coins"] for l in lines), "xp": sum(l["xp"] for l in lines),
                "lines": lines, "balance": prof["coins"], "level": prof["level"], "into": prof["xp"],
                "need": need(prof["level"])}

    def last_rewards(self, account: int, skip: str = "") -> dict:
        row = self.db.one("SELECT run FROM plays WHERE account = ? AND run != ? ORDER BY last DESC LIMIT 1",
                          (account, skip))
        return {} if row is None else self.rewards_of(account, row["run"])

    def reroll(self, account: int, body: dict) -> dict:
        kind = "weekly" if str(body.get("kind", "")) == "weekly" else "daily"
        slot = int(body.get("slot", 0))
        period = ("W:" + week_key()) if kind == "weekly" else ("D:" + day_key())
        pool = self.progress.weekly if kind == "weekly" else self.progress.daily
        with self.db.tx() as c:
            self._contracts(c, account)
            day = "D:" + day_key()
            if self._periodic(c, account, day, "rerolls") >= int(self.progress.data.get("rerolls_a_day", 1)):
                raise Fail(429, "You've changed a contract today already.", "rerolls")
            row = c.execute("SELECT cid, done FROM contracts WHERE account = ? AND period = ? AND slot = ?",
                            (account, period, slot)).fetchone()
            if row is None:
                raise Fail(404, "No such contract.", "missing")
            if row["done"] is not None:
                raise Fail(409, "That one is finished.", "done")
            have = {r[0] for r in c.execute("SELECT cid FROM contracts WHERE account = ? AND period = ?",
                                            (account, period)).fetchall()}
            choices = [d for d in pool if d["id"] not in have]
            if not choices:
                raise Fail(409, "Nothing else to change it for.", "none")
            pick = random.choice(choices)
            c.execute("UPDATE contracts SET cid = ?, progress = 0 WHERE account = ? AND period = ? AND slot = ?",
                      (pick["id"], account, period, slot))
            self._periodic_add(c, account, day, "rerolls", 1)
            out = self._contracts(c, account)
        return {"contracts": out, "rerolls": 0}

    def set_title(self, account: int, body: dict) -> dict:
        t = str(body.get("title", ""))[:40]
        if t:
            a = self.progress.ach_by.get(t)
            if a is None or not a.get("title") or self.db.one("SELECT 1 FROM achieved WHERE account = ? AND id = ?",
                                                              (account, t)) is None:
                raise Fail(400, "That title isn't yours yet.", "title")
        self.db.run("UPDATE profiles SET title = ?, updated = ? WHERE account = ?", (t, now(), account))
        return {"title": t}

    def leaderboard(self, account: int, board: str, period: str, scope: str) -> dict:
        self.progress.load()
        b = self.progress.boards.get(board)
        if b is None:
            raise Fail(404, "No such board.", "missing")
        stat = b["stat"]
        if board == "level":
            period = "all"
        period = "week" if period == "week" else "all"
        ids = None
        if scope == "friends":
            ids = set(self.friends_of(account)) | {account}
        if period == "week":
            sql = ("SELECT x.account AS account, x.value AS value FROM periodic x JOIN accounts a ON a.id = x.account "
                   "WHERE a.banned = 0 AND x.period = ? AND x.key = ? AND x.value > 0")
            args = ["W:" + week_key(), stat]
        elif stat == "level":
            sql = ("SELECT p.account AS account, p.level AS value FROM profiles p JOIN accounts a ON a.id = p.account "
                   "WHERE a.banned = 0 AND p.level > 0")
            args = []
        else:
            sql = ("SELECT x.account AS account, x.value AS value FROM stats x JOIN accounts a ON a.id = x.account "
                   "WHERE a.banned = 0 AND x.key = ? AND x.value > 0")
            args = [stat]
        if ids is not None:
            sql += " AND account IN (%s)" % ",".join("?" * len(ids))
            args += sorted(ids)
        rows = self.db.all(sql + " ORDER BY value DESC, account LIMIT 50", args)
        mine = 0
        for r in self.db.all(sql + " AND account = ?", args + [account]):
            mine = int(r["value"])
        rank = 0
        if mine > 0:
            rank = 1 + int(self.db.one("SELECT COUNT(*) FROM (%s AND value > ?)" % sql, args + [mine])[0])
        out = []
        for i, r in enumerate(rows):
            p = self.public(int(r["account"]))
            out.append({"rank": i + 1, "id": int(r["account"]), "name": p.get("name", "?"), "level": p.get("level", 0),
                        "picture": p.get("picture", 0), "title": p.get("title", ""), "frame": p.get("look", {}).get("frame", ""),
                        "value": int(r["value"])})
        return {"board": board, "period": period, "scope": scope, "rows": out, "me": {"rank": rank, "value": mine},
                "week": week_key()}

    # ------------------------------------------------------------------ store
    def store(self, account: int) -> dict:
        self.catalog.load()
        coins = self.db.one("SELECT coins FROM profiles WHERE account = ?", (account,))[0]
        return {"coins": coins, "owned": self.owned_of(account), "items": list(self.catalog.items.values())}

    def buy(self, account: int, body: dict) -> dict:
        item = str(body.get("item", ""))
        price = self.catalog.price(item)
        if price < 0:
            raise Fail(404, "That isn't in the store.", "missing")
        if price == 0:
            raise Fail(400, "That one is free: it's already yours.", "free")
        with self.db.tx() as c:
            if c.execute("SELECT 1 FROM owned WHERE account = ? AND item = ?", (account, item)).fetchone():
                raise Fail(409, "You already own that.", "owned")
            coins = c.execute("SELECT coins FROM profiles WHERE account = ?", (account,)).fetchone()[0]
            if coins < price:
                raise Fail(402, "Not enough coins yet.", "coins")
            c.execute("UPDATE profiles SET coins = coins - ? WHERE account = ?", (price, account))
            c.execute("INSERT INTO owned(account, item, at, price) VALUES(?, ?, ?, ?)", (account, item, now(), price))
            fresh = self._achieve(c, account, "")
            if fresh:
                self._ledger(c, account, "", fresh)
            left = c.execute("SELECT coins FROM profiles WHERE account = ?", (account,)).fetchone()[0]
        return {"coins": left, "owned": self.owned_of(account), "item": item,
                "unlocked": [line[1] for line in fresh]}

    # ------------------------------------------------------------------ friends
    def friends_of(self, account: int) -> list:
        return [r[0] for r in self.db.all("SELECT b FROM friends WHERE a = ? AND state = 'friends'", (account,))]

    def tell_friends(self, account: int, event: dict):
        e = dict(event)
        e["who"] = account
        targets = set(self.friends_of(account))
        pid = self.live.party_of.get(account)
        if pid and pid in self.live.parties:
            targets.update(self.live.parties[pid]["members"])
        targets.discard(account)
        for f in targets:
            self.live.push(f, e)

    def social(self, account: int) -> dict:
        friends = sorted((self.public(f) for f in self.friends_of(account)),
                         key=lambda p: (not p.get("online"), p.get("name", "").lower()))
        asked = [self.public(r[0]) for r in self.db.all("SELECT a FROM friends WHERE b = ? AND state = 'pending'",
                                                        (account,))]
        sent = [self.public(r[0]) for r in self.db.all("SELECT b FROM friends WHERE a = ? AND state = 'pending'",
                                                       (account,))]
        recent = []
        fset = set(self.friends_of(account))
        for r in self.db.all("SELECT other, at, mode FROM recent WHERE account = ? ORDER BY at DESC LIMIT 20",
                             (account,)):
            p = self.public(r["other"])
            if p:
                p["met"] = r["at"]
                p["mode"] = r["mode"]
                p["friend"] = r["other"] in fset
                recent.append(p)
        return {"friends": [f for f in friends if f], "requests": [a for a in asked if a],
                "sent": [s for s in sent if s], "recent": recent, "party": self.party_view(account)}

    def friend_add(self, account: int, body: dict) -> dict:
        other = self.find(body)
        if other == account:
            raise Fail(400, "That's you.", "self")
        if self.db.one("SELECT 1 FROM friends WHERE a = ? AND b = ? AND state = 'friends'", (account, other)):
            return self.social(account)
        if self.db.one("SELECT 1 FROM friends WHERE a = ? AND b = ? AND state = 'pending'", (other, account)):
            return self.friend_accept(account, {"id": other})
        self.limit("friend:%d" % account, 40, 3600)
        self.db.run("INSERT OR REPLACE INTO friends(a, b, state, at) VALUES(?, ?, 'pending', ?)",
                    (account, other, now()))
        self.live.push(other, {"t": "friend_request", "from": self.public(account)})
        return self.social(account)

    def friend_accept(self, account: int, body: dict) -> dict:
        other = self.find(body)
        if not self.db.one("SELECT 1 FROM friends WHERE a = ? AND b = ? AND state = 'pending'", (other, account)):
            raise Fail(404, "No request from that player.", "missing")
        with self.db.tx() as c:
            c.execute("INSERT OR REPLACE INTO friends(a, b, state, at) VALUES(?, ?, 'friends', ?)",
                      (account, other, now()))
            c.execute("INSERT OR REPLACE INTO friends(a, b, state, at) VALUES(?, ?, 'friends', ?)",
                      (other, account, now()))
        self.live.push(other, {"t": "friend_added", "from": self.public(account)})
        return self.social(account)

    def friend_remove(self, account: int, body: dict) -> dict:
        other = self.find(body)
        self.db.run("DELETE FROM friends WHERE (a = ? AND b = ?) OR (a = ? AND b = ?)", (account, other, other, account))
        self.live.push(other, {"t": "friend_removed", "who": account})
        return self.social(account)

    def find(self, body: dict) -> int:
        if "id" in body:
            try:
                other = int(body["id"])
            except (TypeError, ValueError):
                raise Fail(400, "No such player.", "missing")
            if self.db.one("SELECT 1 FROM accounts WHERE id = ?", (other,)):
                return other
            raise Fail(404, "No such player.", "missing")
        name = str(body.get("name", "")).strip()
        row = self.db.one("SELECT id FROM accounts WHERE username = ?", (name,)) or \
            self.db.one("SELECT account FROM profiles WHERE name = ? COLLATE NOCASE", (name,))
        if row is None:
            raise Fail(404, "No player by that name.", "missing")
        return int(row[0])

    # ------------------------------------------------------------------ parties
    def party_view(self, account: int):
        pid = self.live.party_of.get(account)
        p = self.live.parties.get(pid) if pid else None
        if p is None:
            return None
        return {"id": p["id"], "leader": p["leader"], "members": [self.public(m) for m in p["members"]]}

    def party_changed(self, pid: str):
        p = self.live.parties.get(pid)
        if p is None:
            return
        for m in p["members"]:
            self.live.push(m, {"t": "party", "party": self.party_view(m)})

    def party_invite(self, account: int, body: dict) -> dict:
        other = self.find(body)
        if other == account:
            raise Fail(400, "That's you.", "self")
        with self.live.lock:
            pid = self.live.party_of.get(account)
            if pid is None or pid not in self.live.parties:
                pid = secrets.token_hex(6)
                self.live.parties[pid] = {"id": pid, "leader": account, "members": [account], "invited": {}}
                self.live.party_of[account] = pid
            p = self.live.parties[pid]
            if len(p["members"]) >= PARTY_MAX:
                raise Fail(400, "The party is full.", "full")
            if other in p["members"]:
                return {"party": self.party_view(account)}
            p["invited"][other] = now()
        self.limit("pinv:%d" % account, 60, 600)
        self.live.push(other, {"t": "party_invite", "party": pid, "from": self.public(account),
                               "size": len(p["members"])})
        self.party_changed(pid)
        return {"party": self.party_view(account)}

    def party_join(self, account: int, body: dict) -> dict:
        pid = str(body.get("party", ""))
        with self.live.lock:
            p = self.live.parties.get(pid)
            if p is None:
                raise Fail(404, "That party has broken up.", "missing")
            asked = p["invited"].get(account)
            if asked is None or now() - asked > 600:
                raise Fail(403, "That invite has run out.", "expired")
            if len(p["members"]) >= PARTY_MAX:
                raise Fail(400, "The party is full.", "full")
            self.party_leave(account, quiet=True)
            p["invited"].pop(account, None)
            p["members"].append(account)
            self.live.party_of[account] = pid
        self.party_changed(pid)
        room = self.live.room_of.get(p["leader"])
        return {"party": self.party_view(account), "room": self.room_view(room, account) if room else None}

    def party_leave(self, account: int, quiet=False) -> dict:
        with self.live.lock:
            pid = self.live.party_of.pop(account, None)
            p = self.live.parties.get(pid) if pid else None
            if p is not None:
                if account in p["members"]:
                    p["members"].remove(account)
                if not p["members"] or (len(p["members"]) == 1 and not p["invited"]):
                    for m in p["members"]:
                        self.live.party_of.pop(m, None)
                        self.live.push(m, {"t": "party", "party": None})
                    self.live.parties.pop(pid, None)
                    p = None
                elif p["leader"] == account:
                    p["leader"] = p["members"][0]
        if p is not None:
            self.party_changed(pid)
        if not quiet:
            self.live.push(account, {"t": "party", "party": None})
        return {"party": None}

    def party_kick(self, account: int, body: dict) -> dict:
        other = self.find(body)
        with self.live.lock:
            pid = self.live.party_of.get(account)
            p = self.live.parties.get(pid) if pid else None
            if p is None or p["leader"] != account:
                raise Fail(403, "Only the party leader can do that.", "leader")
            if other not in p["members"] or other == account:
                raise Fail(404, "Not in your party.", "missing")
        self.party_leave(other)
        return {"party": self.party_view(account)}

    def party_lead(self, account: int, body: dict) -> dict:
        other = self.find(body)
        with self.live.lock:
            pid = self.live.party_of.get(account)
            p = self.live.parties.get(pid) if pid else None
            if p is None or p["leader"] != account or other not in p["members"]:
                raise Fail(403, "Only the party leader can do that.", "leader")
            p["leader"] = other
        self.party_changed(pid)
        return {"party": self.party_view(account)}

    def party_room(self, account: int, body: dict) -> dict:
        """The leader tells the party where to go (the room they host or joined)."""
        code = str(body.get("code", "")).upper()
        room = self.live.rooms.get(code)
        if room is None:
            raise Fail(404, "That room has closed.", "missing")
        pid = self.live.party_of.get(account)
        p = self.live.parties.get(pid) if pid else None
        if p is None or p["leader"] != account:
            raise Fail(403, "Only the party leader can do that.", "leader")
        for m in p["members"]:
            if m != account:
                self.live.push(m, {"t": "party_room", "room": self.room_view(code, m), "from": self.public(account)})
        return {"ok": True}

    # ------------------------------------------------------------------ rooms
    def new_code(self) -> str:
        while True:
            code = "".join(secrets.choice(CODE_CHARS) for _ in range(6))
            if code not in self.live.rooms:
                return code

    def room_view(self, code, viewer=None):
        r = self.live.rooms.get(code) if code else None
        if r is None:
            return None
        out = {k: r[k] for k in ("code", "host", "name", "kind", "title", "max", "p", "b", "st", "version", "privacy",
                                 "dropin", "listing", "level")}
        out["picture"] = r.get("picture", 0)
        return out

    def room_open(self, account: int, body: dict) -> dict:
        prof = self.db.one("SELECT name, level, picture_ver FROM profiles WHERE account = ?", (account,))
        with self.live.lock:
            code = self.live.room_of.get(account)
            if code is None or code not in self.live.rooms:
                code = self.new_code()
            r = self.live.rooms.get(code) or {"code": code, "host": account, "made": now()}
            r.update({"name": prof["name"], "level": prof["level"], "picture": prof["picture_ver"], "at": now()})
            self.apply_room(r, body)
            self.live.rooms[code] = r
            self.live.room_of[account] = code
        self.live.touch(account, state="hosting", kind=r["kind"], room=code)
        self.tell_friends(account, {"t": "presence"})
        return {"room": self.room_view(code)}

    @staticmethod
    def apply_room(r: dict, body: dict):
        kind = str(body.get("kind", r.get("kind", "mission")))
        r["kind"] = kind if kind in MODES else "mission"
        r["title"] = str(body.get("title", r.get("title", "")))[:60]
        for k, lo, hi, d in (("max", 1, 24, 5), ("p", 0, 24, 1), ("b", 0, 24, 0)):
            try:
                r[k] = max(lo, min(int(body.get(k, r.get(k, d))), hi))
            except (TypeError, ValueError):
                r[k] = r.get(k, d)
        st = str(body.get("st", r.get("st", "lobby")))
        r["st"] = st if st in ("lobby", "playing") else "lobby"
        r["version"] = str(body.get("version", r.get("version", "")))[:20]
        pv = str(body.get("privacy", r.get("privacy", "public")))
        r["privacy"] = pv if pv in ("public", "friends", "invite") else "public"
        r["dropin"] = bool(body.get("dropin", r.get("dropin", True)))
        listing = body.get("listing", r.get("listing", {}))
        r["listing"] = listing if isinstance(listing, dict) and len(json.dumps(listing)) < 4000 else {}
        members = body.get("members", r.get("members", []))
        r["members"] = [int(m) for m in members if isinstance(m, int)][:24] if isinstance(members, list) else []

    def room_update(self, account: int, body: dict) -> dict:
        code = str(body.get("code", "")).upper()
        with self.live.lock:
            r = self.live.rooms.get(code)
            if r is None or r["host"] != account:
                return self.room_open(account, body)
            self.apply_room(r, body)
            r["at"] = now()
        self.live.touch(account, state="playing" if r["st"] == "playing" else "hosting", kind=r["kind"], room=code)
        return {"room": self.room_view(code)}

    def room_close(self, account: int, body: dict) -> dict:
        with self.live.lock:
            code = self.live.room_of.get(account)
            if code:
                self.live.close_room(code)
        self.live.touch(account, state="menu", kind="", room="")
        self.tell_friends(account, {"t": "presence"})
        return {"ok": True}

    def room_get(self, account: int, code: str) -> dict:
        self.live.sweep()
        code = code.upper().replace("-", "").strip()
        r = self.room_view(code, account)
        if r is None:
            raise Fail(404, "No open room with that code.", "missing")
        return {"room": r}

    def visible(self, r: dict, account: int, friends: set) -> bool:
        if r["privacy"] == "public":
            return True
        if r["privacy"] == "friends":
            return r["host"] in friends
        return False

    def rooms(self, account: int, kind: str) -> dict:
        self.live.sweep()
        friends = set(self.friends_of(account))
        out = []
        with self.live.lock:
            for code, r in self.live.rooms.items():
                if kind and r["kind"] != kind:
                    continue
                if r["host"] == account or not self.visible(r, account, friends):
                    continue
                v = self.room_view(code)
                v["friend"] = r["host"] in friends
                out.append(v)
        out.sort(key=lambda v: (not v["friend"], v["st"] != "lobby", -v["p"]))
        return {"rooms": out[:80]}

    def quickplay(self, account: int, body: dict) -> dict:
        """The best open room of that game: same version, public, a place free; rooms that are filling first."""
        self.live.sweep()
        kind = str(body.get("kind", "mission"))
        version = str(body.get("version", ""))
        skip = set(str(c) for c in body.get("skip", []) if isinstance(c, str)) if isinstance(body.get("skip"), list) \
            else set()
        best, score = None, None
        with self.live.lock:
            for code, r in self.live.rooms.items():
                if r["kind"] != kind or r["privacy"] != "public" or r["host"] == account or code in skip:
                    continue
                if version and r["version"] != version:
                    continue
                if r["p"] >= r["max"]:
                    continue
                if r["st"] == "playing" and not r["dropin"]:
                    continue
                s = (0 if r["st"] == "lobby" else 1, -r["p"], -r["at"])
                if score is None or s < score:
                    best, score = code, s
        return {"room": self.room_view(best) if best else None}

    def invite(self, account: int, body: dict) -> dict:
        other = self.find(body)
        code = str(body.get("code", "")).upper()
        if code not in self.live.rooms:
            raise Fail(404, "Your room has closed.", "missing")
        self.limit("rinv:%d" % account, 60, 600)
        self.live.push(other, {"t": "room_invite", "room": self.room_view(code, other), "from": self.public(account)})
        return {"ok": True}

    def presence(self, account: int, body: dict) -> dict:
        fields = {}
        for k in ("state", "kind", "detail", "room"):
            if k in body:
                fields[k] = str(body[k])[:60]
        if self.live.touch(account, **fields):
            self.tell_friends(account, {"t": "presence"})
        return {"ok": True}

    def events(self, account: int, after: int, wait: float) -> dict:
        if self.live.touch(account):
            self.tell_friends(account, {"t": "presence"})
        got, seq = self.live.wait(account, after, wait)
        return {"events": got, "seq": seq if not got else max(e["seq"] for e in got)}

    def health(self) -> dict:
        n = sum(1 for a in list(self.live.presence) if self.live.online(a))
        return {"ok": True, "server": VERSION, "online": n, "rooms": len(self.live.rooms),
                "achievements": len(self.progress.ach)}


# ---------------------------------------------------------------------------------------------------------- HTTP

class Handler(BaseHTTPRequestHandler):
    server_version = "SleepAccounts"
    sys_version = ""
    protocol_version = "HTTP/1.1"
    service: Service = None
    trust_proxy = True

    def log_message(self, fmt, *args):   # quiet: only errors are printed
        pass

    def ip(self) -> str:
        peer = self.client_address[0]
        fwd = self.headers.get("X-Forwarded-For", "")
        if fwd and self.trust_proxy and peer in ("127.0.0.1", "::1"):
            return fwd.split(",")[-1].strip()
        return peer

    def send(self, status: int, data, kind="application/json", cache="no-store"):
        body = data if isinstance(data, (bytes, bytearray)) else json.dumps(data, separators=(",", ":")).encode()
        self.send_response(status)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", cache)
        self.end_headers()
        self.wfile.write(body)

    def body(self) -> bytes:
        n = int(self.headers.get("Content-Length", "0") or 0)
        if n > MAX_BODY:
            raise Fail(413, "Too large.", "size")
        return self.rfile.read(n) if n > 0 else b""

    def token(self) -> str:
        auth = self.headers.get("Authorization", "")
        return auth[7:].strip() if auth.startswith("Bearer ") else ""

    def do_GET(self):
        self.route("GET")

    def do_POST(self):
        self.route("POST")

    def route(self, method: str):
        try:
            url = urlparse(self.path)
            path = url.path
            if path.startswith(API):
                path = path[len(API):]
            q = parse_qs(url.query)
            s = self.service
            if method == "GET":
                if path == "/health":
                    return self.send(200, s.health())
                if path.startswith("/picture/"):
                    try:
                        data = s.picture(int(path.rsplit("/", 1)[1]))
                    except ValueError:
                        data = None
                    if data is None:
                        return self.send(404, {"error": "No picture.", "code": "missing"})
                    return self.send(200, data, "image/png", "public, max-age=604800")
                if path == "/store/catalog":
                    s.catalog.load()
                    return self.send(200, {"items": list(s.catalog.items.values())})
                account = s.account_of(self.token())
                if path == "/me":
                    s.live.touch(account)
                    return self.send(200, s.me(account))
                if path == "/events":
                    after = int((q.get("after") or ["0"])[0] or 0)
                    wait = max(0.0, min(float((q.get("wait") or [str(EVENT_WAIT)])[0]), EVENT_WAIT))
                    return self.send(200, s.events(account, after, wait))
                if path == "/social":
                    return self.send(200, s.social(account))
                if path == "/store":
                    return self.send(200, s.store(account))
                if path == "/players":
                    ids = [i for i in (q.get("ids") or [""])[0].split(",") if i]
                    return self.send(200, {"players": s.players(ids)})
                if path.startswith("/player/"):
                    return self.send(200, s.player(int(path.rsplit("/", 1)[1])))
                if path == "/search":
                    return self.send(200, {"players": s.search(account, (q.get("name") or [""])[0])})
                if path == "/rooms":
                    return self.send(200, s.rooms(account, (q.get("kind") or [""])[0]))
                if path.startswith("/rooms/"):
                    return self.send(200, s.room_get(account, path.rsplit("/", 1)[1]))
                if path == "/run":
                    return self.send(200, s.load_run(account))
                if path == "/rewards":
                    run = (q.get("run") or [""])[0]
                    return self.send(200, s.rewards_of(account, run) if run else s.last_rewards(account))
                if path == "/leaderboard":
                    return self.send(200, s.leaderboard(account, (q.get("board") or ["kills"])[0],
                                                        (q.get("period") or ["all"])[0], (q.get("scope") or ["all"])[0]))
                raise Fail(404, "Not here.", "missing")
            raw = self.body()
            if path == "/picture":
                account = s.account_of(self.token())
                return self.send(200, s.set_picture(account, raw))
            try:
                body = json.loads(raw.decode("utf-8")) if raw else {}
            except ValueError:
                raise Fail(400, "Bad request.", "json")
            if not isinstance(body, dict):
                raise Fail(400, "Bad request.", "json")
            if path == "/register":
                return self.send(200, s.register(body, self.ip()))
            if path == "/login":
                return self.send(200, s.login(body, self.ip()))
            if path == "/logout":
                return self.send(200, s.logout(self.token()))
            account = s.account_of(self.token())
            routes = {
                "/password": s.password, "/delete": s.delete, "/profile": s.set_profile, "/match": s.match,
                "/met": s.met, "/run": s.save_run, "/import": s.import_career, "/store/buy": s.buy,
                "/friends/add": s.friend_add, "/friends/accept": s.friend_accept, "/friends/remove": s.friend_remove,
                "/party/invite": s.party_invite, "/party/join": s.party_join, "/party/kick": s.party_kick,
                "/party/lead": s.party_lead, "/party/room": s.party_room, "/rooms/open": s.room_open,
                "/rooms/update": s.room_update, "/rooms/close": s.room_close, "/quickplay": s.quickplay,
                "/invite": s.invite, "/presence": s.presence,
                "/play/start": s.play_start, "/earn": s.earn, "/contracts/reroll": s.reroll, "/title": s.set_title,
            }
            if path == "/party/leave":
                return self.send(200, s.party_leave(account))
            fn = routes.get(path)
            if fn is None:
                raise Fail(404, "Not here.", "missing")
            return self.send(200, fn(account, body))
        except Fail as f:
            if f.code == "size":
                self.close_connection = True
            return self.send(f.status, {"error": f.message, "code": f.code})
        except (ValueError, KeyError, TypeError) as e:
            print("bad request %s: %r" % (self.path, e), file=sys.stderr, flush=True)
            return self.send(400, {"error": "Bad request.", "code": "bad"})
        except (BrokenPipeError, ConnectionResetError):
            return None
        except Exception as e:   # never take the service down for one request
            print("error %s: %r" % (self.path, e), file=sys.stderr, flush=True)
            try:
                return self.send(500, {"error": "Something went wrong on the server.", "code": "server"})
            except OSError:
                return None


class Server(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = True
    request_queue_size = 128

    def handle_error(self, request, client_address):
        # A game that closes its waiting call (sign-out, quitting) drops the socket: not worth a traceback.
        err = sys.exc_info()[1]
        if isinstance(err, (ConnectionResetError, ConnectionAbortedError, BrokenPipeError, TimeoutError)):
            return
        super().handle_error(request, client_address)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--host", default="127.0.0.1")
    ap.add_argument("--port", type=int, default=8481)
    ap.add_argument("--db", default="accounts.db")
    ap.add_argument("--catalog", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), "catalog.json"))
    ap.add_argument("--progress", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), "progress.json"))
    ap.add_argument("--backups", default="")
    ap.add_argument("--no-proxy", action="store_true", help="do not trust X-Forwarded-For (no Caddy in front)")
    a = ap.parse_args()
    db = Db(a.db)
    Handler.service = Service(db, Catalog(a.catalog), Progress(a.progress))
    Handler.trust_proxy = not a.no_proxy
    srv = Server((a.host, a.port), Handler)

    def chores():
        last_backup = 0.0
        while True:
            time.sleep(20)
            try:
                Handler.service.live.sweep()
                if a.backups and now() - last_backup > 6 * 3600:
                    last_backup = now()
                    db.backup(a.backups)
            except Exception as e:
                print("chores: %r" % e, file=sys.stderr, flush=True)

    threading.Thread(target=chores, daemon=True).start()
    print("sleep accounts %s on %s:%d (db %s)" % (VERSION, a.host, a.port, a.db), flush=True)
    try:
        srv.serve_forever(poll_interval=0.5)
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
