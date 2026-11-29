extends Node3D

const WorldKit := preload("res://systems/world_kit.gd")
const OzEncounters := preload("res://systems/oz_encounters.gd")

## L3 · The Deadly Poppy Field (Baum ch.VIII–IX) — between Munchkin party and West.
## Flesh (Dorothy + Lion) both fall asleep in the scarlet scent on first pass.
## Scarecrow + Tin Man immune. Rescue is three clear pickups:
##   1) CLEAR AIR (south meadow) → wakes Dorothy, parks her south
##   2) MICE CART (east of road) → you must hold the cart
##   3) E on sleeping Lion with cart → haul south on YBR
## FINAL STEP = south West gate E.

const PLAYER_SCENE := preload("res://actors/dorothy/player.tscn")
const HUD_SCENE := preload("res://ui/play_hud.tscn")
const SCARECROW_SCENE := preload("res://actors/companions/scarecrow.tscn")
const LION_SCENE := preload("res://actors/companions/lion.tscn")
const TINMAN_SCENE := preload("res://actors/companions/tinman.tscn")
const WEST_SCENE := "res://regions/winkie/west_castle.tscn"
const EMERALD_SCENE := "res://regions/emerald_city/wizard_tower.tscn"

const PLAY_BOUND_X := 48.0
const PLAY_BOUND_Z := 70.0
const YBR_SPAWN := Vector3(0.0, 0.08, -58.0)
const POPPY_START_Z := -28.0
const POPPY_END_Z := 28.0
const SAFE_SOUTH := Vector3(0.0, 0.08, 38.0)
const CLEAR_AIR_POS := Vector3(0.0, 0.08, 36.0)
const LION_FALL := Vector3(0.0, 0.08, 8.0)
const DOROTHY_FALL := Vector3(0.0, 0.08, -4.0)
const CART_POS := Vector3(8.0, 0.08, 20.0)
const WEST_GATE := Vector3(0.0, 0.08, 58.0)

const SLEEP_RATE := 28.0
const SLEEP_MAX := 100.0

enum Beat {
	ENTER,
	WALK_FIELD,
	FLESH_DOWN,
	GET_CLEAR_AIR,
	GET_CART,
	HAUL_LION,
	ROAD_OPEN,
}

var hud: CanvasLayer
var player: CharacterBody3D
var scarecrow: CharacterBody3D
var lion: CharacterBody3D
var tinman: CharacterBody3D
var beat: Beat = Beat.ENTER
var compass: Label
var sleep_label: Label

var dorothy_sleep: float = 0.0
var lion_sleep: float = 0.0
var dorothy_asleep: bool = false
var lion_asleep: bool = false
var dorothy_safe: bool = false
var lion_safe: bool = false
var clear_air_got: bool = false
var cart_owned: bool = false
var hauling: bool = false

var clear_air: Node3D
var cart: Node3D
var _near_clear: bool = false
var _near_cart: bool = false
var _near_lion: bool = false
var _near_gate: bool = false
var _going: bool = false
var _dorothy_sleepy_said: bool = false
var _lion_yawn_said: bool = false
var _zzz_timer: float = 0.0
var _loading_lion: bool = false
var _load_cam: Camera3D = null
var _load_prev_cam: Camera3D = null
var _load_t: float = 0.0
var _load_lion_start: Vector3 = Vector3.ZERO
var _load_bed_pos: Vector3 = Vector3.ZERO
var _load_sc_start: Vector3 = Vector3.ZERO
var _load_tm_start: Vector3 = Vector3.ZERO
var _load_set_down_fx: bool = false
var _waking_dorothy: bool = false
var _waking_lion: bool = false
var _flesh_switch_done: bool = false

func _switch_once_to_immune_lead() -> void:
	if _flesh_switch_done:
		return
	_flesh_switch_done = true
	var party := get_node_or_null("/root/Party")
	if party == null or not party.has_method("set_leader"):
		return
	var lid: StringName = _lead_id()
	if lid == &"scarecrow" or lid == &"tinman":
		return
	var choices: Array[StringName] = [&"scarecrow", &"tinman"]
	var chosen: StringName = choices[randi() % choices.size()]
	if not bool(party.call("set_leader", chosen)):
		chosen = &"tinman" if chosen == &"scarecrow" else &"scarecrow"
		party.call("set_leader", chosen)
	var nice := "Scarecrow" if chosen == &"scarecrow" else "Tin Man"
	if hud and hud.has_method("show_toast"):
		hud.call("show_toast", "Dorothy & the Lion succumb to the poppies — %s takes the Lead!" % nice, 3.5)
var _clear_air_ring: Node3D = null

func _enter_tree() -> void:
	var p := get_node_or_null("/root/Party")
	if p and p.has_method("reset_party"):
		p.reset_party()

func _ready() -> void:
	_build_world()
	_spawn_party()
	_spawn_set_pieces()
	_add_poppy_whimsy()
	_ensure_compass()
	_ensure_sleep_hud()
	if hud and hud.has_method("set_kansas_mode"):
		hud.set_kansas_mode(false)
	_set_beat(Beat.ENTER)
	var lt := get_node_or_null("/root/LevelTransition")
	if lt and lt.has_method("on_level_start"):
		lt.on_level_start("The Deadly Poppy Field")
	var d := get_node_or_null("/root/DialogueUI")
	if d and d.has_method("say"):
		d.say("Narrator", "The Yellow Brick Road runs on — but scarlet poppies crowd both sides. Their scent is deadly to flesh. Straw and tin feel nothing.", true, 4.5)
	await get_tree().create_timer(0.4).timeout
	if beat == Beat.ENTER:
		_set_beat(Beat.WALK_FIELD)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F10:
			_go_west("Playtest — hourglass to West…")
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F11:
			_go_emerald()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F9:
			_go_west("The poppies thin — Winkie Country ahead…")
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F8:
			_debug_skip_field()
			get_viewport().set_input_as_handled()

func _debug_skip_field() -> void:
	dorothy_asleep = false
	lion_asleep = false
	dorothy_safe = true
	lion_safe = true
	clear_air_got = true
	cart_owned = true
	hauling = false
	dorothy_sleep = 0.0
	lion_sleep = 0.0
	if player:
		player.visible = true
		if player.has_method("set_parked"):
			player.call("set_parked", false)
		player.global_position = SAFE_SOUTH + Vector3(-1.5, 0, 0)
	if lion:
		lion.set_physics_process(true)
		if lion.has_method("set_parked"):
			lion.call("set_parked", false)
		lion.global_position = SAFE_SOUTH + Vector3(1.5, 0, 0)
	_hide_node(clear_air)
	_hide_node(cart)
	for n in ["SafeDorothyLab", "LionAsleepLab", "DorothyAsleepLab"]:
		if has_node(n):
			get_node(n).queue_free()
	_set_beat(Beat.ROAD_OPEN)

