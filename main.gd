extends Node2D

const W := 960.0
const H := 540.0
const FLOOR := 444.0
const GRAVITY := 1450.0
const REWARDS := [
	{"name":"Keen Edge", "desc":"Attack damage +1", "kind":"damage", "color":Color("#f06b83")},
	{"name":"Fleet Step", "desc":"Move speed +35", "kind":"speed", "color":Color("#5dd8c4")},
	{"name":"Long Reach", "desc":"Melee range +24", "kind":"range", "color":Color("#ffc66d")},
	{"name":"Kindled Heart", "desc":"Max health +1 and heal 1", "kind":"heart", "color":Color("#ff7f9d")},
	{"name":"Echo Bolt", "desc":"Special cooldown -0.35s", "kind":"cooldown", "color":Color("#8da9ff")},
	{"name":"Heavy Hands", "desc":"Knockback +70%", "kind":"knockback", "color":Color("#d69aff")},
	{"name":"Soul Siphon", "desc":"Kills restore +0.04 health", "kind":"siphon", "color":Color("#72e8df")},
	{"name":"Wide Arc", "desc":"Melee arc grows wider", "kind":"wide", "color":Color("#ffb56d")}
]

var player := Vector2(185, FLOOR - 28)
var velocity := Vector2.ZERO
var facing := 1.0
var hp := 5.0
var max_hp := 5.0
var room := 1
var room_time := 0.0
var enemy_list: Array[Dictionary] = []
var bolts: Array[Dictionary] = []
var doors: Array[Dictionary] = []
var current_rewards: Array[Dictionary] = []
var damage := 1.0
var move_speed := 340.0
var attack_range := 76.0
var knockback_mult := 1.0
var kill_heal := 0.12
var special_cooldown := 1.8
var wide_arc := 0.0
var attack_clock := 0.0
var attack_anim := 0.0
var dash_clock := 0.0
var dash_lock := 0.0
var special_clock := 0.0
var hurt_clock := 0.0
var invuln_clock := 0.0
var room_banner := 0.0
var walk_phase := 0.0
var slash_hits: Array[Dictionary] = []
var dead := false
var wins := 0
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.randomize()
	start_room()

func _process(delta: float) -> void:
	if dead:
		queue_redraw()
		return
	room_time += delta
	walk_phase += delta * 12.0
	for i in range(slash_hits.size() - 1, -1, -1):
		slash_hits[i].age += delta
		if slash_hits[i].age >= 0.28:
			slash_hits.remove_at(i)
	attack_clock = maxf(0.0, attack_clock - delta)
	attack_anim = maxf(0.0, attack_anim - delta)
	dash_clock = maxf(0.0, dash_clock - delta)
	dash_lock = maxf(0.0, dash_lock - delta)
	special_clock = maxf(0.0, special_clock - delta)
	hurt_clock = maxf(0.0, hurt_clock - delta)
	invuln_clock = maxf(0.0, invuln_clock - delta)
	room_banner = maxf(0.0, room_banner - delta)
	if doors.is_empty():
		move_player(delta)
		if Input.is_action_just_pressed("attack") and attack_clock <= 0.0:
			attack()
		if Input.is_action_just_pressed("special") and special_clock <= 0.0:
			fire_bolt()
		update_enemies(delta)
		update_bolts(delta)
	else:
		velocity = Vector2.ZERO
		if Input.is_action_just_pressed("choice_1"):
			select_door(0)
		elif Input.is_action_just_pressed("choice_2"):
			select_door(1)
		elif Input.is_action_just_pressed("choice_3"):
			select_door(2)
	queue_redraw()

