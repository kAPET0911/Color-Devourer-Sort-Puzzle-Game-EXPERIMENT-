@tool
extends Node3D
class_name LevelVisualizer

@export_category("Setup")
@export var block_scene: Array[PackedScene]
@export var level_data: LevelData

@export_category("Tools")
@export_tool_button("Bake Level", "ArrayMesh") 
var bake_btn = _bake_level
@export_tool_button("Clear Level", "Clear")
var clear_btn = clear_level

func clear_level():
	for child in get_children():
		child.queue_free()
	print("[LevelVisualizer] Level cleared!")

func _bake_level():
	if not level_data or block_scene.is_empty():
		printerr("[LevelVisualizer] Missing level data or Block scenes!")
		return
	
	clear_level()
	
	var is_editor: bool = Engine.is_editor_hint()
	var tree_root = get_tree().edited_scene_root if is_editor else null
	
	for data in level_data.block_data:
		var shape_idx = data.get("shape_index", 0)
		shape_idx = min(shape_idx, block_scene.size() - 1)
		
		var block = block_scene[shape_idx].instantiate()
		add_child(block)
		if is_editor: block.owner = tree_root
		
		block.position = data["position"]
		
		var base_color: Color = data["color"]
		block.set_meta("color_id", base_color)
		block.set_meta("volume", data.get("volume", 1))
		
		var mesh_inst = block.get_node_or_null("MeshInstance3D")
		if mesh_inst:
			var visual_color: Color = base_color
			var shade_type: int = randi() % 10
			match shade_type:
				1: visual_color = base_color.darkened(0.12)
				2: visual_color = base_color.lightened(0.12)
			mesh_inst.set_instance_shader_parameter("block_color", visual_color)
			block.set_meta("visual_color", visual_color)
		
		#if not is_editor:
			#block.sleeping = true
			#block.freeze = true
	
	for extra in level_data.extra_objects_data:
		var scene = load(extra["scene_path"])
		if scene:
			var obj = scene.instantiate()
			add_child(obj)
			if is_editor: obj.owner = tree_root
			
			obj.transform  = extra["transform"]
			if obj is Decoration:
				obj.color_id = extra["color"]
				obj.spawn_amount = extra["spawn_amount"]
				if obj.has_method("set_color"):
					obj.set_color(extra["color"])
	
	print("[LevelVisualizer] Spawned ", level_data.total_blocks, " block and ", level_data.extra_objects_data.size(), " decorations!")
