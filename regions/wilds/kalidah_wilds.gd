extends Node3D

## L3a · The Kalidah Wilds & Great Chasms (Baum Ch. 7 — "The Journey to the Great Oz").
## Bridges Munchkinland (L2) and the Deadly Poppy Field (L3b):
## 1) First Great Chasm — Interactive Spyro-camera party counsel + Lion's Courage Leap!
## 2) Central Ridge Ambush — 2 sculpted 3D Kalidah Beasts (bear bodies + sabre-tiger heads)!
## 3) Second Great Chasm — Tin Man chops the Towering Ancient Pine (F / C / E) so it topples
##    90° across the gorge as a solid walkable timber bridge to the Poppy Field portal!

const PLAYER_SCENE := preload("res://actors/dorothy/player.tscn")
const HUD_SCENE := preload("res://ui/play_hud.tscn")
const SCARECROW_SCENE := preload("res://actors/companions/scarecrow.tscn")
const LION_SCENE := preload("res://actors/companions/lion.tscn")
const TINMAN_SCENE := preload("res://actors/companions/tinman.tscn")
const WorldKit := preload("res://systems/world_kit.gd")
const OzEncounters := preload("res://systems/oz_encounters.gd")
const POPPY_SCENE := "res://regions/poppy/poppy_road.tscn"

const PLAY_BOUND_X := 52.0
const PLAY_BOUND_Z := 104.0
const SPAWN_POS := Vector3(0.0, 0.08, -88.0)
const CHASM1_BRINK := Vector3(0.0, 0.08, -32.0)
const CHASM1_LAND := Vector3(0.0, 0.08, -17.5)
const PINE_POS := Vector3(2.8, 0.0, 34.0)
const CHASM2_NORTH_BRINK := Vector3(0.0, 0.08, 33.4)
const CHASM2_SOUTH_BRINK := Vector3(0.0, 0.08, 49.4)
const POPPY_GATE := Vector3(0.0, 0.08, 90.0)

enum Beat {
	CHASM_COUNSEL,
	LEAP_CHASM,
	KALIDAH_AMBUSH,
	FELL_PINE,
	ROAD_TO_POPPIES,
}

var hud: CanvasLayer
var player: CharacterBody3D
var scarecrow: CharacterBody3D
var lion: CharacterBody3D
var tinman: CharacterBody3D
var compass: Label
var beat: Beat = Beat.CHASM_COUNSEL

var _counsel_idx: int = 0
var _counsel_done: bool = false
var _chasm2_counsel_idx: int = 0
var _chasm2_counsel_done: bool = false
var _pine_felled: bool = false
var _pine_pivot: Node3D = null
var _pine_bridge_body: StaticBody3D = null
var _chasm1_barrier: StaticBody3D = null
var _chasm2_barrier: StaticBody3D = null
var _leap_cutscene_active: bool = false
var _leap_cam: Camera3D = null
var _leap_prev_cam: Camera3D = null
var _leap_t: float = 0.0
var _leap_dir_south: bool = true
var _leap_lion_start: Vector3 = Vector3.ZERO
var _leap_lion_takeoff: Vector3 = Vector3.ZERO
var _leap_lion_dest: Vector3 = Vector3.ZERO
var _leap_lion_roared: bool = false
var _leap_lion_landed: bool = false
var _leap_actors: Array[Dictionary] = []
var _log_cutscene_active: bool = false
var _log_cam: Camera3D = null
var _log_prev_cam: Camera3D = null
var _log_t: float = 0.0
var _log_dir_south: bool = true
var _log_actors: Array[Dictionary] = []
var _kalidahs: Array[CharacterBody3D] = []
var _kalidah_kills: int = 0
var _going: bool = false

const COUNSEL_LINES := [
	"Dorothy: \"Oh! Look how deep that rocky gorge is — the Yellow Brick Road breaks right off at the cliff!\"",
	"Scarecrow: \"Wait — let me think with these new straw brains of mine. None of us can fly, so someone must carry us across.\"",
	"Tin Man: \"Even with my axe I couldn't chop enough stone to fill a chasm that wide.\"",
	"Scarecrow: \"Then the Lion must leap across on his strong legs, carrying us all on his back!\"",
	"Lion: \"M-me?! I am terribly afraid of falling into that dark gulf… Still, if you hold fast to my mane, I suppose I must try!\"",
	"Dorothy: \"Good, brave Lion! Switch to the Lion [4 / Tab] and press E at the brink so we can grab your mane and leap across!\"",
]

const CHASM2_COUNSEL_LINES := [
	"Dorothy: \"Another great chasm — and this one has a roaring river far below! It's way too wide even for the Lion to jump.\"",
	"Scarecrow: \"Look at that towering pine right on the edge of the cliff! If we chop it cleanly, it will fall straight across as a timber bridge.\"",
	"Lion: \"My paws won't fell a tree that thick — this is a job for a steady heart and a sharp axe!\"",
	"Tin Man: \"Stand back, friends! Switch to me [3 / Tab] and press E (or F) at the pine so I can chop our bridge across the gorge!\"",
]

func _enter_tree() -> void:
	var p := get_node_or_null("/root/Party")
	if p and p.has_method("reset_party"):
		p.reset_party()

func _ready() -> void:
	_build_world()
	_spawn_party()
	_spawn_kalidahs()
	_add_wilds_whimsy()
	_ensure_compass()
	if hud and hud.has_method("set_kansas_mode"):
		hud.set_kansas_mode(false)
	_set_beat(Beat.CHASM_COUNSEL)
	var lt := get_node_or_null("/root/LevelTransition")
	if lt and lt.has_method("on_level_start"):
		lt.on_level_start("The Kalidah Wilds · Great Chasms")

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F8:
			_fell_pine_bridge()
			_set_beat(Beat.ROAD_TO_POPPIES)
			get_viewport().set_input_as_handled()
		elif event.keycode in [KEY_F9, KEY_F10]:
			_go_poppy_road()
			get_viewport().set_input_as_handled()

func _lead() -> CharacterBody3D:
	var p := get_node_or_null("/root/Party")
	if p and p.has_method("leader_body"):
		var b = p.call("leader_body")
		if b is CharacterBody3D:
			return b as CharacterBody3D
	return player

func _process(delta: float) -> void:
	if player == null or _going:
		return
	if _leap_cutscene_active:
		_tick_leap_cutscene(delta)
		return
	if _log_cutscene_active:
		_tick_log_cutscene(delta)
		return
	_tick_kalidahs(delta)
	_update_compass()
	var actor := _lead()
	if actor == null:
		return

	# Auto-recover if anyone ever slips below canyon rim
	var party_n := get_node_or_null("/root/Party")
	var cur_lead_id: StringName = party_n.call("leader_id") if (party_n and party_n.has_method("leader_id")) else &"dorothy"
	if party_n and party_n.has_method("each_member"):
		for m in party_n.call("each_member"):
			if m is CharacterBody3D and is_instance_valid(m):
				var mb := m as CharacterBody3D
				if mb.global_position.y < -1.8:
					mb.global_position = Vector3(0.0, 0.25, -34.0 if mb.global_position.z < -25.0 else (-14.5 if mb.global_position.z < 12.0 else 50.5))
					mb.velocity = Vector3.ZERO

	# Advance past Chasm 1 automatically if player crosses south of z = -13.5
	if beat in [Beat.CHASM_COUNSEL, Beat.LEAP_CHASM] and actor.global_position.z > -13.5:
		var p_cam := get_node_or_null("/root/Party")
		if p_cam and p_cam.has_method("exit_dialogue_shot"):
			p_cam.call("exit_dialogue_shot")
		_set_beat(Beat.KALIDAH_AMBUSH)

	var near_brink_north := Vector2(actor.global_position.x - CHASM1_BRINK.x, actor.global_position.z - CHASM1_BRINK.z).length() < 6.2 and actor.global_position.z < -26.0
	var near_brink_south := Vector2(actor.global_position.x - CHASM1_LAND.x, actor.global_position.z - CHASM1_LAND.z).length() < 5.5 and actor.global_position.z > -24.0
	var near_brink := near_brink_north or (beat == Beat.CHASM_COUNSEL and _counsel_idx > 0 and not _counsel_done)
	var near_chasm2_north := (Vector2(actor.global_position.x - CHASM2_NORTH_BRINK.x, actor.global_position.z - CHASM2_NORTH_BRINK.z).length() < 6.2 or actor.global_position.distance_to(PINE_POS) < 5.2) and actor.global_position.z < 40.0
	var near_chasm2_south := Vector2(actor.global_position.x - CHASM2_SOUTH_BRINK.x, actor.global_position.z - CHASM2_SOUTH_BRINK.z).length() < 6.0 and actor.global_position.z > 43.0
	var in_chasm2_counsel := _chasm2_counsel_idx > 0 and not _chasm2_counsel_done
	var near_gate := actor.global_position.distance_to(POPPY_GATE) < 4.8

	if Input.is_action_just_pressed("interact"):
		if beat == Beat.CHASM_COUNSEL and near_brink and not _counsel_done:
			_advance_counsel()
		elif near_brink_north or near_brink_south:
			if cur_lead_id != &"lion":
				if hud and hud.has_method("show_toast"):
					hud.call("show_toast", "Switch to the Cowardly Lion [4 / Tab] to leap across the Rocky Abyss!", 2.8)
			else:
				_perform_lion_chasm_leap(near_brink_north)
		elif not _pine_felled and (near_chasm2_north or in_chasm2_counsel):
			if not _chasm2_counsel_done:
				_advance_chasm2_counsel()
			elif cur_lead_id != &"tinman":
				if hud and hud.has_method("show_toast"):
					hud.call("show_toast", "Switch to the Tin Man [3 / Tab] to chop down the Towering Pine!", 2.8)
			else:
				_fell_pine_bridge()
		elif _pine_felled and near_chasm2_north:
			_perform_pine_log_crossing(true)
		elif _pine_felled and near_chasm2_south:
			_perform_pine_log_crossing(false)
		elif near_gate and (beat == Beat.ROAD_TO_POPPIES or _pine_felled):
			_go_poppy_road()
		else:
			var w := get_node_or_null("/root/Whimsy")
			if w and w.has_method("try_collect"):
				w.call("try_collect", actor)

	if hud:
		if beat == Beat.CHASM_COUNSEL and near_brink and not _counsel_done:
			hud.set_prompt("E  —  Hold council at the Rocky Abyss (%d/%d)" % [_counsel_idx + 1, COUNSEL_LINES.size()])
		elif near_brink_north:
			if cur_lead_id == &"lion":
				hud.set_prompt("E  —  Lion's Mane Leap across the Rocky Abyss!")
			else:
				hud.set_prompt("Switch to Lion [4 / Tab], then E  —  Leap across the Rocky Abyss")
		elif near_brink_south:
			if cur_lead_id == &"lion":
				hud.set_prompt("E  —  Lion's Mane Leap back north across the Rocky Abyss")
			else:
				hud.set_prompt("Switch to Lion [4 / Tab], then E  —  Leap back north")
		elif not _pine_felled and (near_chasm2_north or in_chasm2_counsel):
			if not _chasm2_counsel_done:
				hud.set_prompt("E  —  Hold council at the River Gorge (%d/%d)" % [_chasm2_counsel_idx + 1, CHASM2_COUNSEL_LINES.size()])
			elif cur_lead_id == &"tinman":
				hud.set_prompt("E / F  —  Chop down the Towering Pine (Tin Man)")
			else:
				hud.set_prompt("Switch to Tin Man [3 / Tab], then E / F  —  Chop down the Towering Pine")
		elif _pine_felled and near_chasm2_north:
			hud.set_prompt("E  —  Walk across the Fallen Pine Log bridge!")
		elif _pine_felled and near_chasm2_south:
			hud.set_prompt("E  —  Walk back north across the Fallen Pine Log")
		elif near_gate:
			hud.set_prompt("E  —  Enter the Deadly Poppy Field (Ch. VIII)")