func move_player(delta: float) -> void:
	var axis := Input.get_axis("left", "right")
	if axis != 0.0:
		facing = signf(axis)
	if Input.is_action_just_pressed("jump") and player.y >= FLOOR - 29.0:
		velocity.y = -565.0
	if Input.is_action_just_pressed("dash") and dash_lock <= 0.0:
		dash_clock = 0.16
		dash_lock = 0.68
		invuln_clock = maxf(invuln_clock, 0.2)
	if dash_clock > 0.0:
		velocity.x = facing * 800.0
	else:
		velocity.x = move_toward(velocity.x, axis * move_speed, 2100.0 * delta)
		velocity.y += GRAVITY * delta
	player += velocity * delta
	if player.y > FLOOR - 28.0:
		player.y = FLOOR - 28.0
		velocity.y = 0.0
	player.x = clampf(player.x, 56.0, W - 56.0)

func attack() -> void:
	attack_clock = 0.28
	attack_anim = 0.19
	for i in range(enemy_list.size() - 1, -1, -1):
		var e: Dictionary = enemy_list[i]
		if enemy_inside_swing(e):
			e.hp -= damage
			e.vel.x = facing * (250.0 + 110.0 * knockback_mult)
			e.vel.y = -95.0
			e.flash = 0.12
			slash_hits.append({"pos":e.pos, "age":0.0, "dir":facing})
			if e.hp <= 0.0:
				kill_enemy(i)
			else:
				enemy_list[i] = e

func enemy_inside_swing(enemy: Dictionary) -> bool:
	# Match the full crescent drawn by draw_player(), with padding for the enemy body.
	var swing_origin := player + Vector2(0.0, -8.0)
	var offset: Vector2 = enemy.pos - swing_origin
	var radius := offset.length()
	var body_radius: float = maxf(enemy.size.x, enemy.size.y) * 0.5
	var inner_edge := 10.0
	var outer_edge := attack_range
	if radius + body_radius < inner_edge or radius - body_radius > outer_edge:
		return false
	var forward_angle := 0.0 if facing > 0.0 else PI
	var half_arc := 1.12 + wide_arc * 0.1
	var body_padding := asin(clampf(body_radius / maxf(radius, body_radius), 0.0, 1.0))
	var angle_difference := absf(wrapf(offset.angle() - forward_angle, -PI, PI))
	return angle_difference <= half_arc + body_padding

func fire_bolt() -> void:
	special_clock = special_cooldown
	bolts.append({"pos":player + Vector2(facing * 30.0, -2.0), "vel":Vector2(facing * 630.0, 0), "life":1.2, "damage":damage + 1.0})

func update_enemies(delta: float) -> void:
	for i in range(enemy_list.size() - 1, -1, -1):
		var e: Dictionary = enemy_list[i]
		e.flash = maxf(0.0, e.flash - delta)
		e.attack_clock -= delta
		var dx: float = player.x - e.pos.x
		if e.kind == "boss":
			if absf(dx) > 105.0:
				e.vel.x = signf(dx) * e.speed
			else:
				e.vel.x = move_toward(e.vel.x, 0.0, 1700.0 * delta)
			if e.attack_clock <= 0.0 and absf(dx) < 165.0 and absf(player.y - e.pos.y) < 100.0:
				e.attack_clock = 1.05
				damage_player(1.0)
		elif e.kind == "flyer":
			e.vel.x = signf(dx) * e.speed
			e.pos.y = 330.0 + sin(room_time * 4.0 + e.phase) * 26.0
			if e.attack_clock <= 0.0 and absf(dx) < 55.0:
				e.attack_clock = 1.0
				damage_player(1.0)
		else:
			if absf(dx) > 45.0:
				e.vel.x = signf(dx) * e.speed
			else:
				e.vel.x = move_toward(e.vel.x, 0.0, 1100.0 * delta)
			if e.attack_clock <= 0.0 and absf(dx) < 56.0 and absf(player.y - e.pos.y) < 70.0:
				e.attack_clock = 1.05
				damage_player(1.0)
		if e.kind != "flyer":
			e.vel.y += GRAVITY * delta
			e.pos += e.vel * delta
			if e.pos.y > FLOOR - e.size.y * 0.5:
				e.pos.y = FLOOR - e.size.y * 0.5
				e.vel.y = 0.0
		else:
			e.pos.x += e.vel.x * delta
		if e.pos.x < 35.0 or e.pos.x > W - 35.0:
			e.pos.x = clampf(e.pos.x, 35.0, W - 35.0)
			e.vel.x *= -0.5
		enemy_list[i] = e
	if enemy_list.is_empty():
		make_doors()

