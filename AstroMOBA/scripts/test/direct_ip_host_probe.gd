extends SceneTree

const PORT := 7777
const TIMEOUT_MSEC := 12000


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame

	var lobby: Node = root.get_node_or_null("/root/LobbyManager")
	if lobby == null:
		print("HOST_PROBE_FAIL: LobbyManager missing")
		quit(1)
		return

	if not bool(lobby.call("host_direct_ip_lobby", PORT)):
		print("HOST_PROBE_FAIL: host_direct_ip_lobby failed")
		quit(1)
		return

	print("HOST_PROBE_READY: 127.0.0.1:%d" % PORT)
	var deadline := Time.get_ticks_msec() + TIMEOUT_MSEC
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if int(lobby.call("get_active_player_count")) >= 2:
			print("HOST_PROBE_PASS: client joined")
			for _i in range(90):
				await process_frame
			lobby.call("return_to_main_menu")
			await process_frame
			quit(0)
			return

	print("HOST_PROBE_FAIL: timed out waiting for client")
	lobby.call("return_to_main_menu")
	await process_frame
	quit(1)
