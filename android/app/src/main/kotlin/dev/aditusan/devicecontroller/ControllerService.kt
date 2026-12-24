package dev.aditusan.devicecontroller

import android.Manifest
import android.app.*
import android.bluetooth.*
import android.content.*
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.*
import java.io.File
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger

@Suppress("MissingPermission")
class ControllerService : Service() {
    companion object {
        @Volatile var instance: ControllerService? = null
        @Volatile var status = "idle"
        @Volatile var message = "Enable the keyboard to begin."
        @Volatile var name = "Your phone"
        @Volatile var peerName = ""
        @Volatile var sent = 0
        val session = AtomicInteger(0)
        private val history = ArrayDeque<String>()
        @Synchronized fun record(context: Context, text: String) {
            history.addLast("${java.time.Instant.now()} $text")
            while (history.size > 800) history.removeFirst()
            try { File(context.getExternalFilesDir(null), "controller-diagnostics.txt").writeText(diagnostics(context)) } catch (_: Exception) { }
        }
        @Synchronized fun diagnostics(context: Context): String =
            "KumaKeys 0.2.47+49\nAndroid ${Build.VERSION.RELEASE} / API ${Build.VERSION.SDK_INT}\n" +
            "Device: ${Build.MANUFACTURER} ${Build.MODEL}\nStatus: $status\nMessage: $message\n" +
            "Name: $name\nPeer: $peerName\nKey presses submitted: $sent\n" + history.joinToString("\n") + "\n"
    }
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()
    private val queued = AtomicInteger(0)
    private val typingGeneration = AtomicInteger(0)
    private var adapter: BluetoothAdapter? = null
    private var hid: BluetoothHidDevice? = null
    @Volatile private var host: BluetoothDevice? = null
    @Volatile private var registered = false
    @Volatile private var stopping = false
    @Volatile private var protocol = BluetoothHidDevice.PROTOCOL_REPORT_MODE
    @Volatile private var suspended = false
    private var originalName: String? = null
    private var renamed = false
    private var advertisedName="KumaKeys"
    private var foregroundStarted = false
    private var connectingAddress: String? = null
    private val connectionDeadline = Runnable {
        val pending = connectingAddress
        connectingAddress = null
        if (!stopping && host == null && pending != null) {
            record(this, "HID-only connection attempt timed out; no automatic profile retry")
            state("waiting", "The HID connection did not complete. Connect from the receiver’s Bluetooth settings.")
        }
    }
    private var lastReport = ByteArray(8)
    private var lastGamepad = GamepadHid.neutral()
    private var lastConsumer = ByteArray(ConsumerHid.REPORT_BYTES)
    private var heldKeyboard = ByteArray(8)
    private var heldConsumer = 0
    private var typingKey: HidKeys.Key? = null
    private var lastKeyboardTime = 0L
    @Volatile private var controlsMode: String? = null
    private var lastControlTime = 0L
    private val controlWatchdog = object : Runnable {
        override fun run() {
            synchronized(this@ControllerService) {
                if ((heldKeyboard.any { it.toInt() != 0 } || heldConsumer != 0) && SystemClock.elapsedRealtime() - lastKeyboardTime > 850) {
                    session.incrementAndGet(); releaseAll()
                    record(this@ControllerService, "Keyboard heartbeat expired; held keys released")
                }
                if (controlsMode != null && SystemClock.elapsedRealtime() - lastControlTime > 850) {
                    endControls()
                    record(this@ControllerService, "Input heartbeat expired; neutral state sent")
                }
            }
            if (!stopping) main.postDelayed(this, 150)
        }
    }
    private val deadline = Runnable {
        if (!registered && !stopping) fail("The phone did not register the Bluetooth HID keyboard. Check Bluetooth is enabled, then stop and enable again.")
    }
    private fun state(next: String, detail: String) {
        status = next; message = detail
        record(this, "$next: $detail")
        updateNotification()
    }
    private fun fail(detail: String) {
        state("error", detail)
        stopSelf()
    }
    private val callback = object : BluetoothHidDevice.Callback() {
        override fun onAppStatusChanged(device: BluetoothDevice?, value: Boolean) {
            if (stopping) return
            registered = value
            main.removeCallbacks(deadline)
            if (value) {
                // Registration may restore an existing virtual cable. Recover its
                // actual state before exposing a button that could connect twice.
                if (device != null && hid?.getConnectionState(device) == BluetoothProfile.STATE_CONNECTED) {
                    onConnectionStateChanged(device, BluetoothProfile.STATE_CONNECTED)
                    return
                }
                if (host != null && status == "connected") { record(this@ControllerService, "Late registration callback: preserving active HID link"); return }
                state("waiting", "Keyboard ready. Tap Make discoverable, then pair from the receiving device’s Bluetooth settings.")
            } else {
                host = null; peerName = ""; session.incrementAndGet()
                fail("Android unregistered the keyboard. Return to the app and enable it again.")
            }
        }
        override fun onConnectionStateChanged(device: BluetoothDevice, newState: Int) {
            if (stopping) return
            record(this@ControllerService, "HID state=$newState peer=${device.name ?: device.address}")
            when (newState) {
                BluetoothProfile.STATE_CONNECTED -> {
                    connectingAddress = null; main.removeCallbacks(connectionDeadline)
                    if (host?.address == device.address && status == "connected") { record(this@ControllerService, "Duplicate HID connected callback ignored"); return }
                    if (host != null && host?.address != device.address) {
                        hid?.disconnect(device)
                        record(this@ControllerService, "Rejected an additional active receiver")
                        return
                    }
                    // The platform supports one active keyboard receiver for this prototype.
                    host = device; peerName = device.name ?: device.address
                    protocol = BluetoothHidDevice.PROTOCOL_REPORT_MODE; suspended = false
                    controlsMode = null
                    session.incrementAndGet()
                    releaseAll()
                    state("connected", "Connected as a Bluetooth keyboard. Open a text field on the receiving device.")
                }
                BluetoothProfile.STATE_CONNECTING -> {
                    if (host != null) { record(this@ControllerService, "Ignoring late CONNECTING callback while HID remains connected"); return }
                    connectingAddress = device.address
                    main.removeCallbacks(connectionDeadline)
                    main.postDelayed(connectionDeadline, 20000)
                    state("connecting", "Connecting the keyboard to ${device.name ?: device.address}…")
                }
                BluetoothProfile.STATE_DISCONNECTED -> {
                    if (host == null && connectingAddress != null && connectingAddress != device.address) {
                        record(this@ControllerService, "Ignoring disconnect from a different pending receiver")
                        return
                    }
                    if (host == null || host?.address == device.address) {
                        connectingAddress = null; main.removeCallbacks(connectionDeadline)
                        releaseAll()
                        host = null; peerName = ""; session.incrementAndGet()
                        controlsMode = null
                        state("waiting", "Receiver disconnected. Reconnect from its Bluetooth settings or the paired list below.")
                    }
                }
            }
        }
        override fun onGetReport(device: BluetoothDevice, type: Byte, id: Byte, bufferSize: Int) {
            if (type == BluetoothHidDevice.REPORT_TYPE_INPUT && id.toInt() in listOf(0, 1, 2, 3)) {
                val bytes = when (id.toInt()) { 2 -> lastGamepad; 3 -> lastConsumer; else -> lastReport }
                hid?.replyReport(device, type, id, if (bufferSize in 1 until bytes.size) bytes.copyOf(bufferSize) else bytes)
            } else if (type == BluetoothHidDevice.REPORT_TYPE_OUTPUT) {
                hid?.replyReport(device, type, id, byteArrayOf(0))
            } else hid?.reportError(device, BluetoothHidDevice.ERROR_RSP_UNSUPPORTED_REQ)
        }
        override fun onSetReport(device: BluetoothDevice, type: Byte, id: Byte, data: ByteArray) {
            if (type == BluetoothHidDevice.REPORT_TYPE_OUTPUT && data.isNotEmpty()) {
                hid?.reportError(device, BluetoothHidDevice.ERROR_RSP_SUCCESS)
            } else hid?.reportError(device, BluetoothHidDevice.ERROR_RSP_UNSUPPORTED_REQ)
        }
        override fun onSetProtocol(device: BluetoothDevice, value: Byte) {
            if (value == protocol) { record(this@ControllerService, "Repeated HID protocol=$value; preserving input session"); return }
            endControls(); releaseAll(); session.incrementAndGet()
            protocol = value
            record(this@ControllerService, "Protocol=$value")
        }
        override fun onVirtualCableUnplug(device: BluetoothDevice) {
            host = null; controlsMode = null; peerName = ""; session.incrementAndGet()
            state("waiting", "Receiver removed the keyboard. Pair again to reconnect.")
        }
    }
    private val listener = object : BluetoothProfile.ServiceListener {
        override fun onServiceConnected(profile: Int, proxy: BluetoothProfile) {
            if (stopping) { adapter?.closeProfileProxy(profile, proxy); return }
            if (profile != BluetoothProfile.HID_DEVICE) return
            hid = proxy as BluetoothHidDevice
            try {
                val subclass = (BluetoothHidDevice.SUBCLASS1_KEYBOARD.toInt() or BluetoothHidDevice.SUBCLASS2_GAMEPAD.toInt()).toByte()
                val sdp = BluetoothHidDeviceAppSdpSettings(advertisedName, "Keyboard and generic gamepad", "Aditusan", subclass, HidKeys.descriptor + GamepadHid.descriptor + ConsumerHid.descriptor)
                if (hid?.registerApp(sdp, null, null, main::post, callback) != true) fail("Android rejected the HID registration request.")
            } catch (e: Exception) { fail("HID registration failed: ${e.message}") }
        }
        override fun onServiceDisconnected(profile: Int) {
            hid = null; host = null; peerName = ""; registered = false; session.incrementAndGet()
            if (!stopping) fail("The Bluetooth HID service disconnected. Enable the keyboard again.")
        }
    }
    private val radio = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.action == BluetoothAdapter.ACTION_STATE_CHANGED) {
                if (intent.getIntExtra(BluetoothAdapter.EXTRA_STATE, -1) == BluetoothAdapter.STATE_OFF && !stopping)
                    fail("Bluetooth was turned off. Turn it on and enable the keyboard again.")
                return
            }
            @Suppress("DEPRECATION") val device = intent.getParcelableExtra<BluetoothDevice>(BluetoothDevice.EXTRA_DEVICE)
            if (device?.address != host?.address && device?.address != connectingAddress) return
            val state = intent.getIntExtra(BluetoothProfile.EXTRA_STATE, -1)
            val previous = intent.getIntExtra(BluetoothProfile.EXTRA_PREVIOUS_STATE, -1)
            record(this@ControllerService, "System profile: ${intent.action} $previous->$state; active HID=${host != null}; app=$status")
            // Other profile failures are diagnostic only. Never tear down working HID.
        }
    }
    private fun runningNotification(): Notification {
        val open = PendingIntent.getActivity(this, 0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val stop = PendingIntent.getService(this, 71,
            Intent(this, ControllerService::class.java).setAction("STOP"),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val detail = when (status) {
            "connected" -> "Connected to ${peerName.ifEmpty { "receiver" }} · ${when (controlsMode) { "gamepad" -> "Gamepad controls"; "keyboard" -> "Keyboard controls"; else -> "Ready" }}"
            "connecting" -> "Connecting to receiver…"
            "waiting" -> "Waiting for a receiver"
            else -> "Starting Bluetooth controller…"
        }
        val builder = Notification.Builder(this, "controller")
            .setSmallIcon(R.drawable.ic_controller_notification)
            .setContentTitle("KumaKeys is running").setContentText(detail)
            .setContentIntent(open).setOngoing(true).setOnlyAlertOnce(true).setShowWhen(false)
            .setCategory(Notification.CATEGORY_SERVICE)
            .addAction(Notification.Action.Builder(android.R.drawable.ic_menu_close_clear_cancel,
                "Disconnect", stop).build())

        if (Build.VERSION.SDK_INT >= 31) builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        return builder.build()
    }
    private fun updateNotification() {
        if (foregroundStarted && !stopping) {
            try { (getSystemService(NOTIFICATION_SERVICE) as NotificationManager).notify(71, runningNotification()) }
            catch (e: SecurityException) { record(this, "Running notification blocked: ${e.message}") }
        }
    }
    fun refreshRunningNotification() = updateNotification()
    override fun onCreate() {
        super.onCreate()
        instance = this
        (getSystemService(NOTIFICATION_SERVICE) as NotificationManager).createNotificationChannel(
            NotificationChannel("controller", "Running controller", NotificationManager.IMPORTANCE_LOW)
                .apply { description = "Bluetooth controller status" })
    }
    private fun startSharing() {
        if (foregroundStarted || stopping) return
        status = "starting"
        val notification = runningNotification()
        if (Build.VERSION.SDK_INT >= 29) startForeground(71, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
        else startForeground(71, notification)
        foregroundStarted = true
        adapter = (getSystemService(BLUETOOTH_SERVICE) as BluetoothManager).adapter
        if (adapter?.isEnabled != true) { fail("Enable Bluetooth before starting the keyboard."); return }
        session.incrementAndGet(); sent = 0
        originalName = adapter?.name
        advertisedName=getSharedPreferences("controller_settings",MODE_PRIVATE).getString("name","KumaKeys") ?: "KumaKeys"
        // setName may be restricted by the OS. Always display the actual adapter name.
        renamed = try { adapter?.setName(advertisedName) == true } catch (_: Exception) { false }
        name = if (renamed) advertisedName else originalName ?: Build.MODEL
        val filter = IntentFilter(BluetoothAdapter.ACTION_STATE_CHANGED).apply {
            addAction(BluetoothA2dp.ACTION_CONNECTION_STATE_CHANGED)
            addAction(BluetoothHeadset.ACTION_CONNECTION_STATE_CHANGED)
            addAction(BluetoothHidDevice.ACTION_CONNECTION_STATE_CHANGED)
            addAction(BluetoothDevice.ACTION_ACL_CONNECTED)
            addAction(BluetoothDevice.ACTION_ACL_DISCONNECTED)
        }
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(radio, filter, Context.RECEIVER_EXPORTED)
        else registerReceiver(radio, filter)
        state("starting", "Registering this phone as a Bluetooth keyboard…")
        main.postDelayed(deadline, 12000)
        main.postDelayed(controlWatchdog, 150)
        if (adapter?.getProfileProxy(this, listener, BluetoothProfile.HID_DEVICE) != true) fail("This phone does not provide the Bluetooth HID device profile.")
    }
    override fun onStartCommand(intent: Intent?, flags: Int, id: Int): Int {
        if (intent?.action == "DISCONNECT" || intent?.action == "STOP") {
            // A stale notification action must never initialize or rename the radio.
            stopping = true
            endControls()
            session.incrementAndGet()
            releaseAll()
            state("idle", "Controller stopped.")
            stopSelf()
        } else {
            try { startSharing() }
            catch (e: Exception) { fail("Cannot start controller: ${e.message}") }
        }
        return START_NOT_STICKY
    }
    fun reconcileConnection() {
        if (!registered || stopping) return
        val profile = hid ?: return
        val current = profile.connectedDevices.firstOrNull() ?: return
        if (host?.address != current.address || status != "connected") {
            record(this, "Recovered an active HID link from the native profile")
            callback.onConnectionStateChanged(current, BluetoothProfile.STATE_CONNECTED)
        }
    }
    fun connect(address: String) {
        check(registered) { "Wait for the keyboard to be ready." }
        val device = adapter?.bondedDevices?.firstOrNull { it.address == address } ?: error("Pair this receiver through Bluetooth settings first.")
        reconcileConnection()
        if (host?.address == address) return
        check(host == null) { "Disconnect the current receiver first." }
        val profile = checkNotNull(hid) { "Wait for the keyboard to be ready." }
        val nativeState = profile.getConnectionState(device)
        record(this, "Reconnect selected=${device.name ?: address}; native HID=$nativeState; app=$status")
        if (nativeState == BluetoothProfile.STATE_CONNECTED) {
            callback.onConnectionStateChanged(device, nativeState)
            return
        }
        if (nativeState == BluetoothProfile.STATE_CONNECTING || connectingAddress == address) {
            // Windows may already be opening the incoming HID connection. An
            // outbound request here can collide with it and trigger an OS popup.
            callback.onConnectionStateChanged(device, BluetoothProfile.STATE_CONNECTING)
            return
        }
        check(nativeState == BluetoothProfile.STATE_DISCONNECTED && connectingAddress == null) { "Wait for the current Bluetooth connection to finish." }
        record(this, "Requesting HID_DEVICE only connection to ${device.name ?: device.address}; no audio/PAN connect requested")
        connectingAddress = device.address
        main.removeCallbacks(connectionDeadline); main.postDelayed(connectionDeadline, 20000)
        state("connecting", "Connecting to ${device.name ?: device.address}…")
        if (!profile.connect(device)) {
            connectingAddress = null; main.removeCallbacks(connectionDeadline)
            state("waiting", "The receiver did not accept the connection. Reconnect from its Bluetooth settings.")
        }
    }
    fun disconnect() {
        releaseAll()
        val current = host ?: return
        session.incrementAndGet()
        check(hid?.disconnect(current) == true) { "The keyboard disconnect request was rejected." }
    }
    @Synchronized private fun report(bytes: ByteArray, id: Int = 1, token: Int? = null): Boolean {
        if (token != null && token != session.get()) return false
        val current = host ?: return false
        if (id != 1 && protocol == BluetoothHidDevice.PROTOCOL_BOOT_MODE) return false
        when (id) { 2 -> lastGamepad = bytes; 3 -> lastConsumer = bytes; else -> lastReport = bytes }
        return hid?.sendReport(current, if (id == 1 && protocol == BluetoothHidDevice.PROTOCOL_BOOT_MODE) 0 else id, bytes) == true
    }
    @Synchronized fun releaseAll() {
        typingGeneration.incrementAndGet()
        heldKeyboard = ByteArray(8); heldConsumer = 0; typingKey = null
        lastReport = ByteArray(8); lastGamepad = GamepadHid.neutral(); lastConsumer = ByteArray(ConsumerHid.REPORT_BYTES)
        try { report(ByteArray(8)); report(GamepadHid.neutral(), 2); report(ByteArray(ConsumerHid.REPORT_BYTES), 3) } catch (_: Exception) { }
    }
    @Synchronized fun keyboardState(bytes: ByteArray, consumer: Int, token: Int) {
        check(token == session.get() && status == "connected" && host != null && controlsMode == null) { "Keyboard session changed. Input was released." }
        KeyboardReports.validate(bytes)
        require(consumer in 0..ConsumerHid.MAX_MASK) { "Invalid consumer keys." }
        check(consumer == 0 || protocol != BluetoothHidDevice.PROTOCOL_BOOT_MODE) { "Media keys need HID report mode. Reconnect the receiver." }
        heldKeyboard = bytes.copyOf(); heldConsumer = consumer; lastKeyboardTime = SystemClock.elapsedRealtime()
        check(report(KeyboardReports.merge(heldKeyboard, typingKey), token = token)) { "Bluetooth rejected keyboard input." }
        val packet = ConsumerHid.packet(consumer)
        if (!packet.contentEquals(lastConsumer)) check(report(packet, 3, token)) { "Bluetooth rejected media input." }
    }
    @Synchronized fun keyboardRelease(token: Int) {
        if (token == session.get()) releaseAll()
    }
    @Synchronized private fun typeKey(key: HidKeys.Key?, token: Int, typingToken: Int) {
        check(!stopping && token == session.get() && typingToken == typingGeneration.get() && status == "connected" && controlsMode == null) { "The typing session ended." }
        typingKey = key
        check(report(KeyboardReports.merge(heldKeyboard, typingKey), token = token)) { "Bluetooth rejected a keyboard report." }
    }
    @Synchronized fun beginControls(mode: String) {
        require(mode == "keyboard" || mode == "gamepad") { "Unsupported controller mode." }
        check(host != null && status == "connected") { "Connect a receiver first." }
        check(mode != "gamepad" || protocol == BluetoothHidDevice.PROTOCOL_REPORT_MODE) { "Receiver selected keyboard boot mode. Reconnect using a gamepad-capable host." }
        releaseAll(); session.incrementAndGet(); controlsMode = mode
        lastControlTime = SystemClock.elapsedRealtime()
        record(this, "Controls enabled: $mode; session=${session.get()}")
        updateNotification()
    }
    @Synchronized fun endControls() {
        if (controlsMode == null) return
        controlsMode = null; session.incrementAndGet(); releaseAll()
        updateNotification()
    }
    @Synchronized fun submitState(id: Int, bytes: ByteArray, token: Int) {
        check(controlsMode != null && token == session.get()) { "The input session ended. Resume controls." }
        require(id == if (controlsMode == "keyboard") 1 else 2) { "Report does not match the active mode." }
        require(bytes.size == if (id == 1) 8 else GamepadHid.REPORT_BYTES) { "Invalid report length." }
        if (id == 2) require((bytes[2].toInt() and 255) in 0..8) { "Invalid D-pad state." }
        check(!suspended && status == "connected") { "Receiver is unavailable or suspended." }
        check(report(bytes, id, token)) { "Bluetooth rejected the controller report." }
        lastControlTime = SystemClock.elapsedRealtime()
    }
    fun send(keys: List<HidKeys.Key>, expectedSession: Int? = null, done: (String?) -> Unit) {
        if (expectedSession != null && expectedSession != session.get()) { done("The receiver changed; unsent text was discarded."); return }
        if (controlsMode != null) { done("Close the controller pad before typing text."); return }
        if (status != "connected" || host == null) { done("Connect a receiver before typing."); return }
        if (queued.addAndGet(keys.size) > 4096 || keys.size > 2048) {
            queued.addAndGet(-keys.size); done("The keyboard queue is full. Pause typing and try again."); return
        }
        val token = session.get()
        val typingToken = typingGeneration.get()
        worker.execute {
            var failure: String? = null
            try {
                for (key in keys) {
                    check(!stopping && token == session.get() && status == "connected") { "The receiver changed or disconnected. Unsent keys were discarded." }
                    check(!suspended) { "The receiving device suspended the keyboard." }
                    typeKey(key, token, typingToken)
                    Thread.sleep(12)
                    typeKey(null, token, typingToken)
                    sent++
                    Thread.sleep(8)
                }
                record(this, "Submitted ${keys.size} key presses; total=$sent")
            } catch (e: Exception) { failure = e.message; record(this, "Input stopped: $failure") }
            finally {
                // Never release a later session's keys from an older queued job.
                if (token == session.get() && typingToken == typingGeneration.get()) try { typeKey(null, token, typingToken) } catch (_: Exception) { }
                queued.addAndGet(-keys.size)
                main.post { done(failure) }
            }
        }
    }
    override fun onDestroy() {
        stopping = true; controlsMode = null; session.incrementAndGet(); main.removeCallbacks(deadline); main.removeCallbacks(connectionDeadline); main.removeCallbacks(controlWatchdog)
        releaseAll()
        try { host?.let { hid?.disconnect(it) }; hid?.unregisterApp(); hid?.let { adapter?.closeProfileProxy(BluetoothProfile.HID_DEVICE, it) } } catch (_: Exception) { }
        try { if (renamed && adapter?.name == advertisedName) originalName?.let { adapter?.setName(it) } } catch (_: Exception) { }
        try { unregisterReceiver(radio) } catch (_: Exception) { }
        worker.shutdownNow(); hid = null; host = null; registered = false; peerName = ""
        if (status != "error") state("idle", "Keyboard stopped. Enable it when you want to connect again.")
        instance = null
        stopForeground(STOP_FOREGROUND_REMOVE)
        super.onDestroy()
    }
    override fun onBind(intent: Intent?): IBinder? = null
}
