extends Node3D

const WorldKit := preload("res://systems/world_kit.gd")
const OzEncounters := preload("res://systems/oz_encounters.gd")

## Act 3 · Winkie Country — Witch of the West castle (vault [[Witch of the West]]).
## Dark iron/ember arena. Book-true water melt (Baum) as the finish window — not a film gag alone.
## Prototype spine: L3 after Munchkinland OPEN_ROAD. F9 → Emerald City.

const PLAYER_SCENE := preload("res://actors/dorothy/player.tscn")
const HUD_SCENE := preload("res://ui/play_hud.tscn")
const PUPPET_SCENE := preload("res://actors/enemies/puppet_munchkin.tscn")
const WINGED_MONKEY_SCRIPT := preload("res://actors/enemies/winged_monkey.gd")
const SCARECROW_SCENE := preload("res://actors/companions/scarecrow.tscn")
const LION_SCENE := preload("res://actors/companions/lion.tscn")
const TINMAN_SCENE := preload("res://actors/companions/tinman.tscn")
const EMERALD_SCENE := "res://regions/emerald_city/wizard_tower.tscn"

const PLAY_BOUND_X := 48.0
const PLAY_BOUND_Z := 76.0
## North Emerald exit sits *outside* the gatehouse arch on the open YBR (never inside a solid block).
const YBR_EMERALD_GATE := Vector3(0.0, 0.08, -50.0)

enum Beat {
	ENTER,
	CLEAR_COURT,
	FACE_WEST,
	WATER_READY,
	MELTING,
	ROAD_OPEN,
}

var hud: CanvasLayer
var player: CharacterBody3D
var scarecrow: CharacterBody3D
var lion: CharacterBody3D
var tinman: CharacterBody3D
var west: CharacterBody3D
var cistern: Node3D
var bucket: Area3D
var beat: Beat = Beat.ENTER
var court_kills: int = 0
var court_need: int = 5
var _wave2_spawned: bool = false
var west_hp: int = 120
var west_grounded: bool = false
var has_water: bool = false
var melt_done: bool = false
var _near_bucket: bool = false
var _near_west: bool = false
var _near_gate: bool = false
var compass: Label
var gate_pos: Vector3 = YBR_EMERALD_GATE

func _enter_tree() -> void:
	var p := get_node_or_null("/root/Party")
	if p and p.has_method("reset_party"):
		p.reset_party()

func _ready() -> void:
	_build_world()
	_spawn_party()
	_add_west_whimsy()
	_spawn_court_guards()
	_spawn_west()
	_spawn_cistern()
	_ensure_compass()
	if hud and hud.has_method("set_kansas_mode"):
		hud.set_kansas_mode(false)
	_set_beat(Beat.ENTER)
	var lt := get_node_or_null("/root/LevelTransition")
	if lt and lt.has_method("on_level_start"):
		lt.on_level_start("Winkie Country · the West castle")
	# Brief ENTER then court fight.
	await get_tree().create_timer(0.35).timeout
	if beat == Beat.ENTER:
		_set_beat(Beat.CLEAR_COURT)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F9:
			_go_emerald("The hourglass turns — Emerald City…")
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F8:
			# Playtest: force water-ready + melt path.
			if not melt_done:
				west_grounded = true
				west_hp = mini(west_hp, 40)
				has_water = true
				_set_beat(Beat.WATER_READY)
				hud.set_prompt("F8 debug — water ready. E on the Witch to melt her.")
			get_viewport().set_input_as_handled()

