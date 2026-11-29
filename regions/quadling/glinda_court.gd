extends Node3D

## Act 5 · Quadling Country — Glinda's court (vault [[Q4 - Glinda & the Road Home]]).
## Book-true: Glinda = Good Witch of the South. Silver Shoes were always the key home.
## FINAL STEP = Road Home pad → heel clicks → hourglass → L6 Kansas homecoming.
## Dorothy does NOT ride the Wizard's balloon (that is his exit in Emerald).

const PLAYER_SCENE := preload("res://actors/dorothy/player.tscn")
const HUD_SCENE := preload("res://ui/play_hud.tscn")
const SCARECROW_SCENE := preload("res://actors/companions/scarecrow.tscn")
const LION_SCENE := preload("res://actors/companions/lion.tscn")
const TINMAN_SCENE := preload("res://actors/companions/tinman.tscn")
const WorldKit := preload("res://systems/world_kit.gd")
const OzEncounters := preload("res://systems/oz_encounters.gd")
const HOMECOMING_SCENE := "res://regions/kansas/homecoming.tscn"

const PLAY_BOUND_X := 42.0
const PLAY_BOUND_Z := 52.0
const YBR_SPAWN := Vector3(0.0, 0.08, 36.0)
const GLINDA_POS := Vector3(0.0, 0.08, -18.0)
const ROAD_HOME_PAD := Vector3(0.0, 0.08, -40.0)

enum Beat {
	APPROACH,
	MEET_GLINDA,
	REVEAL,
	CHOICE,
	HEELS,
	DONE,
}

var hud: CanvasLayer
var player: CharacterBody3D
var scarecrow: CharacterBody3D
var lion: CharacterBody3D
var tinman: CharacterBody3D
var glinda: Node3D
var beat: Beat = Beat.APPROACH
var compass: Label
var _near_glinda: bool = false
var _near_home: bool = false
var _glinda_line: int = 0
var _heel_clicks: int = 0
var _going_home: bool = false
var _splash_cd: float = 0.0
var _glinda_lines: PackedStringArray = PackedStringArray([
	"Glinda: \"Welcome to the South, Dorothy. I am Glinda — and your journey down the Yellow Brick Road has been watched with admiration.\"",
	"Dorothy: \"Oh, Glinda! The Wizard's balloon drifted away without me. Can you help me get back home to Kansas?\"",
	"Glinda: \"Your Silver Shoes have always held the power to carry you anywhere in the world in three steps — you had it from your very first day in Oz.\"",
	"Dorothy: \"From the very first day?! Why didn't anyone tell me?\"",
	"Scarecrow: \"If they had, Dorothy, I'd still be stuffed on a pole in that cornfield — and I never would have found my wits!\"",
	"Tin Man: \"And I would have rusted solid in the forest without a heart to feel how much I'll miss you.\"",
	"Lion: \"And I'd still be hiding in the brambles, jumping at my own shadow. You gave us our courage, Dorothy.\"",
	"Dorothy: \"Oh, I'm going to miss you all terribly… Glinda, how do I use the shoes?\"",
	"Glinda: \"Step onto the Road Home altar ahead, click your heels three times, and command them to carry you to Aunt Em. Farewell, brave Seeker.\"",
])

func _enter_tree() -> void:
	var p := get_node_or_null("/root/Party")
	if p and p.has_method("reset_party"):
		p.reset_party()

