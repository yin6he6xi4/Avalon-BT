package com.avalon.ble

import android.annotation.SuppressLint
import android.bluetooth.*
import android.bluetooth.le.*
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.ParcelUuid
import android.util.Log
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.SignalInfo
import org.godotengine.godot.plugin.UsedByGodot
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap

/**
 * GodotBLEPlugin — BLE Star Topology for Avalon
 *
 * Host (開房者) = GATT Peripheral + Advertiser
 * Member        = GATT Central    + Scanner
 *
 * GATT Service Layout:
 *   SERVICE_UUID
 *   ├── JOIN_CHAR  (WRITE)          Member → Host  玩家加入/名稱
 *   ├── ROLE_CHAR  (NOTIFY)         Host  → Member 角色分配
 *   └── GAME_CHAR  (WRITE + NOTIFY) 雙向遊戲訊息
 *
 * Build as .aar and place in android/plugins/GodotBLE.aar
 * Requires: minSdk 23, compileSdk 34
 * Permissions: BLUETOOTH, BLUETOOTH_ADMIN, BLUETOOTH_CONNECT,
 *              BLUETOOTH_SCAN, ACCESS_FINE_LOCATION
 */
@SuppressLint("MissingPermission")
class GodotBLEPlugin(godot: Godot) : GodotPlugin(godot) {

    companion object {
        private const val TAG = "GodotBLE"

        // Avalon custom UUIDs
        val SERVICE_UUID   : UUID = UUID.fromString("0000AAAA-0000-1000-8000-00805F9B34FB")
        val JOIN_CHAR_UUID : UUID = UUID.fromString("0000BB01-0000-1000-8000-00805F9B34FB")
        val ROLE_CHAR_UUID : UUID = UUID.fromString("0000BB02-0000-1000-8000-00805F9B34FB")
        val GAME_CHAR_UUID : UUID = UUID.fromString("0000BB03-0000-1000-8000-00805F9B34FB")
        val CCCD_UUID      : UUID = UUID.fromString("00002902-0000-1000-8000-00805F9B34FB")

        const val MTU_SIZE = 512
    }

    // ── Plugin Identity ───────────────────────────────────────────────────────
    override fun getPluginName(): String = "GodotBLE"

    override fun getPluginSignals(): Set<SignalInfo> = setOf(
        SignalInfo("device_connected",    String::class.java),
        SignalInfo("device_disconnected", String::class.java),
        SignalInfo("device_discovered",   String::class.java, String::class.java, Int::class.java),
        SignalInfo("data_received",       String::class.java, String::class.java, ByteArray::class.java),
        SignalInfo("ble_ready"),
        SignalInfo("ble_error",           String::class.java)
    )

    // ── Bluetooth Objects ─────────────────────────────────────────────────────
    private val mainHandler = Handler(Looper.getMainLooper())

    private val bluetoothManager: BluetoothManager? by lazy {
        activity?.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
    }
    private val bluetoothAdapter: BluetoothAdapter?
        get() = bluetoothManager?.adapter

    // Host side
    private var gattServer: BluetoothGattServer? = null
    private var advertiser: BluetoothLeAdvertiser? = null
    private val connectedDevices = ConcurrentHashMap<String, BluetoothDevice>()

    // Member side
    private var scanner: BluetoothLeScanner? = null
    private var gattClient: BluetoothGatt? = null

    // Characteristics (cached after service setup)
    private var joinChar: BluetoothGattCharacteristic? = null
    private var roleChar: BluetoothGattCharacteristic? = null
    private var gameChar: BluetoothGattCharacteristic? = null

