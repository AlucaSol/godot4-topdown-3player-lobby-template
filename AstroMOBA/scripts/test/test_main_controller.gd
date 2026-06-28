class_name TestMainController
extends Node

const PAUSE_MENU_SCENE: PackedScene = preload("res://scenes/pause_menu.tscn")

@export var auto_start_local_session: bool = true
@export var auto_begin_match: bool = false
@export var enable_keyboard_shortcuts: bool = true
@export var default_port: int = 7777

var _pause_layer: CanvasLayer = null


func _ready() -> void:
	_connect_game_hud()
	var match_manager := get_node_or_null("/root/MatchManager")
	if match_manager != null:
		if match_manager.has_signal("match_ended"):
			match_manager.connect("match_ended", _on_match_ended)
		if match_manager.has_signal("host_migration_failed"):
			match_manager.connect("host_migration_failed", _on_host_migration_failed)

	if auto_start_local_session:
		var lobby: Node = _lobby_manager()
		if lobby == null:
			return
		if int(lobby.call("get_active_player_count")) == 0:
			lobby.call("host_lobby", "local", default_port)
		if auto_begin_match:
			_ready_all_local_players()
			lobby.call("begin_game")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause_menu") or _is_escape_pressed(event):
		_toggle_pause_menu()
		return

	if not enable_keyboard_shortcuts:
		return
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return

	match key_event.keycode:
		KEY_F1:
			var lobby: Node = _lobby_manager()
			if lobby != null:
				lobby.call("host_lobby", "local", default_port)
		KEY_F2:
			var local_player_manager: Node = _local_player_manager()
			if local_player_manager != null:
				local_player_manager.call("add_local_player")
		KEY_F3:
			_ready_all_local_players()
			var lobby: Node = _lobby_manager()
			if lobby != null:
				lobby.call("begin_game")
		KEY_F4:
			_accept_first_pending_player()
		KEY_F5:
			var lobby: Node = _lobby_manager()
			if lobby != null:
				lobby.call("end_match")
		KEY_F6:
			var lobby: Node = _lobby_manager()
			if lobby != null:
				lobby.call("return_to_main_menu")


func _ready_all_local_players() -> void:
	var lobby: Node = _lobby_manager()
	if lobby == null:
		return
	for player in lobby.call("get_players"):
		if player.is_local:
			lobby.call("set_ready", player.player_id, true)


func _accept_first_pending_player() -> void:
	var lobby: Node = _lobby_manager()
	if lobby == null:
		return
	var pending: Array = lobby.call("get_pending_players")
	if pending.is_empty():
		return
	lobby.call("accept_pending_player", pending[0].player_id)


func _lobby_manager() -> Node:
	return get_node_or_null("/root/LobbyManager")


func _local_player_manager() -> Node:
	return get_node_or_null("/root/LocalPlayerManager")


func _toggle_pause_menu() -> void:
	var match_manager := get_node_or_null("/root/MatchManager")
	if match_manager == null or not bool(match_manager.call("is_match_running")):
		return
	if _pause_layer != null and is_instance_valid(_pause_layer):
		_close_pause_menu()
		return
	_open_pause_menu()


func open_pause_menu() -> void:
	var match_manager := get_node_or_null("/root/MatchManager")
	if match_manager == null or not bool(match_manager.call("is_match_running")):
		return
	if _pause_layer != null and is_instance_valid(_pause_layer):
		return
	_open_pause_menu()


func _open_pause_menu() -> void:
	var match_manager := get_node_or_null("/root/MatchManager")
	if match_manager != null:
		match_manager.call("pause_match")
	_pause_layer = CanvasLayer.new()
	_pause_layer.name = "PauseMenuLayer"
	_pause_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_pause_layer)
	var pause_menu := PAUSE_MENU_SCENE.instantiate()
	pause_menu.process_mode = Node.PROCESS_MODE_ALWAYS
	if pause_menu.has_signal("close_requested"):
		pause_menu.connect("close_requested", _close_pause_menu)
	_pause_layer.add_child(pause_menu)


func close_pause_menu() -> void:
	_close_pause_menu()


func _close_pause_menu() -> void:
	var match_manager := get_node_or_null("/root/MatchManager")
	if match_manager != null:
		match_manager.call("resume_match")
	if _pause_layer != null and is_instance_valid(_pause_layer):
		_pause_layer.queue_free()
	_pause_layer = null


func _clear_pause_menu_without_resume() -> void:
	if _pause_layer != null and is_instance_valid(_pause_layer):
		_pause_layer.queue_free()
	_pause_layer = null


func _connect_game_hud() -> void:
	var hud := get_parent().get_node_or_null("GameHUD") if get_parent() != null else null
	if hud != null and hud.has_signal("pause_requested"):
		hud.connect("pause_requested", open_pause_menu)


func _on_match_ended() -> void:
	_clear_pause_menu_without_resume()


func _on_host_migration_failed(_reason: String, _delay_seconds: float) -> void:
	_clear_pause_menu_without_resume()


func _is_escape_pressed(event: InputEvent) -> bool:
	if not (event is InputEventKey):
		return false
	var key_event := event as InputEventKey
	return key_event.pressed and not key_event.echo and key_event.keycode == KEY_ESCAPE