func _process(delta: float) -> void:
	if player == null or _going:
		return
	if _loading_lion:
		_tick_load_vignette(delta)
		return
	_update_compass()
	_tick_flesh_sleep(delta)
	_tick_haul(delta)
	_pin_parked_bodies()
	if _clear_air_ring and is_instance_valid(_clear_air_ring):
		_clear_air_ring.rotate_y(delta * 1.8)
	if _waking_dorothy and player:
		var pb := player.get_node_or_null("Visual/Body")
		if pb and pb.has_method("set_locomotion"):
			pb.call("set_locomotion", 4.2, delta)
	if _waking_lion and lion:
		var lb := lion.get_node_or_null("Visual/Body")
		if lb and lb.has_method("set_locomotion"):
			lb.call("set_locomotion", 4.0, delta)
	var actor := _lead()
	if actor == null:
		return
	_near_clear = beat == Beat.GET_CLEAR_AIR and not clear_air_got and clear_air \
		and actor.global_position.distance_to(CLEAR_AIR_POS) < 4.5
	_near_cart = beat == Beat.GET_CART and not cart_owned and cart \
		and actor.global_position.distance_to(cart.global_position) < 4.5
	_near_lion = beat == Beat.HAUL_LION and lion_asleep and not lion_safe and not hauling and cart_owned \
		and actor.global_position.distance_to(lion.global_position if lion else LION_FALL) < 5.5
	_near_gate = beat == Beat.ROAD_OPEN and actor.global_position.distance_to(WEST_GATE) < 4.5
	if Input.is_action_just_pressed("interact"):
		if _near_gate:
			_go_west("The Yellow Brick Road leaves the poppies — West waits…")
		elif _near_clear:
			_collect_clear_air()
		elif _near_cart:
			_collect_cart()
		elif _near_lion:
			_start_haul()
		elif beat == Beat.HAUL_LION and not cart_owned and lion_asleep and not lion_safe \
				and actor.global_position.distance_to(lion.global_position if lion else LION_FALL) < 5.5:
			hud.set_prompt("Need the MICE CART first — compass east · E the brown cart")
		else:
			var w := get_node_or_null("/root/Whimsy")
			if w and w.has_method("try_collect"):
				w.call("try_collect", actor)
	_update_prompt()

func _lead() -> CharacterBody3D:
	var party := get_node_or_null("/root/Party")
	if party and party.has_method("leader_body"):
		var b = party.call("leader_body")
		if b is CharacterBody3D:
			return b
	return player

func _lead_id() -> StringName:
	var party := get_node_or_null("/root/Party")
	if party and party.has_method("leader_id"):
		return party.call("leader_id") as StringName
	return &"dorothy"

func _in_poppy(pos: Vector3) -> bool:
	return pos.z >= POPPY_START_Z and pos.z <= POPPY_END_Z

## Both flesh bodies sleep from THEIR position — not only the Lead.
func _tick_flesh_sleep(delta: float) -> void:
	if beat >= Beat.ROAD_OPEN:
		dorothy_sleep = 0.0
		lion_sleep = 0.0
		_refresh_sleep_hud()
		return
	if player and not dorothy_asleep and not dorothy_safe:
		# Guaranteed 100% first-pass sleep: couple sleep meter to BOTH time AND field penetration depth
		# so sprinting, jumping, or Silver-Blinking can NEVER bypass the scarlet poppy slumber!
		if player.global_position.z >= POPPY_START_Z:
			var depth_sleep := clampf((player.global_position.z - POPPY_START_Z) / 26.0, 0.0, 1.0) * SLEEP_MAX
			dorothy_sleep = minf(maxf(dorothy_sleep + delta * SLEEP_RATE, depth_sleep), SLEEP_MAX)
			if dorothy_sleep >= 35.0 and not _dorothy_sleepy_said:
				_dorothy_sleepy_said = true
				var d1 := get_node_or_null("/root/DialogueUI")
				if d1 and d1.has_method("say"):
					d1.say("Dorothy", "I'm getting so sleepy… the scent of these scarlet flowers is so heavy…", true, 3.2)
		else:
			dorothy_sleep = maxf(dorothy_sleep - delta * 40.0, 0.0)
		if dorothy_sleep >= SLEEP_MAX or player.global_position.z >= -2.0:
			_drop_dorothy_asleep()
	if lion and not lion_asleep and not lion_safe:
		if lion.global_position.z >= POPPY_START_Z:
			var l_depth := clampf((lion.global_position.z - POPPY_START_Z) / 26.0, 0.0, 1.0) * SLEEP_MAX
			lion_sleep = minf(maxf(lion_sleep + delta * SLEEP_RATE, l_depth), SLEEP_MAX)
			if lion_sleep >= 65.0 and not _lion_yawn_said:
				_lion_yawn_said = true
				var d2 := get_node_or_null("/root/DialogueUI")
				if d2 and d2.has_method("say"):
					d2.say("Lion", "*Yaaawn*… my paws feel like lead, Dorothy… I just need to close my eyes…", true, 3.2)
		else:
			lion_sleep = maxf(lion_sleep - delta * 40.0, 0.0)
		if lion_sleep >= SLEEP_MAX or lion.global_position.z >= -2.0:
			_drop_lion_asleep()
	# Spawn rising "Z · z" slumber particles above sleeping Dorothy and Lion
	if dorothy_asleep or lion_asleep:
		_zzz_timer -= delta
		if _zzz_timer <= 0.0:
			_zzz_timer = 0.95
			var fx := get_node_or_null("/root/CombatFx")
			if fx and fx.has_method("spawn_sleep_zzz"):
				if dorothy_asleep and player:
					fx.call("spawn_sleep_zzz", self, player.global_position)
				if lion_asleep and lion:
					fx.call("spawn_sleep_zzz", self, lion.global_position)
	# Dorothy down → Lion cannot finish the crossing
	if dorothy_asleep and not dorothy_safe and not lion_asleep and lion:
		if lion.global_position.z >= POPPY_START_Z - 2.0:
			_drop_lion_asleep()
	_refresh_sleep_hud()

func _drop_dorothy_asleep() -> void:
	if dorothy_asleep or dorothy_safe:
		return
	dorothy_asleep = true
	dorothy_sleep = 0.0
	var drop := player.global_position if player else DOROTHY_FALL
	drop.y = 0.08
	# Dorothy falls asleep IN the scarlet poppy meadow beside the Yellow Brick Road (not dead-center on bricks!)
	drop.x = -5.4
	drop.z = clampf(drop.z, POPPY_START_Z + 4.0, POPPY_END_Z - 6.0)
	if player and player.has_method("set_parked"):
		player.call("set_parked", true, drop)
	elif player:
		player.global_position = drop
	if player and player.has_method("set_sleeping"):
		player.call("set_sleeping", true)
	if not lion_asleep and not lion_safe:
		_drop_lion_asleep()
	var d := get_node_or_null("/root/DialogueUI")
	if d and d.has_method("say"):
		d.say("Narrator", "Dorothy and the Lion collapse gently into the scarlet poppies. Scarecrow and Tin Man feel nothing — walk SOUTH for Clear Air.", true, 5.0)
	_set_beat(Beat.FLESH_DOWN)
	_set_beat(Beat.GET_CLEAR_AIR)
	# Smooth visual fall-asleep transition (0.75s) before handing Lead ONCE to a random immune companion!
	if DisplayServer.get_name() in ["headless", "Dummy"]:
		_switch_once_to_immune_lead()
	else:
		var vis := player.get_node_or_null("Visual") as Node3D if player else null
		if vis:
			var stw := create_tween()
			stw.tween_property(vis, "rotation_degrees:x", 82.0, 0.75).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			stw.tween_callback(_switch_once_to_immune_lead)
		else:
			_switch_once_to_immune_lead()

