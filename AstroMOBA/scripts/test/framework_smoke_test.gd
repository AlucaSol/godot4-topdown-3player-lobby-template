extends SceneTree

const MAIN_MENU_SCENE_PATH := "res://scenes/main_menu.tscn"
const LOBBY_SCENE_PATH := "res://scenes/lobby.tscn"
const PAUSE_MENU_SCENE_PATH := "res://scenes/pause_menu.tscn"
const GAME_HUD_SCENE_PATH := "res://scenes/game_hud.tscn"
const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const PLAYER_SCENE_PATH := "res://scenes/player.tscn"

var _failures: Array[String] = []
var _main_instance: Node = null


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame

	print("AstroMOBA framework smoke test started.")

	var main_menu_scene: PackedScene = load(MAIN_MENU_SCENE_PATH)
	var lobby_scene: PackedScene = load(LOBBY_SCENE_PATH)
	var pause_menu_scene: PackedScene = load(PAUSE_MENU_SCENE_PATH)
	var game_hud_scene: PackedScene = load(GAME_HUD_SCENE_PATH)
	var main_scene: PackedScene = load(MAIN_SCENE_PATH)
	var player_scene: PackedScene = load(PLAYER_SCENE_PATH)

	_expect(main_menu_scene != null, "load main_menu.tscn")
	_expect(lobby_scene != null, "load lobby.tscn")
	_expect(pause_menu_scene != null, "load pause_menu.tscn")
	_expect(game_hud_scene != null, "load game_hud.tscn")
	_expect(main_scene != null, "load main.tscn")
	_expect(player_scene != null, "load player.tscn")

	var framework_state: Node = _autoload("FrameworkState")
	var network_manager: Node = _autoload("NetworkManager")
	var lobby_manager: Node = _autoload("LobbyManager")
	var match_manager: Node = _autoload("MatchManager")
	var local_player_manager: Node = _autoload("LocalPlayerManager")

	_expect(framework_state != null, "FrameworkState autoload exists")
	_expect(network_manager != null, "NetworkManager autoload exists")
	_expect(lobby_manager != null, "LobbyManager autoload exists")
	_expect(match_manager != null, "MatchManager autoload exists")
	_expect(local_player_manager != null, "LocalPlayerManager autoload exists")

	if main_menu_scene == null or lobby_scene == null or pause_menu_scene == null or game_hud_scene == null or main_scene == null or player_scene == null:
		_finish()
		return
	if lobby_manager == null or match_manager == null or local_player_manager == null:
		_finish()
		return

	_verify_scene_structure(main_menu_scene, lobby_scene, pause_menu_scene, game_hud_scene)
	await _verify_lobby_ready_chat_pending_and_spawning(main_scene, lobby_scene, pause_menu_scene, lobby_manager, match_manager, local_player_manager)
	await _verify_accepted_pending_player_transitions_to_main(lobby_scene, lobby_manager, match_manager)
	await _verify_host_migration(lobby_manager, local_player_manager)
	await _verify_host_migration_failure_recovery(main_scene, lobby_manager, match_manager, local_player_manager, network_manager)

	_finish()


