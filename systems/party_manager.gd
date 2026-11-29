extends Node

## Party / Lead swap. See obsidian-oz: Party Control and the Bond.
## The Shoes stay on Dorothy. Only agency moves.

signal leader_changed(id: StringName, body: Node3D)
signal unlock_changed(id: StringName, unlocked: bool)
signal swap_failed(reason: String)

const ID_DOROTHY := &"dorothy"
const ID_SCARECROW := &"scarecrow"
const ID_TINMAN := &"tinman"
const ID_LION := &"lion"
const ID_TOTO := &"toto"

var _members: Dictionary = {} # StringName -> CharacterBody3D
var _unlocked: Dictionary = {ID_DOROTHY: true}
var _present: Dictionary = {ID_DOROTHY: true} # in party / on map and free to lead
var _leader_id: StringName = ID_DOROTHY
var _swap_cd: float = 0.0
var _camera_rig: Node3D = null
var looking: bool = false
var mouse_sensitivity: float = 0.0028
var last_fail: String = ""

# Spyro: Year of the Dragon-style Cinematic Dialogue Shot / Reverse-Shot Camera
var _dlg_active: bool = false
var _dlg_cam: Camera3D = null
var _dlg_prev_cam: Camera3D = null
var _dlg_target_pos: Vector3 = Vector3.ZERO
var _dlg_target_look: Vector3 = Vector3.ZERO
var _dlg_sway_t: float = 0.0
var active_dialogue_speaker: Node3D = null
var active_dialogue_listener: Node3D = null
var _dlg_parted_bodies: Dictionary = {} # Node3D -> Vector3 (saved pre-part position)
var _dlg_staged_npc: Node3D = null
var _dlg_staged_party_only: bool = false
var _dlg_stage_center: Vector3 = Vector3.ZERO
var _dlg_override_active: bool = false
var _dlg_override_center: Vector3 = Vector3.ZERO
var _dlg_override_look: Vector3 = Vector3.ZERO
var _dlg_front_dir: Vector3 = Vector3.BACK

## Optional per-scene safe staging override for party-only counsel (e.g. Chasm 1 & Chasm 2 brinks)
## so all 5 playable characters stand safely on the solid road facing forward toward the landmark!
func set_dialogue_stage_override(center: Vector3, look_target: Vector3) -> void:
	_dlg_override_active = true
	_dlg_override_center = center
	_dlg_override_look = look_target

func is_dialogue_active() -> bool:
	return _dlg_active

func _is_party_member(n: Node3D) -> bool:
	if n == null or not is_instance_valid(n):
		return false
	for b in _members.values():
		if b == n:
			return true
	return false

func _face_node_toward(node: Node3D, target_pos: Vector3) -> void:
	if node == null or not is_instance_valid(node):
		return
	var to := target_pos - node.global_position
	to.y = 0.0
	if to.length() < 0.08:
		return
	var yaw := atan2(-to.x, -to.z)
	var vis := node.get_node_or_null("Visual") as Node3D
	if vis:
		vis.rotation.y = yaw
	else:
		# For NPCs whose meshes sit directly on the root node (Aunt Em, Uncle Henry, Glinda, China Princess)
		node.rotation.y = yaw
	if "_yaw" in node:
		node.set("_yaw", yaw)

func _collect_stageable_party() -> Array[Node3D]:
	var order: Array[StringName] = [ID_DOROTHY, ID_TOTO, ID_SCARECROW, ID_TINMAN, ID_LION]
	var out: Array[Node3D] = []
	for id_k in order:
		if not _members.has(id_k):
			continue
		var m := _members[id_k] as Node3D
		if m == null or not is_instance_valid(m) or not m.visible:
			continue
		if not _present.get(id_k, false):
			continue
		if "parked" in m and bool(m.get("parked")):
			continue
		if "rusted" in m and bool(m.get("rusted")):
			continue
		if "bound_on_pole" in m and bool(m.get("bound_on_pole")):
			continue
		if "hiding" in m and bool(m.get("hiding")):
			continue
		out.append(m)
	# Kansas fallback: kansas_controller.gd doesn't register with Party._members, so include player & Toto!
	if out.is_empty() and get_tree():
		var pl := get_tree().get_first_node_in_group("player") as Node3D
		if pl and is_instance_valid(pl) and pl.visible:
			out.append(pl)
		for t in get_tree().get_nodes_in_group("toto"):
			if t is Node3D and is_instance_valid(t) and (t as Node3D).visible and not out.has(t):
				out.append(t as Node3D)
	return out

