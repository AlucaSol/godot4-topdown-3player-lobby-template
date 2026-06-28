class_name LobbyScreen
extends Control

const MAIN_MENU_SCENE_PATH := "res://scenes/main_menu.tscn"
const GAME_SCENE_PATH := "res://scenes/main.tscn"

@onready var host_info_label: Label = $MarginContainer/MainContainer/TopRow/DebugInfoPanel/DebugInfoVBox/HostInfoLabel
@onready var port_label: Label = $MarginContainer/MainContainer/TopRow/DebugInfoPanel/DebugInfoVBox/PortLabel
@onready var friend_code_label: Label = $MarginContainer/MainContainer/TopRow/DebugInfoPanel/DebugInfoVBox/FriendCodeLabel
@onready var status_label: Label = $MarginContainer/MainContainer/TopRow/DebugInfoPanel/DebugInfoVBox/StatusLabel
@onready var chat_history: RichTextLabel = $MarginContainer/MainContainer/TopRow/ChatPanel/ChatVBox/ChatScroll/ChatHistory
@onready var chat_input_line_edit: LineEdit = $MarginContainer/MainContainer/TopRow/ChatPanel/ChatVBox/ChatInputRow/ChatInputLineEdit
@onready var send_button: Button = $MarginContainer/MainContainer/TopRow/ChatPanel/ChatVBox/ChatInputRow/SendButton
@onready var player_table_rows: GridContainer = $MarginContainer/MainContainer/CenterPlayerTablePanel/PlayerTableVBox/PlayerTableRows
@onready var ready_button: Button = $MarginContainer/MainContainer/BottomButtonRow/ReadyButton
@onready var start_game_button: Button = $MarginContainer/MainContainer/BottomButtonRow/StartGameButton
@onready var leave_lobby_button: Button = $MarginContainer/MainContainer/BottomButtonRow/LeaveLobbyButton


func _ready() -> void:
	ready_button.pressed.connect(_on_ready_pressed)
	start_game_button.pressed.connect(_on_start_game_pressed)
	leave_lobby_button.pressed.connect(_on_leave_lobby_pressed)
	send_button.pressed.connect(_on_send_chat_pressed)
	chat_input_line_edit.text_submitted.connect(_on_chat_text_submitted)

	var lobby: Node = _lobby_manager()
	if lobby != null:
		if lobby.has_signal("lobby_updated"):
			lobby.connect("lobby_updated", _on_lobby_updated)
		if lobby.has_signal("lobby_join_failed"):
			lobby.connect("lobby_join_failed", _on_lobby_join_failed)
		if lobby.has_signal("returned_to_main_menu"):
			lobby.connect("returned_to_main_menu", _on_returned_to_main_menu)
		if lobby.has_signal("chat_message_received"):
			lobby.connect("chat_message_received", _on_chat_message_received)

	var match_manager: Node = _match_manager()
	if match_manager != null and match_manager.has_signal("match_started"):
		match_manager.connect("match_started", _on_match_started)

	var network: Node = _network_manager()
	if network != null:
		if network.has_signal("disconnected"):
			network.connect("disconnected", _on_network_disconnected)
		if network.has_signal("connection_failed"):
			network.connect("connection_failed", _on_connection_failed)

	_refresh()


func _on_lobby_updated(_lobby_data) -> void:
	if not is_inside_tree():
		return
	_refresh()


func _on_lobby_join_failed(reason: String) -> void:
	if not is_inside_tree():
		return
	_set_status(reason)


func _on_chat_message_received(_sender_id: int, _sender_name: String, _message: String) -> void:
	if not is_inside_tree():
		return
	_refresh_chat()


func _on_ready_pressed() -> void:
	var lobby: Node = _lobby_manager()
	var player: PlayerInfo = _local_non_host_player()
	if lobby == null or player == null:
		return
	lobby.call("set_ready", player.player_id, not player.ready)


func _on_start_game_pressed() -> void:
	var lobby: Node = _lobby_manager()
	if lobby == null:
		_set_status("LobbyManager is not available.")
		return
	if not bool(lobby.call("is_local_player_host")):
		_set_status("Only the host can start the game.")
		return
	if not bool(lobby.call("is_everyone_ready")):
		_set_status("All non-host players must be ready.")
		return

	_set_status("Starting game...")
	var started: bool = bool(lobby.call("begin_game"))
	if not started:
		_set_status("Could not start. All non-host players must be ready.")


func _on_leave_lobby_pressed() -> void:
	var lobby: Node = _lobby_manager()
	if lobby != null:
		lobby.call("return_to_main_menu")
	_open_main_menu_scene()


func _on_send_chat_pressed() -> void:
	_send_chat_message()


func _on_chat_text_submitted(_text: String) -> void:
	_send_chat_message()


