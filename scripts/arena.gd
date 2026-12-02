extends Node2D

const Cover := preload("res://scripts/cover.gd")
const Difficulty := preload("res://scripts/difficulty.gd")
const Dynamite := preload("res://scripts/dynamite.gd")
const Mob := preload("res://scripts/mob.gd")
const Pickup := preload("res://scripts/pickup.gd")
const Upgrades := preload("res://scripts/upgrades.gd")
const FULL_HEART := preload("res://Assets/Effect/Heart/Heart full.png")
const EMPTY_HEART := preload("res://Assets/Effect/Heart/Hearth empty.png")
const FULL_DYNAMITE := preload("res://Assets/Weapon/dynamite.png")
const EMPTY_DYNAMITE := preload("res://Assets/Weapon/dynamite empty.png")
const BAR_BACKGROUND := preload("res://Assets/Background/Bar.png")
const HOTEL_BACKGROUND := preload("res://Assets/Background/Hotel.png")
const MENU := "res://scenes/menu.tscn"
const CHARACTER_SELECT := "res://scenes/character_select.tscn"
const BOSS_BACKGROUND := 3
const COMBAT_BACKGROUNDS: Array[int] = [2, 4]
const STAGE_COUNT := 10
const STARTING_LIVES := 3
const TOWN_STAGES: Dictionary[int, Dictionary] = {
	3: { "name": "Bar", "background": BAR_BACKGROUND },
	6: { "name": "Hotel", "background": HOTEL_BACKGROUND },
	9: { "name": "Bar", "background": BAR_BACKGROUND },
}
const COMBAT_WAVES: Dictionary[int, Vector2i] = {
	1: Vector2i(2, 3),
	2: Vector2i(2, 3),
	4: Vector2i(3, 3),
	5: Vector2i(3, 3),
	7: Vector2i(3, 4),
	8: Vector2i(3, 4),
}
const COMBAT_WIDTH := 1950
const TOWN_WIDTH := 1280
const FLOOR_Y := 615
const ROOM_FLOOR_MARGIN := 8
const GOLD_PER_STAGE := 3
const BARREL_GOLD_CHANCE := 20
const PLATFORM_COUNT := 3
const PLATFORM_CRATE_SLOTS := [2]
const WAVE_PROMPT_DURATION := 1.0
const SPAWN_DISTANCE := 435.0
const BOSS_SPAWN_DISTANCE := 710.0
const MOB_SPACING := 110.0
const SPAWN_JITTER := 24.0
const GROUND_SPAWN_GAP := 48.0
const PLATFORM_SPAWN_MARGIN := 36.0
const RANGED_PLATFORM_MIN_DISTANCE := 400.0
const ALL_MOBS := [Mob.Kind.PISTOL, Mob.Kind.KNIFE, Mob.Kind.DYNAMITE, Mob.Kind.CANNON]

@onready var area_label: Label = %AreaTitle
@onready var gold_count: Label = %GoldCount
@onready var wave_banner: Label = %WaveBanner
@onready var health_hearts: HBoxContainer = %HealthHearts
@onready var life_portrait: TextureRect = %LifePortrait
@onready var life_count: Label = %LifeCount
@onready var dynamite_icons: HBoxContainer = %DynamiteIcons
@onready var victory_panel: Panel = %Victory
@onready var game_over_overlay: ColorRect = %GameOver
@onready var upgrade_choice: ColorRect = %UpgradeChoice
@onready var world: Node2D = $World
@onready var player: CharacterBody2D = $World/Player
@onready var camera: Camera2D = $Camera
@onready var stage_background: Node2D = $StageBackground

var stage_number := 1
var difficulty_mode := Difficulty.Mode.EASY
var first_combat_background := -1
var spare_lives := STARTING_LIVES - 1
var gold := 0
var level_width := COMBAT_WIDTH
var pending_mobs: Array[Mob.Kind] = []
var mobs_per_wave := 0
var wave_number := 0
var wave_remaining := 0
var wave_intro_remaining := 0.0
var choosing_upgrade := false
var remaining: int:
	get:
		return pending_mobs.size() + wave_remaining
var finished := false
var gate: CollisionShape2D
var platforms: Array[Rect2] = []


