package dev.aditusan.devicecontroller

import android.Manifest
import android.app.NotificationManager
import android.bluetooth.*
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

@Suppress("MissingPermission")
class MainActivity : FlutterActivity() {
    private var controllerFullscreen = false
    private var originalCutoutMode: Int? = null
    @Suppress("DEPRECATION")
    private fun applyFullscreen() {
        if (originalCutoutMode == null) originalCutoutMode=window.attributes.layoutInDisplayCutoutMode
        window.attributes=window.attributes.apply {
            layoutInDisplayCutoutMode=if(controllerFullscreen) {
                if(Build.VERSION.SDK_INT>=30) android.view.WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
                else android.view.WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
            } else originalCutoutMode ?: android.view.WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_DEFAULT
        }
        if (Build.VERSION.SDK_INT >= 30) {
            window.setDecorFitsSystemWindows(!controllerFullscreen)
            window.insetsController?.apply {
                systemBarsBehavior = android.view.WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                if (controllerFullscreen) hide(android.view.WindowInsets.Type.systemBars())
                else show(android.view.WindowInsets.Type.systemBars())
            }
        } else {
            val appearanceFlags = window.decorView.systemUiVisibility and (
                android.view.View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR or android.view.View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR)
            window.decorView.systemUiVisibility = appearanceFlags or if (controllerFullscreen)
                android.view.View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY or android.view.View.SYSTEM_UI_FLAG_FULLSCREEN or
                android.view.View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or android.view.View.SYSTEM_UI_FLAG_LAYOUT_STABLE or
                android.view.View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or android.view.View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
            else android.view.View.SYSTEM_UI_FLAG_LAYOUT_STABLE
        }
    }
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus && controllerFullscreen) applyFullscreen()
    }
    override fun onResume() {
        super.onResume()
        ControllerService.instance?.refreshRunningNotification()
    }
    private var pending: MethodChannel.Result? = null
    private val adapter get() = (getSystemService(BLUETOOTH_SERVICE) as BluetoothManager).adapter
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        registerBrandLinks(this, engine.dartExecutor.binaryMessenger)
        MethodChannel(engine.dartExecutor.binaryMessenger, "dev.aditusan.devicecontroller/control").setMethodCallHandler { call, result ->
            try { handle(call, result) } catch (e: Exception) { result.error("bluetooth", e.message ?: "Bluetooth operation failed.", null) }
        }
    }
    private fun allowed(): Boolean = Build.VERSION.SDK_INT < 31 ||
        listOf(Manifest.permission.BLUETOOTH_CONNECT, Manifest.permission.BLUETOOTH_ADVERTISE).all { checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }
    private fun begin() {
        check(adapter != null) { "This device has no Bluetooth adapter." }
        if (adapter?.isEnabled != true) startActivityForResult(Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE), 202)
        else startForegroundService(Intent(this, ControllerService::class.java))
    }
    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        val service = ControllerService.instance
        when (call.method) {
            "getThemeMode" -> {
                result.success(getSharedPreferences("controller_appearance", MODE_PRIVATE).getString("theme", "system"))
            }
            "setThemeMode" -> {
                val mode=call.argument<String>("mode")
                require(mode in listOf("system", "light", "dark")) { "Invalid appearance setting." }
                check(getSharedPreferences("controller_appearance", MODE_PRIVATE).edit().putString("theme",mode).commit()) { "Could not save the appearance setting." }
                result.success(null)
            }
            "setControllerFullscreen" -> { controllerFullscreen = call.argument<Boolean>("enabled") == true; applyFullscreen(); result.success(null) }
            "setDeviceName" -> {
                check(service == null) { "Stop the controller before changing its name." }
                val name=(call.argument<String>("name") ?: "").trim()
                require(name.isNotEmpty() && name.length<=32 && name.toByteArray(Charsets.UTF_8).size<=96 && name.none { it.isISOControl() }) { "Use a device name of 1–32 characters without control characters." }
                check(getSharedPreferences("controller_settings",MODE_PRIVATE).edit().putString("name",name).commit()) { "Could not save the name." }
                result.success(null)
            }
            "getState" -> {
                if (allowed()) service?.reconcileConnection()
                val devices = if (allowed()) adapter?.bondedDevices?.map { mapOf("name" to (it.name ?: "Paired device"), "address" to it.address) } ?: emptyList() else emptyList()
                val notifications = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
                val notificationChannel = notifications.getNotificationChannel("controller")
                result.success(mapOf("configuredName" to getSharedPreferences("controller_settings",MODE_PRIVATE).getString("name","KumaKeys"), "status" to ControllerService.status, "message" to ControllerService.message,
                    "deviceName" to (if (allowed()) adapter?.name else null ?: ControllerService.name),
                    "peerName" to ControllerService.peerName, "sentCount" to ControllerService.sent,
                    "session" to ControllerService.session.get(), "pairedDevices" to devices,
                    "notificationsEnabled" to (notifications.areNotificationsEnabled() && notificationChannel?.importance != NotificationManager.IMPORTANCE_NONE)))
            }
            "start" -> {
                check(service == null) { "The keyboard is already running. Stop it before enabling again." }
                check(pending == null) { "A permission request is already open." }
                val permissions = mutableListOf<String>()
                if (!allowed()) permissions.addAll(listOf(Manifest.permission.BLUETOOTH_CONNECT, Manifest.permission.BLUETOOTH_ADVERTISE))
                val preferences = getSharedPreferences("controller_settings", MODE_PRIVATE)
                if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED &&
                    !preferences.getBoolean("notificationPermissionAsked", false)) {
                    permissions.add(Manifest.permission.POST_NOTIFICATIONS)
                    preferences.edit().putBoolean("notificationPermissionAsked", true).apply()
                }
                if (permissions.isNotEmpty()) {
                    pending = result
                    requestPermissions(permissions.toTypedArray(), 201)
                } else { begin(); result.success(null) }
            }
            "stop" -> { stopService(Intent(this, ControllerService::class.java)); result.success(null) }
            "discoverable" -> {
                check(service != null) { "Enable the keyboard first." }
                startActivityForResult(Intent(BluetoothAdapter.ACTION_REQUEST_DISCOVERABLE).putExtra(BluetoothAdapter.EXTRA_DISCOVERABLE_DURATION, 300), 203)
                result.success(null)
            }
            "openBluetoothSettings" -> { startActivity(Intent(Settings.ACTION_BLUETOOTH_SETTINGS)); result.success(null) }
            "openNotificationSettings" -> {
                startActivity(Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, packageName).putExtra(Settings.EXTRA_CHANNEL_ID, "controller"))
                result.success(null)
            }
            "connect" -> { checkNotNull(service) { "Enable the keyboard first." }.connect(call.argument<String>("address") ?: ""); result.success(null) }
            "disconnect" -> { result.error("unsupported", "Disconnect from the receiving device or use Stop controller.", null) }
            "releaseAll" -> { service?.releaseAll(); result.success(null) }
            "keyboardState" -> {
                checkNotNull(service) { "Enable the keyboard first." }.keyboardState(
                    call.argument<ByteArray>("bytes") ?: byteArrayOf(), call.argument<Number>("consumer")?.toInt() ?: 0,
                    call.argument<Number>("session")?.toInt() ?: -1)
                result.success(null)
            }
            "keyboardRelease" -> { service?.keyboardRelease(call.argument<Number>("session")?.toInt() ?: -1); result.success(null) }
            "beginControls" -> { checkNotNull(service) { "Enable the controller first." }.beginControls(call.argument<String>("mode") ?: ""); result.success(null) }
            "endControls" -> { service?.endControls(); result.success(null) }
            "inputState" -> {
                checkNotNull(service) { "Enable the controller first." }.submitState(
                    call.argument<Int>("reportId") ?: 0, call.argument<ByteArray>("bytes") ?: byteArrayOf(),
                    call.argument<Number>("session")?.toInt() ?: -1)
                result.success(null)
            }
            "loadProfiles" -> { result.success(getSharedPreferences("controller_profiles", MODE_PRIVATE).getString("json", "")) }
            "saveProfiles" -> {
                val json = call.argument<String>("json") ?: ""
                require(json.length <= 1048576) { "Profile data is too large." }
                val data = JSONObject(json)
                val schema=data.getInt("schema")
                require(schema in 1..2 && data.getJSONArray("profiles").length() in 1..256) { "Invalid profiles." }
                if (schema==2) require(data.getJSONArray("groups").length() in 1..64) { "Invalid input profiles." }
                val prefs=getSharedPreferences("controller_profiles", MODE_PRIVATE)
                val edit=prefs.edit().putString("json",json)
                val old=prefs.getString("json","") ?: ""
                if(schema==2 && old.isNotEmpty() && !prefs.contains("beforeSchema2")) edit.putString("beforeSchema2",old)
                check(edit.commit()) { "Could not save profiles." }
                result.success(null)
            }
            "getDiagnostics" -> { ControllerService.record(this, "Diagnostics requested"); result.success(ControllerService.diagnostics(this)) }
            "edit", "key" -> {
                checkNotNull(service) { "Enable the keyboard first." }
                val keys = if (call.method == "key") {
                    val usage = call.argument<Int>("usage") ?: 0
                    require(usage in 4..115) { "Unsupported test key." }
                    listOf(HidKeys.Key(usage))
                } else {
                    val deletes = call.argument<Int>("deletes") ?: 0
                    val text = call.argument<String>("text") ?: ""
                    require(deletes in 0..1024 && text.length <= 1024) { "Typing edit is too large." }
                    val mapped = text.map { HidKeys.fromChar(it) ?: error("Use the English (US) keyboard layout; that character is unsupported.") }
                    List(deletes) { HidKeys.Key(42) } + mapped
                }
                val modifiers=call.argument<Number>("modifiers")?.toInt() ?: 0
                require(modifiers in 0..255) { "Invalid modifiers." }
                val chord=keys.map { key -> key.copy(modifier=key.modifier or modifiers) }
                service.send(chord, call.argument<Number>("session")?.toInt()) { failure -> if (failure == null) result.success(null) else result.error("input", failure, null) }
            }
            else -> result.notImplemented()
        }
    }
    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, grants: IntArray) {
        super.onRequestPermissionsResult(code, permissions, grants)
        if (code == 201) {
            val result = pending; pending = null
            try { if (!allowed()) error("Nearby devices permission is needed to expose a Bluetooth keyboard."); begin(); result?.success(null) }
            catch (e: Exception) { result?.error("permission", e.message, null) }
        }
    }
    @Deprecated("Activity result API is provided by FlutterActivity")
    override fun onActivityResult(code: Int, result: Int, data: Intent?) {
        super.onActivityResult(code, result, data)
        if (code == 202 && result == RESULT_OK) {
            try { startForegroundService(Intent(this, ControllerService::class.java)) }
            catch (e: Exception) { ControllerService.status = "error"; ControllerService.message = e.message ?: "Cannot start keyboard service." }
        }
        if (code == 203) ControllerService.record(this, "Discoverability prompt result=$result seconds")
    }
}