func _verify_scene_structure(main_menu_scene: PackedScene, lobby_scene: PackedScene, pause_menu_scene: PackedScene, game_hud_scene: PackedScene) -> void:
	var menu_instance: Node = main_menu_scene.instantiate()
	_expect(menu_instance != null, "instantiate main_menu.tscn")
	if menu_instance != null:
		_expect(menu_instance.get_node_or_null("MarginContainer/PanelContainer/VBoxContainer/NewGameButton") != null, "main menu has New Game button")
		_expect(menu_instance.get_node_or_null("MarginContainer/PanelContainer/VBoxContainer/JoinRow/JoinGameButton") != null, "main menu has Join Game button")
		_expect(menu_instance.get_node_or_null("MarginContainer/PanelContainer/VBoxContainer/JoinRow/JoinCodeLineEdit") != null, "main menu has join address entry")
		_expect(menu_instance.get_node_or_null("MarginContainer/PanelContainer/VBoxContainer/JoinRow/PortLineEdit") != null, "main menu has port entry")
		menu_instance.queue_free()

	var lobby_instance: Node = lobby_scene.instantiate()
	_expect(lobby_instance != null, "instantiate lobby.tscn")
	if lobby_instance != null:
		_expect(lobby_instance.get_node_or_null("MarginContainer/MainContainer/TopRow/DebugInfoPanel/DebugInfoVBox/HostInfoLabel") != null, "lobby has host info label")
		_expect(lobby_instance.get_node_or_null("MarginContainer/MainContainer/TopRow/ChatPanel/ChatVBox/ChatScroll/ChatHistory") != null, "lobby has chat history")
		_expect(lobby_instance.get_node_or_null("MarginContainer/MainContainer/TopRow/ChatPanel/ChatVBox/ChatInputRow/ChatInputLineEdit") != null, "lobby has chat input")
		_expect(lobby_instance.get_node_or_null("MarginContainer/MainContainer/CenterPlayerTablePanel/PlayerTableVBox/PlayerTableRows") != null, "lobby has player table rows")
		_expect(lobby_instance.get_node_or_null("MarginContainer/MainContainer/BottomButtonRow/ReadyButton") != null, "lobby has Ready button")
		_expect(lobby_instance.get_node_or_null("MarginContainer/MainContainer/BottomButtonRow/StartGameButton") != null, "lobby has Start Game button")
		_expect(lobby_instance.get_node_or_null("MarginContainer/MainContainer/BottomButtonRow/LeaveLobbyButton") != null, "lobby has Leave Lobby button")
		lobby_instance.queue_free()

	var pause_instance: Node = pause_menu_scene.instantiate()
	_expect(pause_instance != null, "instantiate pause_menu.tscn")
	if pause_instance != null:
		_expect(pause_instance.get_node_or_null("MarginContainer/PanelContainer/VBoxContainer/ActivePlayerList") != null, "pause menu has active player list")
		_expect(pause_instance.get_node_or_null("MarginContainer/PanelContainer/VBoxContainer/PendingSection/PendingPlayerList") != null, "pause menu has pending player list")
		_expect(pause_instance.get_node_or_null("MarginContainer/PanelContainer/VBoxContainer/ButtonRow/ResumeButton") != null, "pause menu has Resume button")
		_expect(pause_instance.get_node_or_null("MarginContainer/PanelContainer/VBoxContainer/ButtonRow/EndGameButton") != null, "pause menu has End Game button")
		pause_instance.queue_free()

	var player_instance: Node = load(PLAYER_SCENE_PATH).instantiate()
	_expect(player_instance is CharacterBody3D, "player.tscn root is CharacterBody3D")
	if player_instance != null:
		_expect(player_instance.get_node_or_null("CameraPivot/Camera3D") is Camera3D, "player.tscn has per-player Camera3D")
		_expect(player_instance.has_method("set_player_info"), "player.tscn has player controller ownership setup")
		player_instance.queue_free()

	var player_script := FileAccess.open("res://scripts/player/player_controller.gd", FileAccess.READ)
	_expect(player_script != null, "player_controller.gd exists")
	if player_script != null:
		var player_source := player_script.get_as_text()
		_expect(player_source.find("move_and_slide") >= 0, "player movement script uses move_and_slide")
		_expect(player_source.find("player_transform_sync") >= 0, "player movement script has movement sync hook")

	var hud_instance: Node = game_hud_scene.instantiate()
	_expect(hud_instance != null, "instantiate game_hud.tscn")
	if hud_instance != null:
		_expect(hud_instance.get_node_or_null("Root/PauseButton") != null, "game HUD has visible Pause button")
		_expect(hud_instance.get_node_or_null("Root/StatusLabel") != null, "game HUD has recovery status label")
		hud_instance.queue_free()