## Stages ALL active playable characters into a clean, well-spaced semicircular arc
## IN FRONT of the NPC they are conversing with (never behind an NPC like Glinda),
## so every Spyro dialogue camera pan frames the speaking character unobstructed.
func _stage_party_for_dialogue(npc_node: Node3D) -> void:
	var party_list := _collect_stageable_party()
	if party_list.is_empty():
		return
	var lead := leader_body()
	var base_y: float = lead.global_position.y if (lead and is_instance_valid(lead)) else party_list[0].global_position.y

	if npc_node != null and is_instance_valid(npc_node):
		var npc_pos := npc_node.global_position
		var n_name := npc_node.name.to_lower()
		var is_wiz_proj := n_name.contains("wizard") or n_name.contains("projection")
		# Use the NPC's true forward-facing direction so the party is ALWAYS staged in front of the NPC!
		# Note: WizardProjection faces +Z down the Great Hall; standard NPCs face -global_basis.z.
		var front_dir := Vector3.BACK
		if is_wiz_proj:
			front_dir = Vector3(0.0, 0.0, 1.0)
		else:
			var n_fwd := -npc_node.global_basis.z
			n_fwd.y = 0.0
			if n_fwd.length() > 0.05:
				front_dir = n_fwd.normalized()
			else:
				var approach := (lead.global_position - npc_pos) if (lead and is_instance_valid(lead)) else (party_list[0].global_position - npc_pos)
				approach.y = 0.0
				front_dir = approach.normalized() if approach.length() > 0.25 else Vector3.BACK
		_dlg_front_dir = front_dir

		var arc_radius := 9.4 if is_wiz_proj else 3.65
		var count := party_list.size()
		var span_deg := minf(68.0 if is_wiz_proj else 118.0, float(maxi(count - 1, 0)) * (18.0 if is_wiz_proj else 30.0))

		for i in range(count):
			var m := party_list[i]
			var t := (float(i) / float(count - 1) - 0.5) if count > 1 else 0.0
			var ang := deg_to_rad(t * span_deg)
			var offset := front_dir.rotated(Vector3.UP, ang) * arc_radius
			var spot := Vector3(npc_pos.x + offset.x, base_y, npc_pos.z + offset.z)
			m.global_position = spot
			if m is CharacterBody3D:
				(m as CharacterBody3D).velocity = Vector3.ZERO
			_face_node_toward(m, npc_pos)
		if not is_wiz_proj:
			_face_node_toward(npc_node, npc_pos + front_dir * arc_radius)
		_dlg_staged_npc = npc_node
		_dlg_staged_party_only = false
	else:
		# Party-only counsel (e.g. Kalidah Wilds chasms):
		# If a safe road anchor + landmark target is provided, arrange all 5 characters in a clean,
		# evenly-spaced open arc on the solid road facing FORWARD toward the landmark (never inside rocks or behind trees!).
		var count := party_list.size()
		if _dlg_override_active:
			var center := Vector3(_dlg_override_center.x, base_y, _dlg_override_center.z)
			var look_t := Vector3(_dlg_override_look.x, base_y, _dlg_override_look.z)
			var to_land := look_t - center
			to_land.y = 0.0
			var fdir := to_land.normalized() if to_land.length() > 0.1 else Vector3.BACK
			var rdir := Vector3(-fdir.z, 0.0, fdir.x)
			for i in range(count):
				var m := party_list[i]
				var u := (float(i) / float(maxi(count - 1, 1))) - 0.5 # -0.5 .. +0.5
				var side_x := u * 6.4 # generous ~1.6m spacing across the road!
				var arc_back := -absf(u) * 1.65 # gentle forward-opening crescent
				m.global_position = center + rdir * side_x + fdir * arc_back
				if m is CharacterBody3D:
					(m as CharacterBody3D).velocity = Vector3.ZERO
				_face_node_toward(m, look_t)
			_dlg_staged_npc = null
			_dlg_staged_party_only = true
			_dlg_stage_center = center + fdir * 2.65
		else:
			var center := lead.global_position if (lead and is_instance_valid(lead)) else party_list[0].global_position
			center.y = base_y
			var radius := 3.25
			for i in range(count):
				var m := party_list[i]
				var ang := (float(i) / float(maxi(count, 1))) * TAU
				var offset := Vector3(sin(ang), 0.0, cos(ang)) * radius
				m.global_position = Vector3(center.x + offset.x, base_y, center.z + offset.z)
				if m is CharacterBody3D:
					(m as CharacterBody3D).velocity = Vector3.ZERO
				_face_node_toward(m, center)
			_dlg_staged_npc = null
			_dlg_staged_party_only = true
			_dlg_stage_center = center

