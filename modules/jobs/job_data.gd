class_name JobData
extends Resource
## Data definition for a timed point-to-point delivery job route.

@export var job_id: String = ""
@export var title: String = "Express Drop"
@export var pickup_pos: Vector3 = Vector3.ZERO
@export var dropoff_pos: Vector3 = Vector3.ZERO
@export var time_limit_sec: float = 90.0
@export var base_payout: int = 400
@export_range(1, 3, 1) var risk_level: int = 1
