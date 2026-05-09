extends Node

# ── Mode ─────────────────────────────────────────────────────────────────────
enum Mode { NONE, HOST, MEMBER }
var mode: Mode = Mode.NONE
var local_peer_id: String = ""
var host_peer_id:  String = ""   # Only meaningful on Member

# ── Connected Peers ───────────────────────────────────────────────────────────
# On Host:   { peer_id: { "name": String, "player_index": int, "last_seen": float } }
# On Member: just the host entry
var peers: Dictionary = {}

# ── Message Type Constants ────────────────────────────────────────────────────
const MSG_NOISE_HANDSHAKE : int = 0x01
const MSG_ROLE_ASSIGNMENT : int = 0x10
const MSG_MEMBER_READY    : int = 0x11
const MSG_GAME_START      : int = 0x12
const MSG_GAME_STATE      : int = 0x13
const MSG_PLAYER_ACTION   : int = 0x14
const MSG_GAME_END        : int = 0x15
const MSG_HEARTBEAT       : int = 0x20
const MSG_ACKNOWLEDGMENT  : int = 0x21
const MSG_RESYNC          : int = 0x22
const MSG_ERROR           : int = 0xFF

# Action sub-type constants
const ACTION_VOTE         : String = "vote"
const ACTION_MISSION_CARD : String = "mission_card"
const ACTION_TEAM_SELECT  : String = "team_select"
const ACTION_ASSASSINATE  : String = "assassinate"

# ── Signals ───────────────────────────────────────────────────────────────────
signal member_connected(peer_id: String)
signal member_disconnected(peer_id: String)
signal member_ready_received(peer_id: String, player_index: int)
signal role_assignment_received(payload: Dictionary)
signal game_start_received(payload: Dictionary)
signal game_state_received(payload: Dictionary)
signal player_action_received(peer_id: String, action_type: String, payload: Dictionary)
signal game_end_received(payload: Dictionary)
signal resync_requested(peer_id: String)
signal error_received(peer_id: String, error_code: int, error_message: String)

# ── Heartbeat Config ──────────────────────────────────────────────────────────
const HEARTBEAT_INTERVAL   : float = 5.0
const PEER_TIMEOUT_SECONDS : float = 15.0
const MAX_ACK_RETRIES      : int   = 3
const ACK_RETRY_INTERVAL   : float = 2.0

var _heartbeat_timer: Timer
var _pending_acks: Dictionary = {}   # { msg_id: { msg, retries, timestamp } }

# ── BLE Transport ─────────────────────────────────────────────────────────────
# BLEAdapter autoload handles the actual transport.
# _ble_stub_loopback is kept for editor-only testing without BLE hardware.
var _ble_stub_loopback: bool = false

# ── Init ─────────────────────────────────────────────────────────────────────
func _ready() -> void:
	local_peer_id = _generate_peer_id()
	_setup_heartbeat_timer()
	GameManager.vote_completed.connect(_on_vote_completed)
	GameManager.mission_completed.connect(_on_mission_completed)

func _generate_peer_id() -> String:
	# Use hardware-based ID when available so the address is stable
	var hw := OS.get_unique_id()
	return hw if hw.length() > 0 else "peer_%d_%d" % [Time.get_ticks_msec(), randi() % 9999]

func _setup_heartbeat_timer() -> void:
	_heartbeat_timer = Timer.new()
	_heartbeat_timer.wait_time = HEARTBEAT_INTERVAL
	_heartbeat_timer.autostart = false
	_heartbeat_timer.timeout.connect(_on_heartbeat_tick)
	add_child(_heartbeat_timer)

# ── GameManager signal handlers ───────────────────────────────────────────────
func _on_vote_completed(_approved: bool, _approve_count: int, _reject_count: int) -> void:
	if is_host():
		send_game_state("vote_result")

func _on_mission_completed(_success: bool, _fail_count: int) -> void:
	if is_host():
		send_game_state("mission_result")

# ── Mode Activation ───────────────────────────────────────────────────────────
func start_as_host() -> void:
	mode = Mode.HOST
	peers.clear()
	_heartbeat_timer.start()
	# Wire BLEAdapter events → NetworkManager
	BLEAdapter.device_connected.connect(_on_ble_device_connected)
	BLEAdapter.device_disconnected.connect(_on_ble_device_disconnected)
	BLEAdapter.data_received.connect(_on_ble_data_received)
	BLEAdapter.ble_error.connect(_on_ble_error)
	# Start GATT server + advertising
	BLEAdapter.start_advertising()
	print("[NetworkManager] HOST mode, peer_id=", local_peer_id)