func _is_sightline_blocked(speaker_node: Node3D, cam_pos: Vector3) -> bool:
	var a := Vector2(speaker_node.global_position.x, speaker_node.global_position.z)
	var b := Vector2(cam_pos.x, cam_pos.z)
	var ab := b - a
	var ab_len_sq := ab.length_squared()
	if ab_len_sq < 0.01:
		return false
	for pm in _collect_stageable_party():
		if pm == speaker_node or not is_instance_valid(pm):
			continue
		var p := Vector2(pm.global_position.x, pm.global_position.z)
		if p.distance_to(b) < 1.15:
			return true
		var t := clampf((p - a).dot(ab) / ab_len_sq, 0.0, 1.0)
		if t > 0.12 and p.distance_to(a + ab * t) < 1.05:
			return true
	return false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func reset_party() -> void:
	## Call when a region scene loads so Kansas refs do not stick.
	_members.clear()
	_unlocked = {ID_DOROTHY: true}
	_present = {ID_DOROTHY: true}
	_leader_id = ID_DOROTHY
	_swap_cd = 0.0
	_camera_rig = null
	last_fail = ""
	exit_dialogue_shot()

## Spyro-style cinematic shot / reverse-shot dialogue camera (ZERO companion or NPC occlusion!)
func enter_dialogue_shot(speaker_node: Node3D, listener_node: Node3D, is_reverse: bool = false) -> void:
	if DisplayServer.get_name() in ["headless", "Dummy"]:
		return
	if speaker_node == null or not is_instance_valid(speaker_node):
		return
	var scene_root := get_tree().current_scene
	if scene_root == null:
		return
	active_dialogue_speaker = speaker_node
	active_dialogue_listener = listener_node

	# Determine whether the party is speaking with an NPC (Glinda, Locasta, Wizard, etc.)
	var npc_node: Node3D = null
	if not _is_party_member(speaker_node):
		npc_node = speaker_node
	elif listener_node != null and is_instance_valid(listener_node) and not _is_party_member(listener_node):
		npc_node = listener_node

	# Stage all active playable characters cleanly IN FRONT of the NPC on conversation entry
	if npc_node != null:
		if _dlg_staged_npc != npc_node or not _dlg_active:
			_stage_party_for_dialogue(npc_node)
	elif not _dlg_staged_party_only or not _dlg_active:
		_stage_party_for_dialogue(null)

	var sp := speaker_node.global_position
	var lp := listener_node.global_position if (listener_node and is_instance_valid(listener_node)) else (sp + _dlg_front_dir * 3.5)
	if _dlg_staged_party_only:
		# In party-only counsel circles, ALWAYS shoot from the open center of the ring directly at the speaker!
		lp = _dlg_stage_center
	var to_listener := lp - sp
	to_listener.y = 0.0
	var dist := to_listener.length()
	var fwd := to_listener.normalized() if dist > 0.15 else _dlg_front_dir
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var side := right * (1.0 if is_reverse else -1.0)

	# Tailor framing height & lens distance to speaker stature (Toto vs Lion vs Humanoid vs Giant Wizard Projection)
	var look_y := 1.32
	var cam_y := 1.44
	var desired_dist := 1.95
	var sp_name := speaker_node.name.to_lower()
	var is_giant_wiz := sp_name.contains("wizard") or sp_name.contains("projection")
	if speaker_node.is_in_group("toto") or sp_name.contains("toto"):
		look_y = 0.50
		cam_y = 0.82
		desired_dist = 1.45
	elif sp_name.contains("lion"):
		look_y = 0.72
		cam_y = 1.02
		desired_dist = 2.15

	if is_giant_wiz:
		# Restored Grand Wide Throne-Hall Shot: frames the ENTIRE party looking up at the full Oz Projection Head!
		_dlg_target_pos = sp + Vector3(0.0, -3.5, 18.8) + side * 1.65
		_dlg_target_look = sp + Vector3(0.0, -2.1, 0.0)
	else:
		# Place the camera STRICTLY inside the open stage so NO companion can ever occlude the speaker!
		var side_off := 0.26 if _dlg_staged_party_only else 0.52
		var safe_dist := minf(desired_dist, maxf(1.35, dist * (0.64 if _dlg_staged_party_only else 0.46)))
		var cand_pos := sp + fwd * safe_dist + side * side_off + Vector3(0.0, cam_y, 0.0)
		cand_pos.y = maxf(cand_pos.y, sp.y + (0.68 if look_y < 0.8 else 1.18))
		# Universal sightline-occlusion safeguard: if any non-speaking party member is near the camera
		# or camera-to-speaker corridor, pick the cleaner side (opposite side or dead-center)!
		if _is_sightline_blocked(speaker_node, cand_pos):
			var alt_center := sp + fwd * safe_dist + Vector3(0.0, cand_pos.y - sp.y, 0.0)
			var alt_opp := sp + fwd * safe_dist - side * side_off + Vector3(0.0, cand_pos.y - sp.y, 0.0)
			if not _is_sightline_blocked(speaker_node, alt_center):
				cand_pos = alt_center
			elif not _is_sightline_blocked(speaker_node, alt_opp):
				cand_pos = alt_opp
		_dlg_target_pos = cand_pos
		_dlg_target_look = sp + Vector3(0.0, look_y, 0.0) + side * 0.04

	# Keep all staged party members cleanly facing the NPC or circle center throughout the scene!
	if npc_node != null and is_instance_valid(npc_node):
		for pm in _collect_stageable_party():
			_face_node_toward(pm, npc_node.global_position)
	elif _dlg_staged_party_only:
		for pm in _collect_stageable_party():
			_face_node_toward(pm, _dlg_stage_center)
	elif dist > 0.2:
		_face_node_toward(speaker_node, lp)
		if listener_node and is_instance_valid(listener_node):
			_face_node_toward(listener_node, sp)

	if _dlg_cam == null or not is_instance_valid(_dlg_cam):
		var vp := get_viewport()
		if vp:
			_dlg_prev_cam = vp.get_camera_3d()
		_dlg_cam = Camera3D.new()
		_dlg_cam.name = "SpyroDialogueCamera"
		_dlg_cam.fov = 42.0
		_dlg_cam.near = 0.08
		_dlg_cam.far = 420.0
		scene_root.add_child(_dlg_cam)
		if _dlg_prev_cam and is_instance_valid(_dlg_prev_cam):
			_dlg_cam.global_transform = _dlg_prev_cam.global_transform
		else:
			_dlg_cam.global_position = _dlg_target_pos
		_dlg_cam.current = true
	if _dlg_cam and is_instance_valid(_dlg_cam):
		_dlg_cam.fov = 54.0 if is_giant_wiz else 42.0
	_dlg_active = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var dui := get_node_or_null("/root/DialogueUI")
	if dui and dui.has_method("set_cinema_letterbox"):
		dui.call("set_cinema_letterbox", true)

