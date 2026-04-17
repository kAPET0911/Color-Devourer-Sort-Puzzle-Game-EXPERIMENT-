@tool
extends Node3D
class_name  LevelFactory

@export_group("Level IO", "source_")
@export_file("*.png", "*.vox") var source_file: String
@export_dir var save_directory: String = "res://data/levels/"

@export_group("Rules & Modes")
@export var is_bonus_level: bool = false
@export var bonus_time_limit: float = 45.0
@export var max_tray_capacity: int = 200

@export_group("Queue Settings")
@export_subgroup("Layout")
@export_range(3, 6) var active_columns: int = 3
@export var cube_spacing: float = 1.0
@export_subgroup("Storage")
@export var max_bucket_capacity: int = 30

@export_group("Editor Visuals")
@export var block_preview_scene: PackedScene
@export var visualizer: LevelVisualizer
@export_node_path("Node3D") var decorations_container: NodePath

@export_group("Factory Actions")
@export_tool_button("Preview Voxels", "PlayScene")
var btn_preview = _preview_voxels
@export_tool_button("Clear Voxels", "Clear")
var btn_clear = _reset_preview
@export_tool_button("Sync Decorations", "VisualShaderNodeColorUniform")
var btn_sync = _sync_decorations
@export_tool_button("Save Level Data", "Save")
var btn_save = _generate_and_save

func _reset_preview() -> void:
	#for child in get_children():
		#if child.name == "PreviewBlocks":
			#child.queue_free()
	if visualizer:
		visualizer.clear_level()
func _check_inputs() -> void:
	if source_file == "" or not block_preview_scene:
		printerr("[LevelFactory] Missing source file or preview block scene!")
		return
	if not visualizer:
		printerr('[LevelFactory] Missing Visualizer!')
		return
func _preview_voxels() -> void:
	_check_inputs()
	_reset_preview()
	
	var blocks = _parse_source()
	
	var temp_data = LevelData.new()
	temp_data.block_data = blocks
	visualizer.level_data = temp_data
	visualizer._bake_level()
	print("[LevelFactory] Preview Generated! Now place your decorations.")
func _sync_decorations() -> void:
	if decorations_container.is_empty() or source_file == "": return
	
	var blocks = _parse_source()
	var unique_colors: Array[Color] = []
	for b in blocks:
		if not unique_colors.has(b["color"]):
			unique_colors.append(b["color"])
	
	if unique_colors.is_empty(): return
	
	var container = get_node(decorations_container)
	for child in container.get_children():
		if child is Decoration:
			var random_palette_color = unique_colors.pick_random()
			child.set_color(random_palette_color)
	
	print("[LevelFactory] Decorations successfully synced to level palette!")


func _generate_and_save() -> void:
	_check_inputs()
	
	var blocks = _parse_source()
	if blocks.is_empty(): return
	
	
	var extra_data: Array[Dictionary] = []
	if not decorations_container.is_empty():
		var container = get_node(decorations_container)
		if container:
			for child in container.get_children():
				if child.scene_file_path != "":
					var dec_color = Color.WHITE
					var dec_spawn = 0
					if child is Decoration:
						dec_color = child.color_id
						dec_spawn = child.spawn_amount
						
					extra_data.append({
						"scene_path": child.scene_file_path,
						"transform": child.transform,
						"color": dec_color,
						"spawn_amount": dec_spawn
					})
				else:
					printerr("[LevelFactory] Ignored ", child.name, " (Not a saved scene!)")
	
	var queues = []
	if not is_bonus_level:
		queues = _calculate_queues(blocks, extra_data)
	_save_to_resource(blocks, queues, extra_data)

func _parse_source() -> Array[Dictionary]:
	var actual_path: String = source_file
	if actual_path.begins_with("uid://"):
		actual_path = ResourceUID.get_id_path(ResourceUID.text_to_id(actual_path))
		
	var ext = actual_path.get_extension().to_lower()
	match ext:
		"png": return _parse_png(actual_path)
		"vox": return _parse_vox(actual_path)
		_: printerr("[LevelFactory] Unsupported file format!")
	return []
func _parse_png(path: String) -> Array[Dictionary]:
	var parsed_blocks: Array[Dictionary] = []
	var img = Image.load_from_file(path)
	if not img: return parsed_blocks
	
	var width = img.get_width()
	var height = img.get_height()
	var offset_x = -width * cube_spacing / 2.0
	var offset_y = height * cube_spacing / 2.0
	
	for y in range(height):
		for x in range(width):
			var color = img.get_pixel(x, y)
			# Ignore transparent pixels
			if color.a > 0.1:
				parsed_blocks.append({
					"position": Vector3(x * cube_spacing + offset_x, 0.5, y * cube_spacing - offset_y),
					"color": color
				})
	return parsed_blocks