func _ready() -> void:
	difficulty_mode = Difficulty.current(get_tree()) as Difficulty.Mode
	var stage_name: String = Difficulty.NAMES[difficulty_mode]
	var floor_y := FLOOR_Y
	var is_town := stage_number in TOWN_STAGES
	if first_combat_background < 0:
		first_combat_background = randi_range(0, COMBAT_BACKGROUNDS.size() - 1)
	if is_town:
		var room := TOWN_STAGES[stage_number]
		stage_name = room.name
		level_width = TOWN_WIDTH
		var room_bottom: float = $Interface/Commands.offset_top
		floor_y = roundi(room_bottom) - ROOM_FLOOR_MARGIN
		player.position.y = floor_y
		stage_background.build_room(room.background, room_bottom)
	elif stage_number == STAGE_COUNT:
		stage_name = "Boss"
		stage_background.build(BOSS_BACKGROUND, stage_number)
	else:
		var combat_index := stage_number - 1
		for town_stage: int in TOWN_STAGES:
			if stage_number > town_stage:
				combat_index -= 1
		var background_theme := COMBAT_BACKGROUNDS[(first_combat_background + combat_index) % COMBAT_BACKGROUNDS.size()]
		stage_background.build(background_theme, stage_number)
	area_label.text = "Stage %d / %d · %s" % [stage_number, STAGE_COUNT, stage_name]

	_add_terrain(Rect2(0, floor_y, level_width, 45))
	_add_terrain(Rect2(-32, -500, 32, 1220))
	_add_terrain(Rect2(level_width, -500, 32, 1220))
	if not is_town:
		gate = _add_terrain(Rect2(level_width - 55, -500, 22, FLOOR_Y + 500))
		_add_platforms()
		_add_cover()
		if stage_number == STAGE_COUNT:
			_spawn_boss()
		else:
			var waves := COMBAT_WAVES[stage_number]
			mobs_per_wave = waves.y
			for index in waves.x * mobs_per_wave:
				pending_mobs.append(ALL_MOBS[index % ALL_MOBS.size()])
			pending_mobs.shuffle()
			_start_wave_intro()
	_add_stage_gold(floor_y)

	var head := AtlasTexture.new()
	head.atlas = player.OYEN if player.is_oyen else player.GREY
	head.region = Rect2(45, 16, 146, 105) if player.is_oyen else Rect2(48, 24, 144, 105)
	head.filter_clip = true
	life_portrait.texture = head
	_update_lives()
	_add_resource_icons(health_hearts, player.MAX_HEALTH, Vector2(34.0, 34.0))
	_add_resource_icons(dynamite_icons, player.MAX_DYNAMITE, Vector2(38.0, 42.0))
	player.health_changed.connect(_update_health)
	player.dynamite_changed.connect(_update_dynamite)
	player.defeated.connect(_on_player_defeated)
	player.respawn_finished.connect(func(): _present_upgrade.call_deferred())
	upgrade_choice.chosen.connect(_on_upgrade_chosen)
	_update_health(player.health)
	_update_dynamite(player.dynamite_stock)
	_update_gold()
	_update_camera()
	camera.reset_smoothing()


func _physics_process(delta: float) -> void:
	_update_camera()
	if finished or choosing_upgrade or player.health <= 0:
		return
	if remaining > 0:
		if wave_remaining == 0:
			_update_wave_intro(delta)
		return
	if stage_number == STAGE_COUNT or player.position.x >= level_width - 35.0:
		_advance_stage.call_deferred()


func _advance_stage() -> void:
	if finished or choosing_upgrade or player.health <= 0:
		return
	if stage_number == STAGE_COUNT and player.respawn_blink_left > 0.0:
		return
	finished = true
	if stage_number == STAGE_COUNT:
		world.process_mode = Node.PROCESS_MODE_DISABLED
		victory_panel.show()
		return

	var arena_scene := load(scene_file_path) as PackedScene
	var next_stage := arena_scene.instantiate()
	next_stage.stage_number = stage_number + 1
	next_stage.first_combat_background = first_combat_background
	next_stage.spare_lives = spare_lives
	next_stage.gold = gold
	var next_player := next_stage.get_node(^"World/Player")
	next_player.health = player.health
	next_player.dynamite_stock = player.dynamite_stock
	next_player.upgrade_levels = player.upgrade_levels.duplicate()
	next_player.shield_cooldown = player.shield_cooldown
	next_player.double_jump_cooldown = player.double_jump_cooldown
	next_player.slide_cooldown = player.slide_cooldown
	next_player.hit_cooldown = player.hit_cooldown
	next_player.respawn_blink_left = player.respawn_blink_left
	get_tree().change_scene_to_node(next_stage)


