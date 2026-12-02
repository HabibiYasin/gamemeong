extends CharacterBody2D

signal defeated

const Bullet := preload("res://scripts/bullet.gd")
const Cover := preload("res://scripts/cover.gd")
const Dynamite := preload("res://scripts/dynamite.gd")
const SHEETS := [
	[preload("res://Assets/Character/Mob/Mob1.1.png"), preload("res://Assets/Character/Mob/Mob1.2.png"), preload("res://Assets/Character/Mob/Mob1.3.png")],
	[preload("res://Assets/Character/Mob/Mob2.1.png"), preload("res://Assets/Character/Mob/Mob2.2.png"), preload("res://Assets/Character/Mob/Mob2.3.png")],
	[preload("res://Assets/Character/Mob/Mob3.1.png"), preload("res://Assets/Character/Mob/Mob3.2.png"), preload("res://Assets/Character/Mob/Mob3.3.png")],
	[preload("res://Assets/Character/Mob/Mob4.1.png"), preload("res://Assets/Character/Mob/Mob4.2.png"), preload("res://Assets/Character/Mob/Mob4.3.png")],
]
const MOVE_SPEED := 145.0
const KNIFE_MOVE_SPEED := 225.0
const EASY_MOVE_SPEED_SCALE := 0.7
const EASY_PROJECTILE_SPEED_SCALE := 0.75
const EASY_ATTACK_ANIMATION_SCALE := 0.6
const EASY_ATTACK_INTERVAL_SCALE := 1.65
const EASY_INITIAL_COOLDOWN := 1.2
const CANNON_WALK_MULTIPLIER := 0.5
const KNIFE_JUMP_SPEED := 810.0
const KNIFE_JUMP_RANGE := 175.0
const KNIFE_RETREAT_DURATION := 2.0
const CANNON_SPEED := 690.0
const OBSTACLE_JUMP_SPEED := 705.0
const CRATE_COVER_PAUSE := 0.65
const DODGE_DURATION := 0.43
const SHOT_DODGE_LOOKAHEAD := 0.35
const BLAST_DODGE_LOOKAHEAD := 0.48
const SOLID_MASK := 1 | Cover.LAYER
const ATTACK_RANGES: Array[float] = [570.0, 72.0, 540.0, 660.0]
const ATTACK_HEIGHTS: Array[float] = [225.0, 63.0, 255.0, 320.0]
const ATTACK_INTERVALS := [1.25, 0.90, 1.85, 2.35]
const HARD_MIN_RANGES := [245.0, 0.0, 280.0, 335.0]
const BASE_FLOORS := [[264, 254, 243], [266, 260, 250], [263, 263, 253], [220, 218, 209]]
const HURT_FLOORS := [249, 253, 257, 215]
const JUMP_FLOORS := [249, 253, 259, 213]
const FALL_DOWN_EDGES := [
	[0, 280, 524, 807, 1122],
	[0, 280, 560, 820, 1122],
	[0, 280, 560, 814, 1122],
	[0, 350, 701, 1051, 1402],
]
const ATTACK_FLOORS := [[333, 318], [338, 330], [333, 327], [277, 275]]
const MAX_HEALTH_BY_KIND: Array[float] = [3.0, 3.0, 4.5, 6.0]
const HEALTH_BAR := Rect2(-26.0, -131.0, 52.0, 7.0)
const BOSS_HEALTH := 18.0
const BOSS_ATTACK_INTERVAL := 1.45
const BOSS_HEALTH_BAR := Rect2(-49.0, -131.0, 98.0, 10.0)

enum Kind { PISTOL, KNIFE, DYNAMITE, CANNON }

var kind := Kind.PISTOL
var player: CharacterBody2D
var difficulty_speed := 1.0
var easy_mode := false
var hard_mode := false
var is_boss := false
var max_health := MAX_HEALTH_BY_KIND[Kind.PISTOL]
var health := max_health
var facing := -1
var cooldown := 0.5
var attacking := false
var attack_target := Vector2.ZERO
var released := false
var sprite: AnimatedSprite2D
var floors := {}
var scatter_direction := -1
var retreat_direction := -1
var retreat_left := 0.0
var dodge_direction := 1
var dodge_left := 0.0
var dodge_cooldown := 0.0
var cover_jump_direction := 0
var behind_crate := false
var crate_cover_left := 0.0