func _verify_lobby_ready_chat_pending_and_spawning(
	main_scene: PackedScene,
	lobby_scene: PackedScene,
	pause_menu_scene: PackedScene,
	lobby_manager: Node,
	match_manager: Node,
	local_player_manager: Node
) -> void:
	lobby_manager.call("return_to_main_menu")
	await process_frame

	_main_instance = main_scene.instantiate()
	_expect(_main_instance != null, "instantiate main.tscn")
	if _main_instance == null:
		return

	var controller: Node = _main_instance.get_node_or_null("TestMainController")
	if controller != null:
		controller.set("auto_start_local_session", false)

	root.add_child(_main_instance)
	await process_frame
	_expect(_main_instance.get_node_or_null("PlayerSpawnRoot") != null, "main.tscn contains PlayerSpawnRoot")
	_expect(_main_instance.get_node_or_null("SpawnPoints/SpawnPoint_East") != null, "main.tscn contains SpawnPoint_East")
	_expect(_main_instance.get_node_or_null("SpawnPoints/SpawnPoint_North") != null, "main.tscn contains SpawnPoint_North")
	_expect(_main_instance.get_node_or_null("SpawnPoints/SpawnPoint_West") != null, "main.tscn contains SpawnPoint_West")

	var hosted: bool = bool(lobby_manager.call("host_lobby", "local", 7777))
	await process_frame
	_expect(hosted, "host local lobby")
	_expect(int(lobby_manager.call("get_active_player_count")) == 1, "Player 1 active after host")
	_expect(_accepted_player_ids(lobby_manager) == [1], "Player 1 accepted")
	_expect(bool(lobby_manager.call("is_everyone_ready")), "host alone may start game")
	_expect(_spawned_player_names() == ["Player_1"], "one spawned scene for Player 1")

	_expect(not bool(lobby_manager.call("send_chat_message", "")), "empty chat message rejected")
	_expect(bool(lobby_manager.call("send_chat_message", "Hello from host")), "host chat message accepted")
	var chat_messages: Array = lobby_manager.call("get_chat_messages")
	_expect(chat_messages.size() == 1 and str(chat_messages[0].get("message", "")) == "Hello from host", "chat message stored with text")

	var added_second: bool = bool(local_player_manager.call("add_local_player"))
	await process_frame
	_expect(added_second, "add second local player")
	_expect(int(lobby_manager.call("get_active_player_count")) == 2, "two active accepted players")
	_expect(not bool(lobby_manager.call("is_everyone_ready")), "new non-host player disables start readiness")

	var lobby_instance: Node = lobby_scene.instantiate()
	root.add_child(lobby_instance)
	await process_frame
	var start_game_button: Button = lobby_instance.get_node_or_null("MarginContainer/MainContainer/BottomButtonRow/StartGameButton")
	var ready_button: Button = lobby_instance.get_node_or_null("MarginContainer/MainContainer/BottomButtonRow/ReadyButton")
	_expect(start_game_button != null and start_game_button.disabled, "Start Game button disabled until non-host ready")
	_expect(ready_button != null and ready_button.visible, "Ready button visible for local non-host player")

	lobby_manager.call("set_ready", 2, true)
	await process_frame
	_expect(bool(lobby_manager.call("is_everyone_ready")), "all non-host players ready")
	_expect(start_game_button != null and not start_game_button.disabled, "Start Game button enabled after ready")
	if lobby_instance != null and is_instance_valid(lobby_instance):
		lobby_instance.queue_free()
	lobby_instance = null
	await process_frame

	var started: bool = bool(lobby_manager.call("begin_game"))
	await process_frame
	_expect(started, "host starts game after ready")
	_expect(bool(match_manager.call("is_match_running")), "MatchManager running after begin_game")
	_expect(_spawned_player_names() == ["Player_1", "Player_2"], "active accepted players spawned after match start")
	_expect(_spawned_player_positions_are_distinct(), "spawned players use distinct spawn points")
	_expect(_local_player_camera_is_current(), "local player camera is current")

	var hud_pause_button: Button = _main_instance.get_node_or_null("GameHUD/Root/PauseButton")
	_expect(hud_pause_button != null, "active game exposes visible Pause button")
	if hud_pause_button != null:
		hud_pause_button.emit_signal("pressed")
	await process_frame
	_expect(bool(match_manager.call("is_match_paused")), "Pause button pauses active match")
	_expect(_main_instance.get_node_or_null("TestMainController/PauseMenuLayer") != null, "Pause button opens pause menu layer")
	if controller != null and controller.has_method("close_pause_menu"):
		controller.call("close_pause_menu")
	await process_frame
	_expect(not bool(match_manager.call("is_match_paused")), "Resume path closes pause menu and unpauses")

	var pause_instance: Node = pause_menu_scene.instantiate()
	root.add_child(pause_instance)
	await process_frame
	_expect(bool(match_manager.call("is_match_paused")), "pause menu pauses active match")
	var pending_list: Node = pause_instance.get_node_or_null("MarginContainer/PanelContainer/VBoxContainer/PendingSection/PendingPlayerList")
	_expect(pending_list != null, "host pause menu has pending list")
	if pause_instance.has_signal("close_requested"):
		pause_instance.emit_signal("close_requested")
	match_manager.call("resume_match")
	pause_instance.queue_free()
	await process_frame
	_expect(not bool(match_manager.call("is_match_paused")), "resume clears paused state")

	var pending_id: int = int(lobby_manager.call("join_local_player", 2, -1))
	await process_frame
	_expect(pending_id == 3, "joining during match creates Player 3 pending slot")
	_expect(int(lobby_manager.call("get_active_player_count")) == 2, "pending player is not active before acceptance")
	_expect(_pending_player_ids(lobby_manager) == [3], "Player 3 is pending")
	_expect(_spawned_player_names() == ["Player_1", "Player_2"], "pending player is not spawned")

	lobby_manager.call("accept_pending_player", pending_id)
	await process_frame
	await process_frame
	_expect(int(lobby_manager.call("get_active_player_count")) == 3, "accepted pending player becomes active")
	_expect(_pending_player_ids(lobby_manager).is_empty(), "pending list clears after acceptance")
	_expect(_spawned_player_names() == ["Player_1", "Player_2", "Player_3"], "accepted pending player spawns once")
	_expect(_spawned_player_positions_are_distinct(), "three active players use three distinct spawn points")

	lobby_manager.call("remove_local_player", 2)
	await process_frame
	await process_frame
	_expect(int(lobby_manager.call("get_active_player_count")) == 2, "active count drops after removing Player 2")
	_expect(_accepted_player_ids(lobby_manager) == [1, 3], "only Player 2 removed from accepted players")
	_expect(_spawned_player_names() == ["Player_1", "Player_3"], "despawn removed Player 2 only")

	lobby_manager.call("return_to_main_menu")
	await process_frame
	await process_frame
	_expect(_spawned_player_names().is_empty(), "return to main menu clears spawned player scenes")

	if _main_instance != null and is_instance_valid(_main_instance):
		_main_instance.queue_free()
	_main_instance = null
	current_scene = null
	await process_frame