func _add_platforms() -> void:
	for slot in PLATFORM_COUNT:
		var x := 370.0 + slot * 460.0 + randf_range(0.0, 70.0)
		var holds_crate := slot in PLATFORM_CRATE_SLOTS
		var y := randf_range(468.0, 508.0 if holds_crate else 532.0)
		var width := randf_range(200.0 if holds_crate else 140.0, 225.0)
		var platform := Rect2(x, y, width, 17.0)
		platforms.append(platform)
		_add_terrain(platform, true)


func _add_cover() -> void:
	var left_edge := 205.0
	var has_ground_crate := false
	for index in range(platforms.size() + 1):
		var has_platform := index < platforms.size()
		var right_edge := platforms[index].position.x if has_platform else level_width - 160.0
		if right_edge - left_edge >= 146.0:
			var center := (left_edge + right_edge) * 0.5 + randf_range(-34.0, 34.0)
			var x := clampf(center, left_edge + 57.0, right_edge - 57.0)
			var is_barrel := index % 2 == 0 and (has_platform or has_ground_crate)
			_spawn_cover(Vector2(x, FLOOR_Y), is_barrel)
			has_ground_crate = has_ground_crate or not is_barrel
		if has_platform:
			left_edge = platforms[index].end.x
	for slot: int in PLATFORM_CRATE_SLOTS:
		var platform := platforms[slot]
		var inset := Cover.CRATE_WIDTH * 0.5 + 4.0
		var x := platform.position.x + inset if randf() < 0.5 else platform.end.x - inset
		_spawn_cover(Vector2(x, platform.position.y), false)


func _spawn_cover(at: Vector2, is_barrel: bool) -> void:
	var cover := Cover.new()
	cover.position = at
	cover.is_barrel = is_barrel
	if is_barrel:
		cover.destroyed.connect(_drop_barrel_loot)
	world.add_child(cover)


func _add_stage_gold(floor_y: int) -> void:
	for index in GOLD_PER_STAGE:
		var x := level_width * float(index + 1) / (GOLD_PER_STAGE + 1)
		var surface_y := float(floor_y)
		if not platforms.is_empty():
			var slot := roundi(float(index) / (GOLD_PER_STAGE - 1) * (platforms.size() - 1))
			var platform := platforms[slot]
			x = platform.get_center().x
			if index == 1:
				surface_y = platform.position.y
		_spawn_pickup(Pickup.Kind.GOLD, Vector2(x, surface_y - 28.0))


func _drop_barrel_loot(at: Vector2) -> void:
	var roll := randi_range(1, 100)
	var drop_position := world.to_local(at) + Vector2(0.0, -28.0)
	if roll <= BARREL_GOLD_CHANCE:
		_spawn_pickup(Pickup.Kind.GOLD, drop_position)
	elif roll <= 50:
		return
	elif roll <= 60:
		_spawn_pickup(Pickup.Kind.HEALTH, drop_position)
	elif roll <= 70:
		_spawn_pickup(Pickup.Kind.DYNAMITE, drop_position)
	else:
		var bomb := Dynamite.new()
		bomb.loot_bomb = true
		bomb.fuse = 1.0
		bomb.enemy_player = player
		bomb.position = drop_position
		world.add_child(bomb)


func _start_wave_intro() -> void:
	wave_intro_remaining = WAVE_PROMPT_DURATION * 2.0
	wave_banner.text = "WAVE %d" % (wave_number + 1)
	wave_banner.modulate = Color("#ffcf8d")
	wave_banner.visible = player.health > 0


