class_name ScanlinesOverlay
extends CanvasLayer
## 16-bit CRT scanlines + subtle vignette post-overlay (OFF / LIGHT / HEAVY).

var _rect: ColorRect
var _mat: ShaderMaterial

const SHADER_CODE := """
shader_type canvas_item;
uniform float strength : hint_range(0.0, 1.0) = 0.28;
uniform float line_count : hint_range(120.0, 480.0) = 240.0;

void fragment() {
	float s = sin(UV.y * line_count * 3.14159265) * 0.5 + 0.5;
	float line_alpha = (1.0 - s) * strength;
	vec2 d = UV - vec2(0.5);
	float vig = dot(d, d) * strength * 0.85;
	COLOR = vec4(0.0, 0.0, 0.0, clamp(line_alpha + vig, 0.0, 0.65));
}
"""


func _ready() -> void:
	layer = 100
	_rect = ColorRect.new()
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = SHADER_CODE
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_rect.material = _mat
	add_child(_rect)
	Game.settings_changed.connect(_apply)
	_apply()


func _apply() -> void:
	var mode := int(Game.settings.scanlines)
	_rect.visible = mode > 0
	if mode == 1:
		_mat.set_shader_parameter("strength", 0.11)
	elif mode == 2:
		_mat.set_shader_parameter("strength", 0.26)
