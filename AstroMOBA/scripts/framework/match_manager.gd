extends Node

signal match_started
signal match_paused
signal match_resumed
signal match_ended
signal lobby_overlay_opened
signal lobby_overlay_hidden
signal host_migration_failed(reason, delay_seconds)

const MAIN_MENU_SCENE_PATH := "res://scenes/main_menu.tscn"
const DEFAULT_HOST_MIGRATION_FAILURE_DELAY := 2.5

var _match_running: bool = false
var _match_paused: bool = false
var _lobby_overlay_open: bool = false
var _applying_remote_pause_state: bool = false
var _host_migration_recovery_in_progress: bool = false
var _recovery_timer: Timer = null


func _ready() -> void:
	var lobby := get_node_or_null("/root/LobbyManager")
	if lobby != null:
		lobby.match_begin_requested.connect(begin_match)
		lobby.match_end_requested.connect(end_match)
		lobby.main_menu_return_requested.connect(return_to_main_menu)

	var network := get_node_or_null("/root/NetworkManager")
	if network != null and network.has_signal("message_received"):
		network.message_received.connect(_on_network_message_received)

	_recovery_timer = Timer.new()
	_recovery_timer.one_shot = true
	_recovery_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	_recovery_timer.timeout.connect(_complete_host_migration_failure_recovery)
	add_child(_recovery_timer)


func begin_match() -> void:
	if _match_running:
		return
	_match_running = true
	_match_paused = false
	_lobby_overlay_open = false
	match_started.emit()


func pause_match() -> void:
	if not _match_running or _match_paused:
		return
	_match_paused = true
	match_paused.emit()
	_send_pause_state(true)


func resume_match() -> void:
	if not _match_running or not _match_paused:
		return
	_match_paused = false
	match_resumed.emit()
	_send_pause_state(false)


func end_match() -> void:
	if not _match_running:
		return
	_match_running = false
	_match_paused = false
	_lobby_overlay_open = false
	match_ended.emit()


func return_to_main_menu() -> void:
	var was_running := _match_running
	_match_running = false
	_match_paused = false
	_lobby_overlay_open = false
	get_tree().paused = false
	if was_running:
		match_ended.emit()


func handle_host_migration_failed(reason := "Host migration failed. Returning to main menu...", delay_seconds := DEFAULT_HOST_MIGRATION_FAILURE_DELAY) -> void:
	if _host_migration_recovery_in_progress:
		return
	_host_migration_recovery_in_progress = true
	print("Host migration failed")
	print("Returning all players to main menu")

	var was_running := _match_running
	_match_running = false
	_match_paused = false
	_lobby_overlay_open = false
	get_tree().paused = false
	if was_running:
		match_ended.emit()

	host_migration_failed.emit(reason, float(delay_seconds))
	return_to_main_menu_after_delay(float(delay_seconds))


func return_to_main_menu_after_delay(seconds: float) -> void:
	if _recovery_timer == null:
		_complete_host_migration_failure_recovery()
		return
	_recovery_timer.start(max(0.0, seconds))


func open_lobby_overlay() -> void:
	if _lobby_overlay_open:
		return
	_lobby_overlay_open = true
	lobby_overlay_opened.emit()


func hide_lobby_overlay() -> void:
	if not _lobby_overlay_open:
		return
	_lobby_overlay_open = false
	lobby_overlay_hidden.emit()


func is_match_running() -> bool:
	return _match_running


func is_match_paused() -> bool:
	return _match_paused


func is_host_migration_recovery_in_progress() -> bool:
	return _host_migration_recovery_in_progress


func _send_pause_state(paused: bool) -> void:
	if _applying_remote_pause_state:
		return
	var network := get_node_or_null("/root/NetworkManager")
	if network == null or network.get_transport_mode() == "local":
		return
	if network.is_host():
		network.broadcast_rpc("match_pause_state", [paused])
	else:
		network.send_rpc(1, "match_pause_request" if paused else "match_resume_request", [])


func _on_network_message_received(method_name: String, _args: Array, _sender_peer_id: int) -> void:
	var network := get_node_or_null("/root/NetworkManager")
	match method_name:
		"match_pause_request":
			if network != null and network.is_host():
				pause_match()
		"match_resume_request":
			if network != null and network.is_host():
				resume_match()
		"match_pause_state":
			if _args.size() > 0:
				_apply_remote_pause_state(bool(_args[0]))


func _apply_remote_pause_state(paused: bool) -> void:
	_applying_remote_pause_state = true
	if paused:
		pause_match()
	else:
		resume_match()
	_applying_remote_pause_state = false


func _complete_host_migration_failure_recovery() -> void:
	get_tree().paused = false
	_match_running = false
	_match_paused = false
	_lobby_overlay_open = false
	print("Match state reset")

	var network := get_node_or_null("/root/NetworkManager")
	if network != null and network.has_method("reset_network_state"):
		network.call("reset_network_state")

	var lobby := get_node_or_null("/root/LobbyManager")
	if lobby != null and lobby.has_method("reset_lobby_state_for_recovery"):
		lobby.call("reset_lobby_state_for_recovery")

	var local_player_manager := get_node_or_null("/root/LocalPlayerManager")
	if local_player_manager != null and local_player_manager.has_method("reset_local_players"):
		local_player_manager.call("reset_local_players")

	_host_migration_recovery_in_progress = false
	var result := get_tree().change_scene_to_file(MAIN_MENU_SCENE_PATH)
	if result != OK:
		push_error("Could not return to main menu after host migration failure: %s" % error_string(result))
