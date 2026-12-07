extends Node
## Batch 2 Full-Map Restyle: Mainland terrain & retaining walls, 480 roads/bridges,
## cloud routes/sky islands, oceans, nearshore lagoons, coral reefs, shallow rivers & beds.
## Preserves Batch 1 pilot restyled materials and supports --restyle=0 clean fallback.

const MCTex = preload("res://scripts/renewal/restyle/mc_tex.gd")
const FrameBudget = preload("res://scripts/renewal/frame_budget.gd")
const CapePaving = preload("res://scripts/renewal/restyle/cape_paving.gd")

const SH_TERRAIN := preload("res://scripts/renewal/restyle/shaders/mc_mainland_terrain.gdshader")
const SH_TERRAIN_CUT := preload("res://scripts/renewal/restyle/shaders/mc_mainland_terrain_cut.gdshader")
const SH_ROAD := preload("res://scripts/renewal/restyle/shaders/mc_road_paving.gdshader")
const SH_OCEAN := preload("res://scripts/renewal/restyle/shaders/mc_ocean_reimagined.gdshader")
const SH_NEARSHORE := preload("res://scripts/renewal/restyle/shaders/mc_nearshore_reimagined.gdshader")
const SH_RIVER_WATER := preload("res://scripts/renewal/restyle/shaders/mc_river_water_reimagined.gdshader")
const SH_RIVER_BED := preload("res://scripts/renewal/restyle/shaders/mc_river_bed_reimagined.gdshader")
const SH_CLOUD := preload("res://scripts/renewal/restyle/shaders/mc_cloud_block.gdshader")
const B01_PLAZA_JSON := "res://data/renewal/b01_plaza.json"
const RIBBON_CACHE := "res://data/renewal/spawn_ribbons/"
const LEGACY_RIBBON_CACHE := "res://scripts/renewal/rebuild/assets/spawn_ribbons/"

var _b01_cfg := {}
var _cut_cells := {
	"Cell_2_2": true, "Cell_3_2": true, "Cell_3_3": true,
	"TerrainStrata_2_2": true, "TerrainStrata_3_2": true, "TerrainStrata_3_3": true,
	"Cell_1_4": true, "Cell_2_4": true, "Cell_3_4": true,
	"Cell_1_5": true, "Cell_2_5": true, "Cell_3_5": true,
	"TerrainStrata_1_4": true, "TerrainStrata_2_4": true, "TerrainStrata_3_4": true,
	"TerrainStrata_1_5": true, "TerrainStrata_2_5": true, "TerrainStrata_3_5": true,
}

var layer: Node
var enabled := true
var _applied := false
var _mats := {}
var _far_mats := {}
var _pending: Array[WeakRef] = []
var _stats := {"terrain": 0, "road_chunks": 0, "water": 0, "sky_clouds": 0, "site_fixes": 0, "ribbon_tris_removed": 0}
var _audit_printed := false
var _audited_oceans := {}
var _last_night_f := -1.0
var _night_check_accum := 0.0
var _lamp_mats: Array[StandardMaterial3D] = []
var _lamps_scanned := false
var _ribbon_cache_ready := false
var _ribbon_grid := {}
var _ribbon_aprons: Array[Dictionary] = []
var _ribbon_bridges: Array[Rect2] = []
var _bake_ribbons := false
var _spawn_ribbons: Dictionary = {}
var _cape_coverage: ImageTexture

var _sky_routes_restyled := false

func setup(owner_layer: Node) -> void:
	layer = owner_layer
	for a in OS.get_cmdline_user_args():
		if a == "--restyle=0":
			enabled = false
		elif a == "--bake-spawn-ribbons":
			_bake_ribbons = true

func apply() -> void:
	if not enabled or _applied or layer == null:
		return
	_applied = true
	if not _bake_ribbons:
		for cache_dir in [RIBBON_CACHE, LEGACY_RIBBON_CACHE]:
			if not DirAccess.dir_exists_absolute(cache_dir):
				continue
			for file in DirAccess.get_files_at(cache_dir):
				if file.ends_with(".res"):
					var bk := file.get_basename()
					if not _spawn_ribbons.has(bk):
						_spawn_ribbons[bk] = load(cache_dir + file)
	var roads: Node = layer.get("roads")
	if roads != null and bool(roads.get("built")):
		_cape_coverage = CapePaving.coverage(roads.get("groups"))
	_init_materials()
	_disable_legacy_terrain_appearance()
	_restyle_terrain_existing()
	_restyle_site_fixes()
	_restyle_roads()
	_restyle_water_existing()
	apply_sky_expansion_late()
	var atm = layer.get("restyle_atmosphere")
	if atm != null and atm.has_method("apply_preset"):
		atm.apply_preset(int(atm.get("active_preset")), false)
	var disp: Variant = layer.get("stream_dispatcher") if layer != null else null
	if disp != null and disp.has_method("register_handler"):
		disp.call("register_handler", 2, "batch2_restyle", Callable(self, "_on_dispatch_cell"), Callable(), Rect2i(), true, true, false)
	else:
		get_tree().node_added.connect(_on_node_added)
	print("BATCH2_RESTYLE_APPLIED ", _stats)


func apply_sky_expansion_late() -> void:
	if not enabled or _sky_routes_restyled or layer == null:
		return
	if layer.get("sky_expansion") == null:
		return
	_sky_routes_restyled = true
	_restyle_sky_routes_and_islands()


func restyle_roads_late() -> void:
	if not enabled or not _applied:
		return
	_restyle_roads()


func restyle_water_late() -> void:
	if not enabled or not _applied:
		return
	_restyle_water_existing()

