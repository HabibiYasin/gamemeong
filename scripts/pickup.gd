extends Node2D

signal life_collected
signal gold_collected

const DYNAMITE_ART := preload("res://Assets/Weapon/dynamite.png")
const HEART_ART := preload("res://Assets/Effect/Heart/Heart full.png")
const GOLD_SHEET := preload("res://Assets/Items/Gold_Spritesheet.png")
const GOLD_COLUMNS := 5
const GOLD_ROWS := 2
const PICKUP_RADIUS := 43.0

enum Kind { NONE, DYNAMITE, HEALTH, LIFE, GOLD }

var kind := Kind.DYNAMITE
var player: CharacterBody2D
var sprite: Node2D
var elapsed := 0.0


func _ready() -> void:
	z_index = 1
	if kind == Kind.GOLD:
		var coin := _create_gold_sprite()
		sprite = coin
		add_child(coin)
		coin.play()
		return
	var icon := Sprite2D.new()
	var uses_heart := kind == Kind.HEALTH or kind == Kind.LIFE
	icon.texture = HEART_ART if uses_heart else DYNAMITE_ART
	var scale_factor := 40.0 / HEART_ART.get_height() if uses_heart else 0.57
	icon.scale = Vector2.ONE * scale_factor
	sprite = icon
	add_child(icon)
	if kind == Kind.LIFE:
		var badge := Label.new()
		badge.text = "+1"
		badge.position = Vector2(12.0, 3.0)
		badge.add_theme_color_override(&"font_color", Color("#d9ffb5"))
		badge.add_theme_color_override(&"font_outline_color", Color("#273926"))
		badge.add_theme_constant_override(&"outline_size", 5)
		add_child(badge)


func _create_gold_sprite() -> AnimatedSprite2D:
	var frames := SpriteFrames.new()
	frames.set_animation_speed(&"default", 13.0)
	var cell := GOLD_SHEET.get_size() / Vector2(GOLD_COLUMNS, GOLD_ROWS)
	for row in GOLD_ROWS:
		for column in GOLD_COLUMNS:
			var frame := AtlasTexture.new()
			frame.atlas = GOLD_SHEET
			frame.region = Rect2(Vector2(column, row) * cell, cell)
			frame.filter_clip = true
			frames.add_frame(&"default", frame)
	var coin := AnimatedSprite2D.new()
	coin.sprite_frames = frames
	coin.scale = Vector2.ONE * (38.0 / cell.y)
	return coin


func _process(delta: float) -> void:
	elapsed += delta
	sprite.position.y = sin(elapsed * 4.0) * 4.0


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(player) or player.health <= 0:
		return
	var player_center := player.global_position + Vector2(0, -44)
	if global_position.distance_squared_to(player_center) > PICKUP_RADIUS * PICKUP_RADIUS:
		return
	if kind == Kind.LIFE:
		life_collected.emit()
		queue_free()
		return
	if kind == Kind.GOLD:
		gold_collected.emit()
		queue_free()
		return
	var collected: bool = player.restore_health() if kind == Kind.HEALTH else player.refill_dynamite()
	if collected:
		queue_free()


func _draw() -> void:
	if kind == Kind.LIFE:
		draw_circle(Vector2.ZERO, 27, Color("#273926"), true, -1.0, true)
		draw_circle(Vector2.ZERO, 27, Color("#bce390"), false, 2.5, true)
	elif kind == Kind.HEALTH:
		draw_circle(Vector2.ZERO, 27, Color("#4b212a"), true, -1.0, true)
		draw_circle(Vector2.ZERO, 27, Color("#f5a39f"), false, 2.5, true)
	elif kind == Kind.DYNAMITE:
		draw_circle(Vector2.ZERO, 27, Color(0.32, 0.15, 0.11, 0.88), true, -1.0, true)
		draw_circle(Vector2.ZERO, 27, Color("#ffd282"), false, 2.5, true)