func _advance_counsel() -> void:
	var p_cam := get_node_or_null("/root/Party")
	if _counsel_idx >= COUNSEL_LINES.size():
		_counsel_done = true
		if p_cam and p_cam.has_method("exit_dialogue_shot"):
			p_cam.call("exit_dialogue_shot")
		_set_beat(Beat.LEAP_CHASM)
		return
	var line: String = COUNSEL_LINES[_counsel_idx]
	_counsel_idx += 1
	var dui := get_node_or_null("/root/DialogueUI")
	if dui and dui.has_method("say_line"):
		dui.say_line(line, true)
	if p_cam and p_cam.has_method("enter_dialogue_shot") and player and lion:
		var sp_n: Node3D = player
		var ls_n: Node3D = lion
		var rev := false
		if line.begins_with("Scarecrow:") and scarecrow:
			sp_n = scarecrow; ls_n = lion; rev = true
		elif line.begins_with("Tin Man:") and tinman:
			sp_n = tinman; ls_n = scarecrow if scarecrow else player; rev = false
		elif line.begins_with("Lion:"):
			sp_n = lion; ls_n = player; rev = true
		p_cam.call("enter_dialogue_shot", sp_n, ls_n, rev)
	if _counsel_idx >= COUNSEL_LINES.size():
		_counsel_done = true
		if p_cam and p_cam.has_method("exit_dialogue_shot"):
			p_cam.call("exit_dialogue_shot")
		_set_beat(Beat.LEAP_CHASM)

func _advance_chasm2_counsel() -> void:
	var p_cam := get_node_or_null("/root/Party")
	if _chasm2_counsel_idx >= CHASM2_COUNSEL_LINES.size():
		_chasm2_counsel_done = true
		if p_cam and p_cam.has_method("exit_dialogue_shot"):
			p_cam.call("exit_dialogue_shot")
		return
	var line: String = CHASM2_COUNSEL_LINES[_chasm2_counsel_idx]
	_chasm2_counsel_idx += 1
	var dui := get_node_or_null("/root/DialogueUI")
	if dui and dui.has_method("say_line"):
		dui.say_line(line, true)
	if p_cam and p_cam.has_method("enter_dialogue_shot") and player and tinman:
		var sp_n: Node3D = player
		var ls_n: Node3D = tinman
		var rev := false
		if line.begins_with("Scarecrow:") and scarecrow:
			sp_n = scarecrow; ls_n = tinman; rev = true
		elif line.begins_with("Lion:") and lion:
			sp_n = lion; ls_n = tinman; rev = false
		elif line.begins_with("Tin Man:"):
			sp_n = tinman; ls_n = player; rev = true
		p_cam.call("enter_dialogue_shot", sp_n, ls_n, rev)
	if _chasm2_counsel_idx >= CHASM2_COUNSEL_LINES.size():
		_chasm2_counsel_done = true
		if p_cam and p_cam.has_method("exit_dialogue_shot"):
			p_cam.call("exit_dialogue_shot")

func _collect_all_leap_members() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for cand in [player, lion, scarecrow, tinman]:
		if cand and is_instance_valid(cand) and not out.has(cand):
			out.append(cand)
	for t in get_tree().get_nodes_in_group("toto"):
		if t is Node3D and is_instance_valid(t) and not out.has(t):
			out.append(t as Node3D)
	return out

func _set_chasm1_barrier_enabled(enabled: bool) -> void:
	if _chasm1_barrier:
		for c in _chasm1_barrier.get_children():
			if c is CollisionShape3D:
				(c as CollisionShape3D).set_deferred("disabled", not enabled)

func _set_chasm2_barrier_enabled(enabled: bool) -> void:
	if _chasm2_barrier:
		for c in _chasm2_barrier.get_children():
			if c is CollisionShape3D:
				(c as CollisionShape3D).set_deferred("disabled", not enabled)