func _ready() -> void:
	max_health = BOSS_HEALTH if is_boss else MAX_HEALTH_BY_KIND[kind]
	health = max_health
	if easy_mode:
		cooldown = EASY_INITIAL_COOLDOWN
	collision_layer = 8
	collision_mask = 17 | Cover.LAYER
	floor_snap_length = 5.0
	z_index = 1
	add_to_group(&"enemy_mobs")
	var shape := CapsuleShape2D.new()
	shape.radius = 20.0
	shape.height = 92.0
	var collider := CollisionShape2D.new()
	collider.shape = shape
	collider.position.y = -46.0
	add_child(collider)

	sprite = AnimatedSprite2D.new()
	sprite.sprite_frames = SpriteFrames.new()
	var build: Array = SHEETS[kind]
	_add_frames(&"idle", build[0], 4, 5, 0, BASE_FLOORS[kind][0], 5.0, true)
	_add_frames(&"run", build[0], 4, 5, 1, BASE_FLOORS[kind][1], 10.0 * _movement_scale() * _walk_multiplier(), true)
	_add_frames(&"hurt", build[0], 4, 5, 2, HURT_FLOORS[kind], 16.0, false)
	_add_frames(&"jump", build[0], 4, 5, 3, JUMP_FLOORS[kind], 8.0, false)
	_add_frames(&"fall_down", build[0], 4, 5, 4, BASE_FLOORS[kind][2], 9.0, false)
	var attack_columns := 6 if kind == Kind.CANNON else 4
	var attack_speed := EASY_ATTACK_ANIMATION_SCALE if easy_mode else 1.0
	var attack_fps := 9.0 * attack_speed
	_add_frames(&"attack", build[1], attack_columns, 3, 1, ATTACK_FLOORS[kind][0], attack_fps, false)
	_add_frames(&"attack_moving", build[2], attack_columns, 3, 1, ATTACK_FLOORS[kind][1], 11.0 * attack_speed, false)
	if kind == Kind.PISTOL:
		_add_frames(&"attack_up", build[1], 4, 3, 0, 332, attack_fps, false)
		_add_frames(&"attack_down", build[1], 4, 3, 2, 332, attack_fps, false)
	elif kind == Kind.CANNON:
		_add_frames(&"attack_up", build[1], 6, 3, 0, 277, attack_fps, false)
		_add_frames(&"attack_down", build[1], 6, 3, 2, 278, attack_fps, false)
	elif kind == Kind.KNIFE:
		_add_frames(&"attack_air", build[1], 4, 3, 0, 338, 13.0 * attack_speed, false)
	add_child(sprite)
	sprite.frame_changed.connect(_on_attack_frame)
	sprite.animation_finished.connect(_on_animation_finished)
	_play(&"idle")