func _drop_lion_asleep() -> void:
	if lion_asleep or lion_safe:
		return
	lion_asleep = true
	lion_sleep = 0.0
	if lion:
		var lion_meadow := Vector3(5.8, 0.08, LION_FALL.z)
		if lion.has_method("set_parked"):
			lion.call("set_parked", true, lion_meadow)
		else:
			lion.global_position = lion_meadow
		if lion.has_method("set_sleeping"):
			lion.call("set_sleeping", true)
	# Only switch here if Lion was the active Lead while Dorothy is still awake; never double-switch!
	if _lead_id() == &"lion" and not dorothy_asleep:
		_switch_once_to_immune_lead()

func _collect_clear_air() -> void:
	if clear_air_got or not dorothy_asleep:
		return
	clear_air_got = true
	_hide_node(clear_air)
	dorothy_asleep = false
	dorothy_safe = true
	var safe_pos := SAFE_SOUTH + Vector3(-2.0, 0, 0)
	if has_node("DorothyAsleepLab"):
		get_node("DorothyAsleepLab").queue_free()
	if player:
		player.visible = true
		if DisplayServer.get_name() in ["headless", "Dummy"]:
			if player.has_method("set_sleeping"):
				player.call("set_sleeping", false)
			if player.has_method("set_parked"):
				player.call("set_parked", true, safe_pos)
			else:
				player.global_position = safe_pos
		else:
			# Natural stand-up and walk out of the poppies instead of jerking/snapping!
			_waking_dorothy = true
			if player.has_method("set_sleeping"):
				player.call("set_sleeping", false)
			var vis_d := player.get_node_or_null("Visual") as Node3D
			var start_p := player.global_position
			var walk_dir := safe_pos - start_p
			walk_dir.y = 0.0
			if vis_d and walk_dir.length() > 0.1:
				vis_d.rotation.y = atan2(-walk_dir.x, -walk_dir.z)
			var walk_dur := clampf(walk_dir.length() / 4.2, 0.9, 3.2)
			var tw := create_tween()
			if vis_d:
				tw.tween_property(vis_d, "rotation_degrees:x", 0.0, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			tw.tween_property(player, "global_position", safe_pos, walk_dur).set_trans(Tween.TRANS_LINEAR)
			tw.tween_callback(func():
				_waking_dorothy = false
				if player and player.has_method("set_parked"):
					player.call("set_parked", true, safe_pos)
			)
	_ensure_asleep_marker("SafeDorothyLab", safe_pos, "✦ Dorothy — Safe in Clear Air", Color(0.75, 0.95, 1.0))
	if not lion_safe:
		lion_asleep = true
		if lion:
			if lion.has_method("set_parked"):
				lion.call("set_parked", true, LION_FALL)
			else:
				lion.global_position = LION_FALL
		_ensure_asleep_marker("LionAsleepLab", LION_FALL, "LION — ASLEEP\n(too heavy · need CART then E)", Color(1.0, 0.85, 0.35))
	if cart:
		cart.visible = true
		_ensure_cart_label()
	var d := get_node_or_null("/root/DialogueUI")
	if d and d.has_method("say"):
		d.say("Narrator", "Clear air wakes Dorothy. She stays south. The Lion is still too heavy — collect the MICE CART east of the road, then press E on the Lion.", true, 5.0)
	_set_beat(Beat.GET_CART)

func _collect_cart() -> void:
	if cart_owned:
		return
	cart_owned = true
	if cart:
		_ensure_cart_label()
	var d := get_node_or_null("/root/DialogueUI")
	if d and d.has_method("say"):
		d.say("Scarecrow", "The field mice hitch to the cart. Now walk to the sleeping Lion on the road and press E — then walk SOUTH.", true, 4.5)
	_set_beat(Beat.HAUL_LION)

func _start_haul() -> void:
	if hauling or lion_safe or not lion_asleep or not cart_owned:
		return
	hauling = true
	if has_node("LionAsleepLab"):
		get_node("LionAsleepLab").queue_free()
	var d := get_node_or_null("/root/DialogueUI")
	if d and d.has_method("say"):
		d.say("Narrator", "Scarecrow and Tin Man hoist the sleeping Lion gently onto the wooden cart bed. The field mice lean into their harnesses — walk SOUTH!", true, 4.0)
	hud.set_objective("HAULING Lion — walk SOUTH on the YBR until you leave the red field.")
	hud.set_prompt("Hold SOUTH — the Mice Cart rolls the sleeping Lion to clear air")

	if lion == null or cart == null or DisplayServer.get_name() in ["headless", "Dummy"]:
		_loading_lion = false
		if lion:
			if lion.has_method("set_parked"):
				lion.call("set_parked", false)
			if lion.has_method("set_sleeping"):
				lion.call("set_sleeping", true)
			if cart:
				lion.global_position = cart.global_position + Vector3(0.0, 0.72, -0.15)
		return

	# Spyro-style 360° Dynamic Action Vignette: Scarecrow & Tin Man pick up the sleeping Lion
	# together and gently lay him onto the wooden cart bed (ZERO physics fighting / jagged flinging!)
	_loading_lion = true
	_load_t = 0.0
	_load_set_down_fx = false

	# Freeze physics on Lion, Scarecrow & Tin Man during the vignette so gravity/AI never fights the lift!
	lion.set_physics_process(false)
	lion.velocity = Vector3.ZERO
	if lion.has_method("set_parked"):
		lion.call("set_parked", false)
	if lion.has_method("set_sleeping"):
		lion.call("set_sleeping", true)
	if scarecrow and is_instance_valid(scarecrow):
		scarecrow.set_physics_process(false)
		scarecrow.velocity = Vector3.ZERO
	if tinman and is_instance_valid(tinman):
		tinman.set_physics_process(false)
		tinman.velocity = Vector3.ZERO

	_load_lion_start = Vector3(lion.global_position.x, 0.08, lion.global_position.z)
	# Pull the wooden cart cleanly alongside the sleeping Lion (2.25m to the east/side)
	var cart_spot := _load_lion_start + Vector3(2.25, 0.0, 0.0)
	cart.global_position = cart_spot
	cart.visible = true
	_load_bed_pos = cart_spot + Vector3(0.0, 0.72, -0.15)

	_load_sc_start = scarecrow.global_position if (scarecrow and is_instance_valid(scarecrow)) else (_load_lion_start + Vector3(-1.8, 0.0, -1.2))
	_load_tm_start = tinman.global_position if (tinman and is_instance_valid(tinman)) else (_load_lion_start + Vector3(-1.8, 0.0, 1.2))

	if d and d.has_method("set_cinema_letterbox"):
		d.call("set_cinema_letterbox", true)

	var vp := get_viewport()
	_load_prev_cam = vp.get_camera_3d() if vp else null
	_load_cam = Camera3D.new()
	_load_cam.name = "LionLoadActionCam"
	_load_cam.fov = 46.0
	_load_cam.near = 0.08
	_load_cam.far = 420.0
	add_child(_load_cam)
	var mid_pt := (_load_lion_start + _load_bed_pos) * 0.5
	_load_cam.global_position = mid_pt + Vector3(-5.2, 2.8, 4.6)
	_load_cam.look_at(mid_pt + Vector3(0.0, 0.85, 0.0), Vector3.UP)
	_load_cam.current = true

func _face_actor_to(node: Node3D, target_pos: Vector3) -> void:
	if node == null or not is_instance_valid(node):
		return
	var vis := node.get_node_or_null("Visual") as Node3D
	if vis == null:
		return
	var to := target_pos - node.global_position
	to.y = 0.0
	if to.length() > 0.05:
		vis.rotation.y = atan2(-to.x, -to.z)

func _tick_load_vignette(delta: float) -> void:
	_load_t += delta
	var approach_dur := 0.55
	var lift_dur := 0.58
	var carry_dur := 0.70
	var lower_dur := 0.52
	var total_dur := approach_dur + lift_dur + carry_dur + lower_dur + 0.25

	var lion_pos := _load_lion_start
	var sc_grab := _load_lion_start + Vector3(-0.35, 0.0, -0.95)
	var tm_grab := _load_lion_start + Vector3(-0.35, 0.0, 0.95)
	var sc_carry_end := _load_bed_pos + Vector3(-0.45, -0.72, -1.05)
	var tm_carry_end := _load_bed_pos + Vector3(-0.45, -0.72, 1.05)
	var sc_pitch := 0.0
	var tm_pitch := 0.0
	var walk_spd := 0.0

	if _load_t < approach_dur:
		# Phase 1: Scarecrow (front) & Tin Man (hind) walk up and bend down beside the sleeping Lion
		var u := clampf(_load_t / approach_dur, 0.0, 1.0)
		var ease_u := u * u * (3.0 - 2.0 * u)
		if scarecrow and is_instance_valid(scarecrow):
			scarecrow.global_position = _load_sc_start.lerp(sc_grab, ease_u)
			_face_actor_to(scarecrow, _load_lion_start)
		if tinman and is_instance_valid(tinman):
			tinman.global_position = _load_tm_start.lerp(tm_grab, ease_u)
			_face_actor_to(tinman, _load_lion_start)
		sc_pitch = lerpf(0.0, 0.34, ease_u)
		tm_pitch = lerpf(0.0, 0.34, ease_u)
		walk_spd = 4.2 if u < 0.78 else 0.0
		lion_pos = _load_lion_start
	elif _load_t < approach_dur + lift_dur:
		# Phase 2: "Heave-ho!" Both straighten up together, smoothly hoisting the sleeping Lion!
		var u := clampf((_load_t - approach_dur) / lift_dur, 0.0, 1.0)
		var ease_u := u * u * (3.0 - 2.0 * u)
		lion_pos = _load_lion_start + Vector3(0.0, lerpf(0.0, 1.02, ease_u), 0.0)
		if scarecrow and is_instance_valid(scarecrow):
			scarecrow.global_position = sc_grab
			_face_actor_to(scarecrow, lion_pos)
		if tinman and is_instance_valid(tinman):
			tinman.global_position = tm_grab
			_face_actor_to(tinman, lion_pos)
		sc_pitch = lerpf(0.34, -0.06, ease_u)
		tm_pitch = lerpf(0.34, -0.06, ease_u)
		walk_spd = 0.0
	elif _load_t < approach_dur + lift_dur + carry_dur:
		# Phase 3: Carry the sleeping Lion smoothly together over to the wooden cart bed!
		var u := clampf((_load_t - approach_dur - lift_dur) / carry_dur, 0.0, 1.0)
		var ease_u := u * u * (3.0 - 2.0 * u)
		var lift_start := _load_lion_start + Vector3(0.0, 1.02, 0.0)
		var lift_over_bed := _load_bed_pos + Vector3(0.0, 0.36, 0.0)
		lion_pos = lift_start.lerp(lift_over_bed, ease_u)
		if scarecrow and is_instance_valid(scarecrow):
			scarecrow.global_position = sc_grab.lerp(sc_carry_end, ease_u)
			_face_actor_to(scarecrow, lion_pos)
		if tinman and is_instance_valid(tinman):
			tinman.global_position = tm_grab.lerp(tm_carry_end, ease_u)
			_face_actor_to(tinman, lion_pos)
		sc_pitch = -0.06
		tm_pitch = -0.06
		walk_spd = 3.4
	else:
		# Phase 4: Gently lower the sleeping Lion onto the wooden planks and step back!
		var u := clampf((_load_t - approach_dur - lift_dur - carry_dur) / lower_dur, 0.0, 1.0)
		var ease_u := u * u * (3.0 - 2.0 * u)
		var lift_over_bed := _load_bed_pos + Vector3(0.0, 0.36, 0.0)
		lion_pos = lift_over_bed.lerp(_load_bed_pos, ease_u)
		if u >= 0.82 and not _load_set_down_fx:
			_load_set_down_fx = true
			var fx := get_node_or_null("/root/CombatFx")
			if fx and fx.has_method("ring"):
				fx.call("ring", self, _load_bed_pos, Color(0.98, 0.86, 0.45), 1.8, 0.38)
		var step_back := clampf((u - 0.55) / 0.45, 0.0, 1.0)
		if scarecrow and is_instance_valid(scarecrow):
			scarecrow.global_position = sc_carry_end.lerp(sc_carry_end + Vector3(-1.2, 0.0, -0.5), step_back)
			_face_actor_to(scarecrow, _load_bed_pos)
		if tinman and is_instance_valid(tinman):
			tinman.global_position = tm_carry_end.lerp(tm_carry_end + Vector3(-1.2, 0.0, 0.5), step_back)
			_face_actor_to(tinman, _load_bed_pos)
		sc_pitch = lerpf(0.22, 0.0, step_back)
		tm_pitch = lerpf(0.22, 0.0, step_back)
		walk_spd = 2.6 if step_back > 0.05 and step_back < 0.95 else 0.0

	if lion and is_instance_valid(lion):
		lion.global_position = lion_pos
		if lion.has_method("set_sleeping"):
			lion.call("set_sleeping", true)

	for helper in [[scarecrow, sc_pitch], [tinman, tm_pitch]]:
		var h_node := helper[0] as Node3D
		if h_node and is_instance_valid(h_node):
			var hvis := h_node.get_node_or_null("Visual") as Node3D
			if hvis:
				hvis.rotation.x = float(helper[1])
			var hbody := h_node.get_node_or_null("Visual/Body")
			if hbody and hbody.has_method("set_locomotion"):
				hbody.call("set_locomotion", walk_spd, delta)

	# Sweeping 360° Spyro-style dynamic orbit camera showcasing Scarecrow & Tin Man lifting the Lion!
	if _load_cam and is_instance_valid(_load_cam):
		var cam_u := clampf(_load_t / total_dur, 0.0, 1.0)
		var center := (_load_lion_start + _load_bed_pos) * 0.5
		var orbit_ang := lerpf(2.35, -0.75, cam_u)
		var orbit_rad := lerpf(6.8, 5.4, sin(cam_u * PI))
		var cam_y := lerpf(2.75, 2.35, cam_u) + sin(cam_u * PI) * 0.85
		var target_cam := Vector3(
			center.x + cos(orbit_ang) * orbit_rad,
			cam_y,
			center.z + sin(orbit_ang) * orbit_rad
		)
		_load_cam.global_position = _load_cam.global_position.lerp(target_cam, clampf(delta * 5.2, 0.0, 1.0))
		var look_pt := lion_pos + Vector3(0.0, 0.55, 0.0)
		if _load_cam.global_position.distance_to(look_pt) > 0.15:
			_load_cam.look_at(look_pt, Vector3.UP)

	if _load_t >= total_dur:
		_end_load_vignette()

func _end_load_vignette() -> void:
	_loading_lion = false
	for h_node in [scarecrow, tinman]:
		if h_node and is_instance_valid(h_node):
			var hvis := (h_node as Node3D).get_node_or_null("Visual") as Node3D
			if hvis:
				hvis.rotation.x = 0.0
			h_node.set_physics_process(true)
	# Keep Lion physics paused while peacefully asleep on the rolling cart bed (re-enabled in _finish_haul!)
	if lion and is_instance_valid(lion) and cart:
		lion.global_position = cart.global_position + Vector3(0.0, 0.72, -0.15)
		lion.velocity = Vector3.ZERO
	if _load_prev_cam and is_instance_valid(_load_prev_cam):
		_load_prev_cam.current = true
	_load_prev_cam = null
	if _load_cam and is_instance_valid(_load_cam):
		_load_cam.queue_free()
	_load_cam = null
	var d := get_node_or_null("/root/DialogueUI")
	if d and d.has_method("set_cinema_letterbox"):
		d.call("set_cinema_letterbox", false)

func _tick_haul(delta: float) -> void:
	var actor := _lead()
	if actor == null:
		return
	if cart_owned and cart and not lion_safe:
		# Trail cleanly behind the Lead on the road — and steer AROUND the sleeping Lion so the cart NEVER rolls over him!
		var offset := Vector3(0.0, 0.0, -3.2) if hauling else Vector3(2.4, 0.0, -1.8)
		var want_cart := actor.global_position + offset
		if not hauling and lion_asleep and lion and is_instance_valid(lion):
			var to_cart := want_cart - lion.global_position
			to_cart.y = 0.0
			var dist_l := to_cart.length()
			if dist_l < 2.85:
				var push_dir := (to_cart / dist_l) if dist_l > 0.05 else Vector3(1.0, 0.0, 0.0)
				want_cart = lion.global_position + push_dir * 2.95
				want_cart.y = 0.08
		var next_p := cart.global_position.lerp(want_cart, 1.0 - exp(-4.2 * delta))
		if not hauling and lion_asleep and lion and is_instance_valid(lion):
			var d_now := next_p - lion.global_position
			d_now.y = 0.0
			if d_now.length() < 2.65:
				var pd := (d_now.normalized()) if d_now.length() > 0.05 else Vector3(1.0, 0.0, 0.0)
				next_p = lion.global_position + pd * 2.68
				next_p.y = 0.08
		cart.global_position = next_p
		cart.visible = true
	if not hauling or lion == null:
		return
	if cart and not _loading_lion:
		# Seated seamlessly ON TOP of the wooden wagon bed planks (y = +0.72 above cart origin)
		lion.global_position = cart.global_position + Vector3(0.0, 0.72, -0.15)
		if lion.has_method("set_sleeping"):
			lion.call("set_sleeping", true)
	elif not cart:
		lion.global_position = lion.global_position.lerp(
			actor.global_position + Vector3(-1.2, 0, -0.5), 1.0 - exp(-2.5 * delta)
		)
	if actor.global_position.z >= POPPY_END_Z + 6.0 or (
		actor.global_position.z >= SAFE_SOUTH.z - 8.0 and not _in_poppy(actor.global_position)
	):
		_finish_haul()

func _finish_haul() -> void:
	hauling = false
	lion_asleep = false
	lion_safe = true
	var lion_safe_pos := SAFE_SOUTH + Vector3(2.0, 0, 0)
	var cart_park_pos := SAFE_SOUTH + Vector3(4.8, 0, 0)
	if lion:
		lion.set_physics_process(true)
		if lion.has_method("set_sleeping"):
			lion.call("set_sleeping", false)
		if DisplayServer.get_name() in ["headless", "Dummy"]:
			if lion.has_method("set_parked"):
				lion.call("set_parked", false)
			lion.global_position = lion_safe_pos
			if cart:
				cart.global_position = cart_park_pos
		else:
			# Natural Lion stand-up, turn to face FORWARD toward the exit checkpoint / Emerald City, and run forward!
			_waking_lion = true
			var step_off := cart.global_position + Vector3(0.0, 0.08, 2.2) if cart else (lion.global_position + Vector3(0.0, 0.0, 1.8))
			var vis_l := lion.get_node_or_null("Visual") as Node3D
			var d1 := step_off - lion.global_position
			d1.y = 0.0
			var d2 := lion_safe_pos - step_off
			d2.y = 0.0
			if vis_l and d1.length() > 0.1:
				vis_l.rotation.y = atan2(-d1.x, -d1.z)
			var ltw := create_tween()
			ltw.tween_property(lion, "global_position", step_off, 0.48).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			ltw.tween_callback(func():
				if vis_l and is_instance_valid(vis_l) and d2.length() > 0.1:
					vis_l.rotation.y = atan2(-d2.x, -d2.z)
			)
			ltw.tween_property(lion, "global_position", lion_safe_pos, clampf(d2.length() / 4.0, 0.6, 1.8)).set_trans(Tween.TRANS_LINEAR)
			ltw.tween_callback(func():
				_waking_lion = false
				if vis_l and is_instance_valid(vis_l):
					vis_l.rotation.y = PI # Face forward (+Z) toward West Gate / Emerald City!
				if lion and lion.has_method("set_parked"):
					lion.call("set_parked", false)
			)
			if cart:
				var ctw := create_tween()
				ctw.tween_property(cart, "global_position", cart_park_pos, 0.95).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if player and player.has_method("set_parked") and not _waking_dorothy:
		player.call("set_parked", false)
	for n in ["SafeDorothyLab", "LionAsleepLab", "DorothyAsleepLab"]:
		if has_node(n):
			get_node(n).queue_free()
	var d := get_node_or_null("/root/DialogueUI")
	if d and d.has_method("say"):
		d.say("Narrator", "The Lion wakes in clear air. The poppies are behind you. The road runs on to the West.", true, 4.0)
	_set_beat(Beat.ROAD_OPEN)

func _pin_parked_bodies() -> void:
	if dorothy_safe and not lion_safe and not _waking_dorothy and player and player.has_method("set_parked"):
		var sp := SAFE_SOUTH + Vector3(-2.0, 0, 0)
		var p_on = player.get("parked")
		if p_on != true:
			player.call("set_parked", true, sp)
		else:
			player.set("park_pos", sp)
			if player.global_position.distance_to(sp) > 0.4:
				player.global_position = sp
	if lion_asleep and not hauling and not lion_safe and not _waking_lion and lion and lion.has_method("set_parked"):
		var l_on = lion.get("parked")
		if l_on != true:
			lion.call("set_parked", true, LION_FALL)
		else:
			lion.set("park_pos", LION_FALL)
			if lion.global_position.distance_to(LION_FALL) > 0.5:
				lion.global_position = LION_FALL

func _set_beat(next: Beat) -> void:
	beat = next
	match beat:
		Beat.ENTER:
			hud.set_objective("Yellow Brick Road — poppies crowd both sides. Stay alert.")
			hud.set_prompt("F8 skip field · F9/F10 → West · F11 Emerald")
		Beat.WALK_FIELD:
			hud.set_objective("Walk the YBR south. Dorothy and the Lion will grow sleepy in the scarlet scent — straw and tin do not.")
			hud.set_prompt("Sleep meters rise on Dorothy + Lion in the red field")
		Beat.FLESH_DOWN:
			hud.set_objective("Dorothy and Lion sleep in the poppies. Lead Scarecrow or Tin Man (2 / 3).")
			hud.set_prompt("Tab 2 or 3 · compass → CLEAR AIR south")
		Beat.GET_CLEAR_AIR:
			hud.set_objective("1/3  Walk SOUTH out of the red field. Collect CLEAR AIR (crystal wind fountain) with Scarecrow or Tin Man — E.")
			hud.set_prompt("Compass → CLEAR AIR · E")
			if clear_air:
				clear_air.visible = true
				for c in clear_air.get_children():
					if c is CollisionShape3D:
						(c as CollisionShape3D).disabled = false
		Beat.GET_CART:
			hud.set_objective("2/3  Collect the MICE CART east of the Yellow Brick Road — E. Dorothy waits safely south.")
			hud.set_prompt("Compass → MICE CART · E")
			if cart:
				cart.visible = true
				_ensure_cart_label()
		Beat.HAUL_LION:
			hud.set_objective("3/3  Walk to the sleeping LION on the road (you have the cart) and press E. Then walk SOUTH until clear air.")
			hud.set_prompt("Compass → Lion · E starts haul · then hold SOUTH")
			_ensure_asleep_marker("LionAsleepLab", LION_FALL, "LION — E with CART\nto haul south", Color(1.0, 0.9, 0.35))
		Beat.ROAD_OPEN:
			hud.set_objective("FINAL STEP (L3): Follow the Yellow Brick Road SOUTH to the glowing West gate — E.")
			hud.set_prompt("End-gate: YBR south · E on gate · F9/F10 West")
			_ensure_west_gate_label()

func _ensure_west_gate_label() -> void:
	if has_node("WestGateLab"):
		return
	var badge := WorldKit.make_world_badge(self, WEST_GATE + Vector3(0, 3.6, 0), "✦  WINKIE CASTLE GATE  [E]", Color(0.98, 0.78, 0.32), 12.0)
	badge.name = "WestGateLab"

func _ensure_asleep_marker(node_name: String, pos: Vector3, text: String, col: Color) -> void:
	var clean := text.replace("\n", " · ")
	if has_node(node_name):
		var existing := get_node(node_name) as Node3D
		if existing:
			existing.global_position = pos + Vector3(0, 2.65, 0)
			for c in existing.get_children():
				if c is Label3D:
					(c as Label3D).text = clean
		return
	var badge := WorldKit.make_world_badge(self, pos + Vector3(0, 2.65, 0), "✦  " + clean, col, 11.0)
	badge.name = node_name

func _ensure_cart_label() -> void:
	if cart == null:
		return
	var badge := cart.get_node_or_null("WorldBadge")
	if badge:
		for c in badge.get_children():
			if c is Label3D:
				var lab := c as Label3D
				lab.text = "✦  Mice Cart — Walk to Lion (E)" if cart_owned else "✦  Mice Cart — Hitch (E)"
				return
	for c in cart.get_children():
		if c is Label3D:
			var lab := c as Label3D
			lab.text = "✦  Mice Cart — Walk to Lion (E)" if cart_owned else "✦  Mice Cart — Hitch (E)"
			lab.font_size = 28
			lab.pixel_size = 0.0050
			lab.modulate = Color(0.99, 0.94, 0.80)
			lab.outline_size = 9
			lab.outline_modulate = Color(0.09, 0.06, 0.08, 0.96)

func _hide_node(n: Node3D) -> void:
	if n and is_instance_valid(n):
		n.visible = false
		for c in n.get_children():
			if c is CollisionShape3D:
				(c as CollisionShape3D).disabled = true

func _go_west(msg: String) -> void:
	if _going:
		return
	_going = true
	var lt := get_node_or_null("/root/LevelTransition")
	if lt and lt.has_method("go_to"):
		lt.go_to(WEST_SCENE, msg, "Winkie Country · the West castle")
	else:
		get_tree().change_scene_to_file(WEST_SCENE)

func _go_emerald() -> void:
	if _going:
		return
	_going = true
	var lt := get_node_or_null("/root/LevelTransition")
	if lt and lt.has_method("go_to"):
		lt.go_to(EMERALD_SCENE, "Playtest skip — Emerald…", "Emerald City · the Wizard's tower")
	else:
		get_tree().change_scene_to_file(EMERALD_SCENE)

func _build_world() -> void:
	_add_box(Vector3(0, -0.2, 0), Vector3(100, 0.4, 150), Color(0.35, 0.55, 0.32), "Ground")
	_add_box(Vector3(0, 0.05, 0), Vector3(5.8, 0.1, 130), Color(0.95, 0.82, 0.25), "YellowBrickRoad")
	WorldKit.dress_ybr_spine(self, -58.0, 56.0, 2.9)
	WorldKit.build_poppy_beds(self, POPPY_START_Z, POPPY_END_Z)
	WorldKit.add_horizon_hills(self, PLAY_BOUND_X + 4.0, PLAY_BOUND_Z + 4.0, Color(0.28, 0.45, 0.26))
	# Gleaming Emerald City skyline towering ahead along the Yellow Brick Road horizon (+Z)!
	WorldKit.add_emerald_skyline(self, Vector3(0.0, 0.0, 128.0))
	# Offset pads cleanly above road surface (y = 0.08m) so there is ZERO Z-fighting/blinking!
	_add_box(Vector3(0, 0.01, 42), Vector3(40, 0.06, 24), Color(0.4, 0.65, 0.38), "SafeMeadow")
	_add_box(WEST_GATE + Vector3(0, 0.06, 0), Vector3(7.0, 0.06, 7.0), Color(0.55, 0.2, 0.15), "WestGatePad")
	WorldKit.build_grand_portal_arch(self, WEST_GATE, Color(0.95, 0.36, 0.28), "Winkie Castle Gate")
	_add_box(CLEAR_AIR_POS + Vector3(0, 0.06, 0), Vector3(5.0, 0.06, 5.0), Color(0.35, 0.75, 1.0), "ClearAirPad")
	WorldKit.build_grand_portal_arch(self, CLEAR_AIR_POS, Color(0.42, 0.88, 1.0), "Breezy Meadow Shrine")
	var poppy_sign := WorldKit.make_wooden_signpost(Vector3(-3.8, 0.0, -46.0), "POPPY FIELD", Color(1.0, 0.40, 0.45), WEST_GATE)
	add_child(poppy_sign)
	var warn_sign := WorldKit.make_wooden_signpost(Vector3(3.8, 0.0, POPPY_START_Z - 2.0), "DEADLY SCENT", Color(1.0, 0.32, 0.38), WEST_GATE)
	add_child(warn_sign)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.92, 0.85)
	sun.light_energy = 1.05
	sun.rotation_degrees = Vector3(-52, 25, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var fill := OmniLight3D.new()
	fill.light_color = Color(1.0, 0.35, 0.45)
	fill.light_energy = 2.8
	fill.omni_range = 40.0
	add_child(fill)
	fill.global_position = Vector3(0, 6, 0)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.45, 0.55, 0.4)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.45, 0.4)
	e.ambient_light_energy = 0.85
	e.fog_enabled = true
	e.fog_light_color = Color(0.7, 0.25, 0.35)
	e.fog_density = 0.0042
	e.fog_sky_affect = 0.20
	WorldKit.apply_aaa_post_processing(e, "poppy")
	env.environment = e
	add_child(env)
	_add_map_border(PLAY_BOUND_X + 4.0, PLAY_BOUND_Z + 4.0)