## Spyro: Year of the Dragon-style Dynamic 360° Lion's Mane Leap Vignette!
## Faithful to Baum Ch. 7: Dorothy, Scarecrow, Tin Man, and Toto climb onto & hold fast to the
## Cowardly Lion's golden mane/back, and ONLY the Lion sprints and leaps heroically across the
## jagged Rocky Abyss while the sweeping 360° camera orbits them mid-air!
func _perform_lion_chasm_leap(going_south: bool = true) -> void:
	if _leap_cutscene_active or _log_cutscene_active:
		return
	var p_cam := get_node_or_null("/root/Party")
	if p_cam and p_cam.has_method("exit_dialogue_shot"):
		p_cam.call("exit_dialogue_shot")

	var members := _collect_all_leap_members()
	var launch_base := CHASM1_BRINK if going_south else CHASM1_LAND
	var land_base := CHASM1_LAND if going_south else CHASM1_BRINK
	var dir_z := 1.0 if going_south else -1.0
	var face_yaw := PI if going_south else 0.0

	var land_offsets: Array[Vector3] = [
		Vector3(-1.85, 0.0, -0.6 * dir_z),
		Vector3(0.0, 0.0, 0.6 * dir_z),
		Vector3(1.85, 0.0, -0.6 * dir_z),
		Vector3(-1.65, 0.0, -2.5 * dir_z),
		Vector3(1.45, 0.0, -2.1 * dir_z),
	]

	if DisplayServer.get_name() in ["headless", "Dummy"]:
		for i in range(members.size()):
			var off: Vector3 = land_offsets[mini(i, land_offsets.size() - 1)]
			members[i].global_position = land_base + off
		if going_south and beat in [Beat.CHASM_COUNSEL, Beat.LEAP_CHASM]:
			_set_beat(Beat.KALIDAH_AMBUSH)
		return

	_leap_cutscene_active = true
	_leap_t = 0.0
	_leap_dir_south = going_south
	_leap_lion_roared = false
	_leap_lion_landed = false
	_leap_actors.clear()
	_set_chasm1_barrier_enabled(false)

	_leap_lion_start = launch_base + Vector3(0.0, 0.0, -3.4 * dir_z)
	_leap_lion_takeoff = launch_base + Vector3(0.0, 0.0, 0.4 * dir_z)
	_leap_lion_dest = land_base + Vector3(0.0, 0.0, 0.6 * dir_z)

	if lion and is_instance_valid(lion):
		lion.global_position = _leap_lion_start
		lion.velocity = Vector3.ZERO
		var lvis := lion.get_node_or_null("Visual") as Node3D
		if lvis:
			lvis.rotation.y = face_yaw

	var dui := get_node_or_null("/root/DialogueUI")
	if dui:
		if dui.has_method("say"):
			dui.call("say", "Lion", "Hold fast to my mane, everyone — ROOOAR! Over the abyss we go!", true, 2.4)
		if dui.has_method("set_cinema_letterbox"):
			dui.call("set_cinema_letterbox", true)

	# Riders (Dorothy, Scarecrow, Tin Man, Toto) approach from beside the Lion, grab onto his mane/back,
	# ride securely on him across the abyss, then hop off into clean formation on the far road!
	var rider_starts: Array[Vector3] = [
		launch_base + Vector3(-2.1, 0.0, -3.6 * dir_z),
		launch_base + Vector3(2.1, 0.0, -3.6 * dir_z),
		launch_base + Vector3(-1.8, 0.0, -5.0 * dir_z),
		launch_base + Vector3(1.6, 0.0, -2.8 * dir_z),
	]
	var ride_offsets: Array[Vector3] = [
		Vector3(0.0, 0.96, 0.22 * dir_z),     # Dorothy gripping the golden mane right behind Lion's shoulders!
		Vector3(-0.34, 0.90, -0.22 * dir_z),  # Scarecrow clutching left flank of mane/back!
		Vector3(0.34, 0.90, -0.26 * dir_z),   # Tin Man clutching right flank of back!
		Vector3(0.0, 1.18, 0.56 * dir_z),     # Toto nestled right at the front of the Lion's mane!
	]
	var rider_dests: Array[Vector3] = [
		land_base + Vector3(-1.85, 0.0, -0.5 * dir_z),
		land_base + Vector3(1.90, 0.0, -0.5 * dir_z),
		land_base + Vector3(-1.65, 0.0, -2.5 * dir_z),
		land_base + Vector3(1.35, 0.0, 0.2 * dir_z),
	]
	var r_idx := 0
	for m in members:
		if m == lion:
			continue
		var r_start: Vector3 = rider_starts[mini(r_idx, rider_starts.size() - 1)]
		var r_off: Vector3 = ride_offsets[mini(r_idx, ride_offsets.size() - 1)]
		var r_dst: Vector3 = rider_dests[mini(r_idx, rider_dests.size() - 1)]
		m.global_position = r_start
		if m is CharacterBody3D:
			(m as CharacterBody3D).velocity = Vector3.ZERO
		var vis := m.get_node_or_null("Visual") as Node3D
		if vis:
			vis.rotation.y = face_yaw
		_leap_actors.append({
			"node": m,
			"vis": vis,
			"start": r_start,
			"ride_off": r_off,
			"dest": r_dst,
			"face_yaw": face_yaw,
		})
		r_idx += 1

	var vp := get_viewport()
	_leap_prev_cam = vp.get_camera_3d() if vp else null
	_leap_cam = Camera3D.new()
	_leap_cam.name = "ChasmLeapActionCam"
	_leap_cam.fov = 48.0
	_leap_cam.near = 0.08
	_leap_cam.far = 420.0
	add_child(_leap_cam)
	_leap_cam.global_position = Vector3(-8.5, 3.8, launch_base.z - 5.2 * dir_z)
	_leap_cam.look_at(_leap_lion_start + Vector3(0.0, 1.2, 0.0), Vector3.UP)
	_leap_cam.current = true

func _tick_leap_cutscene(delta: float) -> void:
	_leap_t += delta
	var mount_dur := 0.45
	var run_dur := 0.34
	var air_dur := 0.90
	var dismount_dur := 0.48
	var fx := get_node_or_null("/root/CombatFx")
	var dir_z := 1.0 if _leap_dir_south else -1.0
	var face_yaw := PI if _leap_dir_south else 0.0

	var lion_pos := _leap_lion_start
	var lion_pitch := 0.0
	var lion_spd := 0.0

	if _leap_t < mount_dur:
		# Phase 1: Lion braces low while Dorothy, Scarecrow, Tin Man & Toto hop onto his mane/back!
		lion_pos = _leap_lion_start
		lion_pitch = 0.10
		lion_spd = 0.0
	elif _leap_t < mount_dur + run_dur:
		# Phase 2: Mighty roar + Lion sprint-charges the cliff edge carrying everyone!
		if not _leap_lion_roared:
			_leap_lion_roared = true
			if fx:
				if fx.has_method("roar_shockwave"):
					fx.call("roar_shockwave", self, _leap_lion_start + Vector3(0.0, 0.65, 0.0), Vector3(0.0, 0.0, dir_z), 4.6)
				if fx.has_method("ring"):
					fx.call("ring", self, _leap_lion_start + Vector3(0.0, 0.15, 0.0), Color(1.0, 0.86, 0.36), 2.6, 0.42)
		var u := clampf((_leap_t - mount_dur) / run_dur, 0.0, 1.0)
		lion_pos = _leap_lion_start.lerp(_leap_lion_takeoff, u)
		lion_pitch = -0.16
		lion_spd = 11.5
	elif _leap_t < mount_dur + run_dur + air_dur:
		# Phase 3: ONLY the Lion leaps high across the Rocky Abyss with the whole party clinging to his mane!
		var u := clampf((_leap_t - mount_dur - run_dur) / air_dur, 0.0, 1.0)
		if u < 0.08 and fx and fx.has_method("blink_afterimage") and lion and is_instance_valid(lion):
			fx.call("blink_afterimage", lion, _leap_lion_takeoff, Vector3(0.0, 0.0, dir_z), face_yaw)
		var horiz := _leap_lion_takeoff.lerp(_leap_lion_dest, u)
		var arc_y := 4.0 * 5.4 * u * (1.0 - u)
		lion_pos = Vector3(horiz.x, lerpf(_leap_lion_takeoff.y, _leap_lion_dest.y, u) + arc_y, horiz.z)
		lion_pitch = lerpf(-0.36, 0.26, u)
		lion_spd = 12.5
	else:
		# Phase 4: Thunderous landing + companions hop cleanly off the Lion's back into formation!
		lion_pos = _leap_lion_dest
		lion_pitch = 0.0
		lion_spd = 0.0
		if not _leap_lion_landed:
			_leap_lion_landed = true
			if fx and fx.has_method("ring"):
				fx.call("ring", self, _leap_lion_dest + Vector3(0.0, 0.15, 0.0), Color(1.0, 0.88, 0.42), 3.4, 0.48)

	if lion and is_instance_valid(lion):
		lion.global_position = lion_pos
		var lvis := lion.get_node_or_null("Visual") as Node3D
		if lvis:
			lvis.rotation.y = face_yaw
			lvis.rotation.x = lion_pitch
		var lbody := lion.get_node_or_null("Visual/Body")
		if lbody and lbody.has_method("set_locomotion"):
			lbody.call("set_locomotion", lion_spd, delta)

	# Position every rider: mount onto Lion's mane -> cling tightly during leap -> hop off cleanly on landing!
	for entry in _leap_actors:
		var m := entry["node"] as Node3D
		if m == null or not is_instance_valid(m):
			continue
		var vis := entry["vis"] as Node3D
		var r_start: Vector3 = entry["start"]
		var r_off: Vector3 = entry["ride_off"]
		var r_dst: Vector3 = entry["dest"]
		if _leap_t < mount_dur:
			var mu := clampf(_leap_t / mount_dur, 0.0, 1.0)
			var hop_y := sin(mu * PI) * 0.85
			var mount_pt := _leap_lion_start + r_off
			m.global_position = r_start.lerp(mount_pt, mu) + Vector3(0.0, hop_y, 0.0)
			if vis:
				vis.rotation.y = face_yaw
				vis.rotation.x = -0.20 * mu
		elif _leap_t < mount_dur + run_dur + air_dur:
			# Clinging securely onto the Lion's mane & back as HE carries them across the abyss!
			m.global_position = lion_pos + r_off
			if vis:
				vis.rotation.y = face_yaw
				vis.rotation.x = -0.28 + lion_pitch * 0.55
			var rbody := m.get_node_or_null("Visual/Body")
			if rbody and rbody.has_method("set_locomotion"):
				rbody.call("set_locomotion", 0.0, delta)
		else:
			var du := clampf((_leap_t - mount_dur - run_dur - air_dur) / dismount_dur, 0.0, 1.0)
			var dismount_hop := sin(du * PI) * 0.72
			var ride_end := _leap_lion_dest + r_off
			m.global_position = ride_end.lerp(r_dst, du) + Vector3(0.0, dismount_hop, 0.0)
			if vis:
				vis.rotation.y = face_yaw
				vis.rotation.x = 0.0

	# Sweeping 360° Spyro-style dynamic orbit camera tracking the Lion & riders across the abyss!
	var total_dur := mount_dur + run_dur + air_dur + dismount_dur + 0.35
	if _leap_cam and is_instance_valid(_leap_cam):
		var cam_u := clampf(_leap_t / total_dur, 0.0, 1.0)
		var orbit_ang := lerpf(-2.10, 0.85, cam_u) if _leap_dir_south else lerpf(1.05, -1.95, cam_u)
		var orbit_rad := lerpf(11.4, 8.2, sin(cam_u * PI))
		var cam_y := lerpf(3.9, 3.0, cam_u) + sin(cam_u * PI) * 2.2
		var target_cam := Vector3(
			lion_pos.x + cos(orbit_ang) * orbit_rad,
			cam_y,
			lion_pos.z + sin(orbit_ang) * orbit_rad
		)
		_leap_cam.global_position = _leap_cam.global_position.lerp(target_cam, clampf(delta * 5.6, 0.0, 1.0))
		var look_pt := lion_pos + Vector3(0.0, 1.25, 0.0)
		if _leap_cam.global_position.distance_to(look_pt) > 0.15:
			_leap_cam.look_at(look_pt, Vector3.UP)

	if _leap_t >= total_dur:
		_end_leap_cutscene()