func exit_dialogue_shot() -> void:
	var was_active := _dlg_active
	_dlg_active = false
	active_dialogue_speaker = null
	active_dialogue_listener = null
	_dlg_parted_bodies.clear()
	_dlg_staged_npc = null
	_dlg_staged_party_only = false
	_dlg_override_active = false
	if was_active and DisplayServer.get_name() not in ["headless", "Dummy"] and not get_tree().paused:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if _dlg_prev_cam and is_instance_valid(_dlg_prev_cam):
		_dlg_prev_cam.current = true
	_dlg_prev_cam = null
	if _dlg_cam and is_instance_valid(_dlg_cam):
		_dlg_cam.queue_free()
	_dlg_cam = null
	var dui := get_node_or_null("/root/DialogueUI")
	if dui and dui.has_method("set_cinema_letterbox"):
		dui.call("set_cinema_letterbox", false)

const CAM_PITCH_MIN_DEG := -64.0
const CAM_PITCH_MAX_DEG := 17.5
const CAM_MIN_LEN := 2.3
const CAM_MAX_LEN := 6.2
const CAM_FLOOR_CLEARANCE := 0.18
const STICK_DEADZONE := 0.16

func _clamp_camera_above_ground(rig: Node3D, arm: SpringArm3D) -> void:
	if rig == null or arm == null or not is_instance_valid(rig) or not is_instance_valid(arm):
		return
	# Configure real SpringArm3D world collision (Layer 1) so walls/hills push camera smoothly inward
	if arm.collision_mask != 1:
		arm.collision_mask = 1
		arm.margin = 0.24
		if arm.shape == null:
			var sph := SphereShape3D.new()
			sph.radius = 0.22
			arm.shape = sph
	for b in _members.values():
		if b is CollisionObject3D and is_instance_valid(b):
			arm.add_excluded_object((b as CollisionObject3D).get_rid())

	# Compute dynamic max pitch so pivot_y - sin(pitch)*len NEVER dips below ground + clearance!
	var lead := leader_body()
	var floor_y: float = lead.global_position.y if (lead and is_instance_valid(lead)) else 0.0
	var world := rig.get_world_3d()
	if world and world.direct_space_state:
		var space := world.direct_space_state
		var cam_test := arm.find_child("Camera3D", true, false) as Camera3D
		var probe_xz := cam_test.global_position if cam_test else rig.global_position
		var q := PhysicsRayQueryParameters3D.create(
			Vector3(probe_xz.x, rig.global_position.y + 3.5, probe_xz.z),
			Vector3(probe_xz.x, rig.global_position.y - 6.0, probe_xz.z),
			1
		)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			floor_y = maxf(floor_y, float(hit.position.y))

	var pivot_h := maxf(0.45, rig.global_position.y - floor_y)
	var arm_len := maxf(1.2, arm.spring_length)
	# Camera world Y ≈ rig.y - arm_len * sin(pitch_rad). Require >= floor_y + CAM_FLOOR_CLEARANCE:
	var max_sin := clampf((pivot_h - CAM_FLOOR_CLEARANCE) / arm_len, -0.92, 0.45)
	var dyn_max_pitch := minf(CAM_PITCH_MAX_DEG, rad_to_deg(asin(max_sin)))
	var clamped_pitch := clampf(arm.rotation_degrees.x, CAM_PITCH_MIN_DEG, dyn_max_pitch)
	arm.rotation_degrees = Vector3(clamped_pitch, 0.0, 0.0)

	# Final post-transform safety floor clamp on Camera3D local offset so lens NEVER clips under terrain
	var cam := arm.find_child("Camera3D", true, false) as Camera3D
	if cam:
		var min_world_y := floor_y + CAM_FLOOR_CLEARANCE * 0.88
		if cam.global_position.y < min_world_y:
			cam.global_position.y = min_world_y