func update_bolts(delta: float) -> void:
	for i in range(bolts.size() - 1, -1, -1):
		var b: Dictionary = bolts[i]
		b.pos += b.vel * delta
		b.life -= delta
		var hit := -1
		for j in range(enemy_list.size()):
			var e: Dictionary = enemy_list[j]
			if b.pos.distance_to(e.pos) < maxf(e.size.x, e.size.y) * 0.6 + 8.0:
				hit = j
				break
		if hit >= 0:
			var e: Dictionary = enemy_list[hit]
			e.hp -= b.damage
			e.vel.x = signf(b.vel.x) * (200.0 + 100.0 * knockback_mult)
			e.flash = 0.12
			slash_hits.append({"pos":e.pos, "age":0.0, "dir":signf(b.vel.x)})
			if e.hp <= 0.0:
				kill_enemy(hit)
			else:
				enemy_list[hit] = e
			bolts.remove_at(i)
		elif b.life <= 0.0 or b.pos.x < -30.0 or b.pos.x > W + 30.0:
			bolts.remove_at(i)
		else:
			bolts[i] = b

func damage_player(amount: float) -> void:
	if invuln_clock > 0.0 or dead:
		return
	hp -= amount
	invuln_clock = 0.72
	hurt_clock = 0.24
	if hp <= 0.0:
		hp = 0.0
		dead = true

func kill_enemy(index: int) -> void:
	var e: Dictionary = enemy_list[index]
	if e.kind == "boss":
		wins += 1
	else:
		hp = minf(max_hp, hp + kill_heal)
	enemy_list.remove_at(index)

func start_room() -> void:
	room_time = 0.0
	room_banner = 1.8
	doors.clear()
	bolts.clear()
	slash_hits.clear()
	enemy_list.clear()
	player = Vector2(150.0, FLOOR - 28.0)
	velocity = Vector2.ZERO
	if room % 5 == 0:
		spawn_enemy("boss", W - 190.0)
	else:
		var count := mini(2 + int(ceil(float(room) * 0.72)), 8)
		for i in range(count):
			var kind := "grunt"
			if room >= 2 and rng.randf() < 0.24:
				kind = "flyer"
			elif room >= 3 and rng.randf() < 0.25:
				kind = "runner"
			spawn_enemy(kind, 500.0 + float(i % 4) * 86.0 + float(i / 4) * 55.0)

func spawn_enemy(kind: String, x: float) -> void:
	var boss := kind == "boss"
	var size := Vector2(78, 90) if boss else (Vector2(42, 42) if kind == "flyer" else Vector2(36, 50))
	var hp_value: float = 26.0 + float(room) * 2.0 if boss else (2.0 + floor(float(room - 1) / 4.0))
	var speed := 125.0 + minf(float(room) * 2.0, 50.0) if boss else (190.0 if kind == "runner" else 95.0)
	enemy_list.append({"kind":kind, "pos":Vector2(x, 330.0 if kind == "flyer" else FLOOR - size.y * 0.5), "vel":Vector2.ZERO, "hp":hp_value, "max_hp":hp_value, "speed":speed, "size":size, "attack_clock":0.5 + rng.randf() * 0.9, "flash":0.0, "phase":rng.randf() * TAU})

func make_doors() -> void:
	if not doors.is_empty():
		return
	var count := rng.randi_range(1, 3)
	var pool: Array = REWARDS.duplicate()
	pool.shuffle()
	current_rewards.clear()
	for i in range(count):
		current_rewards.append(pool[i])
	var spacing := 210.0
	var start_x := W * 0.5 - spacing * float(count - 1) * 0.5
	for i in range(count):
		doors.append({"x":start_x + spacing * i, "reward":current_rewards[i]})