func _end_leap_cutscene() -> void:
	_leap_cutscene_active = false
	_set_chasm1_barrier_enabled(true)
	if _leap_prev_cam and is_instance_valid(_leap_prev_cam):
		_leap_prev_cam.current = true
	_leap_prev_cam = null
	if _leap_cam and is_instance_valid(_leap_cam):
		_leap_cam.queue_free()
	_leap_cam = null
	var dui := get_node_or_null("/root/DialogueUI")
	if dui and dui.has_method("set_cinema_letterbox"):
		dui.call("set_cinema_letterbox", false)
	var party_f := get_node_or_null("/root/Party")
	if party_f and party_f.has_method("face_all_forward"):
		party_f.call("face_all_forward", PI if _leap_dir_south else 0.0)
	if _leap_dir_south and beat in [Beat.CHASM_COUNSEL, Beat.LEAP_CHASM]:
		_set_beat(Beat.KALIDAH_AMBUSH)

## Spyro-style Dynamic 360° Fallen Pine-Log Crossing Vignette!
## Once Tin Man has felled the pine, ANY character can press E on either brink to walk the entire
## party single-file cleanly along the top of the fallen timber log across the roaring river gorge!
func _perform_pine_log_crossing(going_south: bool = true) -> void:
	if _log_cutscene_active or _leap_cutscene_active or not _pine_felled:
		return
	var p_cam := get_node_or_null("/root/Party")
	if p_cam and p_cam.has_method("exit_dialogue_shot"):
		p_cam.call("exit_dialogue_shot")

	var members := _collect_all_leap_members()
	var start_z := 33.4 if going_south else 49.4
	var end_z := 49.4 if going_south else 33.4
	var dir_z := 1.0 if going_south else -1.0
	var face_yaw := PI if going_south else 0.0
	var land_base := CHASM2_SOUTH_BRINK if going_south else CHASM2_NORTH_BRINK

	var land_offsets: Array[Vector3] = [
		Vector3(0.0, 0.0, 1.4 * dir_z),
		Vector3(1.85, 0.0, 0.4 * dir_z),
		Vector3(-1.85, 0.0, 0.4 * dir_z),
		Vector3(-1.65, 0.0, -1.2 * dir_z),
		Vector3(1.35, 0.0, 1.5 * dir_z),
	]

	if DisplayServer.get_name() in ["headless", "Dummy"]:
		for i in range(members.size()):
			var off: Vector3 = land_offsets[mini(i, land_offsets.size() - 1)]
			members[i].global_position = land_base + off
		return

	_log_cutscene_active = true
	_log_t = 0.0
	_log_dir_south = going_south
	_log_actors.clear()
	_set_chasm2_barrier_enabled(false)

	var dui := get_node_or_null("/root/DialogueUI")
	if dui:
		if dui.has_method("say"):
			dui.call("say", "Dorothy", "Single file across the pine trunk — don't look down at the rapids!", true, 2.5)
		if dui.has_method("set_cinema_letterbox"):
			dui.call("set_cinema_letterbox", true)

	for i in range(members.size()):
		var m := members[i]
		var queue_start := Vector3(0.0, 0.08, start_z - float(i) * 1.35 * dir_z)
		var log_entry := Vector3(0.0, 0.72, start_z + 0.8 * dir_z)
		var log_exit := Vector3(0.0, 0.72, end_z - 0.8 * dir_z)
		var dst_off: Vector3 = land_offsets[mini(i, land_offsets.size() - 1)]
		var dest := land_base + dst_off
		m.global_position = queue_start
		if m is CharacterBody3D:
			(m as CharacterBody3D).velocity = Vector3.ZERO
		var vis := m.get_node_or_null("Visual") as Node3D
		if vis:
			vis.rotation.y = face_yaw
		_log_actors.append({
			"node": m,
			"vis": vis,
			"queue_start": queue_start,
			"log_entry": log_entry,
			"log_exit": log_exit,
			"dest": dest,
			"delay": float(i) * 0.28,
			"face_yaw": face_yaw,
		})

	var vp := get_viewport()
	_log_prev_cam = vp.get_camera_3d() if vp else null
	_log_cam = Camera3D.new()
	_log_cam.name = "PineLogActionCam"
	_log_cam.fov = 48.0
	_log_cam.near = 0.08
	_log_cam.far = 420.0
	add_child(_log_cam)
	_log_cam.global_position = Vector3(-9.5, 4.4, start_z)
	_log_cam.look_at(Vector3(0.0, 1.1, 41.5), Vector3.UP)
	_log_cam.current = true

func _tick_log_cutscene(delta: float) -> void:
	_log_t += delta
	var step_on_dur := 0.26
	var walk_log_dur := 1.35
	var step_off_dur := 0.34
	var focus_sum := Vector3.ZERO
	var focus_cnt := 0
	var all_done := true

	for entry in _log_actors:
		var m := entry["node"] as Node3D
		if m == null or not is_instance_valid(m):
			continue
		var vis := entry["vis"] as Node3D
		var local_t := _log_t - float(entry["delay"])
		var q_start: Vector3 = entry["queue_start"]
		var l_entry: Vector3 = entry["log_entry"]
		var l_exit: Vector3 = entry["log_exit"]
		var dest: Vector3 = entry["dest"]
		var face_yaw: float = float(entry["face_yaw"])
		var body_n := m.get_node_or_null("Visual/Body")

		if local_t < 0.0:
			all_done = false
			m.global_position = q_start
		elif local_t < step_on_dur:
			all_done = false
			var u := clampf(local_t / step_on_dur, 0.0, 1.0)
			m.global_position = q_start.lerp(l_entry, u) + Vector3(0.0, sin(u * PI) * 0.22, 0.0)
			if vis:
				vis.rotation.y = face_yaw
				vis.rotation.z = 0.0
			if body_n and body_n.has_method("set_locomotion"):
				body_n.call("set_locomotion", 5.5, delta)
		elif local_t < step_on_dur + walk_log_dur:
			# Carefully walking single-file right along the top of the fallen pine trunk!
			all_done = false
			var u := clampf((local_t - step_on_dur) / walk_log_dur, 0.0, 1.0)
			m.global_position = l_entry.lerp(l_exit, u)
			if vis:
				vis.rotation.y = face_yaw
				vis.rotation.z = sin(_log_t * 7.5 + float(entry["delay"]) * 4.0) * 0.06
			if body_n and body_n.has_method("set_locomotion"):
				body_n.call("set_locomotion", 6.2, delta)
		elif local_t < step_on_dur + walk_log_dur + step_off_dur:
			all_done = false
			var u := clampf((local_t - step_on_dur - walk_log_dur) / step_off_dur, 0.0, 1.0)
			m.global_position = l_exit.lerp(dest, u) + Vector3(0.0, sin(u * PI) * 0.18, 0.0)
			if vis:
				vis.rotation.y = face_yaw
				vis.rotation.z = 0.0
			if body_n and body_n.has_method("set_locomotion"):
				body_n.call("set_locomotion", 5.0, delta)
		else:
			m.global_position = dest
			if vis:
				vis.rotation.y = face_yaw
				vis.rotation.z = 0.0
			if body_n and body_n.has_method("set_locomotion"):
				body_n.call("set_locomotion", 0.0, delta)
		focus_sum += m.global_position
		focus_cnt += 1

	var total_est := step_on_dur + walk_log_dur + step_off_dur + float(maxi(_log_actors.size() - 1, 0)) * 0.28 + 0.35
	if _log_cam and is_instance_valid(_log_cam) and focus_cnt > 0:
		var center := focus_sum / float(focus_cnt)
		var cam_u := clampf(_log_t / total_est, 0.0, 1.0)
		var orbit_ang := lerpf(-2.25, 0.90, cam_u) if _log_dir_south else lerpf(0.95, -2.15, cam_u)
		var orbit_rad := lerpf(11.8, 9.2, sin(cam_u * PI))
		var cam_y := lerpf(4.6, 3.3, cam_u) + sin(cam_u * PI) * 1.4
		var target_cam := Vector3(
			center.x + cos(orbit_ang) * orbit_rad,
			cam_y,
			center.z + sin(orbit_ang) * orbit_rad
		)
		_log_cam.global_position = _log_cam.global_position.lerp(target_cam, clampf(delta * 4.8, 0.0, 1.0))
		var look_pt := center + Vector3(0.0, 1.1, 0.0)
		if _log_cam.global_position.distance_to(look_pt) > 0.15:
			_log_cam.look_at(look_pt, Vector3.UP)

	if all_done and _log_t >= total_est:
		_end_log_cutscene()

func _end_log_cutscene() -> void:
	_log_cutscene_active = false
	_set_chasm2_barrier_enabled(true)
	if _log_prev_cam and is_instance_valid(_log_prev_cam):
		_log_prev_cam.current = true
	_log_prev_cam = null
	if _log_cam and is_instance_valid(_log_cam):
		_log_cam.queue_free()
	_log_cam = null
	var dui := get_node_or_null("/root/DialogueUI")
	if dui and dui.has_method("set_cinema_letterbox"):
		dui.call("set_cinema_letterbox", false)
	var party_f := get_node_or_null("/root/Party")
	if party_f and party_f.has_method("face_all_forward"):
		party_f.call("face_all_forward", PI if _log_dir_south else 0.0)

