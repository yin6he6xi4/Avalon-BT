extends Control

func _ready() -> void:
	GameManager.make_bg(self)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	vbox.custom_minimum_size = Vector2(500, 0)
	vbox.offset_left   = -250
	vbox.offset_right  =  250
	vbox.offset_top    = -300
	vbox.offset_bottom =  300
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 20)
	add_child(vbox)

	# 標題
	var title := GameManager.make_label("⚔  阿瓦隆", 52, GameManager.COLOR_GOLD)
	title.custom_minimum_size = Vector2(500, 70)
	vbox.add_child(title)

	var sub := GameManager.make_label("Avalon  ·  數位版", 22, GameManager.COLOR_TEXT)
	vbox.add_child(sub)

	vbox.add_child(GameManager.make_separator())

	var desc := GameManager.make_label("選擇人數開始遊戲", 18, Color(0.7, 0.7, 0.7))
	vbox.add_child(desc)

	vbox.add_child(GameManager.make_separator())

	# 5人按鈕
	var btn5 := GameManager.make_button("5 人遊戲", GameManager.COLOR_GOOD)
	btn5.custom_minimum_size = Vector2(500, 70)
	btn5.pressed.connect(_on_5p)
	vbox.add_child(btn5)

	# 6人按鈕
	var btn6 := GameManager.make_button("6 人遊戲", GameManager.COLOR_EVIL)
	btn6.custom_minimum_size = Vector2(500, 70)
	btn6.pressed.connect(_on_6p)
	vbox.add_child(btn6)

	vbox.add_child(GameManager.make_separator())

	# 角色說明
	var role_info := GameManager.make_label(
		"5人：梅林 + 忠誠×2  vs  刺客 + 爪牙\n6人：梅林 + 派西維爾 + 忠誠×2  vs  刺客 + 莫甘娜",
		16, Color(0.65, 0.65, 0.65))
	vbox.add_child(role_info)

	vbox.add_child(GameManager.make_separator())

	# 網路模式說明
	var net_lbl := GameManager.make_label("── 多裝置模式 ──", 16, Color(0.5, 0.5, 0.5))
	vbox.add_child(net_lbl)

	# 加入遊戲（Member）
	var member_btn := GameManager.make_button("加入遊戲 (Member)", GameManager.COLOR_PANEL)
	member_btn.custom_minimum_size = Vector2(500, 60)
	member_btn.pressed.connect(_on_join_game)
	vbox.add_child(member_btn)

func _on_5p() -> void:
	NetworkManager.start_as_host()
	GameManager.player_count = 5
	get_tree().change_scene_to_file("res://scenes/lobby.tscn")

func _on_6p() -> void:
	NetworkManager.start_as_host()
	GameManager.player_count = 6
	get_tree().change_scene_to_file("res://scenes/lobby.tscn")

func _on_join_game() -> void:
	NetworkManager.start_as_member()
	get_tree().change_scene_to_file("res://scenes/member_lobby.tscn")