func _ready() -> void:
	_build_world()
	_spawn_party()
	_spawn_glinda()
	_add_glinda_whimsy()
	_ensure_compass()
	if hud and hud.has_method("set_kansas_mode"):
		hud.set_kansas_mode(false)
	_set_beat(Beat.APPROACH)
	var lt := get_node_or_null("/root/LevelTransition")
	if lt and lt.has_method("on_level_start"):
		lt.on_level_start("Quadling Country · Glinda's court")

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F9:
			_go_homecoming("The shoes know the way — Kansas…")
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F8:
			_glinda_line = _glinda_lines.size()
			_heel_clicks = 0
			_set_beat(Beat.CHOICE)
			get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if player == null or _going_home:
		return
	_update_compass()
	var actor := _lead()
	if actor == null:
		return
	# Splishy-splashy water droplets & ripple rings whenever wading through the reflecting pools!
	_splash_cd = maxf(_splash_cd - delta, 0.0)
	var ap := actor.global_position
	var in_pool := absf(ap.x) >= 8.2 and absf(ap.x) <= 14.8 and ap.z >= -4.8 and ap.z <= 28.8
	if in_pool and actor.velocity.length() > 0.6 and _splash_cd <= 0.0:
		_splash_cd = 0.24
		if CombatFx and CombatFx.has_method("water_splash"):
			CombatFx.water_splash(self, ap)
	if beat == Beat.APPROACH and actor.global_position.distance_to(GLINDA_POS) < 10.0:
		_set_beat(Beat.MEET_GLINDA)
	# Pad is live from REVEAL onward (don't require a second Glinda click).
	var pad_live: bool = beat == Beat.REVEAL or beat == Beat.CHOICE or beat == Beat.HEELS
	_near_glinda = beat == Beat.MEET_GLINDA and (actor.global_position.distance_to(GLINDA_POS) < 5.5 or _glinda_line > 0)
	_near_home = pad_live and actor.global_position.distance_to(ROAD_HOME_PAD) < 5.5
	# Seamless auto-trigger Glinda's dialogue upon approaching her pavilion (consistent with Munchkinland Locasta!)
	if beat == Beat.MEET_GLINDA and _near_glinda and _glinda_line == 0 and DisplayServer.get_name() not in ["headless", "Dummy"]:
		_advance_glinda()
		return
	# Auto-open CHOICE when player reaches the pad during REVEAL.
	if beat == Beat.REVEAL and _near_home:
		_set_beat(Beat.CHOICE)
		var p_home := get_node_or_null("/root/Party")
		if p_home and p_home.has_method("set_leader"):
			p_home.call("set_leader", &"dorothy")
		if player and player.has_method("select_armament_by_name"):
			player.call("select_armament_by_name", "Silver Heel-Click")
	if Input.is_action_just_pressed("interact"):
		if _near_glinda and beat == Beat.MEET_GLINDA:
			_advance_glinda()
		elif beat == Beat.REVEAL and _near_glinda:
			_set_beat(Beat.CHOICE)
		elif _near_home and beat in [Beat.CHOICE, Beat.HEELS]:
			if player and player.has_method("select_armament_by_name"):
				player.call("select_armament_by_name", "Silver Heel-Click")
			hud.set_prompt("Select Silver Heel-Click [Z/X] and press [C] 3 times to click your heels!")
		else:
			var w := get_node_or_null("/root/Whimsy")
			if w and w.has_method("try_collect"):
				w.call("try_collect", actor)
	_update_prompt()

## Triggered directly when Dorothy presses [C] with Silver Heel-Click equipped!
func on_dorothy_heel_click(actor: Node3D) -> void:
	if _going_home:
		return
	var pad_live: bool = beat in [Beat.REVEAL, Beat.CHOICE, Beat.HEELS]
	if pad_live and actor and actor.global_position.distance_to(ROAD_HOME_PAD) < 6.2:
		if beat != Beat.HEELS:
			_set_beat(Beat.HEELS)
		_heel_click(actor)

func _heel_click(_actor: Node3D) -> void:
	_heel_clicks += 1
	var d := get_node_or_null("/root/DialogueUI")
	var left: int = 3 - _heel_clicks
	if _heel_clicks == 1:
		if d and d.has_method("say"):
			d.say("Dorothy", "Take me home to Aunt Em!", true, 2.0)
		hud.set_prompt("✦ Heel click 1 of 3 — press [C] again!")
	elif _heel_clicks == 2:
		if d and d.has_method("say"):
			d.say("Dorothy", "There is no place like home — Aunt Em!", true, 1.8)
		hud.set_prompt("✦ Heel click 2 of 3 — press [C] once more!")
	else:
		if d and d.has_method("say"):
			d.say("Narrator", "The Silver Shoes flash thrice in starlight. The Yellow Brick Road becomes the road home.", true, 2.5)
		hud.set_prompt("✦ Heel click 3 of 3 — the Silver Shoes carry you home!")
		_go_homecoming("The Silver Shoes carry her — the hourglass turns toward Kansas…")
		return
	if left > 0:
		hud.set_objective("FINAL STEP: Click your Silver Heels with [C] on the Road Home pad (%d/3)" % _heel_clicks)

func _lead() -> CharacterBody3D:
	var party := get_node_or_null("/root/Party")
	if party and party.has_method("leader_body"):
		var b = party.call("leader_body")
		if b is CharacterBody3D:
			return b
	return player