func _process(delta: float) -> void:
	_swap_cd = maxf(_swap_cd - delta, 0.0)
	if _dlg_active and _dlg_cam and is_instance_valid(_dlg_cam):
		_dlg_sway_t += delta
		var sway := Vector3(sin(_dlg_sway_t * 1.15) * 0.045, cos(_dlg_sway_t * 0.85) * 0.025, 0.0)
		_dlg_cam.global_position = _dlg_cam.global_position.lerp(_dlg_target_pos + sway, clampf(delta * 6.5, 0.0, 1.0))
		if _dlg_cam.global_position.distance_to(_dlg_target_look) > 0.15:
			_dlg_cam.look_at(_dlg_target_look, Vector3.UP)
		return
	if _camera_rig and is_instance_valid(_camera_rig):
		var arm := _camera_rig.find_child("SpringArm3D", true, false) as SpringArm3D
		var orbit := 0.0
		var pitch_delta_deg := 0.0
		if Input.is_action_pressed("camera_left"):
			orbit += 1.0
		if Input.is_action_pressed("camera_right"):
			orbit -= 1.0

		# PlayStation DualSense / Xbox Gamepad Right-Stick 360° Orbit & Floor-Safe Pitch!
		if not get_tree().paused:
			var rx := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
			var ry := Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
			if Vector2(rx, ry).length() > STICK_DEADZONE:
				orbit -= rx * 1.35
				pitch_delta_deg -= ry * 85.0 * delta
				looking = true

		var orbiting := Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		if orbiting:
			var stick := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
			orbit += -stick.x
			if absf(stick.y) > 0.05:
				pitch_delta_deg += stick.y * 55.0 * delta
		if orbit != 0.0:
			_camera_rig.rotate_y(orbit * 2.2 * delta)
			looking = true
		if arm and absf(pitch_delta_deg) > 0.0001:
			arm.rotation_degrees = Vector3(arm.rotation_degrees.x + pitch_delta_deg, 0.0, 0.0)
		if arm:
			_clamp_camera_above_ground(_camera_rig, arm)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE):
		looking = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			looking = true
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and _camera_rig:
		var z_arm := _camera_rig.find_child("SpringArm3D", true, false) as SpringArm3D
		if z_arm:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				z_arm.spring_length = clampf(z_arm.spring_length - 0.35, CAM_MIN_LEN, CAM_MAX_LEN)
				_clamp_camera_above_ground(_camera_rig, z_arm)
				return
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				z_arm.spring_length = clampf(z_arm.spring_length + 0.35, CAM_MIN_LEN, CAM_MAX_LEN)
				_clamp_camera_above_ground(_camera_rig, z_arm)
				return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and _camera_rig:
		_camera_rig.rotate_y(-event.relative.x * mouse_sensitivity)
		var arm := _camera_rig.find_child("SpringArm3D", true, false) as SpringArm3D
		if arm:
			var pitch_deg: float = arm.rotation_degrees.x - event.relative.y * mouse_sensitivity * 60.0
			arm.rotation_degrees = Vector3(pitch_deg, 0.0, 0.0)
			_clamp_camera_above_ground(_camera_rig, arm)

	# Lead swap — handle Tab & Gamepad D-Pad Left/Right in unhandled_input so UI focus cannot eat it silently
	if _swap_cd > 0.0:
		return
	if event.is_action_pressed("switch_next"):
		cycle_leader()
		get_viewport().set_input_as_handled()
		return
	if InputMap.has_action("switch_prev") and event.is_action_pressed("switch_prev"):
		cycle_leader(-1)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var pk: int = event.physical_keycode
		var kc: int = event.keycode
		if pk == KEY_TAB or kc == KEY_TAB or event.is_action_pressed("switch_next"):
			cycle_leader()
			get_viewport().set_input_as_handled()
			return
		if pk == KEY_1 or event.is_action_pressed("switch_dorothy"):
			_try_set(ID_DOROTHY)
			get_viewport().set_input_as_handled()
			return
		if pk == KEY_2 or event.is_action_pressed("switch_scarecrow"):
			_try_set(ID_SCARECROW)
			get_viewport().set_input_as_handled()
			return
		if pk == KEY_3 or event.is_action_pressed("switch_tinman"):
			_try_set(ID_TINMAN)
			get_viewport().set_input_as_handled()
			return
		if pk == KEY_4 or event.is_action_pressed("switch_lion"):
			_try_set(ID_LION)
			get_viewport().set_input_as_handled()
			return
		if pk == KEY_5:
			_try_set(ID_TOTO)
			get_viewport().set_input_as_handled()
			return

