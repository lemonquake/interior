extends RefCounted
## 0.88: the player's career, kept on this computer across games (user://career.cfg): experience and rank, and what they
## have done in each mode. The rank goes with their name in the room and on the boards; every fifth rank adds to what
## they start a Survive the Night with (PERKS_AT). Squad games only; nothing of it goes anywhere but the rank.

## (Tests write theirs elsewhere: SLEEP_CAREER.)
static var PATH: String = OS.get_environment("SLEEP_CAREER") if OS.get_environment("SLEEP_CAREER") != "" else ("user://career.cfg" if not "--script" in OS.get_cmdline_args() else "user://career_test.cfg")
const MAX_RANK := 50
## What a rank adds to a Survive the Night's start: [rank, piece or thing, how many].
const PERKS_AT := [[5, "palisade", 2], [10, "kit", 1], [15, "stone", 2], [20, "grenade", 2], [25, "sentry", 1], [30, "iron", 2], [35, "floodlight", 1], [40, "reroll", 1], [45, "sentry", 1], [50, "salvage", 100]]
static var _cfg: ConfigFile
static var _dirty := false

static func cfg() -> ConfigFile:
	if _cfg == null:
		_cfg = ConfigFile.new()
		_cfg.load(PATH)
	return _cfg

static func stat(key: String) -> int: return int(cfg().get_value("career", key, 0))

static func add(key: String, n: int) -> void:
	if n == 0: return
	cfg().set_value("career", key, stat(key) + n)
	_dirty = true

static func best(key: String, v: int) -> bool:
	if v <= stat(key): return false
	cfg().set_value("career", key, v)
	_dirty = true
	return true

static func save() -> void:
	if not _dirty: return
	_dirty = false
	cfg().save(PATH)

## What it takes from rank r to the next.
static func need(r: int) -> int: return 400 + r * 160

static func rank() -> int: return clampi(stat("rank"), 0, MAX_RANK)
static func into() -> int: return stat("xp")

## Experience earned: [the rank before, the rank now].
static func earn(n: int) -> Array:
	var was := rank()
	var r := was
	var xp := into() + maxi(n, 0)
	while r < MAX_RANK and xp >= need(r):
		xp -= need(r)
		r += 1
	cfg().set_value("career", "rank", r)
	cfg().set_value("career", "xp", xp)
	_dirty = true
	add("xp_all", maxi(n, 0))
	save()
	return [was, r]

## What this rank starts a night with: [[thing, how many], ...].
static func start_gifts(r: int) -> Array:
	var out: Array = []
	for p: Array in PERKS_AT:
		if r >= int(p[0]): out.append([p[1], p[2]])
	return out

## The next thing a rank gives: [rank, thing, how many], [] past the last.
static func next_gift() -> Array:
	for p: Array in PERKS_AT:
		if rank() < int(p[0]): return p
	return []