func _spawn_party() -> void:
	hud = HUD_SCENE.instantiate()
	add_child(hud)
	player = PLAYER_SCENE.instantiate()
	add_child(player)
	player.global_position = YBR_SPAWN
	# Face +Z straight down the Poppy Road toward Clear Air & Winkie Castle!
	var cp := player.get_node_or_null("CameraPivot") as Node3D
	if cp:
		cp.rotation.y = PI
	var pv := player.get_node_or_null("Visual") as Node3D
	if pv:
		pv.rotation.y = PI
	if "_yaw" in player:
		player.set("_yaw", PI)
	if player.has_method("empower_shoes"):
		player.empower_shoes(true)
	scarecrow = SCARECROW_SCENE.instantiate()
	add_child(scarecrow)
	scarecrow.global_position = YBR_SPAWN + Vector3(-2.2, 0, 2.2)
	if scarecrow.has_method("free_from_pole"):
		scarecrow.free_from_pole()
	lion = LION_SCENE.instantiate()
	add_child(lion)
	lion.global_position = YBR_SPAWN + Vector3(2.2, 0, 2.5)
	if lion.has_method("calm_and_join"):
		lion.calm_and_join()
	elif lion.has_method("calm"):
		lion.calm()
	tinman = TINMAN_SCENE.instantiate()
	add_child(tinman)
	tinman.global_position = YBR_SPAWN + Vector3(0, 0, 3.2)
	if tinman.has_method("oil_and_free"):
		tinman.oil_and_free()
	var party_f := get_node_or_null("/root/Party")
	if party_f and party_f.has_method("face_all_forward"):
		party_f.call_deferred("face_all_forward", PI)

