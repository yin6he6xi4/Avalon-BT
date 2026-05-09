extends Node
## BLE Adapter — Star Topology
##
## Host (開房者) = GATT Server + Advertiser
## Member        = GATT Client  + Scanner
##
## Characteristic routing:
##   JOIN_CHAR  (Write)          Member → Host  送玩家名稱
##   ROLE_CHAR  (Notify)         Host → Member  送角色分配
##   GAME_CHAR  (Write + Notify) 雙向遊戲訊息
##
## 如果 Android 插件未載入（桌面編輯器）則自動降為 Stub 模式，
## 訊息只會被 log 出來，不會真正透過 BLE 傳送。

# ── UUIDs ─────────────────────────────────────────────────────────────────────
const SERVICE_UUID   := "0000AAAA-0000-1000-8000-00805F9B34FB"
const JOIN_CHAR_UUID := "0000BB01-0000-1000-8000-00805F9B34FB"
const ROLE_CHAR_UUID := "0000BB02-0000-1000-8000-00805F9B34FB"
const GAME_CHAR_UUID := "0000BB03-0000-1000-8000-00805F9B34FB"
const CCCD_UUID      := "00002902-0000-1000-8000-00805F9B34FB"

# ── Signals ───────────────────────────────────────────────────────────────────
## Host 模式：發現新 Member 已連上
signal device_connected(device_address: String)
## 裝置中斷連線
signal device_disconnected(device_address: String)
## 掃描中發現可連線的 Host
signal device_discovered(device_address: String, device_name: String, rssi: int)
## 收到 BLE 資料（原始 bytes → NetworkManager 解析）
signal data_received(device_address: String, char_uuid: String, data: PackedByteArray)
## Advertising 或 scan 已啟動（編輯器 stub 也會觸發）
signal ble_ready()
## BLE 錯誤
signal ble_error(message: String)

# ── Internal ──────────────────────────────────────────────────────────────────
var _plugin        = null          # Android GodotBLE singleton
var _is_supported  : bool = false  # true = 真實 BLE 可用
var _stub_loopback : bool = false  # 編輯器測試用 loopback

# ── Init ──────────────────────────────────────────────────────────────────────
func _ready() -> void:
	_try_load_plugin()

func _try_load_plugin() -> void:
	if Engine.has_singleton("GodotBLE"):
		_plugin = Engine.get_singleton("GodotBLE")
		_is_supported = true
		_plugin.device_connected.connect(_on_plugin_connected)
		_plugin.device_disconnected.connect(_on_plugin_disconnected)
		_plugin.device_discovered.connect(_on_plugin_discovered)
		_plugin.data_received.connect(_on_plugin_data)
		_plugin.ble_error.connect(_on_plugin_error)
		print("[BLEAdapter] Android plugin loaded ✓")
	else:
		print("[BLEAdapter] Plugin not found — stub mode")
	_request_permissions()

func _request_permissions() -> void:
	if not OS.has_feature("android"):
		return
	# Android 12+: BLUETOOTH_CONNECT + BLUETOOTH_SCAN
	# Android <12: BLUETOOTH + BLUETOOTH_ADMIN + ACCESS_FINE_LOCATION
	for perm in [
		"android.permission.BLUETOOTH",
		"android.permission.BLUETOOTH_ADMIN",
		"android.permission.BLUETOOTH_CONNECT",
		"android.permission.BLUETOOTH_SCAN",
		"android.permission.ACCESS_FINE_LOCATION",
	]:
		if not OS.has_feature(perm):
			OS.request_permission(perm)

# ── Host API ──────────────────────────────────────────────────────────────────
## 開始 BLE 廣播，成為 GATT Server（Star 中心）
func start_advertising() -> void:
	if _is_supported:
		_plugin.startAdvertising(SERVICE_UUID, JOIN_CHAR_UUID, ROLE_CHAR_UUID, GAME_CHAR_UUID, CCCD_UUID)
	else:
		print("[BLEAdapter STUB] start_advertising()")
		call_deferred("ble_ready.emit")

## 停止廣播並關閉 GATT Server
func stop_advertising() -> void:
	if _is_supported:
		_plugin.stopAdvertising()

## Host 通知特定 Member（unicast）
func notify_device(device_address: String, char_uuid: String, data: PackedByteArray) -> void:
	if _is_supported:
		_plugin.notifyDevice(device_address, char_uuid, data)
	else:
		var txt := data.get_string_from_utf8()
		print("[BLEAdapter STUB] notify_device %s: %s" % [device_address, txt])
		if _stub_loopback:
			call_deferred("data_received.emit", device_address, char_uuid, data)

## Host 廣播給所有已連線 Members
func notify_all(char_uuid: String, data: PackedByteArray) -> void:
	if _is_supported:
		_plugin.notifyAll(char_uuid, data)
	else:
		var txt := data.get_string_from_utf8()
		print("[BLEAdapter STUB] notify_all: %s" % txt)
		if _stub_loopback:
			call_deferred("data_received.emit", "loopback", char_uuid, data)

# ── Member API ────────────────────────────────────────────────────────────────
## 開始掃描帶有 Avalon Service UUID 的 Host
func start_scan() -> void:
	if _is_supported:
		_plugin.startScan(SERVICE_UUID)
	else:
		print("[BLEAdapter STUB] start_scan()")
		call_deferred("ble_ready.emit")

## 停止掃描
func stop_scan() -> void:
	if _is_supported:
		_plugin.stopScan()

## 連接到指定 Host 裝置
func connect_to_host(device_address: String) -> void:
	if _is_supported:
		_plugin.connectToDevice(device_address)
	else:
		print("[BLEAdapter STUB] connect_to_host(%s)" % device_address)
		call_deferred("device_connected.emit", device_address)

## 斷線
func disconnect_from_host(device_address: String) -> void:
	if _is_supported:
		_plugin.disconnectDevice(device_address)

## Member 寫入資料到 Host 的 characteristic
func write_to_host(device_address: String, char_uuid: String, data: PackedByteArray) -> void:
	if _is_supported:
		_plugin.writeCharacteristic(device_address, char_uuid, data)
	else:
		var txt := data.get_string_from_utf8()
		print("[BLEAdapter STUB] write_to_host %s [%s]: %s" % [device_address, char_uuid, txt])
		if _stub_loopback:
			call_deferred("data_received.emit", device_address, char_uuid, data)

# ── Stop All ──────────────────────────────────────────────────────────────────
func stop_all() -> void:
	if _is_supported:
		_plugin.stopAll()

# ── Plugin Callbacks ──────────────────────────────────────────────────────────
func _on_plugin_connected(address: String) -> void:
	device_connected.emit(address)

func _on_plugin_disconnected(address: String) -> void:
	device_disconnected.emit(address)

func _on_plugin_discovered(address: String, name: String, rssi: int) -> void:
	device_discovered.emit(address, name, rssi)

func _on_plugin_data(address: String, char_uuid: String, data: PackedByteArray) -> void:
	data_received.emit(address, char_uuid, data)

func _on_plugin_error(msg: String) -> void:
	push_warning("[BLEAdapter] Error: " + msg)
	ble_error.emit(msg)

# ── Utility ───────────────────────────────────────────────────────────────────
func is_supported() -> bool:
	return _is_supported

func enable_loopback_for_testing(enabled: bool) -> void:
	_stub_loopback = enabled
	print("[BLEAdapter] loopback=%s" % enabled)
