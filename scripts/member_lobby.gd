extends Control

# ── State ─────────────────────────────────────────────────────────────────────
var _name_field:   LineEdit               # Player's own name input
var _scan_btn:     Button
var _status_lbl:   Label
var _device_list:  VBoxContainer          # Populated as hosts are discovered

# Discovered hosts: { address: { name, rssi, btn } }
var _discovered:   Dictionary = {}
var _connected:    bool = false
var _my_name:      String = ""

# ── Ready ─────────────────────────────────────────────────────────────────────
func _ready() -> void:
	GameManager.make_bg(self)
	_build_ui()

	# BLEAdapter events
	BLEAdapter.device_discovered.connect(_on_device_discovered)
	BLEAdapter.device_connected.connect(_on_device_connected)
	BLEAdapter.device_disconnected.connect(_on_device_disconnected)
	BLEAdapter.ble_error.connect(_on_ble_error)

	# NetworkManager events
	NetworkManager.game_start_received.connect(_on_game_start)

# ── UI ────────────────────────────────────────────────────────────────────────
func _build_ui() -> void:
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
	vbox.add_theme_constant_override("separation", 20)
	scroll.add_child(vbox)

	# 標題
	var title := GameManager.make_label("⚔  加入阿瓦隆", 34, GameManager.COLOR_GOLD)
	title.custom_minimum_size = Vector2(0, 56)
	vbox.add_child(title)

	vbox.add_child(GameManager.make_separator())

	# 名稱輸入
	var name_lbl := GameManager.make_label("你的玩家名稱", 18, Color(0.75, 0.75, 0.75))
	vbox.add_child(name_lbl)

	_name_field = LineEdit.new()
	_name_field.placeholder_text = "輸入你的名稱..."
	_name_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_field.custom_minimum_size = Vector2(0, 54)
	_name_field.add_theme_font_size_override("font_size", 20)
	vbox.add_child(_name_field)

	vbox.add_child(GameManager.make_separator())

	# 狀態列
	_status_lbl = GameManager.make_label(
		"輸入名稱後搜尋附近的阿瓦隆房間", 17, Color(0.6, 0.6, 0.6))
	vbox.add_child(_status_lbl)

	# 搜尋按鈕
	_scan_btn = GameManager.make_button("搜尋附近房間", GameManager.COLOR_GOOD)
	_scan_btn.custom_minimum_size = Vector2(0, 60)
	_scan_btn.pressed.connect(_on_scan)
	vbox.add_child(_scan_btn)

	vbox.add_child(GameManager.make_separator())

	# 搜尋結果列表
	var list_lbl := GameManager.make_label("附近的阿瓦隆房間", 17, Color(0.6, 0.6, 0.6))
	vbox.add_child(list_lbl)

	_device_list = VBoxContainer.new()
	_device_list.add_theme_constant_override("separation", 10)
	vbox.add_child(_device_list)

	vbox.add_child(GameManager.make_separator())

	# 返回
	var back_btn := GameManager.make_button("← 返回主選單", GameManager.COLOR_PANEL)
	back_btn.custom_minimum_size = Vector2(0, 50)
	back_btn.pressed.connect(_on_back)
	vbox.add_child(back_btn)

# ── Actions ───────────────────────────────────────────────────────────────────
func _on_scan() -> void:
	var name := _name_field.text.strip_edges()
	if name.is_empty():
		_name_field.placeholder_text = "⚠ 請先輸入名稱！"
		return
	_my_name = name
	_discovered.clear()
	for child in _device_list.get_children():
		child.queue_free()

	_status_lbl.text = "掃描中..."
	_scan_btn.text   = "重新搜尋"
	_scan_btn.modulate = Color(1, 1, 0.6)
	BLEAdapter.start_scan()

func _on_connect_pressed(device_address: String) -> void:
	if _connected:
		return
	_status_lbl.text = "連線中..."
	BLEAdapter.stop_scan()
	# Disable all connect buttons while connecting
	for entry in _discovered.values():
		if entry.has("btn"):
			(entry["btn"] as Button).disabled = true
	BLEAdapter.connect_to_host(device_address)