func _init_materials() -> void:
	_mats["terrain_near"] = _make_mainland_terrain_mat(0.0, Color.WHITE, true, 1.25, 0.0, 0.0, 1.0)
	_mats["terrain_far"] = _make_mainland_terrain_mat(1.0, Color.WHITE, true, 1.25, 0.0, 0.0, 1.0)
	_mats["terrain_sky"] = _make_mainland_terrain_mat(0.0, Color.WHITE, false, -200.0, 1.0, 0.0, 0.55)
	_mats["terrain_sky_grass"] = _make_mainland_terrain_mat(0.0, Color.WHITE, false, -200.0, 2.0, 0.0, 0.55)
	var near_cut := _make_mainland_terrain_mat(0.0, Color.WHITE, true, 1.25, 0.0, 0.0, 1.0, SH_TERRAIN_CUT)
	var ribbon := _make_mainland_terrain_mat(0.0, Color.WHITE, true, 1.25, 3.0, 0.0, 1.0, SH_TERRAIN_CUT)
	ribbon.set_shader_parameter("is_legacy_paving", true)
	_apply_cape_paving(ribbon)
	_apply_cape_paving(near_cut)
	var bay: Dictionary = layer.world.get("spec").get("bay_layout", {})
	var pool: Dictionary = bay.get("play_pool", {})
	if not pool.is_empty():
		var pcut := Vector4(pool.center[0], pool.center[2], float(pool.size[0]) * 0.5, float(pool.size[1]) * 0.5)
		ribbon.set_shader_parameter("pool_cut", pcut)
		ribbon.set_shader_parameter("pool_water_y", float(bay.sea_y) + float(pool.water_h_sea))
		near_cut.set_shader_parameter("pool_cut", pcut)
		near_cut.set_shader_parameter("pool_water_y", float(bay.sea_y) + float(pool.water_h_sea))
		var pcx := floori(float(pool.center[0]) / 96.0)
		var pcz := floori(float(pool.center[2]) / 96.0)
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				_cut_cells["Cell_%d_%d" % [pcx + dx, pcz + dz]] = true
				_cut_cells["TerrainStrata_%d_%d" % [pcx + dx, pcz + dz]] = true
	_apply_plaza_cuts(near_cut)
	_apply_plaza_cuts(ribbon)
	near_cut.set_shader_parameter("coral_bay_cut", Vector4(225.0, 456.0, 86.0, 62.0))
	_mats["terrain_near_cut"] = near_cut
	var far_cut := _make_mainland_terrain_mat(1.0, Color.WHITE, true, 1.25, 0.0, 0.0, 1.0, SH_TERRAIN_CUT)
	far_cut.set_shader_parameter("coral_bay_cut", Vector4(225.0, 456.0, 86.0, 62.0))
	_mats["terrain_far_cut"] = far_cut
	_mats["terrain_paving"] = ribbon
	var spawn_ribbon: ShaderMaterial = ribbon.duplicate()
	spawn_ribbon.set_shader_parameter("clip_spawn_ribbon", true)
	_mats["spawn_ribbon"] = MCTex.register_mat(spawn_ribbon)
	_mats["terrain_retaining"] = _make_mainland_terrain_mat(0.0, Color.WHITE, false, -200.0, 0.0, 1.0, 1.0)
	_mats["site_stone"] = MCTex.make_arch_mat({
		"tex": "block/stone_bricks.png", "scale": 1.0,
		"tint": Color(0.95, 0.93, 0.89), "rough": 0.86, "variation": 0.05
	})
	_mats["site_post"] = MCTex.make_arch_mat({
		"tex": "block/polished_andesite.png", "scale": 1.0,
		"tint": Color(0.94, 0.94, 0.92), "rough": 0.78, "variation": 0.04
	})
	_mats["site_slate"] = MCTex.make_arch_mat({
		"tex": "block/polished_andesite.png", "scale": 1.0,
		"tint": Color(0.76, 0.78, 0.81), "rough": 0.82, "variation": 0.05
	})
	_mats["site_sandstone"] = MCTex.make_arch_mat({
		"tex": "block/cut_sandstone.png", "scale": 1.0,
		"tint": Color(0.98, 0.96, 0.92), "rough": 0.80, "variation": 0.04
	})
	_mats["road_0"] = _make_road_mat(0, "block/stone_bricks.png", "block/polished_andesite.png", "block/gravel.png", Color(0.92, 0.94, 0.96), 1.32, 0.72, 0.42)
	_mats["road_1"] = _make_road_mat(1, "block/terracotta.png", "block/smooth_stone.png", "block/sandstone_top.png", Color(0.96, 0.91, 0.84), 0.84, 0.84, 0.44)
	_mats["road_2"] = _make_road_mat(2, "block/gravel.png", "block/mossy_cobblestone.png", "block/coarse_dirt.png", Color(0.92, 0.89, 0.83), 1.0, 1.0, 0.25)
	_mats["river_water"] = _make_river_water_mat()
	_mats["river_bed"] = _make_river_bed_mat()
	_mats["sky_water"] = MCTex.make_water_mat(Color(0.24, 0.72, 0.82), 0.72, 0.85)

	_mats["cloud_block"] = MCTex.make_arch_mat({
		"tex": "block/white_wool.png",
		"local": false, "scale": 0.75, "tint": Color(0.88, 0.93, 0.98),
		"rough": 0.92, "emit": 0.0, "variation": 0.09, "double_sided": true
	})

	_mats["sky_wood"] = MCTex.make_arch_mat({"tex": "block/oak_planks.png", "local": false, "scale": 0.85, "tint": Color(1.0, 0.96, 0.88), "rough": 0.78, "variation": 0.06, "double_sided": true})
	_mats["sky_edge"] = MCTex.make_arch_mat({"tex": "block/dark_oak_planks.png", "local": false, "scale": 0.85, "tint": Color(0.96, 0.94, 0.90), "rough": 0.80, "variation": 0.05, "double_sided": true})
	_mats["sky_stone"] = MCTex.make_arch_mat({"tex": "block/stone_bricks.png", "local": false, "scale": 0.85, "tint": Color(0.96, 0.97, 1.0), "rough": 0.82, "variation": 0.06, "double_sided": true})
	_mats["sky_jade"] = MCTex.make_arch_mat({"tex": "block/prismarine_bricks.png", "local": false, "scale": 0.85, "tint": Color(0.92, 1.0, 0.98), "rough": 0.65, "metal": 0.12, "variation": 0.05, "double_sided": true})
	_mats["route_deck"] = MCTex.make_arch_mat({"tex": "block/oak_planks.png", "local": false, "scale": 0.75, "tint": Color(0.96, 0.84, 0.64), "rough": 0.78, "variation": 0.08, "double_sided": true})
	_mats["route_jade"] = MCTex.make_arch_mat({"tex": "block/prismarine_bricks.png", "local": false, "scale": 0.75, "tint": Color(0.62, 0.96, 0.88), "rough": 0.66, "variation": 0.07, "double_sided": true})
	_mats["route_stone"] = MCTex.make_arch_mat({"tex": "block/stone_bricks.png", "local": false, "scale": 0.75, "tint": Color(0.82, 0.86, 0.92), "rough": 0.82, "variation": 0.08, "double_sided": true})
	_mats["route_cloud"] = MCTex.make_arch_mat({"tex": "block/stone_bricks.png", "local": false, "scale": 0.75, "tint": Color(0.90, 0.95, 1.00), "rough": 0.84, "emit": 0.0, "variation": 0.08, "double_sided": true})
	_mats["sky_cloud_trim"] = MCTex.make_arch_mat({"tex": "block/white_wool.png", "local": false, "scale": 0.75, "tint": Color(0.90, 0.95, 0.99), "rough": 0.88, "emit": 0.0, "variation": 0.06, "double_sided": true})
	_mats["sky_gold"] = MCTex.make_arch_mat({"tex": "block/gold_block.png", "scale": 1.0, "tint": Color(1.0, 0.96, 0.84), "rough": 0.36, "metal": 0.72, "specular": 0.55, "variation": 0.03, "double_sided": true})
	_mats["sky_light"] = MCTex.make_arch_mat({
		"tex": "block/sea_lantern.png", "scale": 1.0, "rough": 0.35,
		"frames": 5.0, "fps": 2.2,
		"emit": 0.95, "emit_night": 1.85, "emit_col": Color(0.84, 0.98, 1.0), "variation": 0.02
	})
	var ward_mat := StandardMaterial3D.new()
	ward_mat.albedo_texture = MCTex.tex("block/light_blue_stained_glass.png", false)
	ward_mat.albedo_color = Color(0.88, 0.97, 1.0, 0.48)
	ward_mat.roughness = 0.25
	ward_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ward_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_mats["sky_ward"] = ward_mat

func _make_mainland_terrain_mat(far_val: float, _albedo_tint: Color, use_masks: bool = true, sand_y: float = 1.25, sky_mode: float = 0.0, retaining_val: float = 0.0, scale_val: float = 1.0, shader_override: Shader = null) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader_override if shader_override != null else SH_TERRAIN
	mat.set_shader_parameter("tex_grass_top", MCTex.tex("block/grass_block_top.png"))
	mat.set_shader_parameter("tex_grass_side", MCTex.tex("block/grass_block_side_overlay.png"))
	mat.set_shader_parameter("tex_dirt", MCTex.tex("block/dirt.png"))
	mat.set_shader_parameter("tex_sand", MCTex.tex("block/sand.png"))
	mat.set_shader_parameter("tex_stone", MCTex.tex("block/stone.png"))
	mat.set_shader_parameter("tex_andesite", MCTex.tex("block/andesite.png"))
	mat.set_shader_parameter("tex_cobble", MCTex.tex("block/cobblestone.png"))
	mat.set_shader_parameter("tex_stone_bricks", MCTex.tex("block/stone_bricks.png"))
	mat.set_shader_parameter("tex_deepslate", MCTex.tex("block/deepslate.png"))
	mat.set_shader_parameter("tex_gravel", MCTex.tex("block/gravel.png"))
	mat.set_shader_parameter("tex_coral", MCTex.tex("block/brain_coral_block.png"))
	mat.set_shader_parameter("tex_wood", MCTex.tex("block/oak_planks.png"))
	mat.set_shader_parameter("far_mode", far_val)
	mat.set_shader_parameter("retaining_mode", retaining_val)
	mat.set_shader_parameter("use_vertex_masks", 1.0 if use_masks else 0.0)
	mat.set_shader_parameter("sky_island_mode", sky_mode)
	mat.set_shader_parameter("tex_scale", scale_val)
	mat.set_shader_parameter("sea_sand_y", sand_y)
	return MCTex.register_mat(mat)

