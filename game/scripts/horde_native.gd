extends RefCounted
## 1.00: the infected's per-step work in native code (native/horde, game/bin/horde.gdextension), where it is built (the
## Windows game). Each piece is a line-for-line port of the GDScript beside which it is called and gives the same answer
## from the same input (tests/native_same.gd checks it); the GDScript stays and runs wherever the library is not there
## (the Android APK), with `--no-native`, and while `native` is set to null (tests/survive_perf.gd `--ab=native`).
## What it does: the way-search (zombie_nav.gd `_search`), the way in through the base (build.gd `field_start`,
## `field_step`, `edge_cost`) and the lamps' lure (defences.gd `lure_near`). The infected's chase (figure.gd `chase`)
## stays GDScript: its work is reads of the figure's own members, which cost the same across the native boundary.

## The native object, or null: the GDScript way.
static var native = _make()
## (The one made at start, whether or not it is switched on now.)
static var made = native

static func _make():
	if "--no-native" in OS.get_cmdline_user_args() or not ClassDB.class_exists("HordeNative"): return null
	return ClassDB.instantiate("HordeNative")

## (tests) Switched on (the native object made at start) or off (the GDScript).
static func use(on: bool) -> void:
	native = made if on else null

## 1.01: blood's drops (native/horde/src/gore.cpp, scripts/blood.gd `_launch` and the flight in `_process`), or null:
## the GDScript way. Each blood system takes its own GoreNative when it is set up (it keeps the drops it has in the air).
static var gore_on := _gore_on()

static func _gore_on() -> bool:
	return not ("--no-native" in OS.get_cmdline_user_args()) and ClassDB.class_exists("GoreNative")

## A new GoreNative (one per blood system), or null.
static func gore():
	return ClassDB.instantiate("GoreNative") if gore_on else null