func _verify_accepted_pending_player_transitions_to_main(lobby_scene: PackedScene, lobby_manager: Node, match_manager: Node) -> void:
	lobby_manager.call("return_to_main_menu")
	await process_frame
	match_manager.call("return_to_main_menu")

	var lobby_instance: Node = lobby_scene.instantiate()
	_expect(lobby_instance != null, "instantiate lobby for accepted-player transition")
	if lobby_instance == null:
		return
	root.add_child(lobby_instance)
	current_scene = lobby_instance
	await process_frame

	var pending_state := LobbyData.new()
	pending_state.host_id = 1
	pending_state.host_peer_id = 99
	pending_state.transport_mode = "direct_ip"
	pending_state.match_running = true
	pending_state.match_started = true
	pending_state.lobby_open = true
	pending_state.players = [_make_smoke_player(1, 99, false, true)]
	pending_state.pending_players = [_make_smoke_player(2, 1, true, false)]
	lobby_manager.call("_apply_lobby_state", pending_state)
	await process_frame
	_expect(current_scene != null and current_scene.name == "Lobby", "pending accepted-client remains in lobby before acceptance")
	_expect(not bool(match_manager.call("is_match_running")), "pending accepted-client has not entered match before acceptance")

	var accepted_state := pending_state.duplicate_data()
	accepted_state.players = [
		_make_smoke_player(1, 99, false, true),
		_make_smoke_player(2, 1, true, false),
	]
	accepted_state.pending_players = []
	lobby_manager.call("_apply_lobby_state", accepted_state)
	for _i in range(8):
		await process_frame

	_expect(bool(match_manager.call("is_match_running")), "accepted pending player starts local match")
	_expect(current_scene != null and current_scene.name == "Main", "accepted pending player transitions from lobby to main")
	lobby_manager.call("return_to_main_menu")
	await process_frame
	if current_scene != null and is_instance_valid(current_scene):
		current_scene.queue_free()
	current_scene = null