func _fell_pine_bridge() -> void:
	if _pine_felled:
		return
	_pine_felled = true
	_chasm2_counsel_done = true
	# Keep _chasm2_barrier SOLID so nobody can walk across the empty river gorge beside the fallen pine log!
	# Crossing the fallen pine log happens cleanly via the 360° Timber-Log Crossing vignette on [E]!
	if _pine_bridge_body:
		for c in _pine_bridge_body.get_children():
			if c is CollisionShape3D:
				(c as CollisionShape3D).set_deferred("disabled", false)
	var fx := get_node_or_null("/root/CombatFx")
	if fx and fx.has_method("ring"):
		fx.call("ring", self, PINE_POS + Vector3(0, 0.6, 0), Color(0.95, 0.80, 0.35), 3.6, 0.45)
	if _pine_pivot:
		if DisplayServer.get_name() in ["headless", "Dummy"]:
			_pine_pivot.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		else:
			var tw := create_tween()
			tw.tween_property(_pine_pivot, "rotation_degrees:x", 90.0, 0.85).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	var dui := get_node_or_null("/root/DialogueUI")
	if dui and dui.has_method("say_line"):
		dui.say_line("Tin Man: \"TIMBER! Press E at the fallen pine trunk so we can all walk across the bridge!\"", true)
	var sm := get_node_or_null("/root/SaveManager")
	if sm and sm.has_method("add_desire"):
		sm.call("add_desire", 20, "Kalidah Pine Bridge")
	_set_beat(Beat.ROAD_TO_POPPIES)

func on_enemy_down(_who: Node) -> void:
	_kalidah_kills += 1
	if beat == Beat.KALIDAH_AMBUSH and _kalidah_kills >= _kalidahs.size():
		_set_beat(Beat.FELL_PINE)

func _set_beat(next: Beat) -> void:
	beat = next
	if hud == null:
		return
	match beat:
		Beat.CHASM_COUNSEL:
			hud.set_objective("Follow the Yellow Brick Road south through the dark forest to the First Great Chasm (E).")
		Beat.LEAP_CHASM:
			hud.set_objective("Switch to the Cowardly Lion [4 / Tab] and press E at the Rocky Abyss brink to leap across!")
		Beat.KALIDAH_AMBUSH:
			if _kalidah_kills >= _kalidahs.size():
				_set_beat(Beat.FELL_PINE)
				return
			hud.set_objective("Kalidah Beasts ambush the ridge! Defeat the ferocious tiger-bear monsters (%d/%d)." % [_kalidah_kills, _kalidahs.size()])
		Beat.FELL_PINE:
			if _pine_felled:
				_set_beat(Beat.ROAD_TO_POPPIES)
				return
			hud.set_objective("A Second Great Chasm blocks the road! Hold council (E), then switch to Tin Man [3 / Tab] to chop the Towering Pine!")
		Beat.ROAD_TO_POPPIES:
			hud.set_objective("FINAL STEP (L3a): Press E at the fallen pine log to walk across to the Poppy Field Gate (E).")

func _go_poppy_road() -> void:
	if _going:
		return
	_going = true
	var lt := get_node_or_null("/root/LevelTransition")
	if lt and lt.has_method("go_to"):
		lt.go_to(POPPY_SCENE, "Beyond the dark forest, scarlet blossoms scent the breeze…", "The Deadly Poppy Field")
	else:
		get_tree().change_scene_to_file(POPPY_SCENE)