func _add_frames(
	animation: StringName, atlas: Texture2D, columns: int, rows: int,
	row: int, floor_y: int, fps: float, loop: bool
) -> void:
	var frames := sprite.sprite_frames
	frames.add_animation(animation)
	frames.set_animation_speed(animation, fps)
	frames.set_animation_loop(animation, loop)
	var cell := atlas.get_size() / Vector2(columns, rows)
	for column in columns:
		var start := (Vector2(column, row) * cell).round()
		var end := (Vector2(column + 1, row + 1) * cell).round()
		if animation == &"fall_down":
			start.x = FALL_DOWN_EDGES[kind][column]
			end.x = FALL_DOWN_EDGES[kind][column + 1]
		var frame := AtlasTexture.new()
		frame.atlas = atlas
		frame.region = Rect2(start, end - start)
		frame.filter_clip = true
		frames.add_frame(animation, frame)
	var scale_factor := 105.0 / (floor_y - cell.y * 0.10)
	floors[animation] = Vector2(scale_factor, (cell.y * 0.5 - floor_y) * scale_factor)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(player):
		return
	cooldown = maxf(cooldown - delta, 0.0)
	dodge_cooldown = maxf(dodge_cooldown - delta, 0.0)
	crate_cover_left = maxf(crate_cover_left - delta, 0.0)
	if is_on_floor():
		cover_jump_direction = 0
	if health <= 0 or sprite.animation == &"hurt":
		velocity.x = 0.0
		_move_with_gravity(delta)
		return
	var movement_scale := _movement_scale()
	var move_speed := (KNIFE_MOVE_SPEED if kind == Kind.KNIFE else MOVE_SPEED) * movement_scale
	var walk_speed := move_speed * _walk_multiplier()
	if player.health <= 0:
		if is_on_wall():
			scatter_direction = -scatter_direction
		facing = scatter_direction
		_play(&"run")
		_jump_over_cover(facing)
		velocity.x = move_toward(velocity.x, facing * walk_speed, 2100.0 * movement_scale * delta)
		_move_with_gravity(delta)
		return
	if retreat_left > 0.0:
		retreat_left = maxf(retreat_left - delta, 0.0)
		if is_on_wall() and retreat_direction * get_wall_normal().x < 0.0:
			retreat_direction = -retreat_direction
		facing = retreat_direction
		_play(&"run")
		_jump_over_cover(facing)
		velocity.x = move_toward(velocity.x, facing * walk_speed, 2100.0 * movement_scale * delta)
		_move_with_gravity(delta)
		return
	if hard_mode and _dodge_threat(delta, move_speed):
		return
	if cover_jump_direction != 0:
		facing = cover_jump_direction
		_play(&"jump")
		velocity.x = move_toward(velocity.x, facing * move_speed, 2100.0 * movement_scale * delta)
		_move_with_gravity(delta)
		return
	var offset := player.global_position - global_position
	var distance := absf(offset.x)
	var player_above := offset.y < -30.0 and offset.y > -205.0
	if not easy_mode and kind == Kind.KNIFE and is_on_floor() and distance < KNIFE_JUMP_RANGE and player_above and not released:
		velocity.y = -KNIFE_JUMP_SPEED
	var knife_airborne := kind == Kind.KNIFE and (not is_on_floor() or velocity.y < 0.0)
	var aims := kind == Kind.PISTOL or kind == Kind.CANNON
	var moving := false
	if not attacking:
		facing = -1 if offset.x < 0.0 else 1
		var within_height := absf(offset.y) < ATTACK_HEIGHTS[kind]
		var in_range := distance <= ATTACK_RANGES[kind] and within_height
		var clear_shot := not in_range or _has_attack_path(player.global_position)
		var waiting_in_cover := not easy_mode and _wait_in_crate_cover(in_range and not clear_shot)
		var has_footing := is_on_floor() or is_zero_approx(velocity.y)
		var backing_off := hard_mode and clear_shot and has_footing and _should_back_off(distance, offset.y)
		if in_range and clear_shot and not backing_off and cooldown <= 0.0:
			attacking = true
			attack_target = player.global_position
			cooldown = BOSS_ATTACK_INTERVAL if is_boss else ATTACK_INTERVALS[kind]
			if easy_mode:
				cooldown *= EASY_ATTACK_INTERVAL_SCALE
			released = false
			var rushing := not easy_mode and kind == Kind.KNIFE and distance > 48.0
			if aims:
				_play(_ranged_attack_animation(offset))
			elif knife_airborne:
				_play(&"attack_air")
			else:
				_play(&"attack_moving" if rushing else &"attack")
		else:
			var stopping_distance := 32.0 if knife_airborne or not within_height or not clear_shot else ATTACK_RANGES[kind] * 0.82
			moving = not waiting_in_cover and (backing_off or distance > stopping_distance)
			if backing_off:
				facing = -facing
			if moving:
				_jump_over_cover(facing)
			if knife_airborne or velocity.y < 0.0 or (moving and not is_on_floor()):
				_play(&"jump")
			else:
				_play(&"run" if moving else &"idle")

	if aims and attacking and not released and not easy_mode:
		_update_ranged_aim(offset)

	var target_speed := walk_speed if moving else 0.0
	if not easy_mode and attacking and (sprite.animation == &"attack_moving" or (knife_airborne and distance > 48.0)):
		target_speed = move_speed * 0.45
	velocity.x = move_toward(velocity.x, facing * target_speed, 2100.0 * movement_scale * delta)
	_move_with_gravity(delta)