func _process(_delta: float) -> void:
	if player == null:
		return
	_update_compass()
	var actor := _lead()
	if actor == null:
		return
	if not _wave2_spawned and actor.global_position.z <= 22.0 and beat == Beat.CLEAR_COURT:
		_spawn_wave2_sky_stalkers()
	_near_bucket = bucket != null and bucket.monitoring and actor.global_position.distance_to(bucket.global_position) < 2.4
	_near_west = west != null and is_instance_valid(west) and not melt_done \
		and actor.global_position.distance_to(west.global_position) < 3.2
	_near_gate = beat == Beat.ROAD_OPEN and actor.global_position.distance_to(gate_pos) < 4.0
	if Input.is_action_just_pressed("interact"):
		if _near_bucket and not has_water and beat >= Beat.FACE_WEST:
			_take_water()
		elif _near_west and has_water and (west_grounded or west_hp <= 55) and beat >= Beat.WATER_READY:
			_melt_west()
		elif _near_west and has_water and beat >= Beat.FACE_WEST:
			# Holding water but she isn't grounded enough yet
			hud.set_prompt("Water ready — keep hitting her (F/axe) until GROUNDED, then E")
		elif _near_west and beat >= Beat.FACE_WEST and not has_water:
			hud.set_prompt("She reels — take water from the ruptured cistern (E), then douse her.")
		elif _near_gate:
			_go_emerald("West falls — the hourglass turns toward the Emerald City…")
		else:
			var w := get_node_or_null("/root/Whimsy")
			if w and w.has_method("try_collect") and w.call("try_collect", actor):
				pass
	_update_prompt()

func _lead() -> CharacterBody3D:
	var party := get_node_or_null("/root/Party")
	if party and party.has_method("leader_body"):
		var b = party.call("leader_body")
		if b is CharacterBody3D:
			return b
	return player