func _parse_vox(path: String) -> Array[Dictionary]:
	var parsed_blocks: Array[Dictionary] = []
	var file = FileAccess.open(path, FileAccess.READ)
	if not file: return parsed_blocks
	
	# MagicaVoxel binary structure reading
	var header = file.get_buffer(4).get_string_from_ascii()
	if header != "VOX ":
		printerr("[LevelFactory] Invalid .vox file")
		return parsed_blocks
	file.get_32()
	
	var palette: Array = []
	var models: Array = []
	var current_size = Vector3.ZERO
	
	while file.get_position() < file.get_length():
		var chunk_id = file.get_buffer(4).get_string_from_ascii()
		var chunk_content = file.get_32()
		var chunk_children = file.get_32()
		
		if chunk_id == "SIZE":
			current_size = Vector3(file.get_32(), file.get_32(), file.get_32())
		elif chunk_id == "XYZI":
			var num_voxels = file.get_32()
			var voxels = []
			for i in range(num_voxels):
				voxels.append({
					"x": file.get_8(),
					"y": file.get_8(),
					"z": file.get_8(),
					"c": file.get_8() 
				})
			models.append({
				"size": current_size,
				"voxels": voxels
			})
		elif chunk_id == "RGBA":
			for i in range(256):
				var r = file.get_8() / 255.0
				var g = file.get_8() / 255.0
				var b = file.get_8() / 255.0
				var a = file.get_8() / 255.0
				palette.append(Color(r,g,b,a))
		else:
			file.seek(file.get_position() + chunk_content) # Skip unknown chunks :<
	file.close()
	
	var has_palette: bool = palette.size() > 0
	
	for model in models:
		var size_x = model["size"].x
		var size_y = model["size"].y
		var offset_x = -size_x * cube_spacing / 2.0
		var offset_z = -size_y * cube_spacing / 2.0
		
		for v in model["voxels"]:
			var color = Color.WHITE
			if has_palette:
				color = palette[v.c - 1]
			else:
				color = Color(float(v.c) / 255.0, 0.4, 0.8)
			
			var pos: Vector3 = Vector3(
				(v.x * cube_spacing) + offset_x,
				(v.z * cube_spacing) + 0.5,
				(v.y * cube_spacing) + offset_z
			)
			
			parsed_blocks.append({
				"position": pos,
				"color": color
			})
	return parsed_blocks

func _calculate_queues(blocks: Array[Dictionary], decorations: Array[Dictionary]) -> Array:
	var counts = {}
	for b in blocks:
		var col = b["color"]
		counts[col] = counts.get(col, 0) + b.get("volume", 1)
	for d in decorations:
		var col = d["color"]
		counts[col] = counts.get(col, 0) + d.get("spawn_amount", 0)
	
	var all_buckets = []
	for color in counts.keys():
		var total = counts[color]
		var full = total / max_bucket_capacity
		var rem = total % max_bucket_capacity
		
		for i in range(full):
			all_buckets.append({
				"color": color,
				"capacity": max_bucket_capacity
			})
		if rem > 0:
			all_buckets.append({
				"color": color,
				"capacity": rem
			})
	all_buckets.shuffle()
	
	var queues = []
	for i in range(active_columns): queues.append([])
	
	var idx = 0
	for bucket in all_buckets:
		queues[idx].append(bucket)
		idx = (idx + 1) % active_columns
	
	for q in queues: q.shuffle()
	return queues
	
func _save_to_resource(blocks: Array[Dictionary], queues: Array, extra_data: Array[Dictionary]) -> void:
	var dir = DirAccess.open(save_directory)
	if not dir:
		DirAccess.make_dir_absolute(save_directory)
		dir = DirAccess.open(save_directory)
	
	var next_level_num = 1
	dir.list_dir_begin()
	var file_name = dir.get_next()
	
	while file_name != "":
		if file_name.begins_with("Level_") and file_name.ends_with(".tres"):
			var num_str = file_name.replace("Level_", "").replace(".tres", "")
			if num_str.is_valid_int():
				var num = num_str.to_int()
				if num >= next_level_num:
					next_level_num = num + 1
		file_name = dir.get_next()
	dir.list_dir_end()
	
	var level_string_name: String = "Level_" + str(next_level_num)
	if is_bonus_level:
		level_string_name = "Bonus_Level_" + str(next_level_num)
	
	var save_path: String = save_directory + level_string_name + ".tres"
	
	var resource: LevelData = LevelData.new()
	
	resource.level_name = level_string_name
	resource.level_number = next_level_num
	resource.total_blocks = blocks.size()
	resource.is_bonus_level = is_bonus_level
	resource.bonus_time_limit = bonus_time_limit
	resource.max_tray_capacity = max_tray_capacity
	resource.active_columns = active_columns
	resource.block_data = blocks
	resource.queue_blueprint = queues
	
	resource.extra_objects_data = extra_data
	
	ResourceSaver.save(resource, save_path)
	print("[LevelFactory] SUCCESS: ", level_string_name, " created! Total Blocks: ", blocks.size(), " and ", extra_data.size(), " decorations!")
	print("Saved to: ", save_path)
	print("------------------------")