func _build_world() -> void:
	# Three expansive canyon plateaus separated by Two Great Chasms (~15-min deep exploration!)
	# North Plateau: z = -108..-31 | Central Kalidah Ridge: z = -19..+35 | South Plateau: z = +48..+108
	_add_box(Vector3(0, -0.25, -69.5), Vector3(112, 0.5, 77.0), Color(0.16, 0.28, 0.18), "NorthPlateau")
	_add_box(Vector3(0, -0.25, 8.0), Vector3(112, 0.5, 54.0), Color(0.18, 0.26, 0.16), "KalidahRidge")
	_add_box(Vector3(0, -0.25, 78.0), Vector3(112, 0.5, 60.0), Color(0.24, 0.42, 0.24), "SouthPlateau")

	# =========================================================================
	# CHASM 1 (z = -25.0): THE GREAT JAGGED-ROCK DITCH (Baum Ch. 7 — Lion's Mane Leap [E]!)
	# Book-accurate: "a very wide ditch, very deep, with many big, jagged rocks at the bottom."
	# Dense bed of towering jagged obsidian-granite rock teeth, layered boulders, stepped craggy
	# cliffs, swirling canyon mist, and amber brink beacons — unmistakably distinct from Chasm 2!
	# =========================================================================
	var abyss_m := StandardMaterial3D.new()
	abyss_m.albedo_color = Color(0.08, 0.06, 0.10)
	abyss_m.roughness = 0.96
	var mist_m := StandardMaterial3D.new()
	mist_m.albedo_color = Color(0.30, 0.24, 0.40, 0.34)
	mist_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mist_m.emission_enabled = true
	mist_m.emission = Color(0.24, 0.18, 0.36)
	mist_m.emission_energy_multiplier = 0.45
	var crag_dark := StandardMaterial3D.new()
	crag_dark.albedo_color = Color(0.22, 0.19, 0.23)
	crag_dark.roughness = 0.94
	var crag_mid := StandardMaterial3D.new()
	crag_mid.albedo_color = Color(0.32, 0.28, 0.31)
	crag_mid.roughness = 0.92
	var crag_slate := StandardMaterial3D.new()
	crag_slate.albedo_color = Color(0.40, 0.36, 0.38)
	crag_slate.roughness = 0.90
	var rock_mats: Array[StandardMaterial3D] = [crag_dark, crag_mid, crag_slate]

	var cz1 := -25.0
	var ab_mi := MeshInstance3D.new()
	var ab_box := BoxMesh.new(); ab_box.size = Vector3(116.0, 0.4, 14.2)
	ab_mi.mesh = ab_box; ab_mi.material_override = abyss_m
	ab_mi.position = Vector3(0.0, -4.6, cz1)
	add_child(ab_mi)
	for mi_i in range(2):
		var m_pl := MeshInstance3D.new()
		var m_bx := BoxMesh.new(); m_bx.size = Vector3(114.0, 0.08, 12.6)
		m_pl.mesh = m_bx; m_pl.material_override = mist_m
		m_pl.position = Vector3(0.0, -3.4 + float(mi_i) * 1.15, cz1)
		add_child(m_pl)
	# Stepped craggy stone cliff rims along north & south edges of the ditch
	for rim_z1 in [cz1 - 6.6, cz1 + 6.6]:
		var w1 := MeshInstance3D.new()
		var w1_b := BoxMesh.new(); w1_b.size = Vector3(112.0, 4.8, 0.95)
		w1.mesh = w1_b; w1.material_override = crag_dark
		w1.position = Vector3(0.0, -2.4, float(rim_z1))
		add_child(w1)
		var ledge := MeshInstance3D.new()
		var lb := BoxMesh.new(); lb.size = Vector3(112.0, 0.9, 1.35)
		ledge.mesh = lb; ledge.material_override = crag_mid
		ledge.position = Vector3(0.0, -1.65, float(rim_z1) + (0.45 if rim_z1 < cz1 else -0.45))
		add_child(ledge)

	# Dense bed of big, sharp jagged rocks filling the ENTIRE ditch (extra dense right under the road gap!)
	var spire_rng := RandomNumberGenerator.new()
	spire_rng.seed = 909
	# 1) Hero jagged crag teeth right in the central road gap (-12..+12) rising visibly close to the rim!
	for ci in range(26):
		var sx := -11.5 + float(ci) * 0.92 + spire_rng.randf_range(-0.35, 0.35)
		var sz := cz1 + spire_rng.randf_range(-4.8, 4.8)
		var sh := spire_rng.randf_range(2.9, 4.35) # peaks reach y = -1.6 to -0.25 right below the road!
		var sp_mi := MeshInstance3D.new()
		var sp_cyl := CylinderMesh.new()
		sp_cyl.top_radius = spire_rng.randf_range(0.04, 0.16)
		sp_cyl.bottom_radius = spire_rng.randf_range(0.75, 1.45)
		sp_cyl.height = sh
		sp_cyl.radial_segments = spire_rng.randi_range(5, 7)
		sp_mi.mesh = sp_cyl
		sp_mi.material_override = rock_mats[ci % rock_mats.size()]
		sp_mi.position = Vector3(sx, -4.5 + sh * 0.5, sz)
		sp_mi.rotation_degrees = Vector3(spire_rng.randf_range(-16.0, 16.0), spire_rng.randf_range(0.0, 360.0), spire_rng.randf_range(-16.0, 16.0))
		add_child(sp_mi)
		# Chunky jagged boulder shoulder wedged at the base of every second spire
		if ci % 2 == 0:
			var bld := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(spire_rng.randf_range(1.2, 2.2), spire_rng.randf_range(1.3, 2.4), spire_rng.randf_range(1.2, 2.1))
			bld.mesh = bm
			bld.material_override = rock_mats[(ci + 1) % rock_mats.size()]
			bld.position = Vector3(sx + spire_rng.randf_range(-0.6, 0.6), -3.2 + spire_rng.randf_range(0.0, 0.9), sz + spire_rng.randf_range(-0.6, 0.6))
			bld.rotation_degrees = Vector3(spire_rng.randf_range(-28.0, 28.0), spire_rng.randf_range(0.0, 360.0), spire_rng.randf_range(-28.0, 28.0))
			add_child(bld)
	# 2) Flanking jagged rock ridges stretching far left & right across the entire forest ditch
	for si in range(28):
		var side_s := -1.0 if (si % 2 == 0) else 1.0
		var sx := side_s * (12.5 + float(si / 2) * 2.8 + spire_rng.randf_range(-0.8, 0.8))
		var sz := cz1 + spire_rng.randf_range(-4.5, 4.5)
		var sh := spire_rng.randf_range(2.8, 4.2)
		var sp_mi := MeshInstance3D.new()
		var sp_cyl := CylinderMesh.new()
		sp_cyl.top_radius = 0.08
		sp_cyl.bottom_radius = spire_rng.randf_range(0.85, 1.55)
		sp_cyl.height = sh
		sp_cyl.radial_segments = 6
		sp_mi.mesh = sp_cyl; sp_mi.material_override = rock_mats[si % rock_mats.size()]
		sp_mi.position = Vector3(sx, -4.5 + sh * 0.5, sz)
		sp_mi.rotation_degrees = Vector3(spire_rng.randf_range(-14.0, 14.0), spire_rng.randf_range(0.0, 360.0), spire_rng.randf_range(-14.0, 14.0))
		add_child(sp_mi)
	# Amber warning brink stones framing the north & south edges of Chasm 1
	var amber_m := StandardMaterial3D.new()
	amber_m.albedo_color = Color(0.98, 0.72, 0.24)
	amber_m.emission_enabled = true
	amber_m.emission = Color(0.98, 0.68, 0.20)
	amber_m.emission_energy_multiplier = 1.6
	for bx1 in [-3.4, 3.4]:
		for bz1 in [cz1 - 6.3, cz1 + 6.3]:
			var post := MeshInstance3D.new()
			var pc := CylinderMesh.new(); pc.top_radius = 0.16; pc.bottom_radius = 0.24; pc.height = 1.55
			post.mesh = pc; post.material_override = crag_dark
			post.position = Vector3(float(bx1), 0.78, float(bz1))
			add_child(post)
			var orb := MeshInstance3D.new()
			var os := SphereMesh.new(); os.radius = 0.22; os.height = 0.44
			orb.mesh = os; orb.material_override = amber_m
			orb.position = Vector3(float(bx1), 1.68, float(bz1))
			add_child(orb)

	# Full-width IMPASSABLE Canyon Barrier on Chasm 1 (disabled only during the Spyro 360° Sprint-Leap!)
	_chasm1_barrier = StaticBody3D.new()
	_chasm1_barrier.name = "Chasm1ImpassableBarrier"
	_chasm1_barrier.collision_layer = 1
	add_child(_chasm1_barrier)
	_chasm1_barrier.global_position = Vector3(0.0, 3.0, cz1)
	var b1_col := CollisionShape3D.new()
	var b1_sh := BoxShape3D.new()
	b1_sh.size = Vector3(114.0, 8.0, 11.2)
	b1_col.shape = b1_sh
	_chasm1_barrier.add_child(b1_col)

	# =========================================================================
	# CHASM 2 (z = 41.5): THE RAGING TURQUOISE RIVER GORGE (Fell Towering Pine [E / F]!)
	# =========================================================================
	var river_m := StandardMaterial3D.new()
	river_m.albedo_color = Color(0.06, 0.34, 0.44, 0.92)
	river_m.roughness = 0.08
	river_m.metallic = 0.35
	river_m.emission_enabled = true
	river_m.emission = Color(0.05, 0.24, 0.32)
	river_m.emission_energy_multiplier = 0.55
	var foam_m := StandardMaterial3D.new()
	foam_m.albedo_color = Color(0.84, 0.95, 0.98, 0.78)
	foam_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam_m.emission_enabled = true
	foam_m.emission = Color(0.76, 0.92, 0.96)
	foam_m.emission_energy_multiplier = 0.45
	var cliff_m := StandardMaterial3D.new()
	cliff_m.albedo_color = Color(0.18, 0.16, 0.17)
	cliff_m.roughness = 0.95
	var cz := 41.5
	var r_mi := MeshInstance3D.new()
	var r_box := BoxMesh.new(); r_box.size = Vector3(116.0, 0.35, 13.8)
	r_mi.mesh = r_box; r_mi.material_override = river_m
	r_mi.position = Vector3(0.0, -3.6, cz)
	add_child(r_mi)
	for fi in range(5):
		var fm := MeshInstance3D.new()
		var fb := BoxMesh.new(); fb.size = Vector3(110.0, 0.06, 0.48)
		fm.mesh = fb; fm.material_override = foam_m
		fm.position = Vector3(0.0, -3.38, cz - 4.4 + float(fi) * 2.2)
		add_child(fm)
	for rim_z in [cz - 6.6, cz + 6.6]:
		var w_mi := MeshInstance3D.new()
		var w_box := BoxMesh.new(); w_box.size = Vector3(112.0, 4.2, 0.9)
		w_mi.mesh = w_box; w_mi.material_override = cliff_m
		w_mi.position = Vector3(0.0, -2.1, float(rim_z))
		add_child(w_mi)
	for bx in [-4.5, -2.4, 2.4, 4.5, -8.2, 8.2]:
		var rock := MeshInstance3D.new()
		var rs := SphereMesh.new(); rs.radius = 0.62; rs.height = 0.85
		rock.mesh = rs; rock.material_override = cliff_m
		rock.position = Vector3(float(bx), 0.12, cz - 6.35)
		add_child(rock)

	# Full-width IMPASSABLE Canyon Barrier across Chasm 2 (stays solid even after pine falls — cross via 360° Log Vignette [E]!)
	_chasm2_barrier = StaticBody3D.new()
	_chasm2_barrier.name = "Chasm2ImpassableBarrier"
	_chasm2_barrier.collision_layer = 1
	add_child(_chasm2_barrier)
	_chasm2_barrier.global_position = Vector3(0.0, 3.0, cz)
	var bar_col := CollisionShape3D.new()
	var bar_sh := BoxShape3D.new()
	bar_sh.size = Vector3(114.0, 8.0, 11.2)
	bar_col.shape = bar_sh
	_chasm2_barrier.add_child(bar_col)

	# Yellow Brick Road broken cleanly at both chasms
	_add_box(Vector3(0, 0.04, -63.0), Vector3(5.6, 0.08, 62.0), Color(0.94, 0.80, 0.24), "YellowBrickRoad")
	_add_box(Vector3(0, 0.04, 8.0), Vector3(5.6, 0.08, 52.0), Color(0.92, 0.78, 0.22), "YellowBrickRoadMid")
	_add_box(Vector3(0, 0.04, 72.0), Vector3(5.6, 0.08, 48.0), Color(0.95, 0.82, 0.25), "YellowBrickRoadSouth")
	WorldKit.dress_ybr_spine(self, -90.0, -33.0, 2.9)
	WorldKit.dress_ybr_spine(self, -17.0, 33.0, 2.9)
	WorldKit.dress_ybr_spine(self, 49.0, 92.0, 2.9)

	WorldKit.make_world_badge(self, CHASM1_BRINK + Vector3(0, 2.2, 0), "✦  FIRST GREAT CHASM  ·  COUNSEL / LEAP [E]", Color(0.98, 0.84, 0.42), 9.0)

	# Towering Ancient Pine on North Brink of Second Chasm (topples 90° south across z = 24..38!)
	var pine_base := StaticBody3D.new()
	pine_base.name = "GreatChasmPineStump"
	pine_base.collision_layer = 1 | 4
	pine_base.add_to_group("living_tree")
	add_child(pine_base)
	pine_base.global_position = PINE_POS
	pine_base.set_script(_make_pine_hit_script())
	var p_stump_col := CollisionShape3D.new()
	var p_cyl := CylinderShape3D.new()
	p_cyl.radius = 0.65
	p_cyl.height = 1.2
	p_stump_col.shape = p_cyl
	p_stump_col.position = Vector3(0, 0.6, 0)
	pine_base.add_child(p_stump_col)

	_pine_pivot = Node3D.new()
	_pine_pivot.name = "GreatChasmPinePivot"
	_pine_pivot.position = Vector3(0.0, 0.15, 34.2)
	add_child(_pine_pivot)
	var trunk_mi := MeshInstance3D.new()
	var t_cyl := CylinderMesh.new()
	t_cyl.top_radius = 0.52
	t_cyl.bottom_radius = 0.72
	t_cyl.height = 15.2
	trunk_mi.mesh = t_cyl
	var bark_m := StandardMaterial3D.new()
	bark_m.albedo_color = Color(0.30, 0.19, 0.12)
	bark_m.roughness = 0.90
	trunk_mi.material_override = bark_m
	trunk_mi.position = Vector3(0, 7.6, 0)
	_pine_pivot.add_child(trunk_mi)
	var needle_m := StandardMaterial3D.new()
	needle_m.albedo_color = Color(0.12, 0.34, 0.18)
	needle_m.roughness = 0.88
	for ci in range(3):
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.12
		cm.bottom_radius = 2.4 - float(ci) * 0.45
		cm.height = 3.6
		cone.mesh = cm
		cone.material_override = needle_m
		cone.position = Vector3(0, 10.5 + float(ci) * 2.1, 0)
		_pine_pivot.add_child(cone)
	WorldKit.make_world_badge(self, PINE_POS + Vector3(-1.4, 2.5, 0), "✦  ANCIENT PINE  ·  CHOP BRIDGE [E / F]", Color(0.85, 0.95, 0.68), 9.0)

	# Solid walkable Pine Bridge collider (enabled as soon as pine falls!)
	_pine_bridge_body = StaticBody3D.new()
	_pine_bridge_body.name = "FallenPineBridge"
	_pine_bridge_body.collision_layer = 1
	add_child(_pine_bridge_body)
	_pine_bridge_body.global_position = Vector3(0.0, -0.02, 41.5)
	var bcol := CollisionShape3D.new()
	var bsh := BoxShape3D.new()
	bsh.size = Vector3(3.8, 0.35, 15.5)
	bcol.shape = bsh
	bcol.disabled = true
	_pine_bridge_body.add_child(bcol)

	# Primeval Gnarled Forest Trees flanking the canyons
	var rng := RandomNumberGenerator.new()
	rng.seed = 707
	for ti in range(28):
		var side := -1.0 if (ti % 2 == 0) else 1.0
		var tx := side * rng.randf_range(8.5, 34.0)
		var tz := rng.randf_range(-62.0, 56.0)
		if (tz > -26.0 and tz < -11.0) or (tz > 23.0 and tz < 39.0):
			continue
		var tr := WorldKit.make_gnarled_tree(Vector3(tx, 0.0, tz), rng, rng.randf_range(1.05, 1.55))
		add_child(tr)

	# South Poppy Field Portal Arch
	_add_box(POPPY_GATE + Vector3(0, 0.05, 0), Vector3(7.2, 0.08, 7.2), Color(0.75, 0.24, 0.26), "PoppyGatePad")
	WorldKit.build_grand_portal_arch(self, POPPY_GATE, Color(0.98, 0.36, 0.42), "Deadly Poppy Field")
	WorldKit.make_world_badge(self, POPPY_GATE + Vector3(0, 3.4, -1.2), "✦  DEADLY POPPY FIELD  [E]", Color(1.0, 0.56, 0.62), 9.5)

	WorldKit.scatter_swaying_grass(self, Vector3(0, 0, -42), 28.0, 80, 4.5)
	WorldKit.add_horizon_hills(self, PLAY_BOUND_X + 4.0, PLAY_BOUND_Z + 4.0, Color(0.12, 0.22, 0.15))
	_add_map_border(PLAY_BOUND_X + 3.0, PLAY_BOUND_Z + 3.0)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color(0.86, 0.88, 0.98)
	sun.light_energy = 0.88
	sun.rotation_degrees = Vector3(-46, 26, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.08, 0.11, 0.15)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.24, 0.30, 0.34)
	e.ambient_light_energy = 0.78
	WorldKit.apply_aaa_post_processing(e, "winkie")
	env.environment = e
	add_child(env)
	# Gleaming Emerald City skyline towering ahead down the Yellow Brick Road horizon (+Z) beyond the towering pine!
	WorldKit.add_emerald_skyline(self, Vector3(0.0, 0.0, 165.0))

