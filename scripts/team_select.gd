extends Control

var _selected: Array = []   # 已選玩家的 index
var _needed:   int   = 0
var _counter_lbl: Label
var _confirm_btn: Button
var _toggle_btns: Array = []

func _ready() -> void:
	GameManager.make_bg(self)
	_needed = GameManager.get_mission_size()
	_build_ui()

	if NetworkManager.is_host():
		NetworkManager.send_game_state("team_select")
		NetworkManager.player_action_received.connect(_on_player_action_received)

func _build_ui() -> void:
	var vbox := VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.offset_left   = 40
	vbox.offset_right  = -40
	vbox.offset_top    = 40
	vbox.offset_bottom = -40
	vbox.add_theme_constant_override("separation", 18)
	add_child(vbox)

	# 標題
	var title := GameManager.make_label(
		"領袖 %s\n選擇任務成員" % GameManager.get_leader_name(), 28, GameManager.COLOR_GOLD)
	title.custom_minimum_size = Vector2(0, 80)
	vbox.add_child(title)

	# 計數顯示
	_counter_lbl = GameManager.make_label(
		"已選 0 / %d 人" % _needed, 22, GameManager.COLOR_TEXT)
	vbox.add_child(_counter_lbl)

	vbox.add_child(GameManager.make_separator())

	var sub := GameManager.make_label("點擊玩家名稱來選擇／取消", 16, Color(0.6, 0.6, 0.6))
	vbox.add_child(sub)

	# 玩家按鈕清單
	for i in GameManager.player_count:
		var p: Dictionary = GameManager.players[i]
		var btn  := _make_player_btn(i, p["name"])
		_toggle_btns.append(btn)
		vbox.add_child(btn)

	vbox.add_child(GameManager.make_separator())

	# 確認按鈕
	_confirm_btn = GameManager.make_button("確認人選 →", GameManager.COLOR_GOOD)
	_confirm_btn.custom_minimum_size = Vector2(0, 64)
	_confirm_btn.disabled = true
	_confirm_btn.pressed.connect(_on_confirm)
	vbox.add_child(_confirm_btn)

	# 返回
	var back_btn := GameManager.make_button("← 返回", GameManager.COLOR_PANEL)
	back_btn.custom_minimum_size = Vector2(0, 50)
	back_btn.pressed.connect(_on_back)
	vbox.add_child(back_btn)

func _make_player_btn(idx: int, name: String) -> Button:
	var btn := Button.new()
	btn.text = "%d.  %s" % [idx + 1, name]
	btn.custom_minimum_size = Vector2(0, 60)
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
	pressed_style.bg_color = GameManager.COLOR_GOOD
	pressed_style.set_corner_radius_all(8)
	pressed_style.content_margin_left   = 20
	pressed_style.content_margin_right  = 20
	pressed_style.content_margin_top    = 12
	pressed_style.content_margin_bottom = 12
	btn.add_theme_stylebox_override("pressed", pressed_style)

	btn.add_theme_color_override("font_color", GameManager.COLOR_TEXT)
	btn.add_theme_font_size_override("font_size", 20)
	btn.toggled.connect(func(on: bool): _on_player_toggled(idx, on))
	return btn

func _on_player_toggled(idx: int, selected: bool) -> void:
	if selected:
		if _selected.size() >= _needed:
			# 超過人數：取消選取
			_toggle_btns[idx].button_pressed = false
			return
		_selected.append(idx)
	else:
		_selected.erase(idx)
	_counter_lbl.text = "已選 %d / %d 人" % [_selected.size(), _needed]
	_confirm_btn.disabled = (_selected.size() != _needed)

func _on_confirm() -> void:
	if NetworkManager.is_member():
		NetworkManager.send_player_action(NetworkManager.ACTION_TEAM_SELECT, { "team": _selected })
		get_tree().change_scene_to_file("res://scenes/member_waiting.tscn")
		return
	GameManager.set_team(_selected)
	get_tree().change_scene_to_file("res://scenes/vote.tscn")

func _on_back() -> void:
	get_tree().change_scene_to_file("res://scenes/game_board.tscn")

func _on_player_action_received(_peer_id: String, action_type: String, data: Dictionary) -> void:
	if action_type != NetworkManager.ACTION_TEAM_SELECT:
		return
	var team: Array = data.get("team", [])
	GameManager.set_team(team)
	NetworkManager.player_action_received.disconnect(_on_player_action_received)
	NetworkManager.send_game_state("vote")
	get_tree().change_scene_to_file("res://scenes/vote.tscn")
