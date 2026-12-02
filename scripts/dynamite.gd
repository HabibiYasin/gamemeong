extends CharacterBody2D

const Cover := preload("res://scripts/cover.gd")
const ART := preload("res://Assets/Weapon/dynamite.png")
const MOB_ART := preload("res://Assets/Weapon/Mob 3.png")
const CANNON_ART := preload("res://Assets/Weapon/projectile mob 4.png")
const EXPLOSION := [
	preload("res://Assets/Effect/dynamite_explosion/2_1.png"),
	preload("res://Assets/Effect/dynamite_explosion/2_2.png"),
	preload("res://Assets/Effect/dynamite_explosion/2_3.png"),
	preload("res://Assets/Effect/dynamite_explosion/2_4.png"),
	preload("res://Assets/Effect/dynamite_explosion/2_5.png"),
	preload("res://Assets/Effect/dynamite_explosion/2_6.png"),
	preload("res://Assets/Effect/dynamite_explosion/2_7.png"),
	preload("res://Assets/Effect/dynamite_explosion/2_8.png"),
	preload("res://Assets/Effect/dynamite_explosion/2_9.png")
]
const BLAST_RADIUS := 118.0
const PLAYER_BLAST_DAMAGE := 2
const ENEMY_BLAST_DAMAGE := 2
const GRAVITY := 1450.0
const CANNON_GRAVITY := 760.0
const CANNON_COLLISION_MASK := 1 | 4 | 16 | Cover.LAYER
const CANNON_MAX_LIFETIME := 8.0
const COLLISION_RADIUS := 10.0
const MIN_FUSE := 0.5
const MAX_FUSE := 1.5

var fuse := randf_range(MIN_FUSE, MAX_FUSE)
var age := 0.0
var art: Sprite2D
var enemy_player: Node2D
var shooter: Node2D
var firing_position := Vector2.INF
var cannonball := false
var loot_bomb := false
var size_scale := 1.0
var speed_scale := 1.0
var mob_frames: Array[AtlasTexture] = []


func launch(direction: int, distance_scale: float = 1.0) -> void:
	velocity = Vector2(490.0 * direction * distance_scale, -460.0)


func launch_at(offset: Vector2) -> void:
	velocity = throw_velocity(offset, throw_time(offset))


static func throw_time(offset: Vector2) -> float:
	return clampf(absf(offset.x) / 550.0, 0.64, 1.10)


static func throw_velocity(offset: Vector2, flight_time: float, gravity: float = GRAVITY) -> Vector2:
	return offset / flight_time - Vector2.DOWN * (gravity * flight_time * 0.5)


static func clear_muzzle(space: PhysicsDirectSpaceState2D, origin: Vector2, muzzle: Vector2) -> Vector2:
	var hit := space.intersect_ray(PhysicsRayQueryParameters2D.create(origin, muzzle, Cover.LAYER))
	if hit.is_empty():
		return muzzle
	return hit.position + hit.normal * (COLLISION_RADIUS + 1.0)


func _ready() -> void:
	collision_layer = 0
	collision_mask = CANNON_COLLISION_MASK if cannonball else (1 | Cover.LAYER)
	z_index = 4
	if is_instance_valid(enemy_player) and not loot_bomb:
		add_to_group(&"enemy_projectiles")
		if is_instance_valid(shooter):
			firing_position = shooter.global_position
	else:
		add_to_group(&"mob_blast_threats")
	var shape := CircleShape2D.new()
	shape.radius = COLLISION_RADIUS
	var collider := CollisionShape2D.new()
	collider.shape = shape
	add_child(collider)
	art = Sprite2D.new()
	art.texture = ART
	art.scale = Vector2.ONE * (0.48 * size_scale)
	if cannonball:
		art.texture = CANNON_ART
		art.scale = Vector2.ONE * 0.68
	elif loot_bomb or is_instance_valid(enemy_player):
		for column in range(4):
			var frame := AtlasTexture.new()
			frame.atlas = MOB_ART
			frame.region = Rect2(column * 543, 0, 543, 724)
			frame.filter_clip = true
			mob_frames.append(frame)
		art.texture = mob_frames[0]
		art.scale = Vector2.ONE * 0.168
	add_child(art)


func _physics_process(delta: float) -> void:
	var flight_step := (delta if cannonball else minf(delta, fuse - age)) * speed_scale
	age += delta
	var gravity := CANNON_GRAVITY if cannonball else GRAVITY
	var acceleration := Vector2.ZERO if loot_bomb else Vector2.DOWN * gravity
	var motion := (velocity + acceleration * flight_step * 0.5) * flight_step
	velocity += acceleration * flight_step
	if mob_frames.is_empty():
		art.rotation += velocity.x * flight_step * 0.023
	else:
		art.texture = mob_frames[int(age * 13.0) % mob_frames.size()]
	if loot_bomb:
		art.modulate = Color.WHITE.lerp(Color("#ff7045"), absf(sin(age * 22.0)) * age)
	if not motion.is_zero_approx():
		var collision := move_and_collide(motion)
		if collision:
			if cannonball:
				var body := collision.get_collider() as Node
				if is_instance_valid(body) and body.is_in_group(&"destructible_cover"):
					body.take_hit(collision.get_position(), 1 if velocity.x > 0.0 else -1)
				_explode()
				return
			velocity = velocity.bounce(collision.get_normal()) * 0.43
	if cannonball:
		if age >= CANNON_MAX_LIFETIME:
			queue_free()
	elif age >= fuse:
		_explode()


func _explode() -> void:
	var has_player_target := is_instance_valid(enemy_player)
	var blast_center := global_position
	var space := get_world_2d().direct_space_state
	if has_player_target and _blast_reaches(space, enemy_player.global_position + Vector2(0.0, -51.0)):
		var attacker_position := shooter.global_position if is_instance_valid(shooter) else firing_position
		enemy_player.take_blast(
			blast_center, 85.0 if cannonball else BLAST_RADIUS, cannonball, ENEMY_BLAST_DAMAGE, attacker_position
		)
	if not has_player_target or loot_bomb:
		var radius := BLAST_RADIUS * size_scale
		get_tree().call_group(&"practice_targets", &"take_blast", blast_center, radius)
		for mob in get_tree().get_nodes_in_group(&"enemy_mobs"):
			var center: Vector2 = mob.global_position + Vector2(0.0, -46.0)
			if center.distance_squared_to(blast_center) <= radius * radius and _blast_reaches(space, center):
				mob.take_blast(blast_center, radius, PLAYER_BLAST_DAMAGE)

	var frames := SpriteFrames.new()
	frames.set_animation_speed(&"default", 20.0)
	frames.set_animation_loop(&"default", false)
	for texture: Texture2D in EXPLOSION:
		frames.add_frame(&"default", texture)
	var effect := AnimatedSprite2D.new()
	effect.sprite_frames = frames
	effect.position = position
	effect.scale = Vector2.ONE * size_scale
	effect.z_index = 5
	effect.animation_finished.connect(effect.queue_free)
	get_parent().add_child(effect)
	effect.play()
	queue_free()


func _blast_reaches(space: PhysicsDirectSpaceState2D, target: Vector2) -> bool:
	return space.intersect_ray(PhysicsRayQueryParameters2D.create(global_position, target, Cover.LAYER)).is_empty()