func _make_pine_hit_script() -> GDScript:
	var s := GDScript.new()
	s.source_code = """extends StaticBody3D
func take_damage(_amount: int, _src: Vector3, tags: Dictionary = {}) -> void:
	var party := get_node_or_null("/root/Party")
	var is_tin: bool = party != null and party.has_method("leader_id") and StringName(party.call("leader_id")) == &"tinman"
	if is_tin and bool(tags.get("armor_break", false)):
		var p := get_parent()
		if p and p.has_method("_fell_pine_bridge"):
			p.call("_fell_pine_bridge")
"""
	s.reload()
	return s

func _spawn_party() -> void:
	hud = HUD_SCENE.instantiate()
	add_child(hud)
	player = PLAYER_SCENE.instantiate()
	add_child(player)
	player.global_position = SPAWN_POS
	if player.has_method("empower_shoes"):
		player.empower_shoes(true)
	scarecrow = SCARECROW_SCENE.instantiate()
	add_child(scarecrow)
	scarecrow.global_position = SPAWN_POS + Vector3(-2.0, 0.0, -2.0)
	if scarecrow.has_method("free_from_pole"):
		scarecrow.free_from_pole()
	lion = LION_SCENE.instantiate()
	add_child(lion)
	lion.global_position = SPAWN_POS + Vector3(2.0, 0.0, -2.0)
	if lion.has_method("calm_and_join"):
		lion.calm_and_join()
	tinman = TINMAN_SCENE.instantiate()
	add_child(tinman)
	tinman.global_position = SPAWN_POS + Vector3(0.0, 0.0, -3.4)
	if tinman.has_method("oil_and_free"):
		tinman.oil_and_free()
	var party_f := get_node_or_null("/root/Party")
	if party_f and party_f.has_method("face_all_forward"):
		party_f.call_deferred("face_all_forward", PI)

func _spawn_kalidahs() -> void:
	var spots := [
		Vector3(-5.0, 0.08, -2.0),
		Vector3(5.0, 0.08, 8.0),
		Vector3(-6.2, 0.08, 18.0),
		Vector3(6.2, 0.08, 25.0),
	]
	for i in range(spots.size()):
		var kb := CharacterBody3D.new()
		kb.name = "KalidahBeast_%d" % (i + 1)
		kb.collision_layer = 4
		kb.collision_mask = 1
		kb.add_to_group("enemies")
		kb.set_script(_make_kalidah_script())
		kb.set("health", 85)
		add_child(kb)
		kb.global_position = spots[i]
		_build_kalidah_visual(kb)
		var col := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.68
		cap.height = 1.9
		col.shape = cap
		col.position = Vector3(0, 0.95, 0)
		kb.add_child(col)
		WorldKit.make_world_badge(kb, Vector3(0, 2.25, 0), "✦  KALIDAH SHADOW-BEAST", Color(1.0, 0.54, 0.26), 10.0)
		_kalidahs.append(kb)

func _make_kalidah_script() -> GDScript:
	var s := GDScript.new()
	s.source_code = """extends CharacterBody3D
var health: int = 85
var alive: bool = true
var attack_cd: float = 1.4
var gait_t: float = 0.0
var bind_t: float = 0.0
var _chain_partner: Node3D = null
var _chain_t: float = 0.0

func apply_bind(dur: float) -> void:
	bind_t = maxf(bind_t, dur)

func set_chain_partner(p: Node3D, dur: float) -> void:
	_chain_partner = p
	_chain_t = dur

func take_damage(amount: int, src: Vector3, tags: Dictionary = {}) -> void:
	if not alive:
		return
	health -= maxi(1, amount)
	if not bool(tags.get("mirrored", false)) and _chain_t > 0.0 and _chain_partner and is_instance_valid(_chain_partner) and _chain_partner.has_method("take_damage"):
		_chain_partner.call("take_damage", maxi(1, int(float(amount) * 0.75)), src, {"mirrored": true})
	var fx := get_node_or_null("/root/CombatFx")
	if fx and fx.has_method("hit_sparks"):
		fx.call("hit_sparks", self, global_position + Vector3(0, 1.0, 0), Color(1.0, 0.55, 0.20))
	var push := (global_position - src)
	push.y = 0.0
	if push.length() > 0.05:
		velocity = push.normalized() * 5.2
	if health <= 0:
		alive = false
		add_to_group("enemies_dead")
		# Stay visibly fallen & solid (Layer 1) on the ridge so party walks around slain Kalidahs!
		collision_layer = 1
		velocity = Vector3.ZERO
		var vis := get_node_or_null("Visual") as Node3D
		if vis and DisplayServer.get_name() not in ["headless", "Dummy"]:
			var tw := create_tween().set_parallel(true)
			tw.tween_property(vis, "rotation_degrees:z", 84.0, 0.48).set_ease(Tween.EASE_OUT)
			tw.tween_property(vis, "position:y", 0.52, 0.48).set_ease(Tween.EASE_OUT)
		elif vis:
			vis.rotation_degrees.z = 84.0
			vis.position.y = 0.52
		var sc := get_parent()
		if sc and sc.has_method("on_enemy_down"):
			sc.call("on_enemy_down", self)
"""
	s.reload()
	return s