func _verify_host_migration(lobby_manager: Node, local_player_manager: Node) -> void:
	lobby_manager.call("return_to_main_menu")
	await process_frame


func _verify_host_migration_failure_recovery(
	main_scene: PackedScene,
	lobby_manager: Node,
	match_manager: Node,
	local_player_manager: Node,
	network_manager: Node
) -> void:
	lobby_manager.call("return_to_main_menu")
	await process_frame

	_main_instance = main_scene.instantiate()
	_expect(_main_instance != null, "instantiate main.tscn for migration failure recovery")
	if _main_instance == null:
		return

	var controller: Node = _main_instance.get_node_or_null("TestMainController")
	if controller != null:
		controller.set("auto_start_local_session", false)

	root.add_child(_main_instance)
	current_scene = _main_instance
	await process_frame

	_expect(bool(lobby_manager.call("host_lobby", "local", 7777)), "host local lobby before migration failure recovery")
	await process_frame
	_expect(bool(local_player_manager.call("add_local_player")), "add player before migration failure recovery")
	await process_frame
	lobby_manager.call("set_ready", 2, true)
	_expect(bool(lobby_manager.call("begin_game")), "begin match before migration failure recovery")
	await process_frame

	match_manager.call("handle_host_migration_failed", "Host migration failed. Returning to main menu...", 0.05)
	await _wait_seconds(0.15)
	for _i in range(5):
		await process_frame

	_expect(_has_main_menu_scene(), "migration failure recovery returns to main menu")
	_expect(int(lobby_manager.call("get_active_player_count")) == 0, "migration failure clears active players")
	_expect(lobby_manager.call("get_pending_players").is_empty(), "migration failure clears pending players")
	_expect(not bool(match_manager.call("is_match_running")), "migration failure clears match running")
	_expect(not bool(match_manager.call("is_match_paused")), "migration failure clears pause state")
	_expect(str(network_manager.call("get_connection_status")) == "disconnected", "migration failure resets network connection status")
	_expect(bool(lobby_manager.call("host_lobby", "local", 7777)), "new game can start after migration failure recovery")
	await process_frame
	lobby_manager.call("return_to_main_menu")
	await process_frame
	if current_scene != null and is_instance_valid(current_scene):
		current_scene.queue_free()
	current_scene = null

	var hosted: bool = bool(lobby_manager.call("host_lobby", "local", 7777))
	await process_frame
	_expect(hosted, "host local lobby for host migration")
	_expect(bool(local_player_manager.call("add_local_player")), "add migration candidate")
	await process_frame
	lobby_manager.call("remove_local_player", 1)
	await process_frame

	var host_player: PlayerInfo = _host_player(lobby_manager)
	_expect(host_player != null, "host migrates to remaining local player")
	_expect(host_player != null and host_player.player_id == 2, "host migration selects lowest remaining player ID")
	_expect(int(lobby_manager.call("get_active_player_count")) == 1, "host migration keeps remaining player active")

	lobby_manager.call("return_to_main_menu")
	await process_frame