func select_door(index: int) -> void:
	if index >= doors.size():
		return
	var reward: Dictionary = doors[index].reward
	match reward.kind:
		"damage": damage += 1.0
		"speed": move_speed += 35.0
		"range": attack_range += 24.0
		"heart":
			max_hp += 1.0
			hp = minf(max_hp, hp + 1.0)
		"cooldown": special_cooldown = maxf(0.55, special_cooldown - 0.35)
		"knockback": knockback_mult += 0.7
		"siphon": kill_heal += 0.04
		"wide": wide_arc += 0.55
	room += 1
	start_room()

func _unhandled_input(event: InputEvent) -> void:
	if dead and event.is_action_pressed("restart"):
		restart_run()

func restart_run() -> void:
	room = 1
	hp = 5.0
	max_hp = 5.0
	damage = 1.0
	move_speed = 340.0
	attack_range = 76.0
	knockback_mult = 1.0
	kill_heal = 0.12
	special_cooldown = 1.8
	wide_arc = 0.0
	wins = 0
	dead = false
	start_room()

func _draw() -> void:
	draw_background()
	draw_room()
	draw_enemies()
	draw_bolts()
	draw_player()
	draw_hud()
	if not doors.is_empty():
		draw_doors()
	if room_banner > 0.0:
		draw_room_banner()
	if dead:
		draw_death()

func draw_background() -> void:
	draw_rect(Rect2(0, 0, W, H), Color("#0b1020"))
	for i in range(11):
		var x := float(i) * 96.0
		draw_rect(Rect2(x, 60, 1, 384), Color(0.25, 0.34, 0.5, 0.12))
		draw_line(Vector2(x, 60), Vector2(x + 42, 0), Color(0.3, 0.38, 0.55, 0.07), 1.0)
	for i in range(16):
		var x := float((i * 173 + 81) % 940) + 10.0
		var y := float((i * 91 + 42) % 330) + 24.0
		draw_circle(Vector2(x, y), 1.5 if i % 3 == 0 else 1.0, Color(0.63, 0.72, 0.94, 0.3))
	draw_rect(Rect2(0, FLOOR, W, H - FLOOR), Color("#151b2b"))
	draw_rect(Rect2(0, FLOOR, W, 4), Color("#37435f"))
	for i in range(24):
		var x := float(i) * 44.0 + 4.0
		draw_line(Vector2(x, FLOOR + 25), Vector2(x + 23, FLOOR + 25), Color(0.44, 0.53, 0.72, 0.11), 1.0)

