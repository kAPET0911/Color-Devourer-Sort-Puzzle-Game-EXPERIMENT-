extends RigidBody3D
class_name Block

@onready var mesh = $MeshInstance3D

func _ready() -> void:
	var v_color = get_meta("visual_color", get_meta("color_id", Color.WHITE))
	mesh.set_instance_shader_parameter("block_color", v_color)
	
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	
	mouse_entered.connect(_on_mouse_entered)

func _on_mouse_entered() -> void:
	# TEMP: For testing block physics only.
  # NOTE: Blocks spawn frozen and sleeping by default.
	if freeze:
		freeze = false