func _send_chat_message() -> void:
	var lobby: Node = _lobby_manager()
	if lobby == null:
		_set_status("LobbyManager is not available.")
		return
	var message := chat_input_line_edit.text
	if not bool(lobby.call("send_chat_message", message)):
		_set_status("Enter a message before sending.")
		return
	chat_input_line_edit.clear()


func _on_match_started() -> void:
	if not is_inside_tree():
		return
	_open_game_scene()


func _on_returned_to_main_menu() -> void:
	if not is_inside_tree():
		return
	_open_main_menu_scene()


func _on_network_disconnected() -> void:
	if not is_inside_tree():
		return
	_set_status("Disconnected from host.")
	_open_main_menu_scene()


func _on_connection_failed(reason: String) -> void:
	if not is_inside_tree():
		return
	_set_status(reason)


func _refresh() -> void:
	if not is_inside_tree():
		return
	var lobby: Node = _lobby_manager()
	if lobby == null:
		_set_status("LobbyManager is not available.")
		return

	var data: LobbyData = lobby.call("get_lobby_data")
	host_info_label.text = "Host address: %s" % _host_address_text(data)
	port_label.text = "Port: %d" % data.port
	friend_code_label.text = "Friend code: %s" % (data.friend_code if not data.friend_code.is_empty() else "N/A")

	_refresh_player_table(data)
	_refresh_chat()
	_refresh_buttons(lobby, data)


func _refresh_player_table(data: LobbyData) -> void:
	_clear_children(player_table_rows)
	for player in data.players:
		_add_table_label(player.player_name if not player.player_name.is_empty() else "Player %d" % player.player_id)
		_add_table_label("Host" if player.is_host else "Player")
		_add_table_label("Ready" if player.is_host or player.ready else "Not Ready")
		var locality := "Local" if player.is_local else "Remote"
		var status := "Connected" if player.connected else "Disconnected"
		_add_table_label("%s / %s" % [status, locality])


func _refresh_buttons(lobby: Node, data: LobbyData) -> void:
	var is_host: bool = bool(lobby.call("is_local_player_host"))
	var ready_player := _local_non_host_player()
	ready_button.visible = ready_player != null
	ready_button.disabled = ready_player == null
	if ready_player != null:
		ready_button.text = "Not Ready" if ready_player.ready else "Ready"

	start_game_button.visible = is_host
	start_game_button.disabled = not is_host or not bool(lobby.call("is_everyone_ready"))
	if is_host:
		_set_status("Ready to start." if not start_game_button.disabled else "Waiting for non-host players to ready.")
	elif _local_player_is_pending(data):
		_set_status("Waiting for host acceptance.")
	else:
		_set_status("Connected to lobby.")


func _refresh_chat() -> void:
	var lobby: Node = _lobby_manager()
	if lobby == null:
		return
	chat_history.clear()
	var messages: Array = lobby.call("get_chat_messages")
	for entry in messages:
		chat_history.add_text("%s: %s\n" % [entry.get("sender_name", "Player"), entry.get("message", "")])
	chat_history.scroll_to_line(max(0, chat_history.get_line_count() - 1))


func _add_table_label(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.clip_text = true
	player_table_rows.add_child(label)


func _clear_children(node: Node) -> void:
	for child in node.get_children():
		child.queue_free()


func _local_non_host_player() -> PlayerInfo:
	var lobby: Node = _lobby_manager()
	if lobby == null:
		return null
	for player in lobby.call("get_players"):
		if player.is_local and not player.is_host:
			return player
	return null


func _local_player_is_pending(data: LobbyData) -> bool:
	for player in data.pending_players:
		if player.is_local:
			return true
	return false


func _host_address_text(data: LobbyData) -> String:
	if data.transport_mode == "local":
		return "Local simulation"
	if not data.direct_ip_address.is_empty() and data.direct_ip_address != "0.0.0.0":
		return data.direct_ip_address

	var addresses := _local_ipv4_addresses()
	if addresses.is_empty():
		return "127.0.0.1"
	return "127.0.0.1 or %s" % ", ".join(addresses)


func _local_ipv4_addresses() -> Array[String]:
	var result: Array[String] = []
	for address in IP.get_local_addresses():
		if not _is_useful_ipv4(address):
			continue
		result.append(address)
	result.sort()
	return result


func _is_useful_ipv4(address: String) -> bool:
	if address.count(".") != 3:
		return false
	if address.begins_with("127."):
		return false
	if address.begins_with("169.254."):
		return false
	return true


func _set_status(message: String) -> void:
	status_label.text = message


func _open_game_scene() -> void:
	var result := get_tree().change_scene_to_file(GAME_SCENE_PATH)
	if result != OK:
		_set_status("Could not open game scene: %s" % error_string(result))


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


func _network_manager() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/NetworkManager")