func start_as_member() -> void:
	mode = Mode.MEMBER
	peers.clear()
	_heartbeat_timer.start()
	BLEAdapter.device_connected.connect(_on_ble_device_connected)
	BLEAdapter.device_disconnected.connect(_on_ble_device_disconnected)
	BLEAdapter.data_received.connect(_on_ble_data_received)
	BLEAdapter.ble_error.connect(_on_ble_error)
	# Scanning is started explicitly from member_lobby.gd
	print("[NetworkManager] MEMBER mode, peer_id=", local_peer_id)

func stop_network() -> void:
	mode = Mode.NONE
	_heartbeat_timer.stop()
	peers.clear()
	_pending_acks.clear()
	BLEAdapter.stop_all()
	# Disconnect BLEAdapter signals safely
	for sig in ["device_connected","device_disconnected","data_received","ble_error"]:
		if BLEAdapter.is_connected(sig, Callable(self, "_on_ble_" + sig.replace("ble_",""))):
			BLEAdapter.disconnect(sig, Callable(self, "_on_ble_" + sig.replace("ble_","")))

# ── Message Construction ──────────────────────────────────────────────────────
func _build_message(msg_type: int, payload: Dictionary, target_peer_id: String = "") -> Dictionary:
	return {
		"type": msg_type,
		"msg_id": _generate_msg_id(),
		"sender": local_peer_id,
		"target": target_peer_id,
		"timestamp": Time.get_ticks_msec(),
		"payload": payload
	}

func _generate_msg_id() -> String:
	return "%d_%d" % [Time.get_ticks_msec(), randi() % 99999]

# ── Send API ──────────────────────────────────────────────────────────────────
func send_role_assignment(target_peer_id: String, player_index: int, role: String,
		team: String, player_name: String) -> void:
	assert(mode == Mode.HOST, "send_role_assignment: only host may call this")
	var payload := {
		"player_index": player_index,
		"role": role,
		"team": team,
		"player_name": player_name
	}
	var msg := _build_message(MSG_ROLE_ASSIGNMENT, payload, target_peer_id)
	_send_with_ack(msg)

func send_member_ready(player_index: int) -> void:
	assert(mode == Mode.MEMBER, "send_member_ready: only member may call this")
	var payload := { "player_index": player_index }
	var msg := _build_message(MSG_MEMBER_READY, payload, host_peer_id)
	_ble_send(msg)

func send_game_start(player_count: int, player_names: Array, current_leader: int) -> void:
	assert(mode == Mode.HOST, "send_game_start: only host may call this")
	var payload := {
		"player_count": player_count,
		"player_names": player_names,
		"current_leader": current_leader,
		"round": 0
	}
	var msg := _build_message(MSG_GAME_START, payload)
	_broadcast(msg)

func send_game_state(phase: String) -> void:
	assert(mode == Mode.HOST, "send_game_state: only host may call this")
	var payload := {
		"current_round":  GameManager.current_round,
		"current_leader": GameManager.current_leader,
		"vote_fail_count": GameManager.vote_fail_count,
		"mission_results": GameManager.mission_results.duplicate(),
		"current_team":   GameManager.current_team.duplicate(),
		"phase": phase
	}
	var msg := _build_message(MSG_GAME_STATE, payload)
	_broadcast(msg)

func send_player_action(action_type: String, action_payload: Dictionary) -> void:
	assert(mode == Mode.MEMBER, "send_player_action: only member may call this")
	var payload := {
		"action_type": action_type,
		"data": action_payload
	}
	var msg := _build_message(MSG_PLAYER_ACTION, payload, host_peer_id)
	_send_with_ack(msg)

func send_game_end(winner: String, final_roles: Array, assassination_target: int) -> void:
	assert(mode == Mode.HOST, "send_game_end: only host may call this")
	var payload := {
		"winner": winner,
		"final_roles": final_roles,
		"mission_results": GameManager.mission_results.duplicate(),
		"assassination_target": assassination_target
	}
	var msg := _build_message(MSG_GAME_END, payload)
	_broadcast(msg)

func send_resync_request() -> void:
	var target := host_peer_id if mode == Mode.MEMBER else ""
	var msg := _build_message(MSG_RESYNC, {}, target)
	_ble_send(msg)