func _build_world() -> void:
	# Expanded Scorched Winkie Iron Road approach (+Z south) + Castle Courtyard + North Emerald Gate!
	_add_box(Vector3(0, -0.2, 16), Vector3(104, 0.4, 136), Color(0.12, 0.1, 0.11), "Ground")
	_add_box(Vector3(0, -0.2, -48), Vector3(80, 0.4, 50), Color(0.12, 0.1, 0.11), "GroundNorth")
	_add_box(Vector3(0, 0.02, 0), Vector3(36, 0.06, 28), Color(0.18, 0.14, 0.13), "Courtyard")
	# Continuous Yellow Brick Road from South Winkie Approach (z=+72) → Courtyard → North Emerald Gate!
	_add_box(Vector3(0, 0.05, 48), Vector3(5.4, 0.1, 56), Color(0.90, 0.76, 0.19), "YellowBrickRoadSouth")
	_add_box(Vector3(0, 0.05, 4), Vector3(5.4, 0.1, 36), Color(0.92, 0.78, 0.2), "YellowBrickRoad")
	_add_box(Vector3(0, 0.05, -30), Vector3(5.6, 0.1, 28), Color(0.92, 0.78, 0.2), "YellowBrickRoadN")
	_add_box(Vector3(0, 0.05, -50), Vector3(5.8, 0.12, 16), Color(0.95, 0.82, 0.22), "YellowBrickRoadGate")
	# Outer walls — north wall has a WALKABLE gate gap on the YBR (x≈0).
	_add_box(Vector3(-27, 4, -36), Vector3(38, 9, 3), Color(0.10, 0.08, 0.09), "WallN_L")
	_add_box(Vector3(27, 4, -36), Vector3(38, 9, 3), Color(0.10, 0.08, 0.09), "WallN_R")
	_add_box(Vector3(0, 4, 78), Vector3(98, 9, 3), Color(0.10, 0.08, 0.09), "WallS")
	_add_box(Vector3(-48, 4, 21), Vector3(3, 9, 116), Color(0.10, 0.08, 0.09), "WallW")
	_add_box(Vector3(48, 4, 21), Vector3(3, 9, 116), Color(0.10, 0.08, 0.09), "WallE")
	# Keep towers (offset off the brick)
	for xz in [Vector3(-22, 0, -22), Vector3(22, 0, -22), Vector3(-22, 0, 18), Vector3(22, 0, 18)]:
		_add_box(xz + Vector3(0, 6, 0), Vector3(5, 12, 5), Color(0.14, 0.1, 0.11), "Tower")
		_add_box(xz + Vector3(0, 12.5, 0), Vector3(6, 1.2, 6), Color(0.08, 0.06, 0.07), "Battlement")
	# Gatehouse as an OPEN arch on the YBR — pillars + lintel only (no solid fill at walk height).
	_add_box(Vector3(-6.5, 4.5, -36), Vector3(3.5, 9, 5), Color(0.16, 0.11, 0.1), "GatePillarL")
	_add_box(Vector3(6.5, 4.5, -36), Vector3(3.5, 9, 5), Color(0.16, 0.11, 0.1), "GatePillarR")
	_add_box(Vector3(0, 10.5, -36), Vector3(16, 2.5, 5), Color(0.18, 0.12, 0.11), "GateArch")
	# Glowing end-gate pad past the arch (story-gated E after melt).
	_add_box(gate_pos + Vector3(0, -0.02, 0), Vector3(6.5, 0.08, 6.5), Color(0.35, 0.9, 0.45), "EmeraldGatePad")
	WorldKit.build_grand_portal_arch(self, gate_pos, Color(0.28, 0.96, 0.55), "Road to Emerald City")
	WorldKit.make_world_badge(self, gate_pos + Vector3(0, 3.2, 0), "✦  Emerald City Gate (E)", Color(0.45, 0.96, 0.58), 16.0)
	var em_sign := WorldKit.make_wooden_signpost(Vector3(-3.8, 0.0, -20.0), "EMERALD CITY", Color(0.45, 0.95, 0.55), gate_pos)
	add_child(em_sign)
	# Ornate wrought-iron flaming braziers off the brick centerline
	for i in 6:
		var a := float(i) / 6.0 * TAU
		var bpos := Vector3(cos(a) * 14.0, 0.0, sin(a) * 10.0)
		var braz := WorldKit.make_street_lantern(bpos, Color(1.0, 0.42, 0.14), i % 2 == 0)
		add_child(braz)
	# Lighting — readable dusk, not pitch black (still ominous).
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = Color(0.75, 0.62, 0.7)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.shadow_bias = 0.08
	sun.rotation_degrees = Vector3(-48, 35, 0)
	add_child(sun)
	var fill := OmniLight3D.new()
	fill.light_color = Color(0.85, 0.45, 0.28)
	fill.light_energy = 4.5
	fill.omni_range = 42.0
	add_child(fill)
	fill.global_position = Vector3(0, 8, 0)
	var fill2 := OmniLight3D.new()
	fill2.light_color = Color(0.45, 0.55, 0.85)
	fill2.light_energy = 2.8
	fill2.omni_range = 36.0
	add_child(fill2)
	fill2.global_position = Vector3(-12, 5, 4) # cistern side
	var rim := OmniLight3D.new()
	rim.light_color = Color(0.9, 0.7, 0.5)
	rim.light_energy = 2.0
	rim.omni_range = 30.0
	add_child(rim)
	rim.global_position = Vector3(0, 6, -20)
	var gate_light := OmniLight3D.new()
	gate_light.light_color = Color(0.4, 1.0, 0.55)
	gate_light.light_energy = 3.2
	gate_light.omni_range = 18.0
	add_child(gate_light)
	gate_light.global_position = gate_pos + Vector3(0, 4, 0)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.12, 0.1, 0.14)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.42, 0.36, 0.4)
	e.ambient_light_energy = 1.05
	e.fog_enabled = true
	e.fog_light_color = Color(0.22, 0.16, 0.18)
	e.fog_density = 0.004
	e.fog_sky_affect = 0.22
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.adjustment_enabled = true
	e.adjustment_brightness = 1.12
	e.adjustment_contrast = 1.05
	WorldKit.apply_sky_and_weather_to_env(e, "winkie")
	env.environment = e
	add_child(env)
	# Map border rails — north edge past the Emerald gate pad
	_add_map_border(PLAY_BOUND_X + 4.0, PLAY_BOUND_Z + 4.0)
	WorldKit.add_horizon_hills(self, PLAY_BOUND_X + 4.0, PLAY_BOUND_Z + 4.0, Color(0.10, 0.09, 0.12))
	# Gleaming Emerald City skyline towering ahead down the Yellow Brick Road horizon (-Z)!
	WorldKit.add_emerald_skyline(self, Vector3(0.0, 0.0, -140.0))

func _add_map_border(half_x: float, half_z: float) -> void:
	var h := 3.5
	var thick := 2.2
	var col := Color(0.08, 0.12, 0.08)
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
	if color.r > 0.35 and color.g < 0.2:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 0.8
	mi.material_override = mat
	body.add_child(mi)
	return mi