func _movement_scale() -> float:
	var scale_factor := difficulty_speed if kind == Kind.KNIFE else 1.0
	return scale_factor * (EASY_MOVE_SPEED_SCALE if easy_mode else 1.0)


func _walk_multiplier() -> float:
	return CANNON_WALK_MULTIPLIER if kind == Kind.CANNON else 1.0


func _move_with_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y += 1750.0 * delta
	move_and_slide()


func _jump_over_cover(direction: int) -> void:
	if not is_on_floor():
		return
	var center := global_position + Vector2(0.0, -46.0)
	if not _ray(center, center + Vector2(direction * 57.0, 0.0), Cover.LAYER).is_empty():
		cover_jump_direction = direction
		velocity.y = -OBSTACLE_JUMP_SPEED


func _should_back_off(distance: float, height: float) -> bool:
	var preferred_distance: float = HARD_MIN_RANGES[kind]
	if distance >= preferred_distance or absf(height) >= 110.0:
		return false
	if cooldown <= 0.0 and distance < preferred_distance * 0.6:
		return false
	var center := global_position + Vector2(0.0, -46.0)
	return _ray(center, center - Vector2(facing * 41.0, 0.0), SOLID_MASK).is_empty()


func _attack_obstacle(target_position: Vector2) -> Dictionary:
	var aim_height := -49.0 if kind == Kind.PISTOL else -53.0
	var origin := global_position + Vector2(0.0, aim_height)
	var target_height := aim_height if kind == Kind.PISTOL else -51.0
	var target := target_position + Vector2(0.0, target_height)
	return _ray(origin, target, SOLID_MASK)


func _wait_in_crate_cover(blocked: bool) -> bool:
	var sheltered := false
	if blocked and kind != Kind.KNIFE and is_on_floor():
		var cover := _attack_obstacle(player.global_position).get("collider") as Cover
		sheltered = is_instance_valid(cover) and not cover.is_barrel
	if sheltered and not behind_crate:
		crate_cover_left = CRATE_COVER_PAUSE
	behind_crate = sheltered
	return sheltered and crate_cover_left > 0.0


func _has_attack_path(target_position: Vector2) -> bool:
	var obstacle := _attack_obstacle(target_position)
	if obstacle.is_empty():
		return true
	var cover := obstacle.get("collider") as Cover
	if not hard_mode and kind != Kind.KNIFE and is_instance_valid(cover) and cover.is_barrel:
		return true
	if kind != Kind.DYNAMITE:
		return false
	var origin := global_position + Vector2(0.0, -53.0)
	var target := target_position + Vector2(0.0, -51.0)
	var muzzle := origin + Vector2(facing * 43.0, 0.0)
	muzzle = Dynamite.clear_muzzle(get_world_2d().direct_space_state, origin, muzzle)
	var duration := Dynamite.throw_time(target - muzzle)
	var launch_velocity := Dynamite.throw_velocity(target - muzzle, duration)
	var previous := muzzle
	for step in range(1, 6):
		var time := duration * float(step) / 5.0
		var point := muzzle + launch_velocity * time + Vector2.DOWN * (Dynamite.GRAVITY * time * time * 0.5)
		if not _ray(previous, point, SOLID_MASK).is_empty():
			return false
		previous = point
	return true


func _ray(start: Vector2, end: Vector2, mask: int) -> Dictionary:
	return get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(start, end, mask))


func _dodge_threat(delta: float, move_speed: float) -> bool:
	if dodge_left <= 0.0:
		if dodge_cooldown > 0.0:
			return false
		var center := global_position + Vector2(0.0, -46.0)
		var blast := _incoming_blast(center)
		if blast.is_finite():
			_begin_dodge(1 if center.x >= blast.x else -1, true)
		else:
			var bullet := _incoming_bullet(center)
			if not is_instance_valid(bullet):
				return false
			var step := int(signf(bullet.direction.x))
			if absf(bullet.direction.y) > 0.45:
				step = 1 if center.x >= bullet.global_position.x else -1
			_begin_dodge(step, absf(bullet.direction.y) <= 0.45)
	dodge_left = maxf(dodge_left - delta, 0.0)
	if is_on_wall() and velocity.y >= 0.0 and dodge_direction * get_wall_normal().x < 0.0:
		dodge_direction = -dodge_direction
	facing = dodge_direction
	_play(&"jump" if not is_on_floor() or velocity.y < 0.0 else &"run")
	var dodge_speed := clampf(move_speed * 1.4, 260.0, 420.0)
	velocity.x = move_toward(velocity.x, facing * dodge_speed, 2700.0 * delta)
	_move_with_gravity(delta)
	return true


