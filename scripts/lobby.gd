extends Control

# ── State ─────────────────────────────────────────────────────────────────────
var _name_fields: Array = []         # Single-device: LineEdit array
var _members_ready_count: int = 0    # Network: how many Members confirmed ready

# BLE Host waiting room state
var _player_count: int = 0           # Selected before entering this scene
var _host_name_field: LineEdit       # Host's own player name (BLE mode)
var _join_list_labels: Array = []    # Labels showing each joined Member's name
var _status_lbl: Label               # "等待玩家加入 X/N"
var _start_btn: Button               # Enabled when all slots filled

# JOIN messages arriving from Members carry their chosen name
# We store: { peer_id: "player_name" }
var _member_names: Dictionary = {}

# ── Ready ─────────────────────────────────────────────────────────────────────
func _ready() -> void:
	GameManager.make_bg(self)
	_player_count = GameManager.player_count

	if NetworkManager.is_host():
		_build_ble_host_ui()
		NetworkManager.member_connected.connect(_on_member_connected)
		NetworkManager.member_disconnected.connect(_on_member_disconnected)
		BLEAdapter.data_received.connect(_on_ble_join_data)
	else:
		_build_single_device_ui()

# ═══════════════════════════════════════════════════════════════════════════════
# BLE HOST UI  —  等待玩家加入
# ═══════════════════════════════════════════════════════════════════════════════
func _build_ble_host_ui() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left   = 40
	scroll.offset_right  = -40
	scroll.offset_top    = 30
	scroll.offset_bottom = -30
	add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(640, 0)
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 18)
	scroll.add_child(vbox)

	# 標題
	var title := GameManager.make_label(
		"開房等待  ─  %d 人局" % _player_count, 30, GameManager.COLOR_GOLD)
	title.custom_minimum_size = Vector2(0, 56)
	vbox.add_child(title)

	# 廣播中提示
	var adv_lbl := GameManager.make_label(
		"藍牙廣播中，等待其他玩家加入...", 17, Color(0.55, 0.85, 0.55))
	vbox.add_child(adv_lbl)

	vbox.add_child(GameManager.make_separator())

	# 主持人自己的名稱
	var host_row := HBoxContainer.new()
	host_row.add_theme_constant_override("separation", 12)
	vbox.add_child(host_row)

	var host_lbl := Label.new()
	host_lbl.text = "主持人 (你)"
	host_lbl.custom_minimum_size = Vector2(110, 0)
	host_lbl.add_theme_font_size_override("font_size", 18)
	host_lbl.add_theme_color_override("font_color", GameManager.COLOR_GOLD)
	host_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	host_row.add_child(host_lbl)

	_host_name_field = LineEdit.new()
	_host_name_field.placeholder_text = "輸入你的名稱..."
	_host_name_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host_name_field.custom_minimum_size = Vector2(0, 50)
	_host_name_field.add_theme_font_size_override("font_size", 18)
	_host_name_field.text_changed.connect(_on_host_name_changed)
	host_row.add_child(_host_name_field)

	vbox.add_child(GameManager.make_separator())

	# 連線狀態
	_status_lbl = GameManager.make_label(
		"等待玩家加入  1 / %d" % _player_count, 20, GameManager.COLOR_TEXT)
	vbox.add_child(_status_lbl)

	# 玩家槽（Members，從 player index 1 開始）
	for i in (_player_count - 1):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		vbox.add_child(row)

		var idx_lbl := Label.new()
		idx_lbl.text = "玩家 %d" % (i + 2)
		idx_lbl.custom_minimum_size = Vector2(80, 0)
		idx_lbl.add_theme_font_size_override("font_size", 18)
		idx_lbl.add_theme_color_override("font_color", GameManager.COLOR_TEXT)
		idx_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(idx_lbl)

		var name_lbl := GameManager.make_label("等待加入...", 18, Color(0.5, 0.5, 0.5))
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.add_child(name_lbl)

		_join_list_labels.append(name_lbl)

	vbox.add_child(GameManager.make_separator())

	# 角色配置說明
	var pool      := GameManager.ROLE_POOLS[_player_count]
	var cfg_lbl   := GameManager.make_label(
		"正義方：%s\n邪惡方：%s" % [_roles_to_str(pool["good"]), _roles_to_str(pool["evil"])],
		16, Color(0.65, 0.65, 0.65))
	vbox.add_child(cfg_lbl)

	vbox.add_child(GameManager.make_separator())

	# 開始按鈕（等全員加入才開放）
	_start_btn = GameManager.make_button("開始遊戲 →", GameManager.COLOR_GOOD)
	_start_btn.custom_minimum_size = Vector2(0, 68)
	_start_btn.disabled = true
	_start_btn.pressed.connect(_on_ble_start)
	vbox.add_child(_start_btn)

	var back_btn := GameManager.make_button("← 取消開房", GameManager.COLOR_PANEL)
	back_btn.custom_minimum_size = Vector2(0, 48)
	back_btn.pressed.connect(_on_back)
	vbox.add_child(back_btn)

