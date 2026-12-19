class_name SurfaceRegistry
extends RefCounted
## Centralized surface friction, rolling drag, skid threshold, and SFX lookup.

enum SurfaceType {
	ASPHALT,
	DIRT,
	SAND,
	GRASS,
	METAL,
	WATER,
}

const PROFILES: Dictionary = {
	SurfaceType.ASPHALT: {
		"grip": 1.0,
		"rolling_drag": 0.015,
		"skid_threshold": 0.42,
		"sfx_key": &"asphalt",
	},
	SurfaceType.METAL: {
		"grip": 0.88,
		"rolling_drag": 0.014,
		"skid_threshold": 0.38,
		"sfx_key": &"metal",
	},
	SurfaceType.DIRT: {
		"grip": 0.72,
		"rolling_drag": 0.035,
		"skid_threshold": 0.30,
		"sfx_key": &"dirt",
	},
	SurfaceType.GRASS: {
		"grip": 0.68,
		"rolling_drag": 0.045,
		"skid_threshold": 0.28,
		"sfx_key": &"grass",
	},
	SurfaceType.SAND: {
		"grip": 0.58,
		"rolling_drag": 0.075,
		"skid_threshold": 0.24,
		"sfx_key": &"sand",
	},
	SurfaceType.WATER: {
		"grip": 0.45,
		"rolling_drag": 0.120,
		"skid_threshold": 0.20,
		"sfx_key": &"water",
	},
}

static func get_profile(surface: SurfaceType) -> Dictionary:
	return PROFILES.get(surface, PROFILES[SurfaceType.ASPHALT])

static func resolve_from_collider(collider: Object, hit_pos: Vector3, terrain: IslandTerrain3D = null) -> SurfaceType:
	if collider != null:
		if collider.has_meta(&"surface_type"):
			return int(collider.get_meta(&"surface_type")) as SurfaceType
		if collider is CollisionObject3D:
			var co := collider as CollisionObject3D
			if (co.collision_layer & PhysicsLayers.WATER) != 0:
				return SurfaceType.WATER
	if terrain != null:
		return terrain.sample_surface_at(hit_pos.x, hit_pos.z)
	return SurfaceType.ASPHALT