func _spawn_set_pieces() -> void:
	clear_air = StaticBody3D.new()
	clear_air.name = "ClearAir"
	clear_air.collision_layer = 1
	clear_air.collision_mask = 0
	add_child(clear_air)
	clear_air.global_position = CLEAR_AIR_POS
	# Solid carved alabaster & gold pedestal + floating crystal prism + orbiting cyan wind-rings!
	var c_cs := CollisionShape3D.new()
	var c_sh := CylinderShape3D.new()
	c_sh.radius = 0.88
	c_sh.height = 2.6
	c_cs.shape = c_sh
	c_cs.position = Vector3(0, 1.3, 0)
	clear_air.add_child(c_cs)

	var ped_m := StandardMaterial3D.new()
	ped_m.albedo_color = Color(0.88, 0.92, 0.96)
	ped_m.roughness = 0.30
	var gold_m := StandardMaterial3D.new()
	gold_m.albedo_color = Color(0.92, 0.78, 0.36)
	gold_m.metallic = 0.88
	gold_m.roughness = 0.22
	var ped := MeshInstance3D.new()
	var pc := CylinderMesh.new()
	pc.top_radius = 0.62
	pc.bottom_radius = 0.82
	pc.height = 0.85
	ped.mesh = pc
	ped.material_override = ped_m
	ped.position = Vector3(0, 0.42, 0)
	clear_air.add_child(ped)

	var orb := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.48
	sph.height = 0.96
	orb.mesh = sph
	var om := StandardMaterial3D.new()
	om.albedo_color = Color(0.55, 0.92, 1.0, 0.82)
	om.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	om.emission_enabled = true
	om.emission = Color(0.45, 0.92, 1.0)
	om.emission_energy_multiplier = 2.0
	orb.material_override = om
	orb.position = Vector3(0, 1.55, 0)
	clear_air.add_child(orb)

	_clear_air_ring = Node3D.new()
	_clear_air_ring.position = Vector3(0, 1.55, 0)
	clear_air.add_child(_clear_air_ring)
	for ri in range(2):
		var rm := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.62 + float(ri) * 0.16
		tm.outer_radius = 0.68 + float(ri) * 0.16
		rm.mesh = tm
		rm.material_override = gold_m if ri == 0 else om
		rm.rotation_degrees = Vector3(32.0 if ri == 0 else -40.0, 0.0, 24.0 * float(ri))
		_clear_air_ring.add_child(rm)

	WorldKit.make_world_badge(clear_air, Vector3(0, 2.8, 0), "✦  Clear Air Shrine — Wakes Dorothy (E)", Color(0.65, 0.95, 1.0), 14.0)
	var olight := OmniLight3D.new()
	olight.light_color = Color(0.5, 0.85, 1.0)
	olight.light_energy = 3.4
	olight.omni_range = 12.0
	clear_air.add_child(olight)
	olight.position = Vector3(0, 1.65, 0)
	clear_air.visible = false
	c_cs.disabled = true
	cart = Node3D.new()
	cart.name = "MiceCart"
	add_child(cart)
	cart.global_position = CART_POS
	WorldKit.build_mice_cart_visual(cart)
	WorldKit.make_world_badge(cart, Vector3(0, 2.1, 0), "✦  Mice Cart — Hitch (E)", Color(0.98, 0.88, 0.52), 14.0)
	cart.visible = false

