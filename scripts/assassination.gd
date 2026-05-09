extends Control

# 正義方三次任務成功後，刺客嘗試刺殺梅林

var _selected_target: int = -1
var _target_btns: Array = []
var _confirm_btn: Button
var _target_lbl: Label

# Network
var _my_player_index: int = -1

func _ready() -> void:
	GameManager.make_bg(self)

	if NetworkManager.is_host():
		NetworkManager.send_game_state("assassination")
		NetworkManager.player_action_received.connect(_on_player_action_received)

	_build_ui()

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
	vbox.add_theme_constant_override("separation", 18)
	scroll.add_child(vbox)

	# 標題
	var title := GameManager.make_label("🗡  刺殺階段", 32, GameManager.COLOR_EVIL)
	title.custom_minimum_size = Vector2(0, 60)
	vbox.add_child(title)

	# 說明
	var desc := GameManager.make_label(
		"正義方完成了三次任務！\n\n請將手機秘密交給刺客\n刺客：指認你認為是梅林的玩家\n若刺中梅林，邪惡方逆轉獲勝！",
		20, Color(0.8, 0.8, 0.8))
	vbox.add_child(desc)

	# 顯示刺客名稱（讓刺客認識自己）
	if GameManager.assassin_index >= 0:
		var assassin_name: String = GameManager.players[GameManager.assassin_index]["name"]
		var a_lbl := GameManager.make_label("刺客：%s" % assassin_name, 22, GameManager.COLOR_EVIL)
		vbox.add_child(a_lbl)

	vbox.add_child(GameManager.make_separator())

	# 被選目標顯示
	_target_lbl = GameManager.make_label("尚未選擇目標", 20, Color(0.6, 0.6, 0.6))
	vbox.add_child(_target_lbl)

	vbox.add_child(GameManager.make_separator())

	var players_lbl := GameManager.make_label("點擊選擇刺殺目標：", 18, Color(0.7, 0.7, 0.7))
	vbox.add_child(players_lbl)

	# 玩家按鈕（排除刺客自己）
	for i in GameManager.player_count:
		if i == GameManager.assassin_index:
			continue
		var btn := _make_target_btn(i)
		_target_btns.append({"idx": i, "btn": btn})
		vbox.add_child(btn)

	vbox.add_child(GameManager.make_separator())

	# 確認按鈕
	_confirm_btn = GameManager.make_button("確認刺殺 →", GameManager.COLOR_EVIL)
	_confirm_btn.custom_minimum_size = Vector2(0, 64)
	_confirm_btn.disabled = true
	_confirm_btn.pressed.connect(_on_confirm)
	vbox.add_child(_confirm_btn)

func _make_target_btn(player_idx: int) -> Button:
	var player_name: String = GameManager.players[player_idx]["name"]
	var btn := Button.new()
	btn.text = "%d.  %s" % [player_idx + 1, player_name]
	btn.custom_minimum_size = Vector2(0, 58)
	btn.toggle_mode = true

	var normal := StyleBoxFlat.new()
	normal.bg_color = GameManager.COLOR_PANEL
	normal.set_corner_radius_all(8)
	normal.content_margin_left   = 20
	normal.content_margin_right  = 20
	normal.content_margin_top    = 12
	normal.content_margin_bottom = 12
	btn.add_theme_stylebox_override("normal", normal)

	var pressed_style := StyleBoxFlat.new()
	pressed_style.bg_color = GameManager.COLOR_EVIL
	pressed_style.set_corner_radius_all(8)
	pressed_style.content_margin_left   = 20
	pressed_style.content_margin_right  = 20
	pressed_style.content_margin_top    = 12
	pressed_style.content_margin_bottom = 12
	btn.add_theme_stylebox_override("pressed", pressed_style)

	btn.add_theme_color_override("font_color", GameManager.COLOR_TEXT)
	btn.add_theme_font_size_override("font_size", 20)
	btn.toggled.connect(func(on: bool): _on_target_selected(player_idx, on, btn))
	return btn

func _on_target_selected(player_idx: int, selected: bool, source_btn: Button) -> void:
	if selected:
		# 取消其他按鈕
		for entry in _target_btns:
			if entry["idx"] != player_idx:
				entry["btn"].button_pressed = false
		_selected_target = player_idx
		_target_lbl.text = "目標：%s" % GameManager.players[player_idx]["name"]
		_target_lbl.add_theme_color_override("font_color", GameManager.COLOR_EVIL)
		_confirm_btn.disabled = false
	else:
		_selected_target = -1
		_target_lbl.text = "尚未選擇目標"
		_target_lbl.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
		_confirm_btn.disabled = true

func _on_confirm() -> void:
	if NetworkManager.is_member():
		NetworkManager.send_player_action(NetworkManager.ACTION_ASSASSINATE,
			{ "target_index": _selected_target })
		_confirm_btn.disabled = true
		_target_lbl.text = "等待主持人確認..."
		return

	var winner := GameManager.resolve_assassination(_selected_target)
	if NetworkManager.is_host():
		var final_roles: Array = []
		for p in GameManager.players:
			final_roles.append({ "name": p["name"], "role": p["role"], "team": p["team"] })
		NetworkManager.send_game_end(winner, final_roles, _selected_target)
	get_tree().change_scene_to_file("res://scenes/end_game.tscn")

# Host: receive assassination choice from the Assassin's Member device
func _on_player_action_received(_peer_id: String, action_type: String, data: Dictionary) -> void:
	if action_type != NetworkManager.ACTION_ASSASSINATE:
		return
	NetworkManager.player_action_received.disconnect(_on_player_action_received)
	_selected_target = data.get("target_index", -1)
	_on_confirm()