func register(id: StringName, body: CharacterBody3D, unlocked: bool = false) -> void:
	_members[id] = body
	if unlocked:
		_unlocked[id] = true
		_present[id] = true
	if id == ID_DOROTHY and body.has_node("CameraPivot"):
		_camera_rig = body.get_node("CameraPivot")
		looking = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if _leader_id == id:
		_apply_leader()

## Aligns the 360° camera rig AND every party member's Visual to face forward along a level's Yellow Brick Road!
## Use yaw_rad = PI for levels running South (+Z), or 0.0 for levels running North (-Z).
func face_all_forward(yaw_rad: float) -> void:
	if _camera_rig and is_instance_valid(_camera_rig):
		_camera_rig.rotation.y = yaw_rad
	var all_actors: Array[Node3D] = []
	for b in _members.values():
		if b is Node3D and is_instance_valid(b) and not all_actors.has(b):
			all_actors.append(b as Node3D)
	if get_tree():
		for t in get_tree().get_nodes_in_group("toto"):
			if t is Node3D and is_instance_valid(t) and not all_actors.has(t):
				all_actors.append(t as Node3D)
	for b in all_actors:
		if "_empower_tween" in b:
			var et = b.get("_empower_tween")
			if et is Tween and (et as Tween).is_valid():
				(et as Tween).kill()
		var vis := b.get_node_or_null("Visual") as Node3D
		if vis:
			vis.rotation.y = yaw_rad
		if "_yaw" in b:
			b.set("_yaw", yaw_rad)

func set_present(id: StringName, on: bool = true) -> void:
	_present[id] = on
	unlock_changed.emit(id, is_unlocked(id))

