extends RefCounted
## 0.79: where, in the squad game, a hang from an edge (scripts/player.gd `_hang_plan`) never takes the body, up onto a
## top or over to the far side. Street-local boxes (world = Street.ORIGIN + local, the coordinates
## tests/coop_hole_audit.gd prints), set into InteriorSurfaces.no_grab when the run is set up.
##
## Every one is a place the audit's second fill (with the hang) reached and the first (without it) did not, and that
## was judged a way round the game rather than a perch:
## [label, lo, hi].
const BOXES := [
	# The Olivar Mart: the siege is fought on its floor. Its shelves' tops (1.9 m) are out of the infected's reach, and
	# from the back counter's 2.5 m ledge a jump caught the edge of its roof.
	["the mart's shelves, ledge and roof", Vector3(-8.6, -1.0, 55.9), Vector3(8.9, 8.0, 74.4)],
	# Chapter one: over the 2.5 m wall at the courtyard's east end was a pocket with no way back out.
	["the courtyard's east pocket", Vector3(110.0, -5.0, -86.5), Vector3(112.2, -.5, -83.0)],
	# PILCST inside: at both ends of the building a jump caught the edge of the next floor's slab (2.5 m up) through
	# its opening, a storey skipped with its stairs, its story and its bells. The school is fought floor by floor.
	["PILCST's floors", Vector3(-.5, 2.5, 513.5), Vector3(58.5, 17.5, 534.5)],
	# Outer Street: the bus yard's walls (2.4 m) into the yard and up onto the shelters behind them.
	["the bus yard", Vector3(39.5, 1.5, 645.4), Vector3(62.1, 6.5, 664.4)],
	["the bus yard's west shelters", Vector3(30.4, 2.0, 643.1), Vector3(38.9, 3.8, 662.1)],
	# The subway: over the platform's edge wall down onto the track bed, with no way back up.
	["the subway's track bed", Vector3(19.5, -6.0, 677.5), Vector3(56.5, -2.9, 697.0)],
	# Market Row: up the walls at the back of the mart and over into the row's backs, round its table puzzle.
	["Market Row's backs", Vector3(39.4, -.5, 760.1), Vector3(79.4, 6.1, 793.4)],
	# The laboratory: Doctor Lucky is fought among its benches and cabinets; their 2 m tops are out of his reach.
	["the laboratory's cabinets", Vector3(54.5, 9.5, 1313.5), Vector3(84.5, 11.6, 1320.0)],
	# The Rip Room's pastel rooms: up the diving tower's tiers from outside, and from its top over onto the fifth floor.
	["the diving tower", Vector3(407.6, 85.5, 1823.6), Vector3(440.1, 101.0, 1861.4)],
]

static func world(origin: Vector3) -> Array[AABB]:
	var out: Array[AABB] = []
	for b: Array in BOXES:
		var lo: Vector3 = b[1]
		var hi: Vector3 = b[2]
		out.append(AABB(origin + lo, hi - lo))
	return out