func _update_wave_intro(delta: float) -> void:
	wave_intro_remaining = maxf(wave_intro_remaining - delta, 0.0)
	if wave_intro_remaining <= 0.0:
		wave_banner.hide()
		_spawn_wave()
	elif wave_intro_remaining <= WAVE_PROMPT_DURATION and wave_banner.text != "START!":
		wave_banner.text = "START!"
		wave_banner.modulate = Color("#fff0c2")


func _spawn_wave() -> void:
	wave_number += 1
	var farthest_spawn := SPAWN_DISTANCE + (mobs_per_wave - 1) * MOB_SPACING + SPAWN_JITTER
	var direction := 1.0 if player.position.x + farthest_spawn <= level_width - 110.0 else -1.0
	var dynamite_index := randi_range(0, mobs_per_wave - 1)
	var health_index := (dynamite_index + randi_range(1, mobs_per_wave - 1)) % mobs_per_wave
	var available_platforms := platforms.duplicate()
	var next_ground_distance := 0.0
	for index in mobs_per_wave:
		var mob := _create_mob(pending_mobs.pop_back())
		wave_remaining += 1
		var distance := SPAWN_DISTANCE + index * MOB_SPACING + randf_range(-SPAWN_JITTER, SPAWN_JITTER)
		distance = maxf(distance, next_ground_distance)
		mob.position = _mob_spawn_position(distance, direction, mob.kind, available_platforms)
		if mob.position.y == FLOOR_Y:
			next_ground_distance = absf(mob.position.x - player.position.x) + GROUND_SPAWN_GAP
		var drop_kind := Pickup.Kind.NONE
		if index == dynamite_index:
			drop_kind = Pickup.Kind.DYNAMITE
		elif index == health_index:
			drop_kind = Pickup.Kind.HEALTH
		mob.defeated.connect(_on_mob_defeated.bind(mob, drop_kind))
		world.add_child(mob)


func _create_mob(kind: Mob.Kind) -> Mob:
	var mob := Mob.new()
	mob.kind = kind
	mob.player = player
	mob.difficulty_speed = Difficulty.ENEMY_SPEEDS[difficulty_mode]
	mob.easy_mode = difficulty_mode == Difficulty.Mode.EASY
	mob.hard_mode = difficulty_mode == Difficulty.Mode.HARD
	return mob


func _spawn_boss() -> void:
	var boss := _create_mob(Mob.Kind.CANNON)
	boss.is_boss = true
	boss.position = _clear_ground_position(player.position.x + BOSS_SPAWN_DISTANCE, 1.0)
	boss.defeated.connect(_on_boss_defeated.bind(boss))
	wave_remaining = 1
	world.add_child(boss)


func _mob_spawn_position(
	distance: float, direction: float, kind: Mob.Kind, available_platforms: Array[Rect2]
) -> Vector2:
	var ground_x := player.position.x + distance * direction
	var uses_explosives := kind == Mob.Kind.DYNAMITE or kind == Mob.Kind.CANNON
	var platform_chance := 0.65 if uses_explosives else 0.12
	if randf() >= platform_chance:
		return _clear_ground_position(ground_x, direction)

	var min_distance := RANGED_PLATFORM_MIN_DISTANCE if uses_explosives else distance - MOB_SPACING
	var max_distance := Mob.ATTACK_RANGES[kind] - 20.0 if uses_explosives else distance + MOB_SPACING
	var near_x := player.position.x + min_distance * direction
	var far_x := player.position.x + max_distance * direction
	var best_platform := Rect2()
	var best_position := Vector2.ZERO
	var best_distance := INF
	var covers := get_tree().get_nodes_in_group(&"arena_cover")
	for platform in available_platforms:
		var left := maxf(minf(near_x, far_x), platform.position.x + PLATFORM_SPAWN_MARGIN)
		var right := minf(maxf(near_x, far_x), platform.end.x - PLATFORM_SPAWN_MARGIN)
		for cover: Cover in covers:
			if cover.position.y != platform.position.y or not platform.has_point(cover.position):
				continue
			var clearance := cover.body_size.x * 0.5 + 23.0
			if cover.position.x < platform.get_center().x:
				left = maxf(left, cover.position.x + clearance)
			else:
				right = minf(right, cover.position.x - clearance)
		if left > right:
			continue
		var spawn_x := clampf(ground_x, left, right)
		var shift := absf(spawn_x - ground_x)
		if shift < best_distance:
			best_distance = shift
			best_platform = platform
			best_position = Vector2(spawn_x, platform.position.y - 2.0)
	if best_platform.has_area():
		available_platforms.erase(best_platform)
		return best_position
	return _clear_ground_position(ground_x, direction)


