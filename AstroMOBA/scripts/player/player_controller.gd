class_name PlayerController
extends CharacterBody3D

@export var movement_speed: float = 5.5
@export var gravity: float = 18.0
@export var facing_turn_speed: float = 12.0
@export var sync_interval: float = 0.05

var player_id: int = 0
var is_local_player: bool = false
var keyboard_controlled: bool = false
var player_info: PlayerInfo = null

var _facing_y: float = 0.0
var _sync_elapsed: float = 0.0
var _last_sent_position := Vector3.INF
var _last_sent_facing_y: float = INF

@onready var visual_root: Node3D = $PlayerVisualRoot
@onready var camera_pivot: Node3D = $CameraPivot
@onready var player_camera: Camera3D = $CameraPivot/Camera3D


func _ready() -> void:
	var network := _network_manager()
	if network != null and network.has_signal("message_received"):
		network.connect("message_received", _on_network_message_received)
	_configure_camera()


func _physics_process(delta: float) -> void:
	if not keyboard_controlled:
		return

	if _match_is_paused():
		velocity.x = 0.0
		velocity.z = 0.0
		return

	var input_direction := _movement_input_direction()
	var move_direction := Vector3(input_direction.x, 0.0, input_direction.y)
	if move_direction.length_squared() > 1.0:
		move_direction = move_direction.normalized()

	velocity.x = move_direction.x * movement_speed
	velocity.z = move_direction.z * movement_speed
	if not is_on_floor():
		velocity.y -= gravity * delta
	elif velocity.y < 0.0:
		velocity.y = 0.0

	if move_direction.length_squared() > 0.001:
		var target_facing := atan2(-move_direction.x, -move_direction.z)
		_facing_y = lerp_angle(_facing_y, target_facing, min(1.0, facing_turn_speed * delta))
		_apply_facing()

	move_and_slide()
	_send_transform_if_needed(delta)


func set_player_info(info: PlayerInfo) -> void:
	player_info = info.duplicate_info()
	player_id = player_info.player_id
	is_local_player = player_info.is_local
	keyboard_controlled = player_info.is_local and player_info.keyboard_assigned
	_configure_camera()


func _movement_input_direction() -> Vector2:
	var x := Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
	var y := Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")
	return Vector2(x, y)


func _configure_camera() -> void:
	if player_camera == null:
		return
	player_camera.current = keyboard_controlled
	call_deferred("_aim_camera_at_player")


func _aim_camera_at_player() -> void:
	if player_camera == null or not is_inside_tree():
		return
	player_camera.look_at(global_position + Vector3(0.0, 0.8, 0.0), Vector3.UP)


func _apply_facing() -> void:
	if visual_root != null:
		visual_root.rotation.y = _facing_y


func _send_transform_if_needed(delta: float) -> void:
	_sync_elapsed += delta
	if _sync_elapsed < sync_interval:
		return
	_sync_elapsed = 0.0

	if global_position.distance_squared_to(_last_sent_position) < 0.0001 and absf(angle_difference(_last_sent_facing_y, _facing_y)) < 0.001:
		return

	_last_sent_position = global_position
	_last_sent_facing_y = _facing_y
	var network := _network_manager()
	if network == null or network.get_transport_mode() == "local":
		return

	var args := [player_id, global_position, _facing_y]
	# TODO: replace this reliable visual sync with authoritative movement,
	# interpolation, prediction, and reconciliation when gameplay needs it.
	if network.is_host():
		network.broadcast_rpc("player_transform_sync", args)
	else:
		network.send_rpc(1, "player_transform_sync", args)


func _on_network_message_received(method_name: String, args: Array, sender_peer_id: int) -> void:
	if method_name != "player_transform_sync" or args.size() < 3:
		return
	if int(args[0]) != player_id:
		return

	var sync_position: Vector3 = args[1]
	var sync_facing_y := float(args[2])
	if not keyboard_controlled:
		global_position = sync_position
		_facing_y = sync_facing_y
		_apply_facing()

	var network := _network_manager()
	if network != null and network.is_host() and sender_peer_id != network.get_local_peer_id():
		network.broadcast_rpc("player_transform_sync", args)


func _match_is_paused() -> bool:
	var match_manager := get_node_or_null("/root/MatchManager")
	return match_manager != null and bool(match_manager.call("is_match_paused"))


func _network_manager() -> Node:
	return get_node_or_null("/root/NetworkManager")