func unlock(id: StringName) -> void:
	_unlocked[id] = true
	_present[id] = true
	unlock_changed.emit(id, true)
	leader_changed.emit(_leader_id, leader_body())

func is_unlocked(id: StringName) -> bool:
	return bool(_unlocked.get(id, false))

func is_present(id: StringName) -> bool:
	return bool(_present.get(id, false))

func leader_id() -> StringName:
	return _leader_id

func leader_body() -> CharacterBody3D:
	return _members.get(_leader_id) as CharacterBody3D

## Body every non-Lead party member should trail. Always the current Lead.
func follow_body() -> CharacterBody3D:
	return leader_body()

## Unlocked + present party bodies that can be attacked and fight on their own.
func combat_bodies() -> Array:
	var out: Array = []
	for id in [ID_DOROTHY, ID_SCARECROW, ID_LION, ID_TINMAN]:
		if not is_unlocked(id) or not is_present(id):
			continue
		var b: CharacterBody3D = _members.get(id) as CharacterBody3D
		if b == null or not is_instance_valid(b) or not b.visible:
			continue
		if id != ID_DOROTHY and b.has_method("can_take_lead") and not b.can_take_lead():
			continue
		out.append(b)
	return out

## How many live rogues are currently locked onto this body.
func attackers_on(body: Node3D) -> int:
	if body == null or not is_instance_valid(body):
		return 0
	var n := 0
	var tree := get_tree()
	if tree == null:
		return 0
	for e in tree.get_nodes_in_group("enemies"):
		if not is_instance_valid(e):
			continue
		if e.is_in_group("enemies_dead"):
			continue
		var hp = e.get("health")
		if hp != null and int(hp) <= 0:
			continue
		var t = e.get("target")
		if t == body:
			n += 1
	return n

## Spread rogues across the active party — soft stick on current, prefer under-attacked bodies.
func pick_threat_target(from: Node3D, current: Node3D = null, stick_range: float = 48.0) -> Node3D:
	var bodies: Array = combat_bodies()
	if bodies.is_empty():
		return leader_body()
	var best: Node3D = null
	var best_score := 1.0e12
	for b in bodies:
		var body: Node3D = b as Node3D
		if body == null or not is_instance_valid(body):
			continue
		var d: float = from.global_position.distance_to(body.global_position)
		if d > stick_range:
			continue
		var pressure: float = float(attackers_on(body))
		# Closer + under-attacked; soft stick so packs still peel onto free friends.
		var score: float = d + pressure * 7.0
		if body == current:
			score -= 9.0
		if score < best_score:
			best_score = score
			best = body
	if best:
		return best
	# Fall back to nearest combat body even outside stick_range.
	best_score = 1.0e12
	for b2 in bodies:
		var body2: Node3D = b2 as Node3D
		if body2 == null:
			continue
		var d2: float = from.global_position.distance_to(body2.global_position)
		if d2 < best_score:
			best_score = d2
			best = body2
	return best if best else leader_body()

## Nearest live enemy to a party body (for ally auto-combat).
func nearest_enemy(from: Node3D, max_range: float = 22.0) -> Node3D:
	if from == null or not is_instance_valid(from):
		return null
	var tree := get_tree()
	if tree == null:
		return null
	var best: Node3D = null
	var best_d := max_range
	for e in tree.get_nodes_in_group("enemies"):
		if not is_instance_valid(e) or not (e is Node3D):
			continue
		if e.is_in_group("enemies_dead"):
			continue
		var hp = e.get("health")
		if hp != null and int(hp) <= 0:
			continue
		var d: float = from.global_position.distance_to((e as Node3D).global_position)
		if d < best_d:
			best_d = d
			best = e as Node3D
	return best

func member(id: StringName) -> CharacterBody3D:
	return _members.get(id) as CharacterBody3D

func each_member() -> Array:
	var out: Array = []
	for id in _members.keys():
		var b: CharacterBody3D = _members[id]
		if b and is_instance_valid(b):
			out.append(b)
	return out

func camera_basis_node() -> Node3D:
	if _camera_rig and is_instance_valid(_camera_rig):
		return _camera_rig
	return leader_body()