func _clear_ground_position(x: float, direction: float) -> Vector2:
	var covers := get_tree().get_nodes_in_group(&"arena_cover")
	if direction < 0.0:
		covers.reverse()
	for cover: Cover in covers:
		if cover.position.y != FLOOR_Y or cover.is_queued_for_deletion():
			continue
		var clearance := cover.body_size.x * 0.5 + 23.0
		if absf(x - cover.position.x) < clearance:
			x = cover.position.x + clearance * direction
	return Vector2(x, FLOOR_Y)


func _spawn_pickup(kind: Pickup.Kind, at: Vector2) -> void:
	var pickup := Pickup.new()
	pickup.kind = kind
	pickup.player = player
	pickup.position = at
	if kind == Pickup.Kind.LIFE:
		pickup.life_collected.connect(_add_life)
	elif kind == Pickup.Kind.GOLD:
		pickup.gold_collected.connect(_add_gold)
	world.add_child(pickup)


func _add_life() -> void:
	spare_lives += 1
	_update_lives()


func _add_gold() -> void:
	gold += 1
	_update_gold()


func _update_gold() -> void:
	gold_count.text = "%d$" % gold


func _on_mob_defeated(mob: CharacterBody2D, drop_kind: Pickup.Kind) -> void:
	_add_gold()
	if drop_kind != Pickup.Kind.NONE:
		var direction := -1.0 if player.position.x < mob.position.x else 1.0
		var drop_position := _clear_ground_position(mob.position.x, direction) + Vector2(0.0, -24.0)
		_spawn_pickup(drop_kind, drop_position)
	wave_remaining -= 1
	if remaining == 0:
		choosing_upgrade = true
		_present_upgrade.call_deferred()
	elif wave_remaining == 0:
		_start_wave_intro()


func _on_boss_defeated(boss: Mob) -> void:
	_add_gold()
	await boss.tree_exited
	wave_remaining = 0
	_open_exit()


func _present_upgrade() -> void:
	if not choosing_upgrade or finished or player.health <= 0 or player.respawn_blink_left > 0.0 or upgrade_choice.visible:
		return
	var options := Upgrades.roll(player.upgrade_levels)
	if options.is_empty():
		_open_exit()
		return
	world.process_mode = Node.PROCESS_MODE_DISABLED
	upgrade_choice.present(options, player.upgrade_levels)


func _on_upgrade_chosen(id: Upgrades.Id) -> void:
	player.apply_upgrade(id)
	player.shoot_ready = false
	world.process_mode = Node.PROCESS_MODE_INHERIT
	_open_exit()


func _open_exit() -> void:
	choosing_upgrade = false
	gate.set_deferred(&"disabled", true)
	queue_redraw()


func _update_camera() -> void:
	camera.position = Vector2(clampf(player.position.x + 175.0, 640.0, level_width - 640.0), 360.0)


func _add_resource_icons(row: HBoxContainer, count: int, slot_size: Vector2) -> void:
	for _index in count:
		var icon := TextureRect.new()
		icon.custom_minimum_size = slot_size
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)


func _update_resource_icons(row: HBoxContainer, count: int, full: Texture2D, empty: Texture2D) -> void:
	for index in row.get_child_count():
		var icon: TextureRect = row.get_child(index)
		icon.texture = full if index < count else empty


func _update_health(remaining_health: int) -> void:
	_update_resource_icons(health_hearts, remaining_health, FULL_HEART, EMPTY_HEART)
	if remaining_health > 0:
		wave_banner.visible = wave_intro_remaining > 0.0
		return
	wave_banner.hide()
	get_tree().call_group(&"enemy_projectiles", &"queue_free")
	var mobs := get_tree().get_nodes_in_group(&"enemy_mobs")
	mobs.shuffle()
	for index in mobs.size():
		mobs[index].begin_scattering(-1 if index % 2 == 0 else 1)