# ── BLEAdapter Callbacks ──────────────────────────────────────────────────────
func _on_device_discovered(device_address: String, device_name: String, rssi: int) -> void:
	if _discovered.has(device_address):
		# Update RSSI label
		var entry: Dictionary = _discovered[device_address]
		if entry.has("rssi_lbl"):
			(entry["rssi_lbl"] as Label).text = "%d dBm" % rssi
		return

	# New device: add a row to the list
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_device_list.add_child(row)

	var info_vbox := VBoxContainer.new()
	info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info_vbox)

	var name_lbl := GameManager.make_label(device_name, 18, GameManager.COLOR_TEXT)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	info_vbox.add_child(name_lbl)

	var rssi_lbl := GameManager.make_label("%d dBm" % rssi, 14, Color(0.55, 0.75, 0.55))
	rssi_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	info_vbox.add_child(rssi_lbl)

	var addr_lbl := GameManager.make_label(device_address, 12, Color(0.4, 0.4, 0.4))
	addr_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	info_vbox.add_child(addr_lbl)

	var conn_btn := GameManager.make_button("連接", GameManager.COLOR_GOOD)
	conn_btn.custom_minimum_size = Vector2(90, 54)
	conn_btn.pressed.connect(func(): _on_connect_pressed(device_address))
	row.add_child(conn_btn)

	_discovered[device_address] = {
		"name": device_name,
		"rssi": rssi,
		"rssi_lbl": rssi_lbl,
		"btn": conn_btn
	}
	_status_lbl.text = "找到 %d 個房間" % _discovered.size()

func _on_device_connected(device_address: String) -> void:
	_connected = true
	_status_lbl.text = "已連線！等待主持人開始遊戲..."
	_status_lbl.add_theme_color_override("font_color", GameManager.COLOR_GOOD)
	_scan_btn.disabled = true

	# Send JOIN message with player name via GAME_CHAR write
	# We pack it as a handshake message so NetworkManager can parse it
	var join_payload := {
		"peer_id": NetworkManager.local_peer_id,
		"device_name": OS.get_model_name(),
		"player_name": _my_name
	}
	var msg := {
		"type": NetworkManager.MSG_NOISE_HANDSHAKE,
		"msg_id": "%d_%d" % [Time.get_ticks_msec(), randi() % 99999],
		"sender": NetworkManager.local_peer_id,
		"target": device_address,
		"timestamp": Time.get_ticks_msec(),
		"payload": join_payload
	}
	var data := JSON.stringify(msg).to_utf8_buffer()
	# Write to JOIN characteristic so Host can parse player name
	BLEAdapter.write_to_host(device_address, BLEAdapter.JOIN_CHAR_UUID, data)

func _on_device_disconnected(_device_address: String) -> void:
	_connected = false
	_status_lbl.text = "已斷線，請重新搜尋。"
	_status_lbl.add_theme_color_override("font_color", GameManager.COLOR_EVIL)
	_scan_btn.disabled = false

func _on_ble_error(msg: String) -> void:
	_status_lbl.text = "錯誤：%s" % msg
	_status_lbl.add_theme_color_override("font_color", GameManager.COLOR_EVIL)

# ── NetworkManager Callbacks ──────────────────────────────────────────────────
func _on_game_start(payload: Dictionary) -> void:
	var player_count: int = payload.get("player_count", 5)
	var names: Array      = payload.get("player_names", [])
	GameManager.player_count   = player_count
	GameManager.current_leader = payload.get("current_leader", 0)
	GameManager.players.clear()
	for name_str in names:
		GameManager.players.append({ "name": name_str, "role": "", "team": "" })
	get_tree().change_scene_to_file("res://scenes/role_reveal.tscn")

func _on_back() -> void:
	BLEAdapter.stop_all()
	NetworkManager.stop_network()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