func _add_poppy_whimsy() -> void:
	var w := get_node_or_null("/root/Whimsy")
	if w == null or not w.has_method("setup") or hud == null:
		return
	w.call("setup", self, hud, [
		{"pos": Vector3(8, 0, -50), "kind": "bounce", "name": "Roadside bounce"},
		{"pos": Vector3(-9, 0, -44), "kind": "giggle", "name": "Pre-field giggle"},
		{"pos": Vector3(10, 0, 44), "kind": "chime", "name": "Clear-air chime"},
		{"pos": Vector3(-8, 0, 48), "kind": "dance", "name": "Safe meadow dance"},
		{"pos": Vector3(9, 0, 52), "kind": "giggle", "name": "West-gate giggle"},
	], "candy")
	# Phase P8.3: Queen's Lost Mouse-Scouts Chimes, Kalidah Shadow-Chimera & Velvet Sanctum of Thorns!
	OzEncounters.spawn_monument(self, Vector3(-12.5, 0.0, -36.0), "chime", "North Scout Scent-Chime", "poppy_mouse_scouts", Color(0.98, 0.82, 0.44), 15)
	OzEncounters.spawn_monument(self, Vector3(13.5, 0.0, 34.0), "chime", "South Scout Scent-Chime", "poppy_mouse_scouts", Color(0.98, 0.82, 0.44), 15)
	OzEncounters.spawn_kalidah_ambush(self, Vector3(18.5, 0.08, 12.0))
	OzEncounters.spawn_velvet_sanctum(self, Vector3(-20.0, 0.0, 42.0), "sanctum_poppy", "charm_velvet_thorn", "Velvet Sanctum of Thorns")
	for up in [Vector3(-6.5, 0, -48), Vector3(6.5, 0, -42), Vector3(-6.5, 0, 42), Vector3(6.5, 0, 48)]:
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
	compass.add_theme_color_override("font_color", Color(1.0, 0.55, 0.55))