func _go_homecoming(msg: String) -> void:
	if _going_home:
		return
	_going_home = true
	beat = Beat.DONE
	if hud:
		hud.set_objective("The Road Home opens — Kansas waits.")
		hud.set_prompt(msg)
	var lt := get_node_or_null("/root/LevelTransition")
	if lt and lt.has_method("go_to"):
		lt.go_to(HOMECOMING_SCENE, msg, "Kansas · homecoming")
	else:
		get_tree().change_scene_to_file(HOMECOMING_SCENE)

func _build_world() -> void:
	_add_box(Vector3(0, -0.2, 0), Vector3(90, 0.4, 100), Color(0.55, 0.35, 0.48), "Ground")
	_add_box(Vector3(0, -0.2, -30), Vector3(70, 0.4, 50), Color(0.5, 0.32, 0.45), "GroundS")
	# Flush Yellow Brick Road strips (top y = 0.03m — effortless to step onto from any side!)
	_add_box(Vector3(0, 0.00, 10), Vector3(5.6, 0.06, 55), Color(0.95, 0.82, 0.25), "YellowBrickRoad")
	_add_box(Vector3(0, 0.00, -30), Vector3(5.8, 0.06, 30), Color(0.96, 0.84, 0.28), "YellowBrickRoadS")
	_add_box(ROAD_HOME_PAD + Vector3(0, -0.02, 0), Vector3(7.5, 0.08, 7.5), Color(1.0, 0.75, 0.9), "RoadHomePad")
	WorldKit.build_grand_portal_arch(self, ROAD_HOME_PAD, Color(1.0, 0.72, 0.92), "The Road Home")
	# Tall emissive marker so the pad never reads as “just floor”
	var post := MeshInstance3D.new()
	post.name = "RoadHomeMarker"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.18
	cyl.bottom_radius = 0.22
	cyl.height = 5.5
	post.mesh = cyl
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(1.0, 0.7, 0.9)
	pm.emission_enabled = true
	pm.emission = Color(1.0, 0.55, 0.85)
	pm.emission_energy_multiplier = 1.2
	post.material_override = pm
	add_child(post)
	post.global_position = ROAD_HOME_PAD + Vector3(0, 2.8, 0)
	# Royal Quadling Alabaster Rotunda, Reflecting Pools, Rose Trees, Lanterns & Horizon Hills
	WorldKit.dress_ybr_spine(self, -38.0, 34.0, 2.9)
	WorldKit.dress_glinda_court(self, GLINDA_POS, ROAD_HOME_PAD)
	WorldKit.scatter_swaying_grass(self, Vector3(0, 0, 12), 34.0, 130, 5.2)
	WorldKit.add_horizon_hills(self, PLAY_BOUND_X + 4.0, PLAY_BOUND_Z + 4.0, Color(0.46, 0.28, 0.42))
	WorldKit.make_world_badge(self, ROAD_HOME_PAD + Vector3(0, 3.6, 0), "✦  Road Home — Click Heels ×3 [C]", Color(1.0, 0.80, 0.94), 16.0)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.9, 0.95)
	sun.light_energy = 1.1
	sun.rotation_degrees = Vector3(-50, 20, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var fill := OmniLight3D.new()
	fill.light_color = Color(1.0, 0.7, 0.85)
	fill.light_energy = 3.5
	fill.omni_range = 36.0
	add_child(fill)
	fill.global_position = GLINDA_POS + Vector3(0, 5, 0)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.28, 0.16, 0.28)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.4, 0.55)
	e.ambient_light_energy = 0.9
	WorldKit.apply_aaa_post_processing(e, "glinda")
	env.environment = e
	add_child(env)
	_add_map_border(PLAY_BOUND_X + 4.0, PLAY_BOUND_Z + 4.0)
	# Gleaming Emerald City skyline visible far BEHIND the party on the northern horizon (+Z) — turn around to see where you traveled from!
	WorldKit.add_emerald_skyline(self, Vector3(0.0, 0.0, 145.0))
	var sign_glinda := WorldKit.make_wooden_signpost(Vector3(-3.8, 0.0, 22.0), "GLINDA'S COURT", Color(1.0, 0.65, 0.85), GLINDA_POS)
	add_child(sign_glinda)

func _add_map_border(half_x: float, half_z: float) -> void:
	var h := 3.2
	var thick := 2.0
	var col := Color(0.35, 0.2, 0.35)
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
	if color.r > 0.85 and color.b > 0.7:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 0.55
	mi.material_override = mat
	body.add_child(mi)
	return mi