func roster_line() -> String:
	var bits: PackedStringArray = []
	for id in [ID_DOROTHY, ID_SCARECROW, ID_LION, ID_TINMAN]:
		var name := _display_name(id)
		if id == ID_DOROTHY:
			bits.append("1 %s%s" % [name, " *" if _leader_id == id else ""])
		elif not is_unlocked(id):
			bits.append("%s locked" % name)
		elif not is_present(id):
			bits.append("%s away" % name)
		else:
			var key := "2" if id == ID_SCARECROW else ("4" if id == ID_LION else "3")
			bits.append("%s %s%s" % [key, name, " *" if _leader_id == id else ""])
	return "  ·  ".join(bits)

func _display_name(id: StringName) -> String:
	match id:
		ID_DOROTHY:
			return "Dorothy"
		ID_SCARECROW:
			return "Scarecrow"
		ID_TINMAN:
			return "Tin Man"
		ID_LION:
			return "Lion"
		ID_TOTO:
			return "Toto"
	return String(id)

func cycle_leader(step: int = 1) -> void:
	# Order matches vault join order once present: Dorothy → Scarecrow → Lion → Tin Man → Toto
	var order: Array[StringName] = [ID_DOROTHY, ID_SCARECROW, ID_LION, ID_TINMAN, ID_TOTO]
	var start := order.find(_leader_id)
	if start < 0:
		start = 0
	for i in range(1, order.size() + 1):
		var cand: StringName = order[posmod(start + i * step, order.size())]
		if _can_lead(cand):
			set_leader(cand)
			return
	_fail_swap(_why_no_swap())

func _try_set(id: StringName) -> void:
	if not set_leader(id):
		_fail_swap(_why_cannot(id))

func set_leader(id: StringName) -> bool:
	if not _can_lead(id):
		return false
	if id == _leader_id:
		return true
	_leader_id = id
	_swap_cd = 0.45
	_apply_leader()
	leader_changed.emit(_leader_id, leader_body())
	last_fail = ""
	return true

func _can_lead(id: StringName) -> bool:
	if not bool(_unlocked.get(id, false)):
		return false
	if not bool(_present.get(id, true)):
		return false
	var body := _members.get(id) as CharacterBody3D
	if body == null or not is_instance_valid(body):
		return false
	if not body.visible:
		return false
	if body.has_method("can_take_lead") and not body.can_take_lead():
		return false
	return true

func _why_cannot(id: StringName) -> String:
	if id == ID_DOROTHY:
		return "Dorothy is already ready."
	if not _members.has(id) or not is_instance_valid(_members.get(id)):
		return "%s is not on this road yet." % _display_name(id)
	if not is_unlocked(id):
		match id:
			ID_SCARECROW:
				return "Free Scarecrow from the pole after the Shoes (E)."
			ID_LION:
				return "Calm the Lion in the brush first (E)."
			ID_TINMAN:
				return "Oil the Tin Man (can + E) before he can Lead."
			_:
				return "%s is not bonded yet." % _display_name(id)
	if not is_present(id):
		return "%s is not present." % _display_name(id)
	return "Cannot Lead as %s right now." % _display_name(id)

func _why_no_swap() -> String:
	if not is_unlocked(ID_SCARECROW):
		return "No other Lead yet — claim Shoes, free Scarecrow (E)."
	return "No other bonded friend is ready. Tab cycles unlocked Leads."

func _fail_swap(reason: String) -> void:
	last_fail = reason
	swap_failed.emit(reason)
	print("Lead blocked: ", reason)

func _apply_leader() -> void:
	for id in _members.keys():
		var body: CharacterBody3D = _members[id]
		if body == null or not is_instance_valid(body):
			continue
		var lead: bool = id == _leader_id
		if body.has_method("set_leading"):
			body.set_leading(lead)
		elif body.has_method("set_player_controlled"):
			body.set_player_controlled(lead)
	_reattach_camera()

func _reattach_camera() -> void:
	var lead := leader_body()
	if lead == null or _camera_rig == null or not is_instance_valid(_camera_rig):
		return
	if _camera_rig.get_parent() != lead:
		_camera_rig.reparent(lead, false)
	if lead.has_node("CameraAnchor"):
		var anchor: Node3D = lead.get_node("CameraAnchor")
		_camera_rig.position = anchor.position
	else:
		_camera_rig.position = Vector3(0, 1.35, 0)
	_camera_rig.rotation.x = 0.0
	_camera_rig.rotation.z = 0.0
	var cam := _camera_rig.find_child("Camera3D", true, false) as Camera3D
	if cam:
		cam.current = true