# Member 連上時更新狀態列
func _on_member_connected(peer_id: String) -> void:
	_update_member_list()

func _on_member_disconnected(peer_id: String) -> void:
	_member_names.erase(peer_id)
	_update_member_list()

# Member 送來 JOIN 訊息（含玩家名稱）
func _on_ble_join_data(_device_address: String, _char_uuid: String, data: PackedByteArray) -> void:
	var json_str := data.get_string_from_utf8()
	var parsed   := JSON.parse_string(json_str)
	if not parsed is Dictionary:
		return
	# JOIN 訊息 type 為 MSG_NOISE_HANDSHAKE (0x01) 且 payload 帶 player_name
	if parsed.get("type", -1) != NetworkManager.MSG_NOISE_HANDSHAKE:
		return
	var sender     : String = parsed.get("sender", _device_address)
	var player_name: String = parsed.get("payload", {}).get("player_name", "")
	if player_name.is_empty():
		return
	_member_names[sender] = player_name
	NetworkManager.set_peer_name(sender, player_name)
	_update_member_list()

func _update_member_list() -> void:
	var connected_names := _member_names.values()
	for i in _join_list_labels.size():
		var lbl: Label = _join_list_labels[i]
		if i < connected_names.size():
			lbl.text = connected_names[i]
			lbl.add_theme_color_override("font_color", GameManager.COLOR_GOOD)
		else:
			lbl.text = "等待加入..."
			lbl.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5))

	var joined := 1 + connected_names.size()   # 1 = Host 本身
	_status_lbl.text = "已加入  %d / %d" % [joined, _player_count]

	var host_ready := (_host_name_field != null and
		not _host_name_field.text.strip_edges().is_empty())
	_start_btn.disabled = not (joined >= _player_count and host_ready)

func _on_host_name_changed(_new_text: String) -> void:
	_update_member_list()

# 開始遊戲：Host 洗牌分配角色
func _on_ble_start() -> void:
	var host_name := _host_name_field.text.strip_edges()
	if host_name.is_empty():
		_host_name_field.placeholder_text = "⚠ 請輸入你的名稱！"
		return

	# 合併名稱：Host(index 0) + Members(index 1..N-1)
	var names : Array = [host_name]
	for peer_id in NetworkManager.peers.keys():
		names.append(_member_names.get(peer_id, NetworkManager.peers[peer_id].get("name","?")))
	names.resize(_player_count)   # 防呆：確保數量正確

	# 洗牌角色
	var pool   := GameManager.ROLE_POOLS[_player_count]
	var roles  := (pool["good"] as Array).duplicate() + (pool["evil"] as Array).duplicate()
	roles.shuffle()

	GameManager.setup_game(_player_count, names, roles)

	# 發送角色給各 Member
	_send_role_assignments_ble()
	NetworkManager.member_ready_received.connect(_on_member_ready)
	_members_ready_count = 0