func _autoload(name: String) -> Node:
	var node: Node = root.get_node_or_null(name)
	if node == null:
		node = root.get_node_or_null("/root/%s" % name)
	return node


func _accepted_player_ids(lobby_manager: Node) -> Array[int]:
	var ids: Array[int] = []
	var players: Array = lobby_manager.call("get_players")
	for player in players:
		if player.accepted and player.active and player.connected:
			ids.append(player.player_id)
	ids.sort()
	return ids


func _pending_player_ids(lobby_manager: Node) -> Array[int]:
	var ids: Array[int] = []
	var players: Array = lobby_manager.call("get_pending_players")
	for player in players:
		ids.append(player.player_id)
	ids.sort()
	return ids


func _host_player(lobby_manager: Node) -> PlayerInfo:
	var players: Array = lobby_manager.call("get_players")
	for player in players:
		if player.is_host:
			return player
	return null


func _make_smoke_player(player_id: int, peer_id: int, is_local: bool, is_host: bool) -> PlayerInfo:
	var player := PlayerInfo.new()
	player.player_id = player_id
	player.peer_id = peer_id
	player.player_name = "Player %d" % player_id
	player.ready = true
	player.accepted = true
	player.connected = true
	player.is_host = is_host
	player.is_local = is_local
	player.is_remote = not is_local
	player.local_input_index = 0 if is_local else -1
	player.controller_id = -1
	player.keyboard_assigned = is_local
	player.active = true
	return player


func _spawned_player_names() -> Array[String]:
	return _spawned_player_names_for(_main_instance)


func _spawned_player_names_for(scene: Node) -> Array[String]:
	var names: Array[String] = []
	if scene == null or not is_instance_valid(scene):
		return names
	var spawn_root: Node = scene.get_node_or_null("PlayerSpawnRoot")
	if spawn_root == null:
		return names
	for child in spawn_root.get_children():
		names.append(child.name)
	names.sort()
	return names


func _spawned_player_positions_are_distinct() -> bool:
	if _main_instance == null or not is_instance_valid(_main_instance):
		return false
	var spawn_root: Node = _main_instance.get_node_or_null("PlayerSpawnRoot")
	if spawn_root == null:
		return false
	var positions := {}
	for child in spawn_root.get_children():
		if child is Node3D:
			var p: Vector3 = child.global_position
			var key := "%0.2f,%0.2f,%0.2f" % [p.x, p.y, p.z]
			if positions.has(key):
				return false
			positions[key] = true
	return positions.size() == spawn_root.get_child_count()


func _local_player_camera_is_current() -> bool:
	if _main_instance == null or not is_instance_valid(_main_instance):
		return false
	var player := _main_instance.get_node_or_null("PlayerSpawnRoot/Player_1")
	if player == null:
		return false
	var camera := player.get_node_or_null("CameraPivot/Camera3D")
	return camera is Camera3D and camera.current


func _wait_seconds(seconds: float) -> void:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		await process_frame


func _has_main_menu_scene() -> bool:
	if current_scene != null and is_instance_valid(current_scene) and current_scene.name == "MainMenu":
		return true
	return root.get_node_or_null("MainMenu") != null


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("PASS: %s" % label)
	else:
		print("FAIL: %s" % label)
		_failures.append(label)


func _finish() -> void:
	if _main_instance != null and is_instance_valid(_main_instance):
		_main_instance.queue_free()

	if _failures.is_empty():
		print("AstroMOBA framework smoke test PASS.")
		quit(0)
	else:
		push_error("AstroMOBA framework smoke test FAIL: %s" % ", ".join(_failures))
		quit(1)
