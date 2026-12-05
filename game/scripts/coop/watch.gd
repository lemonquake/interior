extends Node
## 0.94: down in the squad game (the story's chapters, Survive the Night), a player can watch a teammate who is still
## standing: left or right click (the gun is away while down) puts the eye at that teammate's shoulder, through their
## fight, and changes who; moving (crawling) brings the eye back home. Up again, or nobody left standing, it ends.
## PvP has its own (pvp.gd `_spectate_tick`, dead).
##
## Only this game's camera moves: the body stays where it fell, and nothing is sent.

var session
## Who is watched (a member id), 0 for nobody.
var watching := 0
var _cam: Camera3D
var _at := Vector3.ZERO
var _yaw := 0.0
var _pitch := 0.0

func setup(owner_session) -> void:
	session = owner_session
	name = "Watch"

func active() -> bool: return watching != 0 and _cam != null and _cam.current

func _standing() -> Array:
	var me: int = session.local_id()
	var out: Array = []
	for id: int in session.team:
		if id != me and int(session.team[id].hp) > 0 and session.avatars.has(id): out.append(id)
	out.sort()
	return out

## Whether this player could watch now: down in a squad game (not PvP), not in a menu.
func can_watch() -> bool:
	if session == null or not session.active or session.mission == null or session.mission.get("pvp") == true: return false
	var me: int = session.local_id()
	if not session.team.has(me) or int(session.team[me].hp) > 0: return false
	return not session.local_menu and not session.chatting and int(session.mission.stage) < session.Mission.OVER

## Left (+1) or right (-1) click while down: the next teammate standing.
func step(by: int) -> void:
	var list := _standing()
	if list.is_empty(): return
	watching = list[posmod(list.find(watching) + by, list.size())] if watching in list else list[0 if by > 0 else list.size() - 1]

func stop() -> void:
	watching = 0
	if _cam != null and _cam.current and is_instance_valid(session.main.player):
		session.main.player.camera.make_current()
		_mark(true)

## The faint centre mark (shown while the gun is away) is this player's own: not over a teammate's view.
func _mark(on: bool) -> void:
	var gun = session.main.story.gun if session.main.get("story") != null else null
	if gun != null and is_instance_valid(gun): gun._set_crosshair(on and not gun.drawn)

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or not can_watch(): return
	var mb := (event as InputEventMouseButton).button_index
	if mb in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		get_viewport().set_input_as_handled()
		step(1 if mb == MOUSE_BUTTON_LEFT else -1)

func _process(delta: float) -> void:
	if watching == 0:
		return
	if not can_watch() or Input.get_vector("left", "right", "forward", "back").length() > .2:
		stop()
		return
	if not watching in _standing():
		# (The one watched went down too: the next still standing, or home.)
		var list := _standing()
		if list.is_empty():
			stop()
			return
		watching = list[0]
	if _cam == null:
		_cam = Camera3D.new()
		_cam.fov = 70.0
		_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(_cam)
	var a = session.avatars[watching]
	if not _cam.current:
		_cam.far = session.main.player.camera.far
		_cam.global_transform = session.main.player.camera.global_transform
		_cam.make_current()
		_mark(false)
		_at = _cam.global_position
		_yaw = a.rotation.y
	_yaw = lerp_angle(_yaw, a.rotation.y, 1.0 - exp(-7.0 * delta))
	_pitch = lerpf(_pitch, float(session.team[watching].get("pitch", 0.0)) * .6, 1.0 - exp(-7.0 * delta))
	var b := Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, clampf(_pitch, -.6, .5))
	var head: Vector3 = a.global_position + Vector3.UP * 1.62
	var want: Vector3 = head + b * Vector3(.42, .18, 2.3)
	var hit: Dictionary = (a as Node3D).get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(head, want, 2))
	if not hit.is_empty(): want = hit.position + (head - want).normalized() * .15
	_at = _at.lerp(want, 1.0 - exp(-12.0 * delta)) if _at.distance_to(want) < 14.0 else want
	_cam.global_transform = Transform3D(b, _at)

func _exit_tree() -> void:
	if _cam != null and _cam.current and session != null and is_instance_valid(session.main) and is_instance_valid(session.main.player):
		session.main.player.camera.make_current()
