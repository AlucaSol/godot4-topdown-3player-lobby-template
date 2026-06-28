class_name MainMenu
extends Control

const LOBBY_SCENE_PATH := "res://scenes/lobby.tscn"
const DEFAULT_PORT := 7777

@onready var join_code_line_edit: LineEdit = $MarginContainer/PanelContainer/VBoxContainer/JoinRow/JoinCodeLineEdit
@onready var port_line_edit: LineEdit = $MarginContainer/PanelContainer/VBoxContainer/JoinRow/PortLineEdit
@onready var status_label: Label = $MarginContainer/PanelContainer/VBoxContainer/StatusLabel
@onready var new_game_button: Button = $MarginContainer/PanelContainer/VBoxContainer/NewGameButton
@onready var join_game_button: Button = $MarginContainer/PanelContainer/VBoxContainer/JoinRow/JoinGameButton
@onready var options_button: Button = $MarginContainer/PanelContainer/VBoxContainer/OptionsButton
@onready var extras_button: Button = $MarginContainer/PanelContainer/VBoxContainer/ExtrasButton

var _joining_remote := false


func _ready() -> void:
	new_game_button.pressed.connect(_on_new_game_pressed)
	join_game_button.pressed.connect(_on_join_game_pressed)
	options_button.pressed.connect(_on_options_pressed)
	extras_button.pressed.connect(_on_extras_pressed)
	join_code_line_edit.text_submitted.connect(_on_join_text_submitted)

	var lobby: Node = _lobby_manager()
	if lobby != null:
		if lobby.has_signal("lobby_joined"):
			lobby.connect("lobby_joined", _on_lobby_joined)
		if lobby.has_signal("lobby_join_failed"):
			lobby.connect("lobby_join_failed", _on_lobby_join_failed)

	var network: Node = _network_manager()
	if network != null and network.has_signal("connection_failed"):
		network.connect("connection_failed", _on_connection_failed)

	_set_status("Ready.")


func _on_new_game_pressed() -> void:
	var lobby: Node = _lobby_manager()
	if lobby == null:
		_set_status("LobbyManager is not available.")
		return

	_set_buttons_disabled(true)
	var port := _get_port()
	_set_status("Starting host session on port %d..." % port)
	var hosted: bool = bool(lobby.call("host_direct_ip_lobby", port))
	if not hosted:
		_set_buttons_disabled(false)
		_set_status("Could not start host session.")
		return

	_open_lobby_scene()


func _on_join_game_pressed() -> void:
	_join_remote_game()


func _on_join_text_submitted(_text: String) -> void:
	_join_remote_game()


func _join_remote_game() -> void:
	var lobby: Node = _lobby_manager()
	if lobby == null:
		_set_status("LobbyManager is not available.")
		return

	var address := _normalize_address(join_code_line_edit.text)
	if address.is_empty():
		_set_status("Enter a host address or IP address.")
		return

	var port := _get_port()
	_joining_remote = true
	_set_buttons_disabled(true)
	_set_status("Joining %s:%d..." % [address, port])

	var join_started: bool = bool(lobby.call("join_direct_ip_lobby", address, port))
	if not join_started:
		_joining_remote = false
		_set_buttons_disabled(false)
		_set_status("Could not start join request.")


func _on_options_pressed() -> void:
	_set_status("Options not implemented yet.")


func _on_extras_pressed() -> void:
	_set_status("Extras not implemented yet.")


func _on_lobby_joined(_lobby_data) -> void:
	if not is_inside_tree():
		return
	if not _joining_remote:
		return
	_open_lobby_scene()


func _on_lobby_join_failed(reason: String) -> void:
	if not is_inside_tree():
		return
	_joining_remote = false
	_set_buttons_disabled(false)
	_set_status(reason)


func _on_connection_failed(reason: String) -> void:
	if not is_inside_tree():
		return
	_joining_remote = false
	_set_buttons_disabled(false)
	_set_status(reason)


func _open_lobby_scene() -> void:
	var result := get_tree().change_scene_to_file(LOBBY_SCENE_PATH)
	if result != OK:
		_joining_remote = false
		_set_buttons_disabled(false)
		_set_status("Could not open lobby scene: %s" % error_string(result))


func _set_status(message: String) -> void:
	status_label.text = message


func _set_buttons_disabled(disabled: bool) -> void:
	new_game_button.disabled = disabled
	join_game_button.disabled = disabled
	options_button.disabled = disabled
	extras_button.disabled = disabled
	join_code_line_edit.editable = not disabled
	port_line_edit.editable = not disabled


func _normalize_address(raw_address: String) -> String:
	var address := raw_address.strip_edges()
	if address.to_lower() == "localhost":
		return "127.0.0.1"
	return address


func _get_port() -> int:
	var parsed := int(port_line_edit.text.strip_edges())
	if parsed <= 0:
		port_line_edit.text = str(DEFAULT_PORT)
		return DEFAULT_PORT
	return parsed


func _lobby_manager() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/LobbyManager")


func _network_manager() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/NetworkManager")