    // ── Host: Start GATT Server + Advertising ─────────────────────────────────
    @UsedByGodot
    fun startAdvertising(
        serviceUUID : String,
        joinCharUUID: String,
        roleCharUUID: String,
        gameCharUUID: String,
        cccdUUID    : String
    ) {
        Log.d(TAG, "startAdvertising()")
        val manager = bluetoothManager ?: run {
            emitSignal("ble_error", "No BluetoothManager"); return
        }

        // Build GATT Service
        val service = BluetoothGattService(SERVICE_UUID, BluetoothGattService.SERVICE_TYPE_PRIMARY)

        // JOIN — Members write their player name here
        joinChar = BluetoothGattCharacteristic(
            JOIN_CHAR_UUID,
            BluetoothGattCharacteristic.PROPERTY_WRITE,
            BluetoothGattCharacteristic.PERMISSION_WRITE
        )
        service.addCharacteristic(joinChar!!)

        // ROLE — Host notifies Members of their assigned role
        roleChar = BluetoothGattCharacteristic(
            ROLE_CHAR_UUID,
            BluetoothGattCharacteristic.PROPERTY_NOTIFY,
            BluetoothGattCharacteristic.PERMISSION_READ
        ).also { c ->
            c.addDescriptor(makeCccd())
        }
        service.addCharacteristic(roleChar!!)

        // GAME — Bidirectional: Members write, Host notifies
        gameChar = BluetoothGattCharacteristic(
            GAME_CHAR_UUID,
            BluetoothGattCharacteristic.PROPERTY_WRITE or BluetoothGattCharacteristic.PROPERTY_NOTIFY,
            BluetoothGattCharacteristic.PERMISSION_WRITE or BluetoothGattCharacteristic.PERMISSION_READ
        ).also { c ->
            c.addDescriptor(makeCccd())
        }
        service.addCharacteristic(gameChar!!)

        gattServer = manager.openGattServer(activity, gattServerCallback)
        gattServer?.addService(service)

        // Start BLE advertising so Members can discover this Host
        val settings = AdvertiseSettings.Builder()
            .setAdvertiseMode(AdvertiseSettings.ADVERTISE_MODE_LOW_LATENCY)
            .setConnectable(true)
            .setTimeout(0)   // advertise indefinitely
            .setTxPowerLevel(AdvertiseSettings.ADVERTISE_TX_POWER_HIGH)
            .build()

        val data = AdvertiseData.Builder()
            .setIncludeDeviceName(true)
            .addServiceUuid(ParcelUuid(SERVICE_UUID))
            .build()

        advertiser = bluetoothAdapter?.bluetoothLeAdvertiser
        advertiser?.startAdvertising(settings, data, advertiseCallback)
    }

    @UsedByGodot
    fun stopAdvertising() {
        advertiser?.stopAdvertising(advertiseCallback)
        gattServer?.close()
        gattServer = null
        connectedDevices.clear()
        Log.d(TAG, "stopAdvertising()")
    }

    // ── Host: Notify Specific Member (unicast) ────────────────────────────────
    @UsedByGodot
    fun notifyDevice(deviceAddress: String, charUUID: String, data: ByteArray) {
        val device = connectedDevices[deviceAddress] ?: return
        val char   = getCharByUUID(UUID.fromString(charUUID)) ?: return
        char.value = data
        gattServer?.notifyCharacteristicChanged(device, char, false)
    }

    // ── Host: Notify All Connected Members (broadcast) ────────────────────────
    @UsedByGodot
    fun notifyAll(charUUID: String, data: ByteArray) {
        val char = getCharByUUID(UUID.fromString(charUUID)) ?: return
        char.value = data
        for (device in connectedDevices.values) {
            gattServer?.notifyCharacteristicChanged(device, char, false)
        }
    }

    // ── Member: Start Scan ────────────────────────────────────────────────────
    @UsedByGodot
    fun startScan(serviceUUID: String) {
        Log.d(TAG, "startScan()")
        scanner = bluetoothAdapter?.bluetoothLeScanner

        val filter = ScanFilter.Builder()
            .setServiceUuid(ParcelUuid(SERVICE_UUID))
            .build()

        val settings = ScanSettings.Builder()
            .setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY)
            .build()

