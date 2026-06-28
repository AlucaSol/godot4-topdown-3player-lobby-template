extends Node

signal state_changed(state)
signal lobby_snapshot_changed(lobby_data)

const STATE_MAIN_MENU := "main_menu"
const STATE_LOBBY := "lobby"
const STATE_MATCH := "match"
const STATE_PAUSED := "paused"

var current_state: String = STATE_MAIN_MENU
var last_lobby_data: LobbyData = null
var last_error: String = ""


func _ready() -> void:
	var lobby := get_node_or_null("/root/LobbyManager")
	if lobby != null:
		lobby.lobby_created.connect(_on_lobby_created)
		lobby.lobby_joined.connect(_on_lobby_joined)
		lobby.lobby_updated.connect(_on_lobby_updated)
		lobby.lobby_join_failed.connect(_on_lobby_join_failed)
		lobby.returned_to_main_menu.connect(_on_returned_to_main_menu)

	var match_manager := get_node_or_null("/root/MatchManager")
	if match_manager != null:
		match_manager.match_started.connect(_set_match_state)
		match_manager.match_paused.connect(_set_paused_state)
		match_manager.match_resumed.connect(_set_match_state)
		match_manager.match_ended.connect(_set_lobby_state)


func set_state(state: String) -> void:
	if current_state == state:
		return
	current_state = state
	state_changed.emit(current_state)


func get_lobby_snapshot() -> LobbyData:
	return last_lobby_data.duplicate_data() if last_lobby_data != null else null


func _on_lobby_created(_code: String) -> void:
	set_state(STATE_LOBBY)


func _on_lobby_joined(_lobby_data: LobbyData) -> void:
	set_state(STATE_LOBBY)


func _on_lobby_updated(lobby_data: LobbyData) -> void:
	last_lobby_data = lobby_data.duplicate_data()
	lobby_snapshot_changed.emit(get_lobby_snapshot())


func _on_lobby_join_failed(reason: String) -> void:
	last_error = reason


func _on_returned_to_main_menu() -> void:
	last_lobby_data = null
	set_state(STATE_MAIN_MENU)


func _set_lobby_state() -> void:
	set_state(STATE_LOBBY)


func _set_match_state() -> void:
	set_state(STATE_MATCH)


func _set_paused_state() -> void:
	set_state(STATE_PAUSED)