func _tick_kalidahs(delta: float) -> void:
	var actor := _lead()
	if actor == null:
		return
	for kb in _kalidahs:
		if kb == null or not is_instance_valid(kb) or not bool(kb.get("alive")):
			continue
		if not kb.is_on_floor():
			kb.velocity.y -= 20.0 * delta
		var d := kb.global_position.distance_to(actor.global_position)
		# Stay on Central Kalidah Ridge (-12..+22) and ambush once party crosses Chasm 1!
		if actor.global_position.z > -13.5 and actor.global_position.z < 24.5 and d < 22.0:
			var to_p := actor.global_position - kb.global_position
			to_p.y = 0.0
			if d > 1.75 and to_p.length() > 0.1:
				var dir := Locomotion.steer(kb, to_p.normalized(), 2.2)
				kb.velocity.x = lerpf(kb.velocity.x, dir.x * 4.8, clampf(delta * 8.0, 0.0, 1.0))
				kb.velocity.z = lerpf(kb.velocity.z, dir.z * 4.8, clampf(delta * 8.0, 0.0, 1.0))
				var vis := kb.get_node_or_null("Visual") as Node3D
				if vis:
					vis.rotation.y = lerp_angle(vis.rotation.y, atan2(dir.x, dir.z), clampf(delta * 10.0, 0.0, 1.0))
			else:
				kb.velocity.x = move_toward(kb.velocity.x, 0.0, 14.0 * delta)
				kb.velocity.z = move_toward(kb.velocity.z, 0.0, 14.0 * delta)
				var cd := float(kb.get("attack_cd")) - delta
				if cd <= 0.0:
					cd = 1.55
					if actor.has_method("take_damage"):
						actor.call("take_damage", 1, kb.global_position)
					var fx := get_node_or_null("/root/CombatFx")
					if fx and fx.has_method("slash_arc"):
						fx.call("slash_arc", self, kb.global_position + Vector3(0, 1.0, 0), (actor.global_position - kb.global_position).normalized(), Color(1.0, 0.45, 0.18), 1.8)
				kb.set("attack_cd", cd)
		else:
			kb.velocity.x = move_toward(kb.velocity.x, 0.0, 12.0 * delta)
			kb.velocity.z = move_toward(kb.velocity.z, 0.0, 12.0 * delta)
		kb.move_and_slide()
		kb.global_position.z = clampf(kb.global_position.z, -11.8, 22.8)

func _build_kalidah_visual(parent: Node3D) -> void:
	# Baum Ch. 7: Bear body + fierce sabre-tiger head & striped flanks + long razor claws!
	var vis := Node3D.new()
	vis.name = "Visual"
	parent.add_child(vis)
	var bear_fur := StandardMaterial3D.new()
	bear_fur.albedo_color = Color(0.16, 0.11, 0.09)
	bear_fur.roughness = 0.88
	var tiger_fur := StandardMaterial3D.new()
	tiger_fur.albedo_color = Color(0.76, 0.42, 0.14)
	tiger_fur.roughness = 0.82
	var eye_m := StandardMaterial3D.new()
	eye_m.albedo_color = Color(1.0, 0.65, 0.12)
	eye_m.emission_enabled = true
	eye_m.emission = Color(1.0, 0.50, 0.08)
	eye_m.emission_energy_multiplier = 2.6
	var claw_m := StandardMaterial3D.new()
	claw_m.albedo_color = Color(0.94, 0.90, 0.82)
	claw_m.roughness = 0.30

	# Hulking bear ribcage & haunches + tiger stripes
	_mi_local(vis, _sph_m(0.68, 1.30), bear_fur, Vector3(0, 0.98, 0.18), Vector3(78, 0, 0))
	_mi_local(vis, _sph_m(0.56, 1.05), bear_fur, Vector3(0, 0.88, -0.48), Vector3(72, 0, 0))
	for si in range(-2, 3):
		_mi_local(vis, _torus_m(0.52, 0.59), tiger_fur, Vector3(0, 0.96, float(si) * 0.22), Vector3(90, 0, 0))
	# Tiger head, striped cheek ruff, ears, glowing eyes & sabre fangs
	_mi_local(vis, _sph_m(0.44, 0.82), tiger_fur, Vector3(0, 1.32, 0.78))
	_mi_local(vis, _sph_m(0.26, 0.48), bear_fur, Vector3(0, 1.18, 1.08))
	for sx in [-1.0, 1.0]:
		_mi_local(vis, _sph_m(0.14, 0.24), tiger_fur, Vector3(float(sx) * 0.34, 1.66, 0.72))
		_mi_local(vis, _sph_m(0.065, 0.11), eye_m, Vector3(float(sx) * 0.17, 1.40, 1.12))
		_mi_local(vis, _cyl_m(0.01, 0.045, 0.24), claw_m, Vector3(float(sx) * 0.13, 1.02, 1.16), Vector3(180, 0, 0))
	# 4 Muscular Bear Limbs + Razor Claws
	for lx in [-0.46, 0.46]:
		for lz in [-0.48, 0.44]:
			_mi_local(vis, _cyl_m(0.18, 0.22, 0.82), bear_fur, Vector3(float(lx), 0.44, float(lz)))
			for ci in [-0.08, 0.0, 0.08]:
				_mi_local(vis, _cyl_m(0.008, 0.03, 0.18), claw_m, Vector3(float(lx) + float(ci), 0.08, float(lz) + 0.22), Vector3(75, 0, 0))

func _mi_local(p: Node3D, m: Mesh, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot
	p.add_child(mi)

func _sph_m(r: float, h: float) -> SphereMesh:
	var s := SphereMesh.new(); s.radius = r; s.height = h; return s

func _cyl_m(tr: float, br: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new(); c.top_radius = tr; c.bottom_radius = br; c.height = h; return c

func _torus_m(ir: float, orad: float) -> TorusMesh:
	var t := TorusMesh.new(); t.inner_radius = ir; t.outer_radius = orad; return t

func _add_wilds_whimsy() -> void:
	var w := get_node_or_null("/root/Whimsy")
	if w and w.has_method("setup") and hud:
		w.call("setup", self, hud, [
			{"pos": Vector3(-7.5, 0, -72), "kind": "bounce", "name": "Mossy cap"},
			{"pos": Vector3(-5.2, 0, -69.5), "kind": "giggle", "name": "Twin fern bloom"},
			{"pos": Vector3(8.0, 0, -52), "kind": "chime", "name": "Canyon chime"},
			{"pos": Vector3(-11.0, 0, -38), "kind": "dance", "name": "Brink waltz"},
			{"pos": Vector3(-8.5, 0, -6), "kind": "giggle", "name": "Briar bloom"},
			{"pos": Vector3(8.5, 0, 12), "kind": "bounce", "name": "Ridge toadstool"},
			{"pos": Vector3(11.0, 0, 14.5), "kind": "chime", "name": "Echo pine chime"},
			{"pos": Vector3(-9.5, 0, 56), "kind": "dance", "name": "Gorge ribbon"},
			{"pos": Vector3(7.5, 0, 68), "kind": "bounce", "name": "Poppy-edge cap"},
			{"pos": Vector3(10.0, 0, 70.5), "kind": "giggle", "name": "Scarlet bud"},
		], "winkie")
	OzEncounters.spawn_velvet_sanctum(self, Vector3(-18.0, 0.0, 66.0), "sanctum_kalidah", "charm_silver_spur", "Velvet Sanctum of the Gorge")
	OzEncounters.spawn_monument(self, Vector3(16.0, 0.0, -56.0), "chime", "Chasm Watch-Bell", "", Color(0.95, 0.78, 0.36), 20)
	for up in [Vector3(-5.0, 0, -60), Vector3(5.2, 0, -42), Vector3(-5.2, 0, 2), Vector3(5.2, 0, 22), Vector3(-5.2, 0, 58), Vector3(5.2, 0, 76)]:
		WorldKit.spawn_destructible_urn(self, up)

func _ensure_compass() -> void:
	compass = Label.new()
	compass.name = "LevelCompass"
	hud.add_child(compass)
	compass.set_anchors_preset(Control.PRESET_TOP_WIDE)
	compass.offset_top = 48.0
	compass.offset_bottom = 78.0
	compass.offset_left = 120.0
	compass.offset_right = -120.0
	compass.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	compass.add_theme_font_size_override("font_size", 18)

func _update_compass() -> void:
	if compass == null:
		return
	var actor := _lead()
	if actor == null:
		return
	var tgt := POPPY_GATE
	var lbl := "Poppy Gate"
	match beat:
		Beat.CHASM_COUNSEL, Beat.LEAP_CHASM:
			tgt = CHASM1_BRINK; lbl = "First Great Chasm"
		Beat.KALIDAH_AMBUSH:
			tgt = Vector3(0, 0, 6); lbl = "Kalidah Ridge"
		Beat.FELL_PINE:
			tgt = PINE_POS; lbl = "Ancient Pine Bridge"
		Beat.ROAD_TO_POPPIES:
			tgt = POPPY_GATE; lbl = "Poppy Field Gate"
	compass.text = "%s  ·  %.0fm" % [lbl, actor.global_position.distance_to(tgt)]

func _add_map_border(half_x: float, half_z: float) -> void:
	var h := 3.2
	var thick := 2.0
	var col := Color(0.10, 0.18, 0.12)
	for s in [
		{"pos": Vector3(0, h * 0.5, -half_z), "size": Vector3(half_x * 2 + thick * 2, h, thick)},
		{"pos": Vector3(0, h * 0.5, half_z), "size": Vector3(half_x * 2 + thick * 2, h, thick)},
		{"pos": Vector3(-half_x, h * 0.5, 0), "size": Vector3(thick, h, half_z * 2)},
		{"pos": Vector3(half_x, h * 0.5, 0), "size": Vector3(thick, h, half_z * 2)},
	]:
		_add_box(s["pos"], s["size"], col, "MapBorder")

func _add_box(pos: Vector3, size: Vector3, color: Color, n: String) -> void:
	var body := StaticBody3D.new()
	body.name = n
	add_child(body)
	body.global_position = pos
	body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.88
	mi.material_override = mat
	body.add_child(mi)