        scanner?.startScan(listOf(filter), settings, scanCallback)
        emitSignal("ble_ready")
    }

    @UsedByGodot
    fun stopScan() {
        scanner?.stopScan(scanCallback)
        scanner = null
    }

    // ── Member: Connect to Host ───────────────────────────────────────────────
    @UsedByGodot
    fun connectToDevice(deviceAddress: String) {
        Log.d(TAG, "connectToDevice($deviceAddress)")
        val device = bluetoothAdapter?.getRemoteDevice(deviceAddress) ?: run {
            emitSignal("ble_error", "Device not found: $deviceAddress"); return
        }
        gattClient = device.connectGatt(
            activity, false, gattClientCallback, BluetoothDevice.TRANSPORT_LE
        )
    }

    @UsedByGodot
    fun disconnectDevice(deviceAddress: String) {
        gattClient?.disconnect()
    }

    // ── Member: Write to Host Characteristic ─────────────────────────────────
    @UsedByGodot
    fun writeCharacteristic(deviceAddress: String, charUUID: String, data: ByteArray) {
        val uuid = UUID.fromString(charUUID)
        val char = gattClient?.getService(SERVICE_UUID)?.getCharacteristic(uuid) ?: run {
            emitSignal("ble_error", "Characteristic $charUUID not found"); return
        }
        char.value = data
        char.writeType = BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT
        gattClient?.writeCharacteristic(char)
    }

    // ── Stop All ──────────────────────────────────────────────────────────────
    @UsedByGodot
    fun stopAll() {
        stopAdvertising()
        stopScan()
        gattClient?.close()
        gattClient = null
    }

    // ── GATT Server Callbacks (Host) ──────────────────────────────────────────
    private val gattServerCallback = object : BluetoothGattServerCallback() {

        override fun onConnectionStateChange(device: BluetoothDevice, status: Int, newState: Int) {
            when (newState) {
                BluetoothProfile.STATE_CONNECTED -> {
                    connectedDevices[device.address] = device
                    Log.d(TAG, "Member connected: ${device.address}")
                    runOnMain { emitSignal("device_connected", device.address) }
                }
                BluetoothProfile.STATE_DISCONNECTED -> {
                    connectedDevices.remove(device.address)
                    Log.d(TAG, "Member disconnected: ${device.address}")
                    runOnMain { emitSignal("device_disconnected", device.address) }
                }
            }
        }

        override fun onCharacteristicWriteRequest(
            device: BluetoothDevice, requestId: Int,
            characteristic: BluetoothGattCharacteristic,
            preparedWrite: Boolean, responseNeeded: Boolean,
            offset: Int, value: ByteArray
        ) {
            if (responseNeeded) {
                gattServer?.sendResponse(device, requestId, BluetoothGatt.GATT_SUCCESS, 0, null)
            }
            // Forward raw bytes to GDScript — NetworkManager will decode JSON
            runOnMain {
                emitSignal("data_received", device.address, characteristic.uuid.toString(), value)
            }
        }

        override fun onDescriptorWriteRequest(
            device: BluetoothDevice, requestId: Int,
            descriptor: BluetoothGattDescriptor,
            preparedWrite: Boolean, responseNeeded: Boolean,
            offset: Int, value: ByteArray
        ) {
            if (responseNeeded) {
                gattServer?.sendResponse(device, requestId, BluetoothGatt.GATT_SUCCESS, 0, null)
            }
            Log.d(TAG, "CCCD write from ${device.address}: ${value.contentToString()}")
        }

        override fun onMtuChanged(device: BluetoothDevice, mtu: Int) {
            Log.d(TAG, "MTU changed for ${device.address}: $mtu")
        }
    }

    // ── GATT Client Callbacks (Member) ────────────────────────────────────────
    private val gattClientCallback = object : BluetoothGattCallback() {

        override fun onConnectionStateChange(gatt: BluetoothGatt, status: Int, newState: Int) {
            if (newState == BluetoothProfile.STATE_CONNECTED) {
                Log.d(TAG, "Connected to Host, requesting MTU $MTU_SIZE")
                gatt.requestMtu(MTU_SIZE)
            } else if (newState == BluetoothProfile.STATE_DISCONNECTED) {
                runOnMain { emitSignal("device_disconnected", gatt.device.address) }
                gatt.close()
            }
        }

        override fun onMtuChanged(gatt: BluetoothGatt, mtu: Int, status: Int) {
            Log.d(TAG, "MTU = $mtu, discovering services...")
            gatt.discoverServices()
        }

        override fun onServicesDiscovered(gatt: BluetoothGatt, status: Int) {
            if (status != BluetoothGatt.GATT_SUCCESS) {
                runOnMain { emitSignal("ble_error", "Service discovery failed: $status") }
                return
            }
            val service = gatt.getService(SERVICE_UUID) ?: run {
                runOnMain { emitSignal("ble_error", "Avalon service not found on host") }
                return
            }
            // Subscribe to ROLE_CHAR notifications (role assignment)
            enableNotification(gatt, service, ROLE_CHAR_UUID)
            // Subscribe to GAME_CHAR notifications (game state)
            enableNotification(gatt, service, GAME_CHAR_UUID)
            Log.d(TAG, "Services discovered, notifications enabled")
            runOnMain { emitSignal("device_connected", gatt.device.address) }
        }

        override fun onCharacteristicChanged(
            gatt: BluetoothGatt,
            characteristic: BluetoothGattCharacteristic
        ) {
            val data = characteristic.value ?: return
            runOnMain {
                emitSignal("data_received", gatt.device.address, characteristic.uuid.toString(), data)
            }
        }

        override fun onCharacteristicWrite(
            gatt: BluetoothGatt,
            characteristic: BluetoothGattCharacteristic,
            status: Int
        ) {
            if (status != BluetoothGatt.GATT_SUCCESS) {
                Log.w(TAG, "Write failed for ${characteristic.uuid}: $status")
            }
        }

        private fun enableNotification(
            gatt: BluetoothGatt,
            service: BluetoothGattService,
            charUUID: UUID
        ) {
            val char = service.getCharacteristic(charUUID) ?: return
            gatt.setCharacteristicNotification(char, true)
            val descriptor = char.getDescriptor(CCCD_UUID) ?: return
            descriptor.value = BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
            gatt.writeDescriptor(descriptor)
        }
    }

    // ── Advertise Callback ────────────────────────────────────────────────────
    private val advertiseCallback = object : AdvertiseCallback() {
        override fun onStartSuccess(settingsInEffect: AdvertiseSettings) {
            Log.d(TAG, "Advertising started ✓")
            runOnMain { emitSignal("ble_ready") }
        }
        override fun onStartFailure(errorCode: Int) {
            val msg = "Advertising failed: $errorCode"
            Log.e(TAG, msg)
            runOnMain { emitSignal("ble_error", msg) }
        }
    }

    // ── Scan Callback ─────────────────────────────────────────────────────────
    private val scanCallback = object : ScanCallback() {
        override fun onScanResult(callbackType: Int, result: ScanResult) {
            val device = result.device
            val name   = device.name ?: "未知裝置"
            val rssi   = result.rssi
            Log.d(TAG, "Discovered: $name  ${device.address}  rssi=$rssi")
            runOnMain { emitSignal("device_discovered", device.address, name, rssi) }
        }
        override fun onScanFailed(errorCode: Int) {
            runOnMain { emitSignal("ble_error", "Scan failed: $errorCode") }
        }
    }

    // ── Helpers ───────────────────────────────────────────────────────────────
    private fun makeCccd(): BluetoothGattDescriptor =
        BluetoothGattDescriptor(
            CCCD_UUID,
            BluetoothGattDescriptor.PERMISSION_READ or BluetoothGattDescriptor.PERMISSION_WRITE
        )

    private fun getCharByUUID(uuid: UUID): BluetoothGattCharacteristic? =
        gattServer?.getService(SERVICE_UUID)?.getCharacteristic(uuid)

    private fun runOnMain(block: () -> Unit) {
        mainHandler.post(block)
    }
}
