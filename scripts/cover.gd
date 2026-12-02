extends StaticBody2D

signal destroyed(at: Vector2)

const LAYER := 32
const MAX_HITS := 4
const BARREL_ART := preload("res://Assets/Background/barrel.png")
const CRATE_ART := preload("res://Assets/Background/crate.png")
const CRATE_REGION := Rect2(108, 142, 1036, 991)
const CRATE_HEIGHT := 94.0
const CRATE_WIDTH := CRATE_REGION.size.x / CRATE_REGION.size.y * CRATE_HEIGHT

var is_barrel := false
var hits_left := MAX_HITS
var body_size: Vector2
var art: Sprite2D
var hit_flash: Tween


func _ready() -> void:
	collision_layer = LAYER
	collision_mask = 0
	add_to_group(&"arena_cover")
	if is_barrel:
		add_to_group(&"destructible_cover")
	var texture := AtlasTexture.new()
	texture.atlas = BARREL_ART if is_barrel else CRATE_ART
	texture.region = Rect2(286, 151, 682, 969) if is_barrel else CRATE_REGION
	texture.filter_clip = true
	var art_height := 100.0 if is_barrel else CRATE_HEIGHT
	body_size = Vector2(texture.get_width() / texture.get_height() * art_height, art_height)

	var shape := RectangleShape2D.new()
	shape.size = body_size
	var collider := CollisionShape2D.new()
	collider.shape = shape
	collider.position.y = -body_size.y * 0.5
	add_child(collider)

	art = Sprite2D.new()
	art.texture = texture
	art.scale = Vector2.ONE * (art_height / texture.get_height())
	art.position = collider.position
	add_child(art)


func take_hit(_point: Vector2, _direction: int) -> void:
	if not is_barrel or hits_left == 0:
		return
	hits_left -= 1
	if hits_left == 0:
		destroyed.emit(global_position)
		queue_free()
		return
	if hit_flash:
		hit_flash.kill()
	art.modulate = Color(1.55, 1.23, 0.94)
	hit_flash = create_tween()
	hit_flash.tween_property(art, "modulate", Color.WHITE, 0.14)
	queue_redraw()


func _draw() -> void:
	if not is_barrel or hits_left == MAX_HITS:
		return
	var top := -body_size.y - 11.0
	draw_rect(Rect2(-19.0, top, 38.0, 7.0), Color("#39271e"))
	for index in hits_left:
		draw_rect(Rect2(-17.0 + index * 9.0, top + 2.0, 7.0, 3.0), Color("#f1ab6e"))