func _begin_dodge(direction: int, jump: bool) -> void:
	dodge_direction = direction
	dodge_left = DODGE_DURATION
	dodge_cooldown = randf_range(0.95, 1.35)
	if attacking and not released:
		cooldown = minf(cooldown, 0.30)
	attacking = false
	released = false
	if jump and is_on_floor():
		velocity.y = -OBSTACLE_JUMP_SPEED
	else:
		_jump_over_cover(direction)


func _incoming_bullet(center: Vector2) -> Node2D:
	for bullet in get_tree().get_nodes_in_group(&"player_bullets"):
		if bullet.is_queued_for_deletion():
			continue
		var speed: float = Bullet.SPEED * bullet.speed_scale
		var offset: Vector2 = center - bullet.global_position
		var forward_distance: float = offset.dot(bullet.direction)
		if forward_distance < speed * 0.10 or forward_distance > speed * SHOT_DODGE_LOOKAHEAD:
			continue
		if forward_distance > Bullet.SPEED * bullet.lifetime:
			continue
		var closest: Vector2 = bullet.global_position + bullet.direction * forward_distance
		if center.distance_squared_to(closest) <= 41.0 * 41.0 and _ray(bullet.global_position, closest, SOLID_MASK).is_empty():
			return bullet
	return null


func _incoming_blast(center: Vector2) -> Vector2:
	for bomb in get_tree().get_nodes_in_group(&"mob_blast_threats"):
		var time: float = bomb.fuse - bomb.age
		if time <= 0.0 or time > BLAST_DODGE_LOOKAHEAD or bomb.is_queued_for_deletion():
			continue
		var danger: Vector2 = bomb.global_position
		if not bomb.loot_bomb:
			danger += bomb.velocity * time + Vector2.DOWN * (Dynamite.GRAVITY * time * time * 0.5)
			var obstacle := _ray(bomb.global_position, danger, SOLID_MASK)
			if not obstacle.is_empty():
				danger = obstacle.position + obstacle.normal * Dynamite.COLLISION_RADIUS
		var reach: float = Dynamite.BLAST_RADIUS * bomb.size_scale + 24.0
		if center.distance_squared_to(danger) <= reach * reach and _ray(danger, center, Cover.LAYER).is_empty():
			return danger
	return Vector2.INF


func begin_scattering(direction: int) -> void:
	scatter_direction = direction
	facing = direction
	attacking = false
	released = false
	retreat_left = 0.0
	dodge_left = 0.0
	cover_jump_direction = 0
	behind_crate = false
	crate_cover_left = 0.0
	_play(&"run")


func _play(animation: StringName) -> void:
	var layout: Vector2 = floors[animation]
	sprite.scale = Vector2.ONE * layout.x
	sprite.position.y = layout.y
	sprite.flip_h = facing > 0
	sprite.play(animation)


func _ranged_attack_animation(offset: Vector2) -> StringName:
	var tilt_threshold := absf(offset.x) * 0.30
	if kind == Kind.CANNON:
		tilt_threshold = minf(tilt_threshold, 45.0)
	if offset.y < -tilt_threshold:
		return &"attack_up"
	if offset.y > tilt_threshold:
		return &"attack_down"
	return &"attack"


func _update_ranged_aim(offset: Vector2) -> void:
	if not is_zero_approx(offset.x):
		facing = -1 if offset.x < 0.0 else 1
	sprite.flip_h = facing > 0
	var animation := _ranged_attack_animation(offset)
	if sprite.animation == animation:
		return
	var frame := sprite.frame
	var progress := sprite.frame_progress
	_play(animation)
	sprite.set_frame_and_progress(frame, progress)