func _send_role_assignments_ble() -> void:
	var peer_ids := NetworkManager.peers.keys()
	for i in peer_ids.size():
		var peer_id     : String = peer_ids[i]
		var player_index: int    = i + 1   # Host is index 0
		NetworkManager.assign_player_index_to_peer(peer_id, player_index)
		var p: Dictionary = GameManager.players[player_index]
		# Send role assignment via ROLE_CHAR (direct notification)
		var payload := {
			"player_index": player_index,
			"role": p["role"],
			"team": p["team"],
			"player_name": p["name"]
		}
		var msg := {
			"type": NetworkManager.MSG_ROLE_ASSIGNMENT,
			"msg_id": "%d_%d" % [Time.get_ticks_msec(), randi() % 99999],
			"sender": NetworkManager.local_peer_id,
			"target": peer_id,
			"timestamp": Time.get_ticks_msec(),
			"payload": payload
		}
		var data := JSON.stringify(msg).to_utf8_buffer()
		BLEAdapter.notify_device(peer_id, BLEAdapter.ROLE_CHAR_UUID, data)

	# Also broadcast game_start to all Members
	var all_names: Array = []
	for p in GameManager.players:
		all_names.append(p["name"])
	NetworkManager.send_game_start(_player_count, all_names, GameManager.current_leader)

func _on_member_ready(_peer_id: String, _player_index: int) -> void:
	_members_ready_count += 1
	if _members_ready_count >= NetworkManager.get_peer_count():
		NetworkManager.member_ready_received.disconnect(_on_member_ready)
		get_tree().change_scene_to_file("res://scenes/role_reveal.tscn")

# ═══════════════════════════════════════════════════════════════════════════════
# SINGLE-DEVICE UI  —  原有名稱輸入欄位（Mode.NONE）
# ═══════════════════════════════════════════════════════════════════════════════
func _build_single_device_ui() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left  = 40
	scroll.offset_right = -40
	scroll.offset_top   = 30
	scroll.offset_bottom = -30
	add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(640, 0)
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 16)
	scroll.add_child(vbox)

	var count := _player_count
	var title := GameManager.make_label("輸入 %d 位玩家名稱" % count, 32, GameManager.COLOR_GOLD)
	title.custom_minimum_size = Vector2(0, 56)
	vbox.add_child(title)

	vbox.add_child(GameManager.make_separator())

	var pool     := GameManager.ROLE_POOLS[count]
	var cfg_lbl  := GameManager.make_label(
		"正義方：%s\n邪惡方：%s" % [_roles_to_str(pool["good"]), _roles_to_str(pool["evil"])],
		17, Color(0.75, 0.75, 0.75))
	vbox.add_child(cfg_lbl)

	vbox.add_child(GameManager.make_separator())

	for i in count:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		vbox.add_child(row)

		var idx_lbl := Label.new()
		idx_lbl.text = "玩家 %d" % (i + 1)
		idx_lbl.custom_minimum_size = Vector2(80, 0)
		idx_lbl.add_theme_font_size_override("font_size", 18)
		idx_lbl.add_theme_color_override("font_color", GameManager.COLOR_TEXT)
		idx_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(idx_lbl)

		var field := LineEdit.new()
		field.placeholder_text = "輸入名稱..."
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		field.custom_minimum_size = Vector2(0, 48)
		field.add_theme_font_size_override("font_size", 18)
		row.add_child(field)
		_name_fields.append(field)

	vbox.add_child(GameManager.make_separator())

	var start_btn := GameManager.make_button("開始遊戲 →", GameManager.COLOR_GOOD)
	start_btn.custom_minimum_size = Vector2(0, 64)
	start_btn.pressed.connect(_on_start_single)
	vbox.add_child(start_btn)

	var back_btn := GameManager.make_button("← 返回", GameManager.COLOR_PANEL)
	back_btn.custom_minimum_size = Vector2(0, 48)
	back_btn.pressed.connect(_on_back)
	vbox.add_child(back_btn)

func _on_start_single() -> void:
	var names: Array = []
	for field in _name_fields:
		var n: String = (field as LineEdit).text.strip_edges()
		if n.is_empty():
			(field as LineEdit).placeholder_text = "⚠ 請填入名稱！"
			return
		names.append(n)

	var pool  := GameManager.ROLE_POOLS[_player_count]
	var roles := (pool["good"] as Array).duplicate() + (pool["evil"] as Array).duplicate()
	roles.shuffle()

	GameManager.setup_game(_player_count, names, roles)
	get_tree().change_scene_to_file("res://scenes/role_reveal.tscn")

# ── Shared ────────────────────────────────────────────────────────────────────
func _roles_to_str(roles: Array) -> String:
	var names: Array = []
	for r in roles:
		names.append(GameManager.ROLES[r]["name_zh"])
	return "、".join(names)

func _on_back() -> void:
	NetworkManager.stop_network()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