func _ensure_sleep_hud() -> void:
	sleep_label = Label.new()
	sleep_label.name = "SleepMeter"
	hud.add_child(sleep_label)
	sleep_label.position = Vector2(16, 100)
	sleep_label.add_theme_font_size_override("font_size", 15)
	sleep_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.55))
	_refresh_sleep_hud()

func _refresh_sleep_hud() -> void:
	if sleep_label == null:
		return
	var d_txt := "—"
	var l_txt := "—"
	if not dorothy_safe:
		if dorothy_asleep:
			d_txt = "ASLEEP"
		elif dorothy_sleep > 1.0:
			d_txt = "%.0f%%" % dorothy_sleep
	else:
		d_txt = "safe"
	if not lion_safe:
		if lion_asleep:
			l_txt = "ASLEEP"
		elif lion_sleep > 1.0:
			l_txt = "%.0f%%" % lion_sleep
	else:
		l_txt = "safe"
	sleep_label.text = "Poppy  Dorothy %s  ·  Lion %s" % [d_txt, l_txt]

func _update_compass() -> void:
	if compass == null:
		return
	var actor := _lead()
	if actor == null:
		return
	var target := WEST_GATE
	var label := "YBR south"
	match beat:
		Beat.WALK_FIELD:
			target = Vector3(0, 0, 0)
			label = "Through poppies"
		Beat.FLESH_DOWN, Beat.GET_CLEAR_AIR:
			target = CLEAR_AIR_POS
			label = "CLEAR AIR (E)"
		Beat.GET_CART:
			target = cart.global_position if cart else CART_POS
			label = "MICE CART (E)"
		Beat.HAUL_LION:
			if hauling:
				target = SAFE_SOUTH
				label = "Haul → clear air"
			else:
				target = lion.global_position if lion else LION_FALL
				label = "Lion (E with cart)"
		Beat.ROAD_OPEN:
			target = WEST_GATE
			label = "YBR → West (FINAL)"
	var dist := actor.global_position.distance_to(target)
	compass.text = "%s  ·  %.0fm" % [label, dist]