func _spawn_party() -> void:
	hud = HUD_SCENE.instantiate()
	add_child(hud)
	player = PLAYER_SCENE.instantiate()
	add_child(player)
	# Peaceful outer road spawn at z = +58 so player walks progressively into the Winkie Siege!
	player.global_position = Vector3(0, 0.08, 58)
	if player.has_method("empower_shoes"):
		player.empower_shoes(true)
	scarecrow = SCARECROW_SCENE.instantiate()
	add_child(scarecrow)
	scarecrow.global_position = Vector3(-2.5, 0.08, 60.5)
	if scarecrow.has_method("free_from_pole"):
		scarecrow.free_from_pole()
	lion = LION_SCENE.instantiate()
	add_child(lion)
	lion.global_position = Vector3(2.5, 0.08, 60.5)
	if lion.has_method("calm_and_join"):
		lion.calm_and_join()
	tinman = TINMAN_SCENE.instantiate()
	add_child(tinman)
	tinman.global_position = Vector3(0, 0.08, 62.0)
	if tinman.has_method("oil_and_free"):
		tinman.oil_and_free()
	var party := get_node_or_null("/root/Party")
	if party:
		if party.has_method("unlock"):
			for id in [&"scarecrow", &"lion", &"tinman"]:
				party.call("unlock", id)
		# Present flags via companion free methods usually; force if needed.
		if party.has_method("set_present"):
			for id in [&"dorothy", &"scarecrow", &"lion", &"tinman"]:
				party.call("set_present", id, true)
		if party.has_method("face_all_forward"):
			party.call_deferred("face_all_forward", 0.0)

func _spawn_court_guards() -> void:
	# Stage 1 (Outer Winkie Road z=+34): Only 2 Vanguard guards greet you down the road (zero instant swarm!)
	var vanguard_marshal: CharacterBody3D = PUPPET_SCENE.instantiate()
	vanguard_marshal.name = "LollipopGuildMarshal_1"
	vanguard_marshal.tint = Color(0.62, 0.12, 0.16)
	vanguard_marshal.armored = true
	vanguard_marshal.health = 55
	vanguard_marshal.scale = Vector3(1.28, 1.28, 1.28)
	vanguard_marshal.notice_range = 18.0
	vanguard_marshal.hunt_range = 24.0
	vanguard_marshal.set_meta("wave", "winkie")
	add_child(vanguard_marshal)
	if vanguard_marshal.has_method("set_play_bounds"):
		vanguard_marshal.set_play_bounds(PLAY_BOUND_X, PLAY_BOUND_Z)
	vanguard_marshal.global_position = Vector3(-3.2, 0.08, 34.0)

	var vanguard_guard: CharacterBody3D = PUPPET_SCENE.instantiate()
	vanguard_guard.name = "WinkieVanguard_1"
	vanguard_guard.tint = Color(0.35, 0.32, 0.38)
	vanguard_guard.notice_range = 18.0
	vanguard_guard.hunt_range = 24.0
	vanguard_guard.set_meta("wave", "winkie")
	add_child(vanguard_guard)
	if vanguard_guard.has_method("set_play_bounds"):
		vanguard_guard.set_play_bounds(PLAY_BOUND_X, PLAY_BOUND_Z)
	vanguard_guard.global_position = Vector3(3.2, 0.08, 34.0)

