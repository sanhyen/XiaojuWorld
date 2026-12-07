extends RefCounted
## Shore profile shared by the walkable island, nearshore water and voyage landing.

const CENTER := Vector2(225.0, 450.0)
const LAND_RADII := Vector2(68.5, 43.5)
const REEF_RADII := Vector2(86.0, 62.0)
const SEA_Y := -2.4
const SEA_WALK_ARRIVAL := Vector3(225.0, 0.80, 459.0)
const DOCK_LANDING := Vector3(200.0, 0.86, 420.0)
const HIGH_CAPE := Vector3(289.0, 1.38, 447.0)
const WEST_LOOKOUT := Vector3(158.0, 1.48, 447.0)
const TIDE_POOLS := [
	[Vector2(170.5, 456.0), Vector2(6.8, 4.4)],
	[Vector2(276.0, 459.0), Vector2(7.4, 5.0)],
]
const PADS := [
	[Vector2(250.0, 424.0), Vector2(12.2, 9.6), 0.96],
	[Vector2(193.0, 471.0), Vector2(12.6, 10.0), 0.96],
	[Vector2(252.0, 470.0), Vector2(11.4, 11.4), 1.00],
	[Vector2(250.0, 437.0), Vector2(4.8, 3.0), 0.90],
	[Vector2(207.0, 471.0), Vector2(4.2, 3.4), 0.92],
	[Vector2(237.2, 470.0), Vector2(4.0, 3.6), 0.90],
	[Vector2(DOCK_LANDING.x, DOCK_LANDING.z), Vector2(3.6, 3.4), 0.72],
	[Vector2(204.0, 449.0), Vector2(4.0, 4.0), 1.28],
	[Vector2(210.5, 474.5), Vector2(3.8, 3.8), 1.06],
	[Vector2(247.0, 439.8), Vector2(3.8, 3.8), 0.96],
	[Vector2(234.5, 474.5), Vector2(3.8, 3.8), 0.96],
	[Vector2(208.0, 423.5), Vector2(4.2, 4.2), 1.08],
]


static func shore_warp(angle: float) -> float:
	var south_beach := exp(-pow(wrapf(angle - PI * 0.5, -PI, PI) / 1.12, 2.0))
	var harbor_cove := exp(-pow(wrapf(angle - PI * 0.5, -PI, PI) / 0.24, 2.0))
	return 1.0 + 0.042 * cos(angle * 2.0) + 0.032 * sin(angle * 3.0 - 0.32) \
		+ 0.018 * cos(angle * 5.0 + 0.38) + 0.34 * south_beach - 0.04 * harbor_cove


static func shore_radius(point: Vector2) -> float:
	var unit := (point - CENTER) / LAND_RADII
	return unit.length() / shore_warp(unit.angle())


static func profile(point: Vector2, seabed: float) -> float:
	var radial := shore_radius(point)
	if radial > 1.23:
		return seabed
	var relative := point - CENTER
	var dunes := sin(relative.x * 0.09 + 0.3) * cos(relative.y * 0.11 - 0.2) * 0.22 \
		+ cos((relative.x - relative.y) * 0.16) * 0.10
	var center_lift := 0.36 * (1.0 - smoothstep(0.0, 0.72, radial))
	var terrain := 1.08 + center_lift + dunes
	terrain -= 3.55 * smoothstep(0.66, 0.995, radial)
	terrain -= 2.25 * smoothstep(0.99, 1.18, radial)
	# Gentle scenic headlands on west/east capes.
	var west_head := exp(-pow((point.x - 163.0) / 10.5, 2.0) - pow((point.y - 443.0) / 7.5, 2.0))
	var east_head := exp(-pow((point.x - 284.0) / 10.0, 2.0) - pow((point.y - 447.0) / 8.0, 2.0))
	terrain += 1.18 * west_head + 1.10 * east_head
	for pool in TIDE_POOLS:
		var ratio: Vector2 = (point - pool[0]) / pool[1]
		terrain = lerpf(terrain, -2.56, 1.0 - smoothstep(0.45, 1.20, ratio.length()))
	for pad in PADS:
		var ratio: Vector2 = (point - pad[0]) / pad[1]
		terrain = lerpf(terrain, float(pad[2]), 1.0 - smoothstep(0.76, 1.22, maxf(absf(ratio.x), absf(ratio.y))))
	# Smoothly anchor the south SeaWalk arrival apron at SEA_WALK_ARRIVAL.y = 0.80.
	var arr_w := 1.0 - smoothstep(1.8, 6.2, point.distance_to(Vector2(SEA_WALK_ARRIVAL.x, SEA_WALK_ARRIVAL.z)))
	terrain = lerpf(terrain, SEA_WALK_ARRIVAL.y, arr_w)
	# Open crescent south arrival harbor channel below the island_landing timber pier.
	if point.y >= 460.0 and point.y <= 504.0:
		var chan_x := 1.0 - smoothstep(3.5, 11.5, absf(point.x - 225.0))
		var chan_z := smoothstep(460.0, 466.0, point.y) * (1.0 - smoothstep(490.0, 504.0, point.y))
		var ramp_deck := lerpf(0.25, -2.65, clampf((point.y - 462.0) / 14.0, 0.0, 1.0))
		terrain = lerpf(terrain, minf(terrain, ramp_deck - 0.35), chan_x * chan_z)
	if radial <= 1.12:
		return terrain
	return lerpf(terrain, seabed, smoothstep(1.12, 1.23, radial))