func _on_attack_frame() -> void:
	var release_frame := 3 if kind == Kind.CANNON else 2
	if not attacking or released or sprite.frame < release_frame or not is_instance_valid(player) or player.health <= 0:
		return
	released = true
	var target_position := attack_target if easy_mode and kind != Kind.KNIFE else player.global_position
	if not _has_attack_path(target_position):
		if not easy_mode:
			cooldown = minf(cooldown, 0.30)
		return
	var projectile_speed_scale := EASY_PROJECTILE_SPEED_SCALE if easy_mode else 1.0
	match kind:
		Kind.PISTOL:
			var offset := target_position - global_position
			if not easy_mode:
				_update_ranged_aim(offset)
			var direction := offset.normalized() if not offset.is_zero_approx() else Vector2(facing, 0.0)
			var bullet := Bullet.new()
			var origin := global_position + Vector2(0.0, -49.0)
			var muzzle := origin + direction * 43.0
			bullet.hostile = true
			bullet.shooter = self
			bullet.speed_scale = difficulty_speed * projectile_speed_scale
			bullet.setup(origin, muzzle, direction, 0.48)
			get_parent().add_child(bullet)
		Kind.KNIFE:
			var offset := player.global_position - global_position
			if absf(offset.y) < 59.0 and offset.x * facing >= -16.0 and absf(offset.x) <= 88.0:
				var previous_health: int = player.health
				player.take_hit(global_position, facing)
				if player.health > 0 and player.health < previous_health:
					retreat_direction = -facing if is_zero_approx(offset.x) else -int(signf(offset.x))
					retreat_left = KNIFE_RETREAT_DURATION
					attacking = false
					released = false
		Kind.DYNAMITE, Kind.CANNON:
			var bomb := Dynamite.new()
			bomb.enemy_player = player
			bomb.cannonball = kind == Kind.CANNON
			var origin := global_position + Vector2(0.0, -53.0)
			var target := target_position + Vector2(0.0, -51.0)
			var offset := target - origin
			var muzzle := origin + Vector2(facing * 43.0, 0.0)
			if bomb.cannonball:
				if not easy_mode:
					_update_ranged_aim(target_position - global_position)
				var direction := offset.normalized() if not offset.is_zero_approx() else Vector2(facing, 0.0)
				muzzle = origin + direction * minf(43.0, offset.length() * 0.5)
				bomb.shooter = self
			muzzle = Dynamite.clear_muzzle(get_world_2d().direct_space_state, origin, muzzle)
			var launch_offset := target - muzzle
			if bomb.cannonball:
				bomb.speed_scale = difficulty_speed * projectile_speed_scale
				var flight_time := maxf(launch_offset.length() / CANNON_SPEED, 0.04)
				bomb.velocity = Dynamite.throw_velocity(launch_offset, flight_time, Dynamite.CANNON_GRAVITY)
			else:
				bomb.speed_scale = projectile_speed_scale
				# Preserve the distance traveled before the fuse expires.
				bomb.fuse /= projectile_speed_scale
				bomb.launch_at(launch_offset)
			bomb.position = get_parent().to_local(muzzle)
			get_parent().add_child(bomb)


func _on_animation_finished() -> void:
	if health <= 0:
		queue_free()
	elif sprite.animation == &"hurt":
		_play(&"idle")
	elif attacking:
		attacking = false
		released = false


func take_hit(_point: Vector2, _direction: int, damage: int = 1) -> void:
	if health <= 0:
		return
	health = maxf(health - damage, 0.0)
	queue_redraw()
	if is_boss and health > 0.0:
		return
	attacking = false
	released = false
	if health == 0:
		remove_from_group(&"enemy_mobs")
		set_deferred(&"collision_layer", 0)
		_play(&"fall_down")
		defeated.emit()
	else:
		_play(&"hurt")
		sprite.set_frame_and_progress(0, 0.0)


func take_blast(center: Vector2, radius: float, damage: int = 1) -> void:
	if (global_position + Vector2(0.0, -46.0)).distance_squared_to(center) <= radius * radius:
		take_hit(center, 1 if global_position.x >= center.x else -1, damage)


func _draw() -> void:
	if health <= 0:
		return
	var bar := BOSS_HEALTH_BAR if is_boss else HEALTH_BAR
	draw_rect(bar.grow(2.0), Color("#2e2223"))
	draw_rect(bar, Color("#703536"))
	var fill := bar
	fill.size.x *= health / max_health
	draw_rect(fill, Color("#ffcf8d") if is_boss else Color("#f57d67"))