func send_error(to_peer_id: String, error_code: int, error_message: String) -> void:
	var payload := { "error_code": error_code, "message": error_message }
	var msg := _build_message(MSG_ERROR, payload, to_peer_id)
	_ble_send(msg)

# ── Transport Layer (BLE Stub) ────────────────────────────────────────────────
func _broadcast(msg: Dictionary) -> void:
	for peer_id in peers.keys():
		var addressed: Dictionary = msg.duplicate(true)
		addressed["target"] = peer_id
		_ble_send(addressed)

func _send_with_ack(msg: Dictionary) -> void:
	_pending_acks[msg["msg_id"]] = {
		"msg": msg,
		"retries": 0,
		"timestamp": Time.get_ticks_msec() / 1000.0
	}
	_ble_send(msg)

func _ble_send(msg: Dictionary) -> void:
	var json_str  := JSON.stringify(msg)
	var data      := json_str.to_utf8_buffer()
	var target    : String = msg.get("target", "")

	if mode == Mode.HOST:
		if target.is_empty():
			# Broadcast → notify_all on GAME_CHAR
			BLEAdapter.notify_all(BLEAdapter.GAME_CHAR_UUID, data)
		else:
			# Unicast → notify specific Member
			BLEAdapter.notify_device(target, BLEAdapter.GAME_CHAR_UUID, data)
	elif mode == Mode.MEMBER:
		# Write to Host's GAME_CHAR
		BLEAdapter.write_to_host(host_peer_id, BLEAdapter.GAME_CHAR_UUID, data)
	else:
		# Stub / no network
		print("[BLE STUB] SEND: %s" % json_str)
		if _ble_stub_loopback:
			call_deferred("_on_ble_received", json_str)

# ── BLEAdapter event handlers ─────────────────────────────────────────────────
func _on_ble_device_connected(device_address: String) -> void:
	if mode == Mode.MEMBER:
		# We just connected to the Host
		host_peer_id = device_address
		peers[device_address] = {
			"name": device_address,
			"player_index": -1,
			"last_seen": Time.get_ticks_msec() / 1000.0
		}
		# Send handshake so Host knows our peer_id and device name
		var hs_payload := {
			"peer_id": local_peer_id,
			"device_name": OS.get_model_name()
		}
		var msg := _build_message(MSG_NOISE_HANDSHAKE, hs_payload, device_address)
		_ble_send(msg)
	else:
		# Host: a new Member connected — wait for their handshake message
		print("[NetworkManager] BLE device connected: ", device_address)

func _on_ble_device_disconnected(device_address: String) -> void:
	if peers.has(device_address):
		peers.erase(device_address)
		member_disconnected.emit(device_address)

func _on_ble_data_received(device_address: String, _char_uuid: String, data: PackedByteArray) -> void:
	# All game messages arrive via GAME_CHAR or JOIN_CHAR as raw UTF-8 JSON
	var json_str := data.get_string_from_utf8()
	if json_str.is_empty():
		return
	# Inject sender address if the JSON sender field contains our placeholder
	var parsed = JSON.parse_string(json_str)
	if parsed is Dictionary and parsed.get("sender", "") == "":
		parsed["sender"] = device_address
		json_str = JSON.stringify(parsed)
	_on_ble_received(json_str)

func _on_ble_error(msg: String) -> void:
	push_warning("[NetworkManager] BLE error: " + msg)

# Called by the BLE transport or stub when data arrives.
func _on_ble_received(json_str: String) -> void:
	var parsed = JSON.parse_string(json_str)
	if parsed == null or not parsed is Dictionary:
		push_warning("[NetworkManager] Failed to parse message: " + json_str)
		return
	_dispatch_message(parsed)

