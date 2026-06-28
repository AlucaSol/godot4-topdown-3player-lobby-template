class_name PauseMenu
extends Control

signal close_requested

const MAIN_MENU_SCENE_PATH := "res://scenes/main_menu.tscn"

@onready var title_label: Label = $MarginContainer/PanelContainer/VBoxContainer/TitleLabel
@onready var active_player_list: VBoxContainer = $MarginContainer/PanelContainer/VBoxContainer/ActivePlayerList
@onready var pending_section: VBoxContainer = $MarginContainer/PanelContainer/VBoxContainer/PendingSection
@onready var pending_player_list: VBoxContainer = $MarginContainer/PanelContainer/VBoxContainer/PendingSection/PendingPlayerList
@onready var status_label: Label = $MarginContainer/PanelContainer/VBoxContainer/StatusLabel
@onready var resume_button: Button = $MarginContainer/PanelContainer/VBoxContainer/ButtonRow/ResumeButton
@onready var leave_game_button: Button = $MarginContainer/PanelContainer/VBoxContainer/ButtonRow/LeaveGameButton
@onready var end_game_button: Button = $MarginContainer/PanelContainer/VBoxContainer/ButtonRow/EndGameButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	resume_button.pressed.connect(_on_resume_pressed)
	leave_game_button.pressed.connect(_on_leave_game_pressed)
	end_game_button.pressed.connect(_on_end_game_pressed)

	var lobby := _lobby_manager()
	if lobby != null:
		if lobby.has_signal("lobby_updated"):
			lobby.connect("lobby_updated", _on_lobby_updated)
		if lobby.has_signal("player_accepted"):
			lobby.connect("player_accepted", _on_player_accepted)
		if lobby.has_signal("lobby_join_failed"):
			lobby.connect("lobby_join_failed", _on_lobby_join_failed)

	var match_manager := _match_manager()
	if match_manager != null:
		match_manager.call("pause_match")

	_refresh()


func _on_lobby_updated(_lobby_data) -> void:
	if is_inside_tree():
		_refresh()


func _on_player_accepted(_player) -> void:
	if is_inside_tree():
		_refresh()


func _on_lobby_join_failed(reason: String) -> void:
	_set_status(reason)


func _on_resume_pressed() -> void:
	var match_manager := _match_manager()
	if match_manager != null:
		match_manager.call("resume_match")
	close_requested.emit()


func _on_leave_game_pressed() -> void:
	var lobby := _lobby_manager()
	if lobby != null:
		lobby.call("return_to_main_menu")
	_open_main_menu_scene()


func _on_end_game_pressed() -> void:
	var lobby := _lobby_manager()
	if lobby == null:
		return
	if not bool(lobby.call("is_local_player_host")):
		_set_status("Only the host can end the game.")
		return
	lobby.call("return_to_main_menu")
	_open_main_menu_scene()


func _refresh() -> void:
	var lobby := _lobby_manager()
	if lobby == null:
		_set_status("LobbyManager is not available.")
		return

	var data: LobbyData = lobby.call("get_lobby_data")
	var is_host: bool = bool(lobby.call("is_local_player_host"))
	title_label.text = "Paused - Host" if is_host else "Paused"
	pending_section.visible = is_host
	end_game_button.visible = is_host
	leave_game_button.visible = not is_host

	_refresh_active_players(data, is_host)
	_refresh_pending_players(data, is_host)
	_set_status("Paused.")


func _refresh_active_players(data: LobbyData, is_host: bool) -> void:
	_clear_children(active_player_list)
	var added_count := 0
	for player in data.players:
		if not is_host and player.is_local:
			continue
		var label := Label.new()
		label.text = "%s  |  %s  |  %s" % [
			player.player_name,
			"Host" if player.is_host else "Player",
			"Local" if player.is_local else "Remote",
		]
		active_player_list.add_child(label)
		added_count += 1
	if added_count == 0:
		var empty_label := Label.new()
		empty_label.text = "No other connected players."
		active_player_list.add_child(empty_label)


func _refresh_pending_players(data: LobbyData, is_host: bool) -> void:
	_clear_children(pending_player_list)
	if not is_host:
		return
	if data.pending_players.is_empty():
		var empty_label := Label.new()
		empty_label.text = "No pending players."
		pending_player_list.add_child(empty_label)
		return

	for player in data.pending_players:
		var row := HBoxContainer.new()
		row.add_child(_make_pending_label(player))
		var accept_button := Button.new()
		accept_button.text = "Accept"
		accept_button.disabled = data.players.size() >= data.max_players
		accept_button.pressed.connect(_on_accept_pending_pressed.bind(player.player_id))
		row.add_child(accept_button)
		pending_player_list.add_child(row)


func _make_pending_label(player: PlayerInfo) -> Label:
	var label := Label.new()
	label.text = "%s  |  Player %d" % [player.player_name, player.player_id]
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func _on_accept_pending_pressed(player_id: int) -> void:
	var lobby := _lobby_manager()
	if lobby == null:
		return
	lobby.call("accept_pending_player", player_id)
	_refresh()


func _clear_children(node: Node) -> void:
	for child in node.get_children():
		child.queue_free()


func _set_status(message: String) -> void:
	status_label.text = message


func _open_main_menu_scene() -> void:
	var result := get_tree().change_scene_to_file(MAIN_MENU_SCENE_PATH)
	if result != OK:
		_set_status("Could not open main menu: %s" % error_string(result))


func _lobby_manager() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/LobbyManager")


func _match_manager() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/MatchManager")