func _make_road_mat(road_kind: int, main_p: String, curb_p: String, alt_p: String, tint_col: Color, brick_w: float, brick_h: float, seam_str: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SH_ROAD
	mat.set_shader_parameter("road_tex", MCTex.tex(main_p))
	mat.set_shader_parameter("curb_tex", MCTex.tex(curb_p))
	mat.set_shader_parameter("gravel_tex", MCTex.tex(alt_p))
	mat.set_shader_parameter("grass_tex", MCTex.tex("block/grass_block_top.png"))
	mat.set_shader_parameter("dirt_tex", MCTex.tex("block/dirt.png"))
	mat.set_shader_parameter("tint_color", Vector3(tint_col.r, tint_col.g, tint_col.b))
	mat.set_shader_parameter("tile_scale", 1.0)
	mat.set_shader_parameter("road_kind", float(road_kind))
	mat.set_shader_parameter("is_gravel", 1.0 if road_kind == 2 else 0.0)
	mat.set_shader_parameter("brick_w", brick_w)
	mat.set_shader_parameter("brick_h", brick_h)
	mat.set_shader_parameter("seam_strength", seam_str)
	mat.set_shader_parameter("z_bias", 0.005)
	return MCTex.register_mat(mat)

func _make_river_water_mat() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SH_RIVER_WATER
	mat.set_shader_parameter("water_flow_tex", MCTex.tex("block/water_flow.png"))
	mat.set_shader_parameter("water_still_tex", MCTex.tex("block/water_still.png"))
	return MCTex.register_mat(mat)

func _make_river_bed_mat() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SH_RIVER_BED
	mat.set_shader_parameter("tex_gravel", MCTex.tex("block/gravel.png"))
	mat.set_shader_parameter("tex_sand", MCTex.tex("block/sand.png"))
	mat.set_shader_parameter("tex_mossy", MCTex.tex("block/mossy_cobblestone.png"))
	mat.set_shader_parameter("tex_dirt", MCTex.tex("block/dirt.png"))
	mat.set_shader_parameter("tex_grass_top", MCTex.tex("block/grass_block_top.png"))
	mat.set_shader_parameter("tex_stone", MCTex.tex("block/stone.png"))
	mat.set_shader_parameter("tex_scale", 1.0)
	return MCTex.register_mat(mat)

func _is_restyle_mat(mat: Material) -> bool:
	if mat is ShaderMaterial:
		var sh: Shader = (mat as ShaderMaterial).shader
		return sh != null and sh.resource_path.contains("/restyle/shaders/")
	return false

func _disable_legacy_terrain_appearance() -> void:
	var roots: Array[Node] = []
	if layer != null:
		roots.append(layer)
	if layer != null and layer.world != null:
		roots.append(layer.world)
	for r in roots:
		for n in r.find_children("*", "Node", true, false):
			var scr: Script = n.get_script() as Script
			if scr != null and scr.resource_path.ends_with("terrain_appearance.gd"):
				n.set_process(false)
				n.set("_pending", [])
				var tree := n.get_tree()
				if tree != null and n.has_method("_on_node_added"):
					var cb := Callable(n, "_on_node_added")
					if tree.node_added.is_connected(cb):
						tree.node_added.disconnect(cb)

func _restyle_terrain_existing() -> void:
	if layer.world != null:
		_scan_terrain_tree(layer.world)

func _scan_terrain_tree(root: Node) -> void:
	if root is MeshInstance3D:
		_try_restyle_terrain_node(root as MeshInstance3D)
	for c in root.get_children():
		_scan_terrain_tree(c)

func _is_batch1_protected(node: Node) -> bool:
	var cur: Node = node
	var hops := 0
	while cur != null and hops < 8:
		var nm := str(cur.name)
		if nm.begins_with("CelestialRealm") or nm.begins_with("CloudCourt") or nm.begins_with("AuthoredGateSlice") or nm.begins_with("SeaBridge") or nm.begins_with("S1_Landform_Terraced"):
			return true
		cur = cur.get_parent()
		hops += 1
	return false

func _ensure_ribbon_corridor_cache() -> void:
	if _ribbon_cache_ready:
		return
	var corridors: Array = []
	if layer != null:
		var roads_node: Variant = layer.get("roads")
		if roads_node != null and (roads_node as Object).has_method("get_rebuilt_corridors"):
			var res: Variant = (roads_node as Object).call("get_rebuilt_corridors")
			if res is Array:
				corridors = res as Array
		if corridors.is_empty() and layer.world != null and layer.world.has_meta("rebuilt_road_corridors"):
			var meta_c: Variant = layer.world.get_meta("rebuilt_road_corridors")
			if meta_c is Array:
				corridors = meta_c as Array
	if corridors.is_empty():
		return
	_ribbon_cache_ready = true
	_ribbon_grid.clear()
	_ribbon_aprons.clear()
	_ribbon_bridges.clear()

	# Protected wooden canal bridge corridor (SB950 reaches x=279.10; never clip bridge planks)
	var cb: Dictionary = _load_b01_plaza_cfg().get("canal_bridge", {})
	var b_x0 := float(cb.get("min_x", 258.5))
	var b_x1 := float(cb.get("max_x", 279.1))
	var b_z0 := float(cb.get("min_z", 248.4))
	var b_z1 := float(cb.get("max_z", 254.6))
	_ribbon_bridges.append(Rect2(b_x0, b_z0, b_x1 - b_x0, b_z1 - b_z0))
	# B01 veranda, bridge-head sill, expanded south forecourt, and east river-trench aprons
	var cfg := _load_b01_plaza_cfg()
	var po: Dictionary = cfg.get("portico", {})
	var fc: Dictionary = cfg.get("forecourt", {})
	var bs: Dictionary = cfg.get("bridge_sill", {})
	var tr: Dictionary = cfg.get("east_trench_deck", {})
	for r_dict in [po, fc, bs, tr]:
		if not r_dict.is_empty():
			var x0 := float(r_dict.get("min_x", 0.0))
			var x1 := float(r_dict.get("max_x", 0.0))
			var z0 := float(r_dict.get("min_z", 0.0))
			var z1 := float(r_dict.get("max_z", 0.0))
			if x1 > x0 and z1 > z0:
				_ribbon_aprons.append({"rect": Rect2(x0, z0, x1 - x0, z1 - z0), "min_y": 2.0, "max_y": 3.95})
	if layer != null and layer.world != null:
		var spec_var: Variant = layer.world.get("spec")
		if spec_var is Dictionary:
			var bay_var: Variant = (spec_var as Dictionary).get("bay_layout", {})
			if bay_var is Dictionary:
				var docks_var: Variant = (bay_var as Dictionary).get("docks", [])
				if docks_var is Array:
					for d in (docks_var as Array):
						if d is Array and (d as Array).size() >= 3:
							var da := d as Array
							var dx := float(da[0])
							var dz := float(da[2])
							_ribbon_aprons.append({"rect": Rect2(dx - 2.25, dz - 2.25, 4.5, 4.5), "min_y": -1.0, "max_y": 12.0})

	var cell_sz := 24.0
	for item in corridors:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var cd := item as Dictionary
		var w := float(cd.get("width", 0.0))
		if w <= 0.1:
			continue
		var pts_var: Variant = cd.get("points", [])
		if not (pts_var is Array):
			continue
		var pts := pts_var as Array
		if pts.size() < 2:
			continue
		var half := w * 0.5 + 1.15
		var is_bridge := bool(cd.get("bridge", false))
		if is_bridge:
			var bmin_x := 1e9
			var bmax_x := -1e9
			var bmin_z := 1e9
			var bmax_z := -1e9
			for pv in pts:
				if pv is Vector3:
					var vp := pv as Vector3
					bmin_x = minf(bmin_x, vp.x)
					bmax_x = maxf(bmax_x, vp.x)
					bmin_z = minf(bmin_z, vp.z)
					bmax_z = maxf(bmax_z, vp.z)
			if bmax_x >= bmin_x:
				_ribbon_bridges.append(Rect2(bmin_x - half, bmin_z - half, (bmax_x - bmin_x) + half * 2.0, (bmax_z - bmin_z) + half * 2.0))
			continue
		for i in range(pts.size() - 1):
			var p0_v: Variant = pts[i]
			var p1_v: Variant = pts[i + 1]
			if not (p0_v is Vector3) or not (p1_v is Vector3):
				continue
			var p0 := p0_v as Vector3
			var p1 := p1_v as Vector3
			var seg := {
				"ax": p0.x, "az": p0.z, "ay": p0.y,
				"bx": p1.x, "bz": p1.z, "by": p1.y,
				"half": half,
			}
			var cx0 := floori((minf(p0.x, p1.x) - half) / cell_sz)
			var cx1 := floori((maxf(p0.x, p1.x) + half) / cell_sz)
			var cz0 := floori((minf(p0.z, p1.z) - half) / cell_sz)
			var cz1 := floori((maxf(p0.z, p1.z) + half) / cell_sz)
			for cx in range(cx0, cx1 + 1):
				for cz in range(cz0, cz1 + 1):
					var ck := Vector2i(cx, cz)
					if not _ribbon_grid.has(ck):
						_ribbon_grid[ck] = []
					(_ribbon_grid[ck] as Array).append(seg)

func _is_ribbon_pt_protected(wpos: Vector3) -> bool:
	var p2 := Vector2(wpos.x, wpos.z)
	for br in _ribbon_bridges:
		if br.has_point(p2):
			return true
	return false

func _is_ribbon_pt_overlapping(wpos: Vector3, extra_margin: float = 0.0) -> bool:
	var p2 := Vector2(wpos.x, wpos.z)
	for ap in _ribbon_aprons:
		var r: Rect2 = ap["rect"]
		if r.has_point(p2) and wpos.y >= float(ap["min_y"]) and wpos.y <= float(ap["max_y"]):
			return true
	var cell := Vector2i(floori(wpos.x / 24.0), floori(wpos.z / 24.0))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var bucket: Variant = _ribbon_grid.get(Vector2i(cell.x + dx, cell.y + dz), null)
			if bucket == null:
				continue
			for seg_v in (bucket as Array):
				var seg := seg_v as Dictionary
				var a := Vector2(float(seg["ax"]), float(seg["az"]))
				var b := Vector2(float(seg["bx"]), float(seg["bz"]))
				var near := Geometry2D.get_closest_point_to_segment(p2, a, b)
				var max_r := float(seg["half"]) + extra_margin
				if p2.distance_squared_to(near) <= max_r * max_r:
					var seg_l := a.distance_to(b)
					var frac := a.distance_to(near) / maxf(0.01, seg_l)
					var sy := lerpf(float(seg["ay"]), float(seg["by"]), frac)
					if absf(wpos.y - sy) <= 0.90:
						return true
	return false

func _spawn_ribbon_overlaps(wpos: Vector3) -> bool:
	var cfg := _load_b01_plaza_cfg()
	var bs: Dictionary = cfg.get("bridge_sill", {})
	var fc: Dictionary = cfg.get("forecourt", {})
	var x0 := float(bs.get("min_x", 278.7))
	var x1 := float(fc.get("max_x", 294.8)) + 0.5
	var z0 := float(bs.get("min_z", 248.55))
	var z1 := float(fc.get("max_z", 255.6)) + 0.4
	return wpos.x >= x0 and wpos.x <= x1 and wpos.z >= z0 and wpos.z <= z1 \
		and wpos.y >= 3.35 and wpos.y <= 3.95 and _is_ribbon_pt_overlapping(wpos, 0.10)

func _clip_overlapping_ribbon_mesh(mi: MeshInstance3D) -> void:
	if mi.has_meta("_ribbon_clipped") or not (mi.mesh is ArrayMesh):
		return
	var key := mi.mesh.resource_path.sha256_text().substr(0, 24)
	if not _bake_ribbons:
		mi.set_meta("_ribbon_clipped", true)
		if _spawn_ribbons.has(key):
			mi.mesh = _spawn_ribbons[key]
		return
	_ensure_ribbon_corridor_cache()
	if not _ribbon_cache_ready:
		return
	mi.set_meta("_ribbon_clipped", true)
	var src := mi.mesh as ArrayMesh
	var sc := src.get_surface_count()
	if sc <= 0:
		return
	var xform := mi.global_transform
	var basis := xform.basis
	var any_removed := false
	var kept_tris_total := 0
	var rebuilt_surfaces: Array[Dictionary] = []

	for s in range(sc):
		var prim: Mesh.PrimitiveType = src.surface_get_primitive_type(s)
		var arrays := src.surface_get_arrays(s)
		if prim != Mesh.PRIMITIVE_TRIANGLES or arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null:
			rebuilt_surfaces.append({"prim": prim, "arrays": arrays, "mat": src.surface_get_material(s)})
			kept_tris_total += 1
			continue
		var verts := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var norms_var: Variant = arrays[Mesh.ARRAY_NORMAL]
		var has_norms := norms_var is PackedVector3Array and (norms_var as PackedVector3Array).size() == verts.size()
		var norms := (norms_var as PackedVector3Array) if has_norms else PackedVector3Array()
		var cols_var: Variant = arrays[Mesh.ARRAY_COLOR]
		var has_cols := cols_var is PackedColorArray and (cols_var as PackedColorArray).size() == verts.size()
		var cols := (cols_var as PackedColorArray) if has_cols else PackedColorArray()
		var idx_var: Variant = arrays[Mesh.ARRAY_INDEX]
		var has_idx := idx_var is PackedInt32Array and (idx_var as PackedInt32Array).size() >= 3
		var src_idx := (idx_var as PackedInt32Array) if has_idx else PackedInt32Array()
		var tri_count := (src_idx.size() / 3) if has_idx else (verts.size() / 3)
		var kept_idx := PackedInt32Array()
		var surf_removed := 0

		for t in range(tri_count):
			var i0 := src_idx[t * 3] if has_idx else (t * 3)
			var i1 := src_idx[t * 3 + 1] if has_idx else (t * 3 + 1)
			var i2 := src_idx[t * 3 + 2] if has_idx else (t * 3 + 2)
			var w0 := xform * verts[i0]
			var w1 := xform * verts[i1]
			var w2 := xform * verts[i2]
			var wc := (w0 + w1 + w2) / 3.0

			var is_up := false
			if has_norms:
				var ny := ((basis * norms[i0]).normalized().y + (basis * norms[i1]).normalized().y + (basis * norms[i2]).normalized().y) / 3.0
				is_up = ny > 0.72
			else:
				var fn := (w1 - w0).cross(w2 - w0)
				is_up = fn.length_squared() > 1e-10 and absf(fn.normalized().y) > 0.72

			var drop_tri := false
			if is_up:
				var keep_green := false
				if has_cols:
					var ac := (cols[i0] + cols[i1] + cols[i2]) / 3.0
					if ac.g > ac.r + 0.025 or ac.b > ac.r + 0.02:
						keep_green = true
				if _spawn_ribbon_overlaps(wc) or (_spawn_ribbon_overlaps(w0) and (_spawn_ribbon_overlaps(w1) or _spawn_ribbon_overlaps(w2))):
					drop_tri = true
				elif not keep_green:
					if not _is_ribbon_pt_protected(wc):
						if _is_ribbon_pt_overlapping(wc, 0.0):
							drop_tri = true
						else:
							var hit_cnt := 0
							if _is_ribbon_pt_overlapping(w0, -0.15):
								hit_cnt += 1
							if _is_ribbon_pt_overlapping(w1, -0.15):
								hit_cnt += 1
							if _is_ribbon_pt_overlapping(w2, -0.15):
								hit_cnt += 1
							if hit_cnt >= 2:
								drop_tri = true
			if drop_tri:
				any_removed = true
				surf_removed += 1
				_stats["ribbon_tris_removed"] = int(_stats.get("ribbon_tris_removed", 0)) + 1
			else:
				kept_idx.append(i0)
				kept_idx.append(i1)
				kept_idx.append(i2)
				kept_tris_total += 1

		if kept_idx.size() >= 3:
			var new_arrays := arrays.duplicate()
			new_arrays[Mesh.ARRAY_INDEX] = kept_idx
			rebuilt_surfaces.append({"prim": prim, "arrays": new_arrays, "mat": src.surface_get_material(s)})

	if not any_removed:
		return
	if kept_tris_total == 0 or rebuilt_surfaces.is_empty():
		mi.visible = false
		push_error("A spawn ribbon was fully clipped: " + str(mi.get_path()))
		return
	var dst := ArrayMesh.new()
	for s_idx in range(rebuilt_surfaces.size()):
		var sd := rebuilt_surfaces[s_idx]
		var sarrays := sd["arrays"] as Array
		var s_i: int = dst.get_surface_count()
		dst.add_surface_from_arrays(int(sd["prim"]) as Mesh.PrimitiveType, sarrays)
		var smat: Material = sd["mat"]
		if smat != null:
			dst.surface_set_material(s_i, smat)
	mi.mesh = dst
	DirAccess.make_dir_recursive_absolute(RIBBON_CACHE)
	var err := ResourceSaver.save(dst, RIBBON_CACHE + key + ".res")
	if err != OK:
		push_error("Could not bake spawn ribbon %s (%d)" % [key, err])
	else:
		print("SPAWN_RIBBON_BAKED ", key, " ", mi.get_path())

func _try_restyle_terrain_node(mi: MeshInstance3D) -> void:
	if not is_instance_valid(mi) or mi.mesh == null:
		return
	if _is_batch1_protected(mi):
		return
	var nm := str(mi.name)
	var is_near := nm.begins_with("TerrainPartition110_") or nm.begins_with("TerrainStrata_")
	var is_far := nm.begins_with("FarStrata_") or nm.begins_with("DistantIsland")
	var is_ribbon := nm.begins_with("ContinuousRibbon")
	if is_ribbon and mi.get_parent().name in ["Cell_2_2", "Cell_3_2"]:
		_clip_overlapping_ribbon_mesh(mi)
	var uses_legacy_terrain := false
	var uses_paving := is_ribbon
	var sc := mi.mesh.get_surface_count()
	for s in range(sc):
		var am: Material = mi.get_active_material(s)
		if am is ShaderMaterial and (am as ShaderMaterial).shader != null:
			var sp := (am as ShaderMaterial).shader.resource_path
			if sp.ends_with("garden_ground.gdshader") or sp.ends_with("terrain_strata.gdshader") or sp.ends_with("terrain_strata_enhanced.gdshader") or sp.ends_with("terrain_far.gdshader"):
				uses_legacy_terrain = true
			elif sp.ends_with("path_paving_079.gdshader"):
				uses_paving = true
	if not is_near and not is_far and not uses_legacy_terrain and not uses_paving:
		return
	var active0: Material = mi.get_active_material(0)
	if _is_restyle_mat(mi.material_override) or _is_restyle_mat(active0):
		return

	if uses_paving and not is_near and not is_far and not uses_legacy_terrain:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if is_ribbon:
			mi.extra_cull_margin = 24.0
		for s in range(sc):
			var key := "spawn_ribbon" if is_ribbon and mi.get_parent().name in ["Cell_2_2", "Cell_3_2"] else "terrain_paving"
			mi.set_surface_override_material(s, _mats[key])
		mi.material_override = null
		_stats["terrain"] = int(_stats["terrain"]) + 1
		return

	if is_far:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var fp := mi.get_parent()
		var fp_name := String(fp.name) if fp != null else ""
		var coral_far := fp_name in ["Far_1_4", "Far_2_4", "Far_3_4", "Far_1_5", "Far_2_5", "Far_3_5"] \
			or nm.ends_with("_1_4") or nm.ends_with("_2_4") or nm.ends_with("_3_4") \
			or nm.ends_with("_1_5") or nm.ends_with("_2_5") or nm.ends_with("_3_5")
		var fmat: Material = _mats["terrain_far_cut"] if coral_far and _mats.has("terrain_far_cut") else _mats["terrain_far"]
		for s in range(sc):
			mi.set_surface_override_material(s, fmat)
	else:
		var p_node := mi.get_parent()
		var tkey := "terrain_near_cut" if p_node != null and _cut_cells.has(str(p_node.name)) else "terrain_near"
		for s in range(sc):
			mi.set_surface_override_material(s, _mats[tkey])
	mi.material_override = null
	_stats["terrain"] = int(_stats["terrain"]) + 1

func _load_b01_plaza_cfg() -> Dictionary:
	if not _b01_cfg.is_empty():
		return _b01_cfg
	if FileAccess.file_exists(B01_PLAZA_JSON):
		var f := FileAccess.open(B01_PLAZA_JSON, FileAccess.READ)
		if f != null:
			var parsed = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary:
				_b01_cfg = parsed as Dictionary
				return _b01_cfg
	_b01_cfg = {
		"portico": {"min_x": 266.8, "max_x": 293.8, "min_z": 241.5, "max_z": 248.8},
		"bridge_sill": {"min_x": 278.7, "max_x": 280.4, "min_z": 248.55, "max_z": 254.4},
		"forecourt": {"min_x": 278.6, "max_x": 294.8, "min_z": 248.8, "max_z": 255.6},
		"east_trench_deck": {"min_x": 293.3, "max_x": 302.5, "min_z": 236.5, "max_z": 252.2},
		"canal_bridge": {"min_x": 258.5, "max_x": 279.1, "min_z": 248.4, "max_z": 254.6},
	}
	return _b01_cfg

func _apply_plaza_cuts(material: ShaderMaterial) -> void:
	if material == null:
		return
	var cfg := _load_b01_plaza_cfg()
	var fc: Dictionary = cfg.get("forecourt", {})
	var bs: Dictionary = cfg.get("bridge_sill", {})
	var po: Dictionary = cfg.get("portico", {})
	var tr: Dictionary = cfg.get("east_trench_deck", {})
	var x0 := minf(float(bs.get("min_x", 278.7)), float(fc.get("min_x", 278.6)))
	var x1 := maxf(float(fc.get("max_x", 294.8)), 301.4)
	var z0 := minf(float(bs.get("min_z", 248.55)), 248.20)
	var z_west := float(bs.get("max_z", 254.4))
	var z_east := maxf(float(fc.get("max_z", 255.6)), 257.2)
	material.set_shader_parameter("station_cut", Vector4(x0, x1, z0, z_west))
	material.set_shader_parameter("station_cut_east_z", z_east)
	material.set_shader_parameter("portico_cut", Vector4(
		float(po.get("min_x", 266.8)) - 0.3,
		float(po.get("max_x", 293.8)),
		float(po.get("min_z", 241.5)) - 0.5,
		float(po.get("max_z", 248.8))
	))
	material.set_shader_parameter("trench_cut", Vector4(
		float(tr.get("min_x", 293.3)),
		float(tr.get("max_x", 302.5)),
		float(tr.get("min_z", 236.5)),
		float(tr.get("max_z", 252.2))
	))

func _restyle_site_fixes() -> void:
	var targets: Array[Node] = []
	if layer != null:
		targets.append_array(layer.find_children("SiteFixMesh*", "MeshInstance3D", true, false))
	if layer != null and layer.world != null:
		for n in layer.world.find_children("SiteFixMesh*", "MeshInstance3D", true, false):
			if not targets.has(n):
				targets.append(n)
	for n in targets:
		_restyle_site_fix_node(n as MeshInstance3D)

func _restyle_site_fix_node(mi: MeshInstance3D) -> void:
	if mi == null or mi.mesh == null or _is_restyle_mat(mi.material_override):
		return
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var kinds: Variant = mi.get_meta("_site_surface_kinds") if mi.has_meta("_site_surface_kinds") else null
	var sc := mi.mesh.get_surface_count()
	for s in range(sc):
		if kinds is Array and s < (kinds as Array).size():
			var kind := str((kinds as Array)[s])
			if _mats.has("site_" + kind):
				mi.set_surface_override_material(s, _mats["site_" + kind])
				continue
		var old_mat: Material = mi.get_active_material(s)
		if old_mat is StandardMaterial3D:
			var c := (old_mat as StandardMaterial3D).albedo_color
			if c.r > 0.78 and c.g > 0.68 and c.b < 0.62:
				mi.set_surface_override_material(s, _mats["site_sandstone"])
			elif c.get_luminance() < 0.22:
				mi.set_surface_override_material(s, _mats["site_slate"])
			elif c.g < c.r * 0.96 and c.b < c.r * 0.92:
				mi.set_surface_override_material(s, _mats["sky_wood"])
			elif c.get_luminance() < 0.36:
				mi.set_surface_override_material(s, _mats["site_post"])
			else:
				mi.set_surface_override_material(s, _mats["site_stone"])
		else:
			mi.set_surface_override_material(s, _mats["site_stone"])
	_stats["site_fixes"] = int(_stats["site_fixes"]) + 1

func _apply_cape_paving(material: ShaderMaterial) -> void:
	if _cape_coverage == null:
		return
	var area: Rect2 = CapePaving.AREA
	material.set_shader_parameter("cape_rect", Vector4(area.position.x, area.position.y, area.size.x, area.size.y))
	material.set_shader_parameter("cape_coverage", _cape_coverage)
	material.set_shader_parameter("cape_height", Vector2(CapePaving.MIN_HEIGHT, CapePaving.HEIGHT_RANGE))
	material.set_shader_parameter("cape_stone", MCTex.tex("block/stone_bricks.png"))


func _restyle_roads() -> void:
	var roads: Node = layer.get("roads") as Node
	if roads == null:
		return
	var groups = roads.get("groups")
	if groups is Array:
		for i in range(groups.size()):
			var grp = groups[i]
			if grp is Dictionary:
				var old_mat: Material = grp.get("material")
				var base_mat: ShaderMaterial = _mats["road_%d" % mini(i, 2)]
				var new_mat := base_mat.duplicate() as ShaderMaterial
				if old_mat is ShaderMaterial:
					var sm := old_mat as ShaderMaterial
					var gv: Variant = sm.get_shader_parameter("is_gravel")
					if gv != null:
						new_mat.set_shader_parameter("is_gravel", float(gv))
				_apply_cape_paving(new_mat)
				new_mat.set_shader_parameter("pool_cut", _mats["terrain_paving"].get_shader_parameter("pool_cut"))
				new_mat.set_shader_parameter("pool_water_y", _mats["terrain_paving"].get_shader_parameter("pool_water_y"))
				MCTex.register_mat(new_mat)
				grp["material"] = new_mat
				_mats["road_live_%d" % i] = new_mat

	for i in range(3):
		var container: Node = null
		if layer != null and layer.world != null:
			container = layer.world.get_node_or_null("RoadRebuild%d" % i)
		if container == null and roads != null:
			container = roads.get_node_or_null("RoadRebuild%d" % i)
		if container == null:
			continue
		var rmat: Material = _mats.get("road_live_%d" % i, _mats["road_%d" % mini(i, 2)])
		for c in container.get_children():
			if c is MeshInstance3D:
				_apply_road_chunk(c as MeshInstance3D, rmat)

func _apply_road_chunk(mi: MeshInstance3D, rmat: Material) -> void:
	if not is_instance_valid(mi):
		return
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = rmat
	if mi.mesh != null:
		for s in range(mi.mesh.get_surface_count()):
			mi.mesh.surface_set_material(s, rmat)
	_stats["road_chunks"] = int(_stats["road_chunks"]) + 1

func _restyle_water_existing() -> void:
	if layer.world == null:
		return
	for nm in ["BackgroundOcean", "CoastalWaterContinuity130"]:
		var n: Node = layer.world.find_child(nm, true, false)
		if n is MeshInstance3D:
			_apply_ocean_mat(n as MeshInstance3D, nm)

	for n in layer.world.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var nname := str(mi.name)
		var old_mat: Material = mi.get_active_material(0)
		if _is_restyle_mat(old_mat):
			continue
		if nname == "NearshoreBand" or nname.begins_with("Reef_"):
			_apply_nearshore_mat(mi, old_mat, nname.begins_with("Reef_"))
		elif nname.begins_with("ShallowRiverWater") or nname == "BayConnectedRivers":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.material_override = _mats["river_water"]
			_stats["water"] = int(_stats["water"]) + 1
		elif nname.begins_with("ShallowRiverBed"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.material_override = _mats["river_bed"]
			_stats["water"] = int(_stats["water"]) + 1
		elif old_mat is ShaderMaterial and (old_mat as ShaderMaterial).shader != null:
			var sp := (old_mat as ShaderMaterial).shader.resource_path
			if sp.ends_with("sky_spring_water.gdshader"):
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.material_override = _mats["sky_water"]
				_stats["water"] = int(_stats["water"]) + 1

	# Also replace templates on NearshoreWater and ShallowRivers so dynamically built parts keep style
	var ns: Node = layer.get("nearshore") as Node
	if ns != null:
		var mb: Variant = ns.get("_mat_band")
		if mb is ShaderMaterial and not _is_restyle_mat(mb):
			ns.set("_mat_band", _clone_nearshore_mat(mb as ShaderMaterial, false))
		var rms: Variant = ns.get("_reef_mats")
		if rms is Array:
			for i in range(rms.size()):
				if rms[i] is ShaderMaterial and not _is_restyle_mat(rms[i]):
					rms[i] = _clone_nearshore_mat(rms[i] as ShaderMaterial, true)

func _apply_ocean_mat(mi: MeshInstance3D, node_name: String) -> void:
	var old_mat: Material = mi.get_active_material(0)
	if _is_restyle_mat(old_mat):
		return
	var mat := ShaderMaterial.new()
	mat.shader = SH_OCEAN
	mat.set_shader_parameter("water_tex", MCTex.tex("block/water_still.png"))
	mat.set_shader_parameter("water_flow_tex", MCTex.tex("block/water_flow.png"))
	mat.set_shader_parameter("sand_tex", MCTex.tex("block/sand.png"))
	mat.set_shader_parameter("coral_tex", MCTex.tex("block/brain_coral_block.png"))
	mat.set_shader_parameter("is_continuity", 1.0 if node_name == "CoastalWaterContinuity130" else 0.0)
	mat.set_shader_parameter("fresnel_strength", 0.48)
	mat.set_shader_parameter("wave_normal_strength", 0.10)
	var rmask: Variant = null
	if old_mat is ShaderMaterial:
		var sm := old_mat as ShaderMaterial
		for pname in ["island_window", "shore_count", "shore_points"]:
			var val: Variant = sm.get_shader_parameter(pname)
			if val != null:
				mat.set_shader_parameter(pname, val)
		var ht: Variant = sm.get_shader_parameter("horizon_tone")
		if ht is Color:
			var hc := ht as Color
			mat.set_shader_parameter("horizon_tone", Vector3(hc.r, hc.g, hc.b))
		elif ht is Vector3:
			mat.set_shader_parameter("horizon_tone", ht)
		rmask = sm.get_shader_parameter("renewal_river_mask")
		if not (rmask is Texture2D):
			rmask = sm.get_shader_parameter("river_mask")
	if not (rmask is Texture2D):
		for mask_path in [
			"res://scripts/renewal/rebuild/assets/river_patches/sea_mask_v11.res",
			"res://scripts/renewal/rebuild/assets/river_patches/sea_mask_v10.res",
			"res://scripts/renewal/rebuild/assets/river_patches/sea_mask_v8.res",
			"res://scripts/renewal/rebuild/assets/river_patches/sea_mask_v7.res",
		]:
			if ResourceLoader.exists(mask_path):
				rmask = load(mask_path)
				break
	if rmask is Texture2D:
		mat.set_shader_parameter("river_mask", rmask)
	MCTex.register_mat(mat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = null
	if mi.mesh != null and mi.mesh.get_surface_count() > 0:
		mi.set_surface_override_material(0, mat)
	_stats["water"] = int(_stats["water"]) + 1
	if not _audited_oceans.has(node_name):
		_audited_oceans[node_name] = true
		print("BATCH2_OCEAN ", node_name, " island_window=", str(mat.get_shader_parameter("island_window")), " shore_count=", str(mat.get_shader_parameter("shore_count")), " river_mask=", str(mat.get_shader_parameter("river_mask")))
	_audit_printed = _audited_oceans.size() >= 2

func _clone_nearshore_mat(old_mat: Material, force_reef: bool = false) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SH_NEARSHORE
	mat.set_shader_parameter("water_tex", MCTex.tex("block/water_still.png"))
	mat.set_shader_parameter("sand_tex", MCTex.tex("block/sand.png"))
	mat.set_shader_parameter("coral_tex", MCTex.tex("block/brain_coral_block.png"))
	mat.set_shader_parameter("coral2_tex", MCTex.tex("block/tube_coral_block.png"))
	var reef_flag := 1.0 if force_reef else 0.0
	if old_mat is ShaderMaterial:
		var sm := old_mat as ShaderMaterial
		if not force_reef:
			var val: Variant = sm.get_shader_parameter("is_reef")
			if val != null:
				reef_flag = float(val)
		var ell: Variant = sm.get_shader_parameter("reef_ellipse")
		if ell is Vector4:
			mat.set_shader_parameter("reef_ellipse", ell)
	mat.set_shader_parameter("is_reef", reef_flag)
	return MCTex.register_mat(mat)

func _apply_nearshore_mat(mi: MeshInstance3D, old_mat: Material, is_reef_node: bool = false) -> void:
	var mat := _clone_nearshore_mat(old_mat, is_reef_node)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = null
	if mi.mesh != null and mi.mesh.get_surface_count() > 0:
		mi.set_surface_override_material(0, mat)
	_stats["water"] = int(_stats["water"]) + 1

func _restyle_sky_routes_and_islands() -> void:
	# Convert TraversalSurfaces CloudEdge spheres into voxel clouds and upgrade route mats
	var surf: Node = layer.get("surfaces") as Node
	if surf != null:
		_upgrade_cloud_edges(surf)
		_upgrade_sky_mats_dict(surf.get("_mats"))
		_scan_sky_meshes(surf)
	var sky_exp: Node = layer.get("sky_expansion") as Node
	if sky_exp != null:
		_upgrade_cloud_edges(sky_exp)
		_scan_sky_meshes(sky_exp)
	if layer.world != null:
		for nm in ["ConnectedRouteArt", "SkyIslandArt", "SkyExpansion"]:
			var n: Node = layer.world.find_child(nm, true, false)
			if n != null:
				_upgrade_cloud_edges(n)
				_scan_sky_meshes(n)

func _upgrade_cloud_edges(root: Node) -> void:
	for n in root.find_children("CloudEdge*", "MultiMeshInstance3D", true, false):
		var mm_node := n as MultiMeshInstance3D
		mm_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mm_node.multimesh != null and not mm_node.has_meta("_batch2_cloud_done"):
			var box := BoxMesh.new()
			box.size = Vector3(1.85, 1.05, 1.85)
			mm_node.multimesh.mesh = box
			mm_node.material_override = _mats["cloud_block"]
			mm_node.set_meta("_batch2_cloud_done", true)
			_stats["sky_clouds"] = int(_stats["sky_clouds"]) + 1

func _upgrade_sky_mats_dict(mats_var: Variant) -> void:
	if not (mats_var is Dictionary):
		return
	var d := mats_var as Dictionary
	var map := {
		"cloud": _mats["cloud_block"],
		"wood": _mats["sky_wood"],
		"edge": _mats["sky_edge"],
		"stone": _mats["sky_stone"],
		"jade": _mats["sky_jade"],
		"gold": _mats["sky_gold"],
		"light": _mats["sky_light"],
		"ward": _mats["sky_ward"],
	}
	for k in map.keys():
		if d.has(k):
			d[k] = map[k]

func _surface_avg_normal_y(mesh: Mesh, surf_idx: int) -> float:
	var arr: Array = mesh.surface_get_arrays(surf_idx)
	if arr.size() <= Mesh.ARRAY_NORMAL:
		return 0.0
	var nrms: Variant = arr[Mesh.ARRAY_NORMAL]
	if not (nrms is PackedVector3Array):
		return 0.0
	var pva := nrms as PackedVector3Array
	if pva.is_empty():
		return 0.0
	var step := maxi(1, pva.size() / 64)
	var sum_y := 0.0
	var cnt := 0
	var idx := 0
	while idx < pva.size():
		sum_y += pva[idx].y
		cnt += 1
		idx += step
	return sum_y / float(maxi(cnt, 1))

func _extract_mat_hint_color(am: Material) -> Color:
	if am is StandardMaterial3D:
		return (am as StandardMaterial3D).albedo_color
	if am is ShaderMaterial:
		var sm := am as ShaderMaterial
		var tv: Variant = sm.get_shader_parameter("tint_color")
		if tv is Color:
			return tv as Color
		if tv is Vector3:
			var v3 := tv as Vector3
			return Color(v3.x, v3.y, v3.z, 1.0)
	return Color(0.85, 0.85, 0.85, 1.0)

func _is_green_sky_mat(am: Material) -> bool:
	var c := _extract_mat_hint_color(am)
	return c.g > c.r + 0.04 and c.g > c.b + 0.03

func _classify_route_surface(mesh: Mesh, surf_idx: int, am: Material, node_name: String) -> Material:
	var c := _extract_mat_hint_color(am)
	if (c.r > c.g + 0.12 and c.b > 0.45) or node_name.contains("Tree") or node_name.contains("Leaf") or node_name.contains("Petal"):
		return null
	if c.a < 0.92:
		return _mats["sky_ward"] if c.b >= c.r else _mats["route_stone"]
	if am is StandardMaterial3D:
		var std := am as StandardMaterial3D
		if std.emission_enabled and std.emission_energy_multiplier > 0.2:
			return _mats["sky_light"]
	if c.r > 0.65 and c.g > 0.50 and c.b < 0.35:
		return _mats["sky_gold"]
	if c.r > c.b * 1.18 and c.g < 0.60:
		return _mats["sky_edge"] if c.get_luminance() < 0.28 else _mats["route_deck"]
	if c.get_luminance() < 0.50 and c.r < 0.42 and c.g < 0.48 and c.b < 0.46:
		return _mats["sky_edge"]
	var avg_ny := _surface_avg_normal_y(mesh, surf_idx)
	if surf_idx == 2:
		return _mats["route_cloud"]
	if surf_idx == 0 or surf_idx == 4 or avg_ny > 0.40:
		return _mats["route_deck"]
	if surf_idx == 1 or surf_idx == 3 or c.g > c.r * 1.04 or c.b > c.r * 1.04:
		return _mats["route_jade"]
	return _mats["route_stone"]

func _get_mm_material(mmi: MultiMeshInstance3D) -> Material:
	if mmi.material_override != null:
		return mmi.material_override
	if mmi.multimesh != null and mmi.multimesh.mesh != null and mmi.multimesh.mesh.get_surface_count() > 0:
		return mmi.multimesh.mesh.surface_get_material(0)
	return null

func _scan_sky_meshes(root: Node) -> void:
	for n in root.find_children("*", "GeometryInstance3D", true, false):
		if _is_batch1_protected(n):
			continue
		if n is MultiMeshInstance3D:
			var mmi := n as MultiMeshInstance3D
			if mmi.has_meta("_batch2_sky_done"):
				continue
			var nname := str(mmi.name)
			if nname.begins_with("SkyRock"):
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mmi.material_override = _mats["terrain_sky"]
				mmi.set_meta("_batch2_sky_done", true)
				_stats["sky_clouds"] = int(_stats["sky_clouds"]) + 1
			elif nname.begins_with("CloudEdge"):
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if mmi.multimesh != null:
					var b := BoxMesh.new()
					b.size = Vector3(1.85, 1.05, 1.85)
					mmi.multimesh.mesh = b
				mmi.material_override = _mats["cloud_block"]
				mmi.set_meta("_batch2_sky_done", true)
				_stats["sky_clouds"] = int(_stats["sky_clouds"]) + 1
			elif not _is_restyle_mat(mmi.material_override):
				var mat0: Material = _get_mm_material(mmi)
				if mat0 is ShaderMaterial and (mat0 as ShaderMaterial).shader != null:
					var sp0 := (mat0 as ShaderMaterial).shader.resource_path
					if sp0.ends_with("cloud_path.gdshader"):
						mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						mmi.material_override = _mats["cloud_block"]
						_stats["sky_clouds"] = int(_stats["sky_clouds"]) + 1
					elif sp0.ends_with("sky_spring_water.gdshader"):
						mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						mmi.material_override = _mats["sky_water"]
						_stats["water"] = int(_stats["water"]) + 1
		elif n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh == null or mi.has_meta("_batch2_sky_done"):
				continue
			var nm := str(mi.name)
			var is_island := nm.begins_with("IslandArt") or nm.begins_with("SkyRock")
			var is_route := nm.begins_with("RouteArt")
			if is_island:
				mi.material_override = null
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				for s in range(mi.mesh.get_surface_count()):
					var am: Material = mi.get_active_material(s)
					if am is ShaderMaterial and (am as ShaderMaterial).shader != null:
						if (am as ShaderMaterial).shader.resource_path.ends_with("cloud_guard.gdshader"):
							continue
					var avg_ny := _surface_avg_normal_y(mi.mesh, s)
					if avg_ny > 0.40 or _is_green_sky_mat(am):
						mi.set_surface_override_material(s, _mats["terrain_sky_grass"])
					else:
						mi.set_surface_override_material(s, _mats["terrain_sky"])
					_stats["sky_clouds"] = int(_stats["sky_clouds"]) + 1
				mi.set_meta("_batch2_sky_done", true)
				continue
			if is_route:
				mi.material_override = null
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				for s in range(mi.mesh.get_surface_count()):
					var am: Material = mi.get_active_material(s)
					if _is_restyle_mat(am):
						continue
					if am is ShaderMaterial and (am as ShaderMaterial).shader != null:
						var sp := (am as ShaderMaterial).shader.resource_path
						if sp.ends_with("cloud_guard.gdshader"):
							continue
						if sp.ends_with("cloud_path.gdshader"):
							mi.set_surface_override_material(s, _mats["route_cloud"])
							_stats["sky_clouds"] = int(_stats["sky_clouds"]) + 1
							continue
						if sp.ends_with("sky_spring_water.gdshader"):
							mi.set_surface_override_material(s, _mats["sky_water"])
							_stats["water"] = int(_stats["water"]) + 1
							continue
					var rep := _classify_route_surface(mi.mesh, s, am, nm)
					if rep != null:
						mi.set_surface_override_material(s, rep)
						_stats["sky_clouds"] = int(_stats["sky_clouds"]) + 1
				mi.set_meta("_batch2_sky_done", true)
				continue
			if _is_restyle_mat((n as GeometryInstance3D).material_override):
				continue
			for s in range(mi.mesh.get_surface_count()):
				var am: Material = mi.get_active_material(s)
				if _is_restyle_mat(am):
					continue
				if am is ShaderMaterial and (am as ShaderMaterial).shader != null:
					var sp := (am as ShaderMaterial).shader.resource_path
					if sp.ends_with("cloud_path.gdshader"):
						mi.set_surface_override_material(s, _mats["cloud_block"])
						_stats["sky_clouds"] = int(_stats["sky_clouds"]) + 1
					elif sp.ends_with("sky_spring_water.gdshader"):
						mi.set_surface_override_material(s, _mats["sky_water"])
						_stats["water"] = int(_stats["water"]) + 1
				elif am is StandardMaterial3D:
					var std := am as StandardMaterial3D
					var rep := _classify_sky_std_mat(std, nm)
					if rep != null:
						mi.set_surface_override_material(s, rep)
						_stats["sky_clouds"] = int(_stats["sky_clouds"]) + 1

func _classify_sky_std_mat(std: StandardMaterial3D, node_name: String) -> Material:
	var c := std.albedo_color
	# Protect cherry foliage, leaf crowns, petals, and architectural walls/roofs for Batch 3/4
	if (c.r > c.g + 0.12 and c.b > 0.45) or node_name.contains("Tree") or node_name.contains("Leaf") or node_name.contains("Petal"):
		return null
	if c.a < 0.92:
		return _mats["cloud_block"] if (c.r > 0.78 and c.g > 0.78 and c.b > 0.78) else _mats["sky_ward"]
	if std.emission_enabled and std.emission_energy_multiplier > 0.2:
		return _mats["sky_light"]
	if node_name.contains("Island") or node_name.contains("Floating") or node_name.contains("Rock") or node_name.contains("Ground") or node_name.contains("Cap"):
		return _mats["terrain_sky"]
	if c.r > 0.65 and c.g > 0.50 and c.b < 0.35:
		return _mats["sky_gold"]
	if c.g > c.r * 1.15 and c.b >= c.r:
		return _mats["sky_jade"]
	if c.r > c.b * 1.25 and c.g < 0.55:
		return _mats["sky_edge"] if c.get_luminance() < 0.28 else _mats["sky_wood"]
	if c.get_luminance() > 0.62 and absf(c.r - c.b) < 0.14:
		return _mats["sky_stone"]
	# Grey cliff bases or green island tops inside SkyIslandArt / RouteArt
	if absf(c.r - c.b) < 0.12 or (c.g > c.r + 0.03 and node_name.begins_with("Sky")):
		return _mats["terrain_sky"]
	return null

func _on_dispatch_cell(cell: Node, info: Dictionary) -> void:
	if not is_instance_valid(cell) or not cell.is_inside_tree():
		return
	if not bool(info.get("is_far", false)) and not bool(info.get("is_roofs", false)):
		_lamps_scanned = false
	for nd in cell.find_children("*", "MeshInstance3D", true, false):
		var mi := nd as MeshInstance3D
		if mi != null and not _is_restyle_mat(mi.material_override):
			_pending.append(weakref(mi))


func _on_node_added(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if _is_restyle_mat(mi.material_override):
			return
		_pending.append(weakref(mi))
		return
	if node is Node3D and layer != null and node.get_parent() == layer.stream:
		if String(node.name).begins_with("Cell_"):
			_lamps_scanned = false

func _update_night_lights(night_f: float) -> void:
	_last_night_f = night_f
	if layer == null or layer.world == null:
		return
	var nls: Variant = layer.world.get("night_lights")
	if nls is Array:
		for item in (nls as Array):
			if item is OmniLight3D:
				var lgt := item as OmniLight3D
				if is_instance_valid(lgt):
					lgt.light_color = Color(1.0, 0.74, 0.36)
					lgt.omni_range = 16.0
					lgt.omni_attenuation = 1.25
					lgt.shadow_enabled = false
					lgt.distance_fade_enabled = true
					lgt.distance_fade_begin = 65.0
					lgt.distance_fade_length = 25.0
					lgt.light_energy = night_f * 4.5
					lgt.visible = (night_f > 0.02)
	if night_f > 0.02 and not _lamps_scanned:
		_lamps_scanned = true
		_lamp_mats.clear()
		for gi in layer.world.find_children("*", "GeometryInstance3D", true, false):
			var mat: Material = null
			if gi is MultiMeshInstance3D:
				mat = _get_mm_material(gi as MultiMeshInstance3D)
			elif gi is MeshInstance3D and (gi as MeshInstance3D).mesh != null:
				mat = (gi as MeshInstance3D).get_active_material(0)
			if mat is StandardMaterial3D:
				var std := mat as StandardMaterial3D
				if std.emission_enabled and std.albedo_color.r > 0.85 and std.albedo_color.g > 0.80:
					if not _lamp_mats.has(std):
						_lamp_mats.append(std)
	for std in _lamp_mats:
		if is_instance_valid(std):
			std.emission = Color(1.0, 0.78, 0.42)
			std.emission_energy_multiplier = lerpf(0.05, 4.2, night_f)

func flush_pending(max_items: int = 100000) -> int:
	var processed := 0
	while not _pending.is_empty() and processed < max_items:
		var ref: WeakRef = _pending.pop_back()
		if _drain_pending_item(ref):
			processed += 1
	return processed


func _drain_pending_item(ref: WeakRef) -> bool:
	if ref == null:
		return false
	var obj: Variant = ref.get_ref()
	if obj == null or not is_instance_valid(obj):
		return false
	var n: Node = obj as Node
	if n == null or not n.is_inside_tree():
		return false
	if not (n is MeshInstance3D):
		return false
	var mi := n as MeshInstance3D
	var nm := str(mi.name)
	var node_span := FrameBudget.begin_detail()
	if nm.begins_with("ShallowRiverWater"):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not _is_restyle_mat(mi.material_override):
			mi.material_override = _mats["river_water"]
	elif nm.begins_with("ShallowRiverBed"):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not _is_restyle_mat(mi.material_override):
			mi.material_override = _mats["river_bed"]
	elif nm.begins_with("Paving_"):
		var parent: Node = mi.get_parent()
		if parent != null:
			var pname := str(parent.name)
			if pname.begins_with("RoadRebuild"):
				var idx := int(pname.replace("RoadRebuild", ""))
				var rmat: Material = _mats.get("road_live_%d" % idx, _mats["road_%d" % mini(idx, 2)])
				_apply_road_chunk(mi, rmat)
	elif nm.begins_with("SiteFixMesh"):
		_restyle_site_fix_node(mi)
	else:
		_try_restyle_terrain_node(mi)
	if node_span != 0:
		FrameBudget.end_detail(node_span, "batch2/" + nm)
	return true


func _process(delta: float) -> void:
	_night_check_accum += delta
	if _night_check_accum >= 0.25:
		_night_check_accum = 0.0
		var rw: ShaderMaterial = _mats.get("river_water") as ShaderMaterial
		if rw != null:
			var nf_var: Variant = rw.get_shader_parameter("night_factor")
			var night_f := clampf(float(nf_var), 0.0, 1.0) if nf_var != null else 0.0
			if absf(night_f - _last_night_f) > 0.02:
				_update_night_lights(night_f)

	if _pending.is_empty():
		return
	var span := FrameBudget.begin_span()
	var rem := FrameBudget.remaining_usec(650, "batch2")
	if rem < FrameBudget.MIN_STEP_USEC:
		FrameBudget.end_span(span, "batch2")
		return
	var deadline := span + rem
	while not _pending.is_empty() and Time.get_ticks_usec() < deadline:
		var ref: WeakRef = _pending.pop_back()
		_drain_pending_item(ref)
	FrameBudget.end_span(span, "batch2")