func _spawn_wave2_sky_stalkers() -> void:
	if _wave2_spawned:
		return
	_wave2_spawned = true
	if hud and hud.has_method("show_toast"):
		hud.call("show_toast", "✦ COURTYARD SIEGE — Winged Monkeys & Guild Marshal!", 3.0)
	# Stage 2 (Inner Courtyard z=+6..-4): 1 Senior Guild Marshal + 2 Swooping Winged Monkeys!
	var mar2: CharacterBody3D = PUPPET_SCENE.instantiate()
	mar2.name = "LollipopGuildMarshal_2"
	mar2.tint = Color(0.66, 0.10, 0.18)
	mar2.armored = true
	mar2.health = 60
	mar2.scale = Vector3(1.30, 1.30, 1.30)
	mar2.set_meta("wave", "winkie")
	add_child(mar2)
	if mar2.has_method("set_play_bounds"):
		mar2.set_play_bounds(PLAY_BOUND_X, PLAY_BOUND_Z)
	mar2.global_position = Vector3(0.0, 0.08, 6.0)

	var monkey_anchors := [Vector3(-8.0, 0.0, 2.0), Vector3(8.0, 0.0, 2.0)]
	for mk_i in monkey_anchors.size():
		var wm := CharacterBody3D.new()
		wm.name = "WingedMonkey_%d" % (mk_i + 1)
		wm.set_script(WINGED_MONKEY_SCRIPT)
		wm.set_meta("wave", "winkie")
		add_child(wm)
		if wm.has_method("set_play_bounds"):
			wm.call("set_play_bounds", PLAY_BOUND_X, PLAY_BOUND_Z)
		if wm.has_method("setup_patrol"):
			wm.call("setup_patrol", monkey_anchors[mk_i], 8.5 + float(mk_i) * 1.5, 2.6 + float(mk_i) * 0.45)

func _spawn_west() -> void:
	west = CharacterBody3D.new()
	west.name = "WitchOfTheWest"
	west.set_script(preload("res://regions/winkie/west_witch_boss.gd"))
	west.collision_layer = 4
	west.collision_mask = 1
	add_child(west)
	west.global_position = Vector3(0, 0.08, -10)
	WorldKit.build_west_witch_visual(west)
	var badge := WorldKit.make_world_badge(west, Vector3(0, 2.72, 0), "✦  WITCH OF THE WEST", Color(0.98, 0.44, 0.38), 14.0)
	badge.name = "WestLabel"
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.45
	cap.height = 2.0
	col.shape = cap
	col.position = Vector3(0, 1.1, 0)
	west.add_child(col)
	if west.has_method("setup"):
		west.call("setup", self)
	# Keep Witch visible high over the inner sanctum (-16) but dormant until outer waves clear!
	west.global_position = Vector3(0, 3.2, -16)

func _spawn_cistern() -> void:
	cistern = Node3D.new()
	cistern.name = "Cistern"
	add_child(cistern)
	cistern.global_position = Vector3(-12, 0, 4)
	WorldKit.build_water_cistern(cistern)
	bucket = Area3D.new()
	bucket.name = "WaterBucket"
	bucket.collision_layer = 0
	bucket.collision_mask = 2
	bucket.monitoring = true
	var bcol := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 2.8
	bcol.shape = sph
	bucket.add_child(bcol)
	cistern.add_child(bucket)
	bucket.position = Vector3(0, 0.5, 0)

func on_enemy_down(who: Node) -> void:
	if who == null:
		return
	if who.is_in_group("boss"):
		return
	var wave := str(who.get_meta("wave")) if who.has_meta("wave") else ""
	if wave == "winkie" and beat == Beat.CLEAR_COURT:
		court_kills += 1
		hud.set_objective("Advance north & defeat the Witch's vanguard (%d/%d)" % [court_kills, court_need])
		if not _wave2_spawned and _count_winkie() <= 0:
			_spawn_wave2_sky_stalkers()
		elif court_kills >= court_need or (_wave2_spawned and _count_winkie() <= 0):
			_set_beat(Beat.FACE_WEST)

func _count_winkie() -> int:
	var n := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		if e == null or not is_instance_valid(e):
			continue
		if e.is_in_group("enemies_dead") or e.is_in_group("boss"):
			continue
		var hp = e.get("health")
		if hp != null and int(hp) <= 0:
			continue
		if e.has_meta("wave") and str(e.get_meta("wave")) == "winkie":
			n += 1
	return n

func on_west_damaged(hp_left: int, grounded: bool) -> void:
	west_hp = hp_left
	west_grounded = grounded
	if melt_done:
		return
	if beat < Beat.FACE_WEST:
		_set_beat(Beat.FACE_WEST)
	if grounded or hp_left <= 55:
		west_grounded = true
		_set_beat(Beat.WATER_READY)
		if not has_water:
			hud.set_objective("WATER BEAT: Cistern west of court (glowing blue) — E draw water, then E on the Witch.")
			hud.set_prompt("She is down — GET WATER from the ruptured cistern (compass → Cistern)")
			_pulse_cistern()
		else:
			hud.set_objective("WATER BEAT: You hold water — walk to the Witch and press E to douse her.")
			hud.set_prompt("E on the grounded Witch — melt her (Baum)")
	else:
		hud.set_objective("Witch of the West — Tin axe (F) breaks smoke. HP %d · then water melts her" % hp_left)
		hud.set_prompt("F kits chip her · axe helps · she cannot die by force alone — water finishes")