func _update_prompt() -> void:
	if _near_gate:
		hud.set_prompt("E  —  FINAL STEP: Yellow Brick Road to the West castle")
	elif _near_clear:
		hud.set_prompt("E  —  Collect CLEAR AIR (wakes Dorothy · she stays south)")
	elif _near_cart:
		hud.set_prompt("E  —  Take the MICE CART (required to haul the Lion)")
	elif _near_lion:
		hud.set_prompt("E  —  Hitch cart · haul Lion SOUTH out of the poppies")
	elif hauling:
		hud.set_prompt("HAULING — hold SOUTH on the Yellow Brick Road")
	elif beat == Beat.GET_CLEAR_AIR:
		hud.set_prompt("Compass → glowing CLEAR AIR south of the field · E")
	elif beat == Beat.GET_CART:
		hud.set_prompt("Compass → brown MICE CART east of road · E")
	elif beat == Beat.HAUL_LION and cart_owned:
		hud.set_prompt("Compass → sleeping Lion on YBR · E then walk SOUTH")
	else:
		var w := get_node_or_null("/root/Whimsy")
		if w and w.has_method("prompt_if_near"):
			var p: String = str(w.call("prompt_if_near"))
			if p != "":
				hud.set_prompt(p)

func _add_map_border(half_x: float, half_z: float) -> void:
	var h := 3.2
	var thick := 2.0
	var col := Color(0.25, 0.4, 0.22)
	for s in [
		{"pos": Vector3(0, h * 0.5, -half_z), "size": Vector3(half_x * 2 + thick * 2, h, thick)},
		{"pos": Vector3(0, h * 0.5, half_z), "size": Vector3(half_x * 2 + thick * 2, h, thick)},
		{"pos": Vector3(-half_x, h * 0.5, 0), "size": Vector3(thick, h, half_z * 2)},
		{"pos": Vector3(half_x, h * 0.5, 0), "size": Vector3(thick, h, half_z * 2)},
	]:
		_add_box(s["pos"], s["size"], col, "MapBorder")

func _add_box(pos: Vector3, size: Vector3, color: Color, n: String) -> MeshInstance3D:
	var body := StaticBody3D.new()
	body.name = n
	add_child(body)
	body.global_position = pos
	body.collision_layer = 1
	var solid := not str(n).begins_with("Poppy")
	if solid:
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
	if color.r > 0.75 and color.b < 0.5:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 0.45
	if str(n).begins_with("ClearAir"):
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 1.2
	mi.material_override = mat
	body.add_child(mi)
	return mi