func _spawn_party() -> void:
	hud = HUD_SCENE.instantiate()
	add_child(hud)
	player = PLAYER_SCENE.instantiate()
	add_child(player)
	player.global_position = YBR_SPAWN
	if player.has_method("empower_shoes"):
		player.empower_shoes(true)
	scarecrow = SCARECROW_SCENE.instantiate()
	add_child(scarecrow)
	scarecrow.global_position = YBR_SPAWN + Vector3(-2.2, 0, 2.5)
	if scarecrow.has_method("free_from_pole"):
		scarecrow.free_from_pole()
	lion = LION_SCENE.instantiate()
	add_child(lion)
	lion.global_position = YBR_SPAWN + Vector3(2.2, 0, 2.8)
	if lion.has_method("calm_and_join"):
		lion.calm_and_join()
	tinman = TINMAN_SCENE.instantiate()
	add_child(tinman)
	tinman.global_position = YBR_SPAWN + Vector3(0, 0, 3.5)
	if tinman.has_method("oil_and_free"):
		tinman.oil_and_free()
	var party := get_node_or_null("/root/Party")
	if party:
		if party.has_method("unlock"):
			for id in [&"scarecrow", &"lion", &"tinman"]:
				party.call("unlock", id)
		if party.has_method("set_present"):
			for id in [&"dorothy", &"scarecrow", &"lion", &"tinman"]:
				party.call("set_present", id, true)
		if party.has_method("face_all_forward"):
			party.call_deferred("face_all_forward", 0.0)

func _spawn_glinda() -> void:
	glinda = CharacterBody3D.new()
	glinda.name = "Glinda"
	add_child(glinda)
	glinda.global_position = Vector3(GLINDA_POS.x, 0.12, GLINDA_POS.z) # feet squarely on top of collidable marble dais!
	glinda.rotation.y = PI # Face +Z squarely toward Dorothy as she approaches!
	WorldKit.build_glinda_visual(glinda)
	WorldKit.make_world_badge(glinda, Vector3(0, 2.75, 0), "✦  Glinda — Good Witch of the South", Color(1.0, 0.82, 0.94), 14.0)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.75, 0.95)
	light.light_energy = 2.8
	light.omni_range = 14.0
	glinda.add_child(light)
	light.position = Vector3(0, 2.5, 0)

func _add_glinda_whimsy() -> void:
	var w := get_node_or_null("/root/Whimsy")
	if w == null or not w.has_method("setup") or hud == null:
		return
	w.call("setup", self, hud, [
		{"pos": Vector3(8, 0, 28), "kind": "bounce", "name": "Rose toadstool"},
		{"pos": Vector3(-9, 0, 18), "kind": "giggle", "name": "South giggle"},
		{"pos": Vector3(10, 0, 0), "kind": "chime", "name": "Crystal chime"},
		{"pos": Vector3(-10, 0, -10), "kind": "dance", "name": "Quadling dance"},
		{"pos": Vector3(8, 0, -32), "kind": "giggle", "name": "Home giggle"},
	], "glinda")
	# Phase P11.3: China Country Alabaster Porcelain Chimes & Rose-Quartz Destructible Urns!
	OzEncounters.spawn_monument(self, Vector3(-16.5, 0.0, 16.0), "chime", "Porcelain Chime I", "glinda_porcelain_chimes", Color(1.0, 0.78, 0.92), 15)
	OzEncounters.spawn_monument(self, Vector3(16.5, 0.0, 8.0), "chime", "Porcelain Chime II", "glinda_porcelain_chimes", Color(1.0, 0.78, 0.92), 15)
	OzEncounters.spawn_monument(self, Vector3(-16.5, 0.0, -14.0), "chime", "Porcelain Chime III", "glinda_porcelain_chimes", Color(1.0, 0.78, 0.92), 15)
	for up in [Vector3(-6.5, 0, 22), Vector3(6.5, 0, 12), Vector3(-6.5, 0, -6), Vector3(6.5, 0, -24)]:
		WorldKit.spawn_destructible_urn(self, up)