func _pulse_cistern() -> void:
	if cistern == null:
		return
	for c in cistern.get_children():
		if c is MeshInstance3D and c.material_override is StandardMaterial3D:
			var m: StandardMaterial3D = c.material_override
			if m.emission_enabled:
				m.emission_energy_multiplier = 1.6

func _take_water() -> void:
	has_water = true
	if bucket:
		bucket.monitoring = false
	hud.set_prompt("Cistern water in hand — walk to the Witch and E to douse her.")
	hud.set_objective("Douse the Witch with cistern water (E) — this is how you defeat her.")
	_set_beat(Beat.WATER_READY)
	var d := get_node_or_null("/root/DialogueUI")
	if d and d.has_method("say"):
		d.say("Narrator", "Water from the cistern — her undoing. Press E on the Witch while she is grounded.", true, 4.0)

func _melt_west() -> void:
	if melt_done or west == null:
		return
	# Accept douse if grounded OR already water-ready (player may have water first).
	if not west_grounded and west_hp > 55:
		hud.set_prompt("Not yet — weaken her with F (axe helps), then douse.")
		return
	melt_done = true
	_set_beat(Beat.MELTING)
	hud.set_prompt("\"You cursed — wretched — girl…!\" — she melts.")
	var actor := _lead()
	var fx := get_node_or_null("/root/CombatFx")
	if fx and fx.has_method("water_splash_and_melt") and actor:
		fx.call("water_splash_and_melt", self, actor.global_position, west.global_position)
	if west.has_method("begin_melt"):
		west.call("begin_melt")
	else:
		west.queue_free()
	await get_tree().create_timer(2.4).timeout
	_set_beat(Beat.ROAD_OPEN)

func _go_emerald(msg: String) -> void:
	var lt := get_node_or_null("/root/LevelTransition")
	if lt and lt.has_method("go_to"):
		lt.go_to(EMERALD_SCENE, msg, "Emerald City · the Wizard's tower")
	else:
		get_tree().change_scene_to_file(EMERALD_SCENE)

func _set_beat(next: Beat) -> void:
	beat = next
	match beat:
		Beat.ENTER:
			hud.set_objective("Winkie Country — the West castle looms. Party is with you.")
			hud.set_prompt("Dark iron and ember. F9 → Emerald City (playtest)")
		Beat.CLEAR_COURT:
			hud.set_objective("Winkie court — clear the guards. %d/%d" % [court_kills, court_need])
			hud.set_prompt("F kits · Tab Lead · guards march from the walls")
		Beat.FACE_WEST:
			hud.set_objective("Witch of the West — Tin axe (F) breaks smoke armor. HP %d" % west_hp)
			hud.set_prompt("Weaken her with F · then cistern WATER (E) melts her — not F alone")
			if west and west.has_method("begin_fight"):
				west.call("begin_fight")
			_pulse_cistern()
		Beat.WATER_READY:
			if has_water:
				hud.set_objective("Douse the Witch (E) — water is her undoing.")
				hud.set_prompt("E on the Witch while she is down")
			else:
				hud.set_objective("Draw cistern water (E) west of the court — then E on the Witch.")
				hud.set_prompt("Compass → Cistern · glowing blue WATER")
			_pulse_cistern()
		Beat.MELTING:
			hud.set_objective("The West melts…")
		Beat.ROAD_OPEN:
			hud.set_objective("FINAL STEP (L3): Follow the Yellow Brick Road NORTH through the open gate — E on the green pad → Emerald City.")
			hud.set_prompt("End-gate: YBR north · open arch · E on green pad · F9 Emerald")
			var lt := get_node_or_null("/root/LevelTransition")
			if lt and lt.has_method("play_exit"):
				lt.play_exit("The West melts — the hourglass turns…")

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
	compass.add_theme_color_override("font_color", Color(0.85, 0.7, 0.55))