func _dispatch_message(msg: Dictionary) -> void:
	if not msg.has_all(["type", "msg_id", "sender", "payload"]):
		push_warning("[NetworkManager] Malformed message, missing required keys")
		return

	var msg_type: int       = msg["type"]
	var sender: String      = msg["sender"]
	var msg_id: String      = msg["msg_id"]
	var payload: Dictionary = msg["payload"]

	if peers.has(sender):
		peers[sender]["last_seen"] = Time.get_ticks_msec() / 1000.0

	match msg_type:
		MSG_NOISE_HANDSHAKE:
			_handle_handshake(sender, payload)
		MSG_ROLE_ASSIGNMENT:
			_send_ack(msg_id, sender)
			role_assignment_received.emit(payload)
		MSG_MEMBER_READY:
			var player_idx: int = payload.get("player_index", -1)
			member_ready_received.emit(sender, player_idx)
		MSG_GAME_START:
			game_start_received.emit(payload)
		MSG_GAME_STATE:
			game_state_received.emit(payload)
		MSG_PLAYER_ACTION:
			_send_ack(msg_id, sender)
			var action_type: String    = payload.get("action_type", "")
			var action_data: Dictionary = payload.get("data", {})
			player_action_received.emit(sender, action_type, action_data)
		MSG_GAME_END:
			game_end_received.emit(payload)
		MSG_HEARTBEAT:
			pass
		MSG_ACKNOWLEDGMENT:
			_pending_acks.erase(payload.get("ack_for", ""))
		MSG_RESYNC:
			resync_requested.emit(sender)
		MSG_ERROR:
			error_received.emit(sender, payload.get("error_code", 0), payload.get("message", ""))
		_:
			push_warning("[NetworkManager] Unknown message type: %d" % msg_type)

func _send_ack(original_msg_id: String, to_peer_id: String) -> void:
	var payload := { "ack_for": original_msg_id }
	var msg := _build_message(MSG_ACKNOWLEDGMENT, payload, to_peer_id)
	_ble_send(msg)

func _handle_handshake(sender: String, payload: Dictionary) -> void:
	# Accept handshake: register peer with name from payload
	if not peers.has(sender):
		peers[sender] = {
			"name": payload.get("device_name", sender),
			"player_index": -1,
			"last_seen": Time.get_ticks_msec() / 1000.0
		}
		print("[NetworkManager] Peer handshook: ", sender, " (", payload.get("device_name","?"), ")")
		member_connected.emit(sender)
	else:
		peers[sender]["name"] = payload.get("device_name", sender)
		peers[sender]["last_seen"] = Time.get_ticks_msec() / 1000.0

# ── Heartbeat ─────────────────────────────────────────────────────────────────
func _on_heartbeat_tick() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var timed_out: Array = []

	for peer_id in peers.keys():
		var entry: Dictionary = peers[peer_id]
		if (now - entry.get("last_seen", now)) > PEER_TIMEOUT_SECONDS:
			timed_out.append(peer_id)

	for peer_id in timed_out:
		peers.erase(peer_id)
		print("[NetworkManager] Peer timed out: ", peer_id)
		member_disconnected.emit(peer_id)

	for peer_id in peers.keys():
		var msg := _build_message(MSG_HEARTBEAT, {}, peer_id)
		_ble_send(msg)

	_retry_pending_acks(now)

func _retry_pending_acks(now: float) -> void:
	var to_remove: Array = []
	for msg_id in _pending_acks.keys():
		var entry: Dictionary = _pending_acks[msg_id]
		if (now - entry["timestamp"]) > ACK_RETRY_INTERVAL:
			if entry["retries"] >= MAX_ACK_RETRIES:
				push_warning("[NetworkManager] ACK timeout for msg_id: " + msg_id)
				to_remove.append(msg_id)
			else:
				entry["retries"] += 1
				entry["timestamp"] = now
				_ble_send(entry["msg"])
	for msg_id in to_remove:
		_pending_acks.erase(msg_id)

# ── Utility ───────────────────────────────────────────────────────────────────
func is_host() -> bool:
	return mode == Mode.HOST

func is_member() -> bool:
	return mode == Mode.MEMBER

func is_networked() -> bool:
	return mode != Mode.NONE

func get_peer_count() -> int:
	return peers.size()

func assign_player_index_to_peer(peer_id: String, player_index: int) -> void:
	if peers.has(peer_id):
		peers[peer_id]["player_index"] = player_index

func get_my_player_index() -> int:
	# On a Member device, find this device's own player_index from the peers dict
	# (Host stored it in peer entry when sending role assignment)
	# For Phase 1: stored externally via _my_player_index in scenes
	return -1

func enable_loopback_for_testing(enabled: bool) -> void:
	_ble_stub_loopback = enabled
	BLEAdapter.enable_loopback_for_testing(enabled)

## 供 lobby.gd 在收到 JOIN 訊息後設定玩家名稱
func set_peer_name(peer_id: String, name: String) -> void:
	if peers.has(peer_id):
		peers[peer_id]["name"] = name

## 取得所有已連線 peers 的名稱（依加入順序）
func get_peer_names() -> Array:
	var names: Array = []
	for entry in peers.values():
		names.append(entry.get("name", "?"))
	return names