func draw_room() -> void:
	var boss_room := room % 5 == 0
	draw_string(ThemeDB.fallback_font, Vector2(34, 42), "HOLLOW HALLS", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#b7c4df"))
	draw_string(ThemeDB.fallback_font, Vector2(W - 34, 42), "BOSS ROOM" if boss_room else "ROOM %02d" % room, HORIZONTAL_ALIGNMENT_RIGHT, -1, 15, Color("#ffd18b") if boss_room else Color("#97a5c1"))

func draw_player() -> void:
	if invuln_clock > 0.0 and int(invuln_clock * 18.0) % 2 == 0:
		return
	var moving := absf(velocity.x) > 28.0 and player.y >= FLOOR - 29.0
	var phase := sin(walk_phase) if moving else sin(room_time * 2.8) * 0.12
	var bob := absf(sin(walk_phase)) * 2.0 if moving else sin(room_time * 2.8) * 1.2
	var p := player + Vector2(0, -bob)
	var body := Color("#e9edf7") if hurt_clock <= 0.0 else Color("#ff8a9a")
	draw_shadow_ellipse(Vector2(player.x, FLOOR - 2), 23, 7, Color(0, 0, 0, 0.26))
	# Animated feet and a split cloak give the wanderer a readable silhouette.
	var foot_a := phase * 5.0 if moving else 0.0
	var foot_b := -phase * 5.0 if moving else 0.0
	draw_line(p + Vector2(-5, 10), p + Vector2(-7 + foot_a, 20), Color("#aeb8d2"), 5.0)
	draw_line(p + Vector2(5, 10), p + Vector2(7 + foot_b, 20), Color("#aeb8d2"), 5.0)
	draw_line(p + Vector2(-10 + foot_a, 20), p + Vector2(-3 + foot_a, 20), Color("#293147"), 4.0)
	draw_line(p + Vector2(4 + foot_b, 20), p + Vector2(11 + foot_b, 20), Color("#293147"), 4.0)
	draw_colored_polygon(PackedVector2Array([p + Vector2(-11, -2), p + Vector2(-19 - facing * 3, 12), p + Vector2(-15 - facing * 4, 18), p + Vector2(-4, 13), p + Vector2(0, 15), p + Vector2(8, 10), p + Vector2(10, -5)]), Color("#596584"))
	draw_colored_polygon(PackedVector2Array([p + Vector2(-13, 15), p + Vector2(-11, -2), p + Vector2(-8, -14), p + Vector2(0, -18), p + Vector2(8, -14), p + Vector2(12, -2), p + Vector2(13, 15)]), body)
	draw_line(p + Vector2(-9, 4), p + Vector2(9, 4), Color("#aab4ca"), 2.0)
	# Pale mask, dark eye slits, and short horn shapes.
	draw_colored_polygon(PackedVector2Array([p + Vector2(-16, -10), p + Vector2(-13, -24), p + Vector2(-8, -19), p + Vector2(-1, -29), p + Vector2(5, -19), p + Vector2(12, -24), p + Vector2(16, -9), p + Vector2(10, 1), p + Vector2(-10, 1)]), Color("#f5f7fc"))
	draw_line(p + Vector2(-7, -7), p + Vector2(-3, -7), Color("#31384f"), 2.0)
	draw_line(p + Vector2(4, -7), p + Vector2(8, -7), Color("#31384f"), 2.0)
	draw_circle(p + Vector2(facing * 5.0, -7), 1.3, Color("#92dded"))
	draw_circle(p + Vector2(-11, 5), 2.0, Color("#c2cadc"))
	if attack_anim > 0.0:
		var age := 0.19 - attack_anim
		var alpha := clampf(1.0 - age / 0.19, 0.0, 1.0)
		var center := p + Vector2(0.0, -8.0)
		if age < 0.045:
			# Short anticipation flash at the hilt, then the weapon sweeps through.
			draw_circle(p + Vector2(facing * 17, -8), 9.0 * alpha, Color(0.65, 0.84, 1.0, 0.22 * alpha))
			draw_line(p + Vector2(facing * 10, -8), p + Vector2(facing * 34, -20), Color(0.85, 0.93, 1.0, alpha), 3.0)
		else:
			var progress := clampf((age - 0.045) / 0.145, 0.0, 1.0)
			var sweep := -0.9 + progress * 1.8
			var slash_angle := sweep if facing > 0.0 else PI - sweep
			var arc_alpha := alpha * (1.0 if progress < 0.72 else (1.0 - progress) / 0.28)
			var slash_span := 1.25 + wide_arc * 0.2
			draw_slash(center, 8.0, attack_range, slash_angle, slash_span + 0.24, Color(0.35, 0.74, 1.0, arc_alpha * 0.24))
			draw_slash(center, 14.0, attack_range * 0.96, slash_angle, slash_span, Color(0.78, 0.91, 1.0, arc_alpha * 0.78))
			draw_slash(center, 18.0, attack_range * 0.88, slash_angle, slash_span * 0.8, Color(1.0, 1.0, 1.0, arc_alpha * 0.6))
			var tip := center + Vector2(cos(slash_angle) * attack_range, sin(slash_angle) * attack_range)
			draw_line(p + Vector2(facing * 10, -12), tip, Color(0.88, 0.96, 1.0, arc_alpha), 3.0)
	for hit in slash_hits:
		var t: float = hit.age / 0.28
		var origin: Vector2 = hit.pos
		for spark in range(5):
			var angle := float(spark) * TAU / 5.0 + t * 2.0
			var reach := 5.0 + t * 17.0
			var end := origin + Vector2(cos(angle) * reach, sin(angle) * reach)
			draw_line(origin, end, Color(0.75, 0.9, 1.0, 1.0 - t), 2.2 * (1.0 - t * 0.45))

func draw_enemies() -> void:
	for e in enemy_list:
		var p: Vector2 = e.pos
		var s: Vector2 = e.size
		var boss: bool = e.kind == "boss"
		var color := Color("#fff2e7") if e.flash > 0.0 else (Color("#a76ce2") if boss else (Color("#67d8d0") if e.kind == "flyer" else (Color("#e0a45e") if e.kind == "runner" else Color("#e25f78"))))
		draw_shadow_ellipse(Vector2(p.x, FLOOR - 1), s.x * 0.62, 6 if not boss else 10, Color(0, 0, 0, 0.3))
		if e.kind == "flyer":
			var flap := sin(room_time * 9.0 + e.phase) * 11.0
			draw_colored_polygon(PackedVector2Array([p + Vector2(-8, 0), p + Vector2(-s.x * 0.52, -18 - flap), p + Vector2(-s.x * 0.1, -10 - flap * 0.3), p + Vector2(-2, 3)]), color.darkened(0.18))
			draw_colored_polygon(PackedVector2Array([p + Vector2(7, -1), p + Vector2(s.x * 0.52, -20 + flap), p + Vector2(s.x * 0.12, -10 + flap * 0.3), p + Vector2(2, 4)]), color.darkened(0.12))
			draw_colored_polygon(PackedVector2Array([p + Vector2(-s.x * 0.34, -5), p + Vector2(-10, -s.y * 0.38), p + Vector2(10, -s.y * 0.4), p + Vector2(s.x * 0.34, -2), p + Vector2(10, s.y * 0.28), p + Vector2(-10, s.y * 0.3)]), color)
			draw_circle(p + Vector2(0, -2), 4, Color("#b8ffef"))
		else:
			var rect := Rect2(p - s * 0.5, s)
			draw_rect(rect, color)
			if boss:
				draw_colored_polygon(PackedVector2Array([p + Vector2(-s.x * 0.4, -s.y * 0.32), p + Vector2(-s.x * 0.62, -s.y * 0.62), p + Vector2(-s.x * 0.13, -s.y * 0.42)]), Color("#cf9bff"))
				draw_colored_polygon(PackedVector2Array([p + Vector2(s.x * 0.4, -s.y * 0.32), p + Vector2(s.x * 0.62, -s.y * 0.62), p + Vector2(s.x * 0.13, -s.y * 0.42)]), Color("#cf9bff"))
				draw_rect(Rect2(p.x - 24, p.y + 14, 48, 8), Color("#5e477b"))
				draw_line(p + Vector2(-13, -12), p + Vector2(-5, -12), Color("#fff0ff"), 3.0)
				draw_line(p + Vector2(5, -12), p + Vector2(13, -12), Color("#fff0ff"), 3.0)
			else:
				var gait := sin(room_time * (10.0 if e.kind == "runner" else 6.0) + p.x * 0.05)
				draw_colored_polygon(PackedVector2Array([p + Vector2(-s.x * 0.5, -s.y * 0.26), p + Vector2(-s.x * 0.72, -s.y * 0.52), p + Vector2(-s.x * 0.14, -s.y * 0.4)]), color.lightened(0.12))
				draw_colored_polygon(PackedVector2Array([p + Vector2(s.x * 0.5, -s.y * 0.26), p + Vector2(s.x * 0.72, -s.y * 0.5), p + Vector2(s.x * 0.14, -s.y * 0.4)]), color.darkened(0.08))
				draw_line(p + Vector2(-6, 12), p + Vector2(-7 + gait * 3, 23), color.darkened(0.22), 4.0)
				draw_line(p + Vector2(6, 12), p + Vector2(7 - gait * 3, 23), color.darkened(0.22), 4.0)
				draw_rect(Rect2(p.x - 9, p.y - 10, 18, 8), color.lightened(0.12))
		var eye_x := p.x + (8 if p.x < player.x else -8)
		if e.kind != "boss":
			draw_rect(Rect2(eye_x - 3, p.y - 4, 6, 4), Color("#252336"))
			draw_circle(Vector2(eye_x, p.y - 2), 1.5, Color("#fff1bb") if e.kind == "runner" else Color("#ffcf95"))
		if boss or e.hp < e.max_hp:
			var bar_w := s.x + 10.0
			var y := p.y - s.y * 0.5 - 12.0
			draw_rect(Rect2(p.x - bar_w * 0.5, y, bar_w, 4), Color("#151525"))
			draw_rect(Rect2(p.x - bar_w * 0.5, y, bar_w * clampf(e.hp / e.max_hp, 0.0, 1.0), 4), Color("#ff7896"))

func draw_bolts() -> void:
	for b in bolts:
		var p: Vector2 = b.pos
		draw_circle(p, 12, Color(0.44, 0.65, 1.0, 0.18))
		draw_circle(p, 6, Color("#9fc0ff"))
		draw_circle(p, 2.5, Color.WHITE)

func draw_hud() -> void:
	var panel := Rect2(25, 461, 315, 57)
	draw_rect(panel, Color(0.035, 0.05, 0.09, 0.87))
	draw_rect(panel, Color(0.31, 0.39, 0.55, 0.55), false, 1.0)
	for i in range(int(ceil(max_hp))):
		var x := 43.0 + float(i) * 25.0
		var fill := clampf(hp - float(i), 0.0, 1.0)
		var c := Color("#ff6e87") if fill >= 0.99 else Color("#ffb0bc")
		draw_circle(Vector2(x + 5, 483), 8.0, Color("#3b2639"))
		if fill > 0.0:
			draw_circle(Vector2(x + 5, 483), 7.0 * fill, c)
	var soul_label := "SOUL  %d%%" % int(special_clock / special_cooldown * 100.0) if special_clock > 0.0 else "SOUL  READY"
	draw_string(ThemeDB.fallback_font, Vector2(43, 508), soul_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#a9b6d1"))
	draw_string(ThemeDB.fallback_font, Vector2(321, 508), "DASH", HORIZONTAL_ALIGNMENT_RIGHT, -1, 10, Color("#7b8aa7"))
	var stats := "ATK %d   REACH %d" % [int(damage), int(attack_range)]
	draw_string(ThemeDB.fallback_font, Vector2(W - 28, 495), stats, HORIZONTAL_ALIGNMENT_RIGHT, -1, 12, Color("#9daaca"))
	draw_string(ThemeDB.fallback_font, Vector2(W - 28, 513), "BOSSES %d" % wins, HORIZONTAL_ALIGNMENT_RIGHT, -1, 11, Color("#697998"))
	draw_string(ThemeDB.fallback_font, Vector2(W * 0.5, 508), "A / D MOVE     W JUMP     SPACE STRIKE     SHIFT DASH     X SOUL BOLT", HORIZONTAL_ALIGNMENT_CENTER, -1, 10, Color("#7483a0"))

func draw_doors() -> void:
	draw_rect(Rect2(0, 58, W, FLOOR - 58), Color(0.025, 0.035, 0.065, 0.69))
	draw_string(ThemeDB.fallback_font, Vector2(W * 0.5, 98), "THE HALL IS QUIET", HORIZONTAL_ALIGNMENT_CENTER, -1, 23, Color("#e7edfa"))
	draw_string(ThemeDB.fallback_font, Vector2(W * 0.5, 123), "Choose a gate and claim its boon", HORIZONTAL_ALIGNMENT_CENTER, -1, 13, Color("#a1afcb"))
	for i in range(doors.size()):
		var door: Dictionary = doors[i]
		var reward: Dictionary = door.reward
		var x: float = door.x
		var rect := Rect2(x - 82, 163, 164, 198)
		draw_rect(rect, Color("#111a2c"))
		draw_rect(rect, reward.color.darkened(0.05), false, 2.0)
		draw_rect(Rect2(x - 37, 188, 74, 92), Color(0.08, 0.1, 0.17))
		draw_arc(Vector2(x, 241), 38, PI, TAU, 24, reward.color, 3.0)
		draw_circle(Vector2(x, 230), 10, reward.color)
		draw_string(ThemeDB.fallback_font, Vector2(x, 304), reward.name, HORIZONTAL_ALIGNMENT_CENTER, -1, 14, Color("#edf1fa"))
		draw_string(ThemeDB.fallback_font, Vector2(x, 327), reward.desc, HORIZONTAL_ALIGNMENT_CENTER, -1, 11, Color("#abb7d1"))
		draw_string(ThemeDB.fallback_font, Vector2(x, 349), "PRESS %d" % (i + 1), HORIZONTAL_ALIGNMENT_CENTER, -1, 10, reward.color)
	if doors.size() == 1:
		draw_string(ThemeDB.fallback_font, Vector2(W * 0.5, 388), "Sometimes the hall offers one path. Make it count.", HORIZONTAL_ALIGNMENT_CENTER, -1, 12, Color("#8592ad"))

func draw_room_banner() -> void:
	var alpha := clampf(room_banner * 1.2, 0.0, 1.0)
	var title := "WARDEN APPROACHES" if room % 5 == 0 else "ROOM %02d" % room
	draw_rect(Rect2(340, 178, 280, 64), Color(0.035, 0.05, 0.09, 0.72 * alpha))
	draw_string(ThemeDB.fallback_font, Vector2(W * 0.5, 218), title, HORIZONTAL_ALIGNMENT_CENTER, -1, 19, Color(0.88, 0.92, 1.0, alpha))

func draw_death() -> void:
	draw_rect(Rect2(0, 0, W, H), Color(0.025, 0.025, 0.05, 0.8))
	draw_string(ThemeDB.fallback_font, Vector2(W * 0.5, 225), "THE HALL CLAIMS ANOTHER", HORIZONTAL_ALIGNMENT_CENTER, -1, 26, Color("#f0e8f2"))
	draw_string(ThemeDB.fallback_font, Vector2(W * 0.5, 264), "You reached room %d and defeated %d wardens" % [room, wins], HORIZONTAL_ALIGNMENT_CENTER, -1, 15, Color("#a9a4b8"))
	draw_string(ThemeDB.fallback_font, Vector2(W * 0.5, 319), "PRESS R TO RETURN", HORIZONTAL_ALIGNMENT_CENTER, -1, 14, Color("#ff9bb0"))

func draw_shadow_ellipse(center: Vector2, rx: float, ry: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in range(20):
		var a := TAU * float(i) / 20.0
		points.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(points, color)

func draw_slash(center: Vector2, inner_radius: float, outer_radius: float, angle: float, span: float, color: Color) -> void:
	var points := PackedVector2Array()
	var segments := 16
	for i in range(segments + 1):
		var a := angle - span * 0.5 + span * float(i) / float(segments)
		points.append(center + Vector2(cos(a) * outer_radius, sin(a) * outer_radius))
	for i in range(segments, -1, -1):
		var a := angle - span * 0.5 + span * float(i) / float(segments)
		points.append(center + Vector2(cos(a) * inner_radius, sin(a) * inner_radius))
	draw_colored_polygon(points, color)