func _update_compass() -> void:
	if compass == null:
		return
	var actor := _lead()
	if actor == null:
		compass.text = ""
		return
	var target := Vector3.ZERO
	var label := ""
	match beat:
		Beat.CLEAR_COURT:
			label = "Winkie guard"
			target = _nearest_enemy(actor)
		Beat.FACE_WEST, Beat.WATER_READY, Beat.MELTING:
			if west and is_instance_valid(west) and not melt_done:
				target = west.global_position
				label = "West"
			if beat == Beat.WATER_READY and not has_water:
				target = cistern.global_position if cistern else target
				label = "Cistern water"
		Beat.ROAD_OPEN:
			target = gate_pos
			label = "YBR → Emerald"
	if label == "" or target == Vector3.ZERO:
		compass.text = "F8 force water · F9 Emerald City"
		return
	var to := target - actor.global_position
	to.y = 0.0
	var dist := to.length()
	compass.text = "%s  ·  %.0fm   ·  F9 Emerald" % [label, dist]

func _nearest_enemy(from: Node3D) -> Vector3:
	var best := Vector3.ZERO
	var best_d := 1e9
	for n in get_tree().get_nodes_in_group("enemies"):
		if n == null or not is_instance_valid(n) or n.is_in_group("boss"):
			continue
		if n.is_in_group("enemies_dead"):
			continue
		var d: float = from.global_position.distance_to((n as Node3D).global_position)
		if d < best_d:
			best_d = d
			best = (n as Node3D).global_position
	return best

func _update_prompt() -> void:
	if beat == Beat.ROAD_OPEN and _near_gate:
		hud.set_prompt("E  —  Follow the Yellow Brick Road to the Emerald City")
	elif _near_bucket and not has_water and beat >= Beat.FACE_WEST:
		hud.set_prompt("E  —  Draw water from the ruptured cistern")
	elif _near_west and has_water and (west_grounded or west_hp <= 55):
		hud.set_prompt("E  —  Douse the Witch of the West (WATER melt)")
	else:
		var w := get_node_or_null("/root/Whimsy")
		if w and w.has_method("prompt_if_near"):
			var p: String = str(w.call("prompt_if_near"))
			if p != "":
				hud.set_prompt(p)

func _add_west_whimsy() -> void:
	var w := get_node_or_null("/root/Whimsy")
	if w == null or not w.has_method("setup") or hud == null:
		return
	# Off the YBR centerline — ember-toned side fun.
	w.call("setup", self, hud, [
		{"pos": Vector3(10, 0, 12), "kind": "bounce", "name": "Ember toadstool"},
		{"pos": Vector3(-11, 0, 8), "kind": "giggle", "name": "Cinder giggle"},
		{"pos": Vector3(9, 0, -8), "kind": "chime", "name": "Iron chime"},
		{"pos": Vector3(-10, 0, -18), "kind": "dance", "name": "Winkie dance ring"},
		{"pos": Vector3(8, 0, -44), "kind": "giggle", "name": "Gate giggle"},
		{"pos": Vector3(-8, 0, -28), "kind": "chime", "name": "Arch chime"},
	], "winkie")
	# Phase P9.3: Winkie Slave-Shackle Pylons, Velvet Sanctum of the Winged Cap & Destructibles!
	OzEncounters.spawn_monument(self, Vector3(-18.0, 0.0, 14.0), "rusted_chain", "West Shackle Pylon", "winkie_bell_shackles", Color(0.95, 0.56, 0.28), 20)
	OzEncounters.spawn_monument(self, Vector3(18.0, 0.0, 14.0), "rusted_chain", "East Shackle Pylon", "winkie_bell_shackles", Color(0.95, 0.56, 0.28), 20)
	OzEncounters.spawn_velvet_sanctum(self, Vector3(24.0, 0.0, -12.0), "sanctum_winkie", "charm_winged_cap", "Sanctum of the Winged Cap")
	for up in [Vector3(-14.0, 0, 22), Vector3(14.0, 0, 22), Vector3(-15.0, 0, -20), Vector3(15.0, 0, -20)]:
		WorldKit.spawn_destructible_urn(self, up)