func _advance_glinda() -> void:
	var p_cam := get_node_or_null("/root/Party")
	if _glinda_line >= _glinda_lines.size():
		if p_cam and p_cam.has_method("exit_dialogue_shot"):
			p_cam.call("exit_dialogue_shot")
		if p_cam and p_cam.has_method("set_leader"):
			p_cam.call("set_leader", &"dorothy")
		_set_beat(Beat.REVEAL)
		return
	var line: String = _glinda_lines[_glinda_line]
	_glinda_line += 1
	var d := get_node_or_null("/root/DialogueUI")
	if d and d.has_method("say_line"):
		d.say_line(line, true)
	elif hud:
		hud.set_prompt(line)
	if p_cam and p_cam.has_method("enter_dialogue_shot") and glinda and player:
		var sp_node: Node3D = glinda
		var ls_node: Node3D = player
		var rev := false
		if line.begins_with("Dorothy:"):
			sp_node = player; ls_node = glinda; rev = true
		elif line.begins_with("Scarecrow:") and scarecrow:
			sp_node = scarecrow; ls_node = glinda; rev = true
		elif line.begins_with("Tin Man:") and tinman:
			sp_node = tinman; ls_node = glinda; rev = true
		elif line.begins_with("Lion:") and lion:
			sp_node = lion; ls_node = glinda; rev = true
		p_cam.call("enter_dialogue_shot", sp_node, ls_node, rev)
	if _glinda_line >= _glinda_lines.size():
		if p_cam and p_cam.has_method("exit_dialogue_shot"):
			p_cam.call("exit_dialogue_shot")
		if p_cam and p_cam.has_method("set_leader"):
			p_cam.call("set_leader", &"dorothy")
		_set_beat(Beat.REVEAL)

func _set_beat(next: Beat) -> void:
	beat = next
	match beat:
		Beat.APPROACH:
			hud.set_objective("Follow the Yellow Brick Road south to Glinda — Good Witch of the South.")
			hud.set_prompt("YBR south · pink court · F8 skip counsel · F9 → Kansas home")
		Beat.MEET_GLINDA:
			hud.set_objective("Speak with Glinda (E) — she holds the truth of the Shoes.")
			hud.set_prompt("E advances Glinda's counsel")
		Beat.REVEAL:
			hud.set_objective("The Shoes were always home. Follow the YBR south to the Road Home pad & equip Silver Heel-Click [Z/X].")
			hud.set_prompt("YBR south · Road Home pad · [Z/X] Silver Heel-Click → [C] ×3")
			if player and player.has_method("select_armament_by_name"):
				player.call("select_armament_by_name", "Silver Heel-Click")
		Beat.CHOICE:
			hud.set_objective("FINAL STEP: Stand on the Road Home pad — press [C] (Silver Heel-Click) 3 times!")
			hud.set_prompt("[C] Click Silver Heels (0/3) · [Z/X] toggle C ability")
			_heel_clicks = 0
		Beat.HEELS:
			hud.set_objective("FINAL STEP: Click your Silver Heels — press [C] on the pad (%d/3)" % _heel_clicks)
		Beat.DONE:
			hud.set_objective("The shoes carry you home…")
			hud.set_prompt("Hourglass → Kansas homecoming")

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
	compass.add_theme_color_override("font_color", Color(1.0, 0.75, 0.9))

func _update_compass() -> void:
	if compass == null:
		return
	var actor := _lead()
	if actor == null:
		return
	var target := GLINDA_POS
	var label := "Glinda"
	match beat:
		Beat.APPROACH, Beat.MEET_GLINDA:
			target = GLINDA_POS
			label = "Glinda"
		Beat.REVEAL, Beat.CHOICE, Beat.HEELS:
			target = ROAD_HOME_PAD
			label = "YBR → Road Home"
			if beat == Beat.HEELS:
				label = "Heels %d/3" % _heel_clicks
		Beat.DONE:
			compass.text = "→ Kansas homecoming"
			return
	var dist := actor.global_position.distance_to(target)
	compass.text = "%s  ·  %.0fm" % [label, dist]

func _update_prompt() -> void:
	if _near_glinda and beat == Beat.MEET_GLINDA:
		hud.set_prompt("E  —  Speak with Glinda")
	elif _near_home and beat == Beat.CHOICE:
		hud.set_prompt("E  —  FINAL STEP: Click heels (1/3)")
	elif _near_home and beat == Beat.HEELS:
		hud.set_prompt("E  —  Heel click %d/3" % mini(_heel_clicks + 1, 3))
	else:
		var w := get_node_or_null("/root/Whimsy")
		if w and w.has_method("prompt_if_near"):
			var p: String = str(w.call("prompt_if_near"))
			if p != "":
				hud.set_prompt(p)