func _update_lives() -> void:
	life_count.text = "×%d" % spare_lives


func _update_dynamite(stock: int) -> void:
	_update_resource_icons(dynamite_icons, stock, FULL_DYNAMITE, EMPTY_DYNAMITE)


func _on_player_defeated() -> void:
	if finished:
		return
	if spare_lives > 0:
		spare_lives -= 1
		_update_lives()
		player.respawn()
		return
	finished = true
	game_over_overlay.show()
	set_deferred(&"process_mode", Node.PROCESS_MODE_DISABLED)
	await get_tree().create_timer(2.0).timeout
	get_tree().change_scene_to_file(CHARACTER_SELECT)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		get_tree().change_scene_to_file(MENU)
	elif event.is_action_pressed(&"restart"):
		get_viewport().set_input_as_handled()
		get_tree().reload_current_scene()


func _add_terrain(bounds: Rect2, one_way: bool = false) -> CollisionShape2D:
	var terrain := StaticBody2D.new()
	terrain.position = bounds.get_center()
	terrain.collision_layer = 16 if one_way else 1
	terrain.collision_mask = 0
	var shape := RectangleShape2D.new()
	shape.size = bounds.size
	var collider := CollisionShape2D.new()
	collider.shape = shape
	collider.one_way_collision = one_way
	terrain.add_child(collider)
	world.add_child(terrain)
	return collider


func _draw() -> void:
	if stage_number in TOWN_STAGES:
		return
	draw_rect(Rect2(0, FLOOR_Y, level_width, 45), Color("#624134"))
	draw_rect(Rect2(0, FLOOR_Y, level_width, 5), Color("#ecad71"))
	draw_rect(Rect2(0, FLOOR_Y + 5, level_width, 5), Color("#b6764c"))
	draw_rect(Rect2(0, FLOOR_Y + 13, level_width, 2), Color("#84583e"))
	for x: int in range(21, level_width, 101):
		draw_rect(Rect2(x, 635, 28, 2), Color("#8f6147"))
		draw_rect(Rect2(x + 42, 641, 20, 2), Color("#4a3029"))
	for platform in platforms:
		_draw_platform(platform)

	_draw_gate(level_width - 55, remaining == 0 and not choosing_upgrade)


func _draw_gate(x: float, is_open: bool) -> void:
	var accent := Color("#e6ad65") if is_open else Color("#e27e58")
	draw_rect(Rect2(x - 9, 450, 10, 165), Color("#56352c"))
	draw_rect(Rect2(x + 24, 450, 10, 165), Color("#56352c"))
	draw_rect(Rect2(x - 12, 449, 49, 27), Color("#4a2827"))
	draw_line(Vector2(x - 7, 451), Vector2(x + 31, 451), accent, 3.0)
	if is_open:
		draw_line(Vector2(x + 3, 463), Vector2(x + 22, 463), accent, 3.0)
		draw_line(Vector2(x + 16, 457), Vector2(x + 22, 463), accent, 3.0)
		draw_line(Vector2(x + 16, 469), Vector2(x + 22, 463), accent, 3.0)
	else:
		draw_rect(Rect2(x, 335, 22, 280), Color("#7d4338"))
		for y: int in range(342, FLOOR_Y, 18):
			draw_line(Vector2(x + 3, y), Vector2(x + 19, y + 9), accent, 2.0)


func _draw_platform(bounds: Rect2) -> void:
	var top := bounds.position
	draw_rect(bounds.grow(2.0), Color("#4c3029"))
	draw_rect(bounds, Color("#9b5b3a"))
	draw_rect(Rect2(top, Vector2(bounds.size.x, 4)), Color("#f5be82"))
	draw_rect(Rect2(top + Vector2(0, 11), Vector2(bounds.size.x, 2)), Color("#75442e"))
	for offset: float in [10.0, bounds.size.x - 10.0]:
		draw_circle(top + Vector2(offset, 9), 2.0, Color("#3e2926"), true, -1.0, true)
	for offset: float in [20.0, bounds.size.x - 27.0]:
		draw_rect(Rect2(top + Vector2(offset, 17.0), Vector2(7.0, 8.0)), Color("#5f3b31"))
