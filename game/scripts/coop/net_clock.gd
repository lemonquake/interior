class_name NetClock
## 0.94: the host's clock as this game hears it, for drawing what the host moves (the squad, the infected) a little
## behind its newest word on them, between the two samples either side (figure.gd `follow` with a time): packets that
## come unevenly (Wi-Fi, a phone, the relay) no longer show as jerks and overshoots.
##
## Each snapshot carries the host's physics frame. `offset` is how far this game's clock runs ahead of the host's as
## heard: the quickest packet sets it at once, slower ones only nudge it up (so a lag spike doesn't pull everything
## back), and a jump of more than a second (a new game, a new host) starts it again. The host draws the players' own
## updates by when they came in (offset 0).

## How far behind the newest sample things are drawn: two snapshots' worth at 20 a second.
const DELAY := .1

static var offset := 0.0
static var ok := false

static func now() -> float: return Time.get_ticks_msec() / 1000.0

## A snapshot from the host stamped `host_t` (its seconds) has just come in.
static func heard(host_t: float) -> void:
	var off := now() - host_t
	if not ok or absf(off - offset) > 1.0:
		offset = off
		ok = true
	elif off < offset: offset = off
	else: offset += (off - offset) * .01

## The host's game: its own clock (what the players send is stamped as it comes in).
static func as_host() -> void:
	offset = 0.0
	ok = true

static func reset() -> void:
	ok = false
	offset = 0.0

## The moment (on the host's clock) drawn now.
static func render_t() -> float: return now() - offset - DELAY

## A host physics frame number in the host's seconds.
static func frame_t(frame: int) -> float: return float(frame) / float(Engine.physics_ticks_per_second)
