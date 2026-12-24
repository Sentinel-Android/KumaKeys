// Windows inbox WinRT types are resolved at runtime, as in PhoneCam Link's
// Wi-Fi Direct helper. This keeps the installer independent of a Windows SDK.
using System;
using System.Collections.Generic;
using System.Collections.Concurrent;
using System.Diagnostics;
using System.Linq;
using System.Reflection;
using System.Text;
using System.Text.RegularExpressions;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;

namespace DeviceController {
public sealed class BluetoothKeyboard : IDisposable {
    static readonly string Bluetooth = "Windows.Devices.Bluetooth.";
    static readonly string Gatt = Bluetooth + "GenericAttributeProfile.";
    static readonly object OutputLock = new object();
    readonly object gate = new object();
    readonly List<Subscription> hooks = new List<Subscription>();
    readonly Dictionary<object, Subscription> sessions = new Dictionary<object, Subscription>();
    readonly ReceiverConnectionState receiver = new ReceiverConnectionState();
    readonly Dictionary<string, ReceiverPeer> peers = new Dictionary<string, ReceiverPeer>();
    readonly object reconcileGate = new object();
    GattAdvertisingLifecycle advertiser;
    volatile string advertisementError = "Success";
    bool discoverable { get { return advertiser != null && advertiser.Current.Discoverable; } }
    volatile bool adapterReady, initialized;
    int refreshingPeers, notifiedReports;
    readonly RefreshRequests connectionChecks = new RefreshRequests();
    long lastPeerRefresh, lastConnectionCheck;
    string peerListMessage = "Loading paired Bluetooth devices…";
    readonly Dictionary<string, object> values = new Dictionary<string, object>();
    object provider, input, bootInput, gamepadInput, consumerInput;
    readonly object keyboardGate = new object();
    byte[] heldKeyboard = new byte[8];
    byte[] lastConsumer = new byte[20];
    int heldConsumer, typingGeneration;
    byte typingUsage, typingModifiers;
    bool typingActive;
    long lastKeyboardTime;
    bool stopped, disposing;
    bool suspended { get { return receiver.Suspended; } }
    byte protocol { get { return receiver.Protocol; } }
    int generation, sent, subscribers;
    string status = "starting", message = "Checking Bluetooth LE peripheral support…", name = Environment.MachineName;
    byte[] last = new byte[8];
    byte[] lastGamepad = NeutralGamepad();
    int controlsMode = 0;
    long lastControlTime;
    static long Now { get { return Stopwatch.GetTimestamp() * 1000 / Stopwatch.Frequency; } }
    static byte[] NeutralGamepad() { var b = new byte[13]; b[2] = 8; return b; }
    static readonly byte[] GamepadMap = {
        0x05,0x01,0x09,0x05,0xA1,0x01,0x85,0x02,
        0x05,0x09,0x19,0x01,0x29,0x10,0x15,0x00,0x25,0x01,
        0x75,0x01,0x95,0x10,0x81,0x02,
        0x05,0x01,0x09,0x39,0x15,0x00,0x25,0x07,
        0x35,0x00,0x46,0x3B,0x01,0x65,0x14,
        0x75,0x04,0x95,0x01,0x81,0x42,
        0x75,0x04,0x95,0x01,0x81,0x03,
        0x65,0x00,0x35,0x00,0x45,0x00,
        0x09,0x30,0x09,0x31,0x09,0x33,0x09,0x34,
        0x16,0x01,0x80,0x26,0xFF,0x7F,0x75,0x10,0x95,0x04,0x81,0x02,
        0x09,0x32,0x09,0x35,0x15,0x00,0x26,0xFF,0x00,
        0x75,0x08,0x95,0x02,0x81,0x02,0xC0
     };

    static readonly int[] ConsumerUsages = { 0xE2,0xEA,0xE9,0xB6,0xCD,0xB5,0x224,0x221,0x223,0x192,0x19E,0x1A2,0x18A,0x70,0x6F };
    static readonly byte[] ConsumerMap = {
        0x05,0x0C,0x09,0x01,0xA1,0x01,0x85,0x03,
        0x15,0x00,0x26,0xFF,0x03,
        0x35,0x00,0x45,0x00,0x55,0x00,0x65,0x00,
        0x19,0x00,0x2A,0xFF,0x03,
        0x75,0x10,0x95,0x0A,0x81,0x00,0xC0
    };
    public static byte[] ConsumerPacket(int mask) {
        if (mask < 0 || mask > 32767) throw new ArgumentException("Invalid consumer keys.");
        if (Convert.ToString(mask, 2).Count(c => c == '1') > 10) throw new ArgumentException("Too many simultaneous consumer keys.");
        var packet = new byte[20];
        int slot = 0;
        for (int bit = 0; bit < ConsumerUsages.Length; bit++) {
            if ((mask & (1 << bit)) == 0) continue;
            int usage = ConsumerUsages[bit];
            packet[slot++] = (byte)usage;
            packet[slot++] = (byte)(usage >> 8);
        }
        return packet;
    }

    Timer watchdog;

    static Type T(string full) {
        var assembly = full.StartsWith(Bluetooth) ? "Windows.Devices.Bluetooth" :
            full.StartsWith("Windows.Devices.Radios.") ? "Windows.Devices.Radios" :
            full.StartsWith("Windows.Storage.") ? "Windows.Storage.Streams" :
            full.StartsWith("Windows.Devices.Enumeration.") ? "Windows.Devices.Enumeration" :
            "Windows.Foundation";
        var t = Type.GetType(full + ", " + assembly + ", ContentType=WindowsRuntime", true);
        return t;
    }
    static object New(string type) { return Activator.CreateInstance(T(type)); }
    static object Get(object target, string type, string prop) { return T(type).GetProperty(prop).GetValue(target, null); }
    static void Set(object target, string type, string prop, object value) {
        var p = T(type).GetProperty(prop);
        p.SetValue(target, p.PropertyType.IsEnum ? Enum.ToObject(p.PropertyType, value) : value, null);
    }
    static object Call(object target, string type, string method, params object[] args) {
        var matches = T(type).GetMethods().Where(m => m.Name == method && m.GetParameters().Length == args.Length).ToArray();
        var match = matches.FirstOrDefault(m => m.GetParameters().Select((p, i) => args[i] == null || p.ParameterType.IsInstanceOfType(args[i])).All(b => b));
        if (match == null) throw new MissingMethodException(type, method);
        return match.Invoke(target, args);
    }
    // Uses WinRT's own async interfaces. No managed AsTask bridge assembly.
    public static object WaitForOperation(object operation, Type infoType, Type operationType, int timeoutMilliseconds) {
        if (operation == null) throw new InvalidOperationException("Windows returned no Bluetooth operation.");
        var statusProperty = infoType.GetProperty("Status");
        var timer = Stopwatch.StartNew();
        bool terminal = false;
        try {
            int state;
            while ((state = Convert.ToInt32(statusProperty.GetValue(operation, null))) == 0) {
                if (timer.ElapsedMilliseconds >= timeoutMilliseconds) {
                    try { infoType.GetMethod("Cancel").Invoke(operation, null); } catch { }
                    throw new TimeoutException("Bluetooth operation timed out.");
                }
                Thread.Sleep(5);
            }
            terminal = true;
            if (state == 2) throw new OperationCanceledException("Bluetooth operation was cancelled.");
            if (state == 3) {
                var error = infoType.GetProperty("ErrorCode").GetValue(operation, null) as Exception;
                if (error != null) throw error;
                throw new InvalidOperationException("Windows rejected the Bluetooth operation.");
            }
            if (state != 1) throw new InvalidOperationException("Windows returned an invalid Bluetooth operation state.");
            return operationType.GetMethod("GetResults").Invoke(operation, null);
        } catch (TargetInvocationException ex) {
            if (ex.InnerException != null) throw ex.InnerException;
            throw;
        } finally {
            if (terminal) { try { infoType.GetMethod("Close").Invoke(operation, null); } catch { } }
        }
    }
    static object Await(object operation, string resultType) {
        var info = T("Windows.Foundation.IAsyncInfo");
        var asyncOperation = T("Windows.Foundation.IAsyncOperation`1").MakeGenericType(T(resultType));
        return WaitForOperation(operation, info, asyncOperation, 20000);
    }
    public static void CheckHardware() {
        var details = new List<string>();
        try {
            details.Add("Windows runtime=" + Environment.OSVersion + "; process=" + (Environment.Is64BitProcess ? "x64" : "x86"));
            var adapter = Await(Call(null, Bluetooth + "BluetoothAdapter", "GetDefaultAsync"), Bluetooth + "BluetoothAdapter");
            if(adapter == null) throw new InvalidOperationException("No default Bluetooth adapter found.");
            foreach(var property in new string[] { "DeviceId", "IsLowEnergySupported", "IsPeripheralRoleSupported", "IsCentralRoleSupported", "IsClassicSupported" }) {
                try { details.Add(property + "=" + Get(adapter, Bluetooth + "BluetoothAdapter", property)); }
                catch(Exception ex) { details.Add(property + " unavailable: " + ex.GetBaseException().Message); }
            }
            object radio = null;
            try {
                radio = Await(Call(adapter, Bluetooth + "BluetoothAdapter", "GetRadioAsync"), "Windows.Devices.Radios.Radio");
                if(radio != null) details.Add("Radio=" + Get(radio,"Windows.Devices.Radios.Radio","Name") + "; state=" + Get(radio,"Windows.Devices.Radios.Radio","State"));
                else details.Add("Radio state unavailable");
            } finally { if(radio is IDisposable) ((IDisposable)radio).Dispose(); }
            var peripheral=(bool)Get(adapter, Bluetooth+"BluetoothAdapter","IsPeripheralRoleSupported");
            details.Add(peripheral ? "Peripheral support reported. Actual discovery/input require receiver connection." : "This default adapter/driver does not report BLE peripheral support.");
        } catch(Exception ex) { var error=ex.GetBaseException(); details.Add("Hardware check error: " + error.GetType().Name + " HRESULT=0x" + error.HResult.ToString("X8") + " " + error.Message); }
        lock(OutputLock) {
            foreach(var detail in details) Console.Out.WriteLine("LOG|HARDWARE " + Clean(detail));
            Console.Out.WriteLine("STATE|hardwareResult=" + Clean(String.Join("; ",details)));
            Console.Out.Flush();
        }
    }
    readonly object radioCommand = new object();
    readonly ReceiverSelection selection = new ReceiverSelection();
    bool InputReady { get { return receiver.Ready && selection.Accepts(receiver.Ids); } }
    string lastLinks = "", lastSubscriptions = "", systemVisibility = "unknown";
    void ObserveRadioVisibility() {
        string visible = LocalBluetoothName.DiscoveryState();
        lock (gate) {
            if (visible != systemVisibility) {
                systemVisibility = visible;
                TraceLink("Windows radio discoverable=" + visible + " controller discoverable=" + discoverable);
            }
        }
    }
    int reads, writes, readCallbacks, writeCallbacks, subscriptionEvents;
    readonly PairingTimeline pairing = new PairingTimeline();
    readonly HidLinkMonitor linkMonitor = new HidLinkMonitor();
    long lastHidActivity;
    bool CanRetryInput(string key) {
        lock (gate) {
            if (disposing || stopped || subscribers != 0 || selection.Target != key ||
                !linkMonitor.CanRetry(key, Now) || Now - Interlocked.Read(ref lastHidActivity) < 5000)
                return false;
        }
        // A callback may have arrived since the last managed snapshot.
        foreach (var report in new object[] { input, bootInput, gamepadInput, consumerInput })
            if (Clients(report).Length != 0) return false;
        return Now - Interlocked.Read(ref lastHidActivity) >= 5000;
    }
    static void TraceLink(string text) {
        Console.Out.WriteLine("LOG|BT " + DateTime.UtcNow.ToString("HH:mm:ss.fff") + " " + Clean(text));
    }
    void ConnectReceiver(string address) {
        lock (radioCommand) { SelectReceiver(address); }
    }
    void SelectReceiver(string address) {
        var key = Identity(address);
        lock (gate) {
            ReceiverPeer peer;
            if (!peers.TryGetValue(key, out peer) || !peer.Paired || peer.LeId == null)
                throw new InvalidOperationException("Pair the controller from the receiving device, then refresh the list.");
            if (InputReady) {
                if (receiver.Ids.Contains(key)) return;
                throw new InvalidOperationException("A receiver is already connected.");
            }
            // Filter immediately, but don't spend the receiver's wait budget
            // creating the service or waiting for Windows to start advertising.
            selection.Prepare(key);
            TraceLink("Connect selected " + key + ". Waiting for the receiver to subscribe to this PC's HID service.");
        }
        // This PC is the peripheral. Opening a second GATT client session to
        // the phone cannot subscribe the phone to our reports. Publish the
        // local service and gate input on the selected inbound subscription.
        try {
            EnsureHidService();
            bool retried = advertiser.OpenForReceiver(delegate { return CanRetryInput(key); });
            lock (gate) {
                // A callback may already have resolved the selected receiver.
                if (selection.Target == key) {
                    long now = Now;
                    selection.BeginWait(now);
                    ReceiverPeer peer;
                    if (peers.TryGetValue(key, out peer)) linkMonitor.Select(peer, now);
                    if (retried) linkMonitor.RecordRetry(key);
                    TraceLink((retried ? "Retry input" : "Connect") + ": waiting for " + key +
                        " discoverable=" + discoverable + " linked=" + linkMonitor.Linked(key));
                }
            }
        } catch {
            lock (gate) { selection.PublicationFailed(); }
            throw;
        } finally { UpdateAdvertisingState(); }
        CheckConnection();
    }
    static Guid U(int shortUuid) { return new Guid("0000" + shortUuid.ToString("x4") + "-0000-1000-8000-00805f9b34fb"); }
    static object Buffer(byte[] bytes) {
        var writer = New("Windows.Storage.Streams.DataWriter");
        Call(writer, "Windows.Storage.Streams.DataWriter", "WriteBytes", bytes);
        return Call(writer, "Windows.Storage.Streams.DataWriter", "DetachBuffer");
    }
    static byte[] Bytes(object buffer) {
        var reader = Call(null, "Windows.Storage.Streams.DataReader", "FromBuffer", buffer);
        var count = (uint)Get(reader, "Windows.Storage.Streams.DataReader", "UnconsumedBufferLength");
        var bytes = new byte[count];
        Call(reader, "Windows.Storage.Streams.DataReader", "ReadBytes", bytes);
        return bytes;
    }
    sealed class Subscription : IDisposable {
        readonly object source, token;
        readonly MethodInfo remove;
        readonly Delegate handler;
        public Subscription(object source, string type, string eventName, object target, string method) {
            this.source = source;
            var ev = T(type).GetEvent(eventName);
            handler = Delegate.CreateDelegate(ev.EventHandlerType, target, target.GetType().GetMethod(method));
            token = ev.GetAddMethod().Invoke(source, new object[] { handler });
            remove = ev.GetRemoveMethod();
        }
        public void Dispose() { try { remove.Invoke(source, new object[] { token }); } catch { } }
    }
    void Hook(object source, string type, string ev, string method) { hooks.Add(new Subscription(source, type, ev, this, method)); }
    string resumeAddress;
    string ConfirmedReceiver() {
        if (!InputReady || receiver.Ids.Length != 1) return "";
        ReceiverPeer peer;
        return peers.TryGetValue(receiver.Ids[0], out peer) && peer.Paired && peer.LeId != null ? peer.Id : "";
    }
    void Emit() {
        lock (gate) {
        lock (OutputLock) {
            var names = receiver.Ids.Where(id => InputReady).Select(id => peers.ContainsKey(id) ? peers[id].Name : "Receiver (" + id + ")");
            Console.Out.WriteLine("STATE|status=" + status + "|deviceName=" + Clean(name) + "|message=" + Clean(message) +
                "|sentCount=" + sent + "|session=" + generation + "|peerName=" + Clean(String.Join(", ", names)) +
                "|discoverable=" + (discoverable ? "1" : "0") +
                "|advertisementStatus=" + Clean(advertiser == null ? "Created" : advertiser.Current.NativeStatus) +
                "|advertisementError=" + Clean(advertiser == null ? "" : advertiser.Current.Error) +
                "|windowsRadioDiscoverable=" + systemVisibility +
                "|confirmedReceiver=" + Clean(ConfirmedReceiver()) +
                "|targetAddress=" + Clean(selection.Target) +
                "|selectedLeLinked=" + linkMonitor.Linked(selection.Target) +
                "|selectedPairing=" + pairing.Origin(selection.Target) +
                "|notifiedReports=" + Interlocked.CompareExchange(ref notifiedReports, 0, 0) +
                "|hidReadCallbacks=" + readCallbacks + "|hidWriteCallbacks=" + writeCallbacks +
                "|inputRetryAddress=" + (linkMonitor.Retried(selection.Target) ? Clean(selection.Target) : "") +
                "|subscriptionSummary=" + Clean(lastSubscriptions) +
                "|hidSuspended=" + suspended + "|hidProtocol=" + protocol +
                "|hidMetadata=" + (initialized ? "WindowsStatic" : "inactive") +
                "|hidInfoReads=n/a|reportMapReads=n/a|subscriptionEvents=" + subscriptionEvents +
                "|hidReads=" + reads + "|hidWrites=" + writes +
                "|peerListMessage=" + Clean(peerListMessage));
            var rows = peers.Values.Where(p => p.Paired || receiver.Ids.Contains(p.Id)).OrderBy(p => p.Name).Select(p =>
                Hex(p.Id) + "," + Hex(p.Name) + "," + Hex(p.Address) + "," + (receiver.Ids.Contains(p.Id) && InputReady ? "1" : p.LeId == null && p.Paired ? "C" :
                !InputReady && subscribers == 0 && discoverable && linkMonitor.Stalled(p.Id, Now) ? "L" : "0"));
            Console.Out.WriteLine("PEERS|items=" + String.Join(";", rows));
            Console.Out.Flush();
        }
        }
    }
    static string Hex(string value) { return BitConverter.ToString(Encoding.UTF8.GetBytes(value ?? "")).Replace("-", ""); }
    static string Identity(string id) { return ReceiverConnectionState.Identity(id); }
    const string Info = "Windows.Devices.Enumeration.DeviceInformation";
    const string LinkProperty = "System.Devices.Aep.IsConnected";
    const string ContainerProperty = "System.Devices.Aep.ContainerId";
    static object EndpointKind() {
        return Enum.Parse(T(Info + "Kind"), "AssociationEndpoint");
    }
    static ReceiverPeer ReadPeer(object info, bool le, bool paired) {
        var id = (string)Get(info, Info, "Id");
        var label = (string)Get(info, Info, "Name");
        Guid container = Guid.Empty;
        bool? linked = null;
        try {
            var props = Get(info, Info, "Properties") as IReadOnlyDictionary<string, object>;
            object value;
            if (props != null && props.TryGetValue(ContainerProperty, out value))
                Guid.TryParse(Convert.ToString(value), out container);
            if (props != null && props.TryGetValue(LinkProperty, out value)) linked = value as bool?;
        } catch { } // Address matching remains available on older Windows versions.
        return new ReceiverPeer { Id = Identity(id), Name = label, Paired = paired,
            Linked = linked, Container = container, LeId = le ? id : null };
    }
    static System.Collections.IEnumerable PairedEndpoints(string selector) {
        try {
            return (System.Collections.IEnumerable)Await(Call(null, Info, "FindAllAsync",
                selector, new string[] { ContainerProperty, LinkProperty }, EndpointKind()), Info + "Collection");
        } catch (Exception ex) {
            Console.Out.WriteLine("LOG|PEERS container query unavailable: " + Clean(ex.GetBaseException().Message));
            return (System.Collections.IEnumerable)Await(Call(null, Info, "FindAllAsync", selector), Info + "Collection");
        }
    }
    void RefreshPeers() {
        if (Interlocked.Exchange(ref refreshingPeers, 1) != 0) return;
        ThreadPool.QueueUserWorkItem(delegate {
            try {
                ObserveRadioVisibility();
                var endpoints = new List<ReceiverPeer>();
                int failures = 0;
                foreach (string kind in new string[] { "BluetoothLEDevice", "BluetoothDevice" }) {
                    try {
                        var selector = (string)Call(null, Bluetooth + kind, "GetDeviceSelectorFromPairingState", true);
                        foreach (var info in PairedEndpoints(selector))
                            endpoints.Add(ReadPeer(info, kind == "BluetoothLEDevice", true));
                    } catch (Exception ex) {
                        failures++;
                        Console.Out.WriteLine("LOG|PEERS " + kind + ": " + Clean(ex.GetBaseException().Message));
                    }
                }
                if (failures == 2) throw new InvalidOperationException("Both Windows device lists are unavailable.");
                string[] ids;
                lock (gate) { if (stopped || disposing) return; ids = sessions.Keys.Select(SafeSessionId).Where(id => id != null).Distinct().ToArray(); }
                foreach (var id in ids) {
                    var key = Identity(id);
                    // A paired row may have only a generic label. Ask Windows
                    // for the exact active session name in that case as well.
                    if (endpoints.Any(p => p.Id == key && p.LeId != null && !ReceiverPeer.Generic(p.Name))) continue;
                    try {
                        var info = Await(Call(null, Info, "CreateFromIdAsync", id,
                            new string[] { ContainerProperty, LinkProperty }, EndpointKind()), Info);
                        if (info != null) {
                            var active = ReadPeer(info, true, false);
                            if (active.Id == key) endpoints.Add(active);
                        }
                    } catch (Exception ex) {
                        Console.Out.WriteLine("LOG|PEERS active name unavailable: " + Clean(ex.GetBaseException().Message));
                    }
                }
                lock (gate) {
                    if (stopped || disposing) return;
                    var found = ReceiverPeer.Group(endpoints, receiver.Ids);
                    var links = String.Join(", ", endpoints.Select(p => (p.LeId == null ? "Classic " : "LE ") +
                        p.Id + " paired=" + p.Paired + " link=" + (p.Linked.HasValue ? p.Linked.ToString() : "unknown")).OrderBy(v => v));
                    if (lastLinks != links) {
                        TraceLink("Windows endpoints: " + links + " groupedRows=" + found.Count);
                        lastLinks = links;
                    }
                    if (failures == 0) {
                        var now = Now;
                        foreach (var change in pairing.Observe(found.Values))
                            TraceLink("Paired LE endpoint " + change + " discovery=" + discoverable);
                        bool linked = linkMonitor.Linked(selection.Target);
                        linkMonitor.Observe(found.Values, discoverable, now);
                        if (linked && !linkMonitor.Linked(selection.Target))
                            TraceLink("Selected LE link no longer tracked. Discovery active=" + discoverable);
                        ObserveSelectedLink(now);
                    }
                    peers.Clear(); foreach (var item in found) peers[item.Key] = item.Value;
                    peerListMessage = failures != 0 ? "Some paired devices could not be loaded. Refresh to retry." :
                        "Connect opens discovery for five minutes and selects a saved receiver. For a Classic pairing, choose Pair controller.";
                }
                Emit();
            } catch (Exception ex) {
                lock (gate) { peerListMessage = "Windows could not refresh paired devices: " + ex.GetBaseException().Message; }
                Emit();
            } finally { Interlocked.Exchange(ref refreshingPeers, 0); }
        });
    }
    void SetDiscoverable(bool enabled) {
        lock (radioCommand) { ChangeDiscovery(enabled); }
    }
    void ChangeDiscovery(bool enabled) {
        if (advertiser == null && !enabled) return;
        EnsureHidService();
        Console.Out.WriteLine("LOG|Advertising request: discoverable=" + enabled);
        lock (gate) {
            if (enabled && subscribers == 0 && (selection.TimedOut || !discoverable)) selection.Clear();
        }
        try { advertiser.SetDiscoverable(enabled); }
        finally { UpdateAdvertisingState(); }
    }
    void StartAdvertising(bool enabled) {
        ObserveRadioVisibility();
        var parameters = New(Gatt + "GattServiceProviderAdvertisingParameters");
        Set(parameters, Gatt + "GattServiceProviderAdvertisingParameters", "IsDiscoverable", enabled);
        Set(parameters, Gatt + "GattServiceProviderAdvertisingParameters", "IsConnectable", true);
        advertisementError = "Success";
        Console.Out.WriteLine("LOG|Advertising parameters: IsDiscoverable=" + Get(parameters, Gatt + "GattServiceProviderAdvertisingParameters", "IsDiscoverable") + "; IsConnectable=" + Get(parameters, Gatt + "GattServiceProviderAdvertisingParameters", "IsConnectable"));
        Call(provider, Gatt + "GattServiceProvider", "StartAdvertising", parameters);
    }
    bool UpdateAdvertisingParameters(bool enabled) {
        var method = T(Gatt + "GattServiceProvider").GetMethod("UpdateAdvertisingParameters");
        if (method == null) return false;
        var parameters = New(Gatt + "GattServiceProviderAdvertisingParameters");
        Set(parameters, Gatt + "GattServiceProviderAdvertisingParameters", "IsDiscoverable", enabled);
        Set(parameters, Gatt + "GattServiceProviderAdvertisingParameters", "IsConnectable", true);
        try { method.Invoke(provider, new object[] { parameters }); return true; }
        catch (TargetInvocationException ex) {
            var cause = ex.GetBaseException();
            // An API member can be projected even when this OS lacks its interface.
            if (cause is NotSupportedException || cause is NotImplementedException ||
                cause.HResult == unchecked((int)0x80004001) || cause.HResult == unchecked((int)0x80004002)) return false;
            throw;
        }
    }
    void ObserveSelectedLink(long now) {
        if (selection.ObserveLink(linkMonitor.Linked(selection.Target), now))
            TraceLink("Selected LE link observed after " + selection.LinkDelay +
                " ms. Allowing 30 seconds for HID subscriptions.");
    }
    GattAdvertisingLifecycle.Snapshot lastAd;
    void UpdateAdvertisingState() {
        lock (gate) {
            if (stopped || disposing || advertiser == null) return;
            var ad = advertiser.Current;
            bool live = GattAdvertisingLifecycle.IsActive(ad.NativeStatus);
            long now = Now;
            if (live) ObserveSelectedLink(now);
            if (selection.Resolve(receiver, now))
                TraceLink("Connect: " + selection.Outcome + " LE observed=" + selection.LinkDelay +
                    " ms (-1 if unseen) subscriptions=" + lastSubscriptions + " dynamic reads=" + reads + " writes=" + writes +
                    " callbacks=" + (readCallbacks + writeCallbacks));
            var next = InputReady ? "connected" : ad.Changing ? "starting" :
                selection.Target != null && !selection.TimedOut && live ? "connecting" : live ? "advertising" : "waiting";
            var detail = InputReady && suspended ? "The receiver suspended controller input. Wake it or reconnect from its Bluetooth settings." :
                InputReady ? "Receiver ready for controller input." :
                ad.Changing ? "Updating Bluetooth advertising…" :
                subscribers > 1 ? "Multiple receivers subscribed. Disconnect the extra receiver to use input." :
                !selection.Accepts(receiver.Ids) ? "A different receiver subscribed. Input is blocked. Disconnect it or select the intended receiver." :
                !String.IsNullOrEmpty(ad.Error) ? ad.Error :
                subscribers == 0 && ad.Discoverable && linkMonitor.Retried(selection.Target) ?
                    "Input is still unavailable. Leave the controller enabled and reconnect to this PC from the receiving device’s Bluetooth settings." :
                selection.Target != null && !selection.TimedOut && linkMonitor.Linked(selection.Target) ?
                    "Bluetooth linked. Waiting for the phone to enable keyboard input." :
                selection.Target != null && !selection.TimedOut && live ? "Select this PC in the receiving device’s Bluetooth settings. Waiting for its Bluetooth LE link." :
                subscribers == 1 ? "Bluetooth linked. Waiting for a keyboard input subscription." :
                ad.Discoverable && (selection.Target == null ? linkMonitor.AnyStalled(now) : linkMonitor.CanRetry(selection.Target, now)) ?
                    "Bluetooth linked without controller input. Choose Retry input next to your phone under Paired devices." :
                selection.TimedOut ? "Input did not start. Tap the saved keyboard on the receiver, or use Make discoverable to pair." :
                ad.Discoverable ? "Pair the keyboard entry in the receiving device’s Bluetooth settings." :
                live ? "Reconnect from the saved controller entry, or make discoverable to pair." :
                "Controller enabled. Choose Make discoverable to pair or Connect for a saved receiver.";
            if (status != next || message != detail) State(next, detail);
            else if (lastAd != ad) Emit();
            lastAd = ad;
        }
    }
    static string Clean(string value) { return (value ?? "").Replace('|','/').Replace('\r',' ').Replace('\n',' '); }
    void State(string next, string detail) { lock (gate) { if (stopped) return; status = next; message = detail; Emit(); } }
    object Characteristic(int uuid, int flags, byte[] initial, bool encrypted) {
        var p = New(Gatt + "GattLocalCharacteristicParameters");
        Set(p, Gatt + "GattLocalCharacteristicParameters", "CharacteristicProperties", flags);
        // GattProtectionLevel: Plain=0, AuthenticationRequired=1, EncryptionRequired=2.
        Set(p, Gatt + "GattLocalCharacteristicParameters", "ReadProtectionLevel", encrypted ? 2 : 0);
        Set(p, Gatt + "GattLocalCharacteristicParameters", "WriteProtectionLevel", encrypted ? 2 : 0);
        if (initial != null) Set(p, Gatt + "GattLocalCharacteristicParameters", "StaticValue", Buffer(initial));
        var service = Get(provider, Gatt + "GattServiceProvider", "Service");
        var r = Await(Call(service, Gatt + "GattLocalService", "CreateCharacteristicAsync", U(uuid), p), Gatt + "GattLocalCharacteristicResult");
        var error = Get(r, Gatt + "GattLocalCharacteristicResult", "Error").ToString();
        if (error != "Success") throw new InvalidOperationException("Cannot create HID characteristic " + uuid.ToString("x4") + ": " + error);
        return Get(r, Gatt + "GattLocalCharacteristicResult", "Characteristic");
    }
    void ReportReference(object c, byte reportType, byte reportId = 1) {
        var p = New(Gatt + "GattLocalDescriptorParameters");
        Set(p, Gatt + "GattLocalDescriptorParameters", "ReadProtectionLevel", 2);
        Set(p, Gatt + "GattLocalDescriptorParameters", "StaticValue", Buffer(new byte[] { reportId, reportType }));
        var r = Await(Call(c, Gatt + "GattLocalCharacteristic", "CreateDescriptorAsync", U(0x2908), p), Gatt + "GattLocalDescriptorResult");
        if (Get(r, Gatt + "GattLocalDescriptorResult", "Error").ToString() != "Success") throw new InvalidOperationException("Cannot create HID report reference.");
    }
    void Initialize() {
        Emit();
        var adapter = Await(Call(null, Bluetooth + "BluetoothAdapter", "GetDefaultAsync"), Bluetooth + "BluetoothAdapter");
        if (adapter == null) throw new InvalidOperationException("No Bluetooth adapter was found. Enable Bluetooth and try again.");
        if (!(bool)Get(adapter, Bluetooth + "BluetoothAdapter", "IsPeripheralRoleSupported"))
            throw new NotSupportedException("This Bluetooth adapter/driver does not support LE peripheral mode. PC keyboard sharing cannot start on this adapter.");
        try {
            var radioName = LocalBluetoothName.Read((ulong)Get(adapter, Bluetooth + "BluetoothAdapter", "BluetoothAddress"));
            if (!String.IsNullOrEmpty(radioName)) name = radioName;
        } catch { }
        try {
            var id = (string)Get(adapter, Bluetooth + "BluetoothAdapter", "DeviceId");
            var info = Await(Call(null, "Windows.Devices.Enumeration.DeviceInformation", "CreateFromIdAsync", id), "Windows.Devices.Enumeration.DeviceInformation");
            var radioName = Get(info, "Windows.Devices.Enumeration.DeviceInformation", "Name") as string;
            // Adapter names may be chipset labels rather than the GAP hostname.
            if (!String.IsNullOrEmpty(radioName)) Console.Out.WriteLine("LOG|Adapter: " + Clean(radioName));
        } catch { }
        ObserveRadioVisibility();
        // A user-requested restart must publish the HID service again. Resolve
        // only an exact paired LE endpoint before opening discovery. Do this
        // before starting periodic peer refreshes so no partial list races it.
        if (!String.IsNullOrEmpty(resumeAddress)) {
            State("starting", "Checking the last controller pairing…");
            ReceiverPeer saved = null;
            bool failed = false;
            try {
                var selector = (string)Call(null, Bluetooth + "BluetoothLEDevice", "GetDeviceSelectorFromPairingState", true);
                var candidates = new List<ReceiverPeer>();
                foreach (var info in PairedEndpoints(selector)) candidates.Add(ReadPeer(info, true, true));
                saved = ReceiverPeer.SavedEndpoint(candidates, resumeAddress);
            } catch (Exception ex) {
                failed = true; TraceLink("Resume lookup failed: " + ex.GetBaseException().Message);
            }
            adapterReady = true;
            if (saved == null) {
                TraceLink("Resume skipped. No verified saved LE endpoint. Discovery stays off.");
                State("waiting", failed ? "Could not verify the last pairing. Refresh and choose Connect." :
                    "The last receiver is no longer paired for input. Choose Connect or Make discoverable.");
            } else {
                lock (gate) { peers[saved.Id] = saved; }
                TraceLink("Enable and reconnect: verified last paired LE receiver.");
                try { ConnectReceiver(saved.Id); }
                catch (Exception ex) {
                    TraceLink("Resume failed: " + ex.GetBaseException().Message);
                    if (!initialized) throw;
                    UpdateAdvertisingState();
                }
            }
            RefreshPeers();
            return;
        }
        adapterReady = true;
        TraceLink("Adapter ready. HID registration deferred until Make discoverable or Connect.");
        State("waiting", "Controller enabled. Choose Make discoverable to pair or Connect for a saved receiver.");
        RefreshPeers();
    }
    // Both command paths hold radioCommand. Register only once, immediately
    // before the first explicit publication, and retain the provider for the
    // lifetime of this controller, even across receiver disconnects.
    void EnsureHidService() {
        if (!adapterReady || stopped || disposing) throw new InvalidOperationException("Enable the controller first.");
        if (initialized) return;
        State("starting", "Preparing the Bluetooth keyboard and gamepad…");
        try {
            RegisterHidService();
            initialized = true;
            TraceLink("HID registered once. Windows serves static Report Map and HID Information. Metadata read counts unavailable.");
        } catch (Exception ex) {
            adapterReady = false;
            State("error", "HID registration failed. Stop and enable the controller to retry. " + ex.GetBaseException().Message);
            throw;
        }
    }
    void RegisterHidService() {
        var result = Await(Call(null, Gatt + "GattServiceProvider", "CreateAsync", U(0x1812)), Gatt + "GattServiceProviderResult");
        var error = Get(result, Gatt + "GattServiceProviderResult", "Error").ToString();
        if (error != "Success") throw new InvalidOperationException("Windows could not create the HID service: " + error);
        provider = Get(result, Gatt + "GattServiceProviderResult", "ServiceProvider");
        Hook(provider, Gatt + "GattServiceProvider", "AdvertisementStatusChanged", "AdvertisementChanged");
        var map = new byte[] {
            0x05,0x01,0x09,0x06,0xA1,0x01,0x85,0x01,
            0x05,0x07,0x19,0xE0,0x29,0xE7,0x15,0x00,0x25,0x01,
            0x75,0x01,0x95,0x08,0x81,0x02,0x95,0x01,0x75,0x08,0x81,0x01,
            0x95,0x05,0x75,0x01,0x05,0x08,0x19,0x01,0x29,0x05,0x91,0x02,
            0x95,0x01,0x75,0x03,0x91,0x01,0x95,0x06,0x75,0x08,0x15,0x00,0x25,0x73,
            0x05,0x07,0x19,0x00,0x29,0x73,0x81,0x00,0xC0 };
        map = map.Concat(GamepadMap).Concat(ConsumerMap).ToArray();
        // Windows answers both metadata reads directly, as in 0.2.26.
        Characteristic(0x2A4B, 2, map, true);
        Characteristic(0x2A4A, 2, new byte[] { 0x11, 1, 0, 2 }, true);
        input = Characteristic(0x2A4D, 2 | 16, null, true); // read + notify
        ReportReference(input, 1);
        gamepadInput = Characteristic(0x2A4D, 2 | 16, null, true);
        ReportReference(gamepadInput, 1, 2);
        Hook(gamepadInput, Gatt + "GattLocalCharacteristic", "ReadRequested", "ReadGamepad");
        Hook(gamepadInput, Gatt + "GattLocalCharacteristic", "SubscribedClientsChanged", "SubscribersChanged");
        consumerInput = Characteristic(0x2A4D, 2 | 16, null, true);
        ReportReference(consumerInput, 1, 3);
        Hook(consumerInput, Gatt + "GattLocalCharacteristic", "ReadRequested", "ReadConsumer");
        Hook(consumerInput, Gatt + "GattLocalCharacteristic", "SubscribedClientsChanged", "SubscribersChanged");
        bootInput = Characteristic(0x2A22, 2 | 16, null, true);
        Hook(input, Gatt + "GattLocalCharacteristic", "ReadRequested", "ReadInput");
        Hook(bootInput, Gatt + "GattLocalCharacteristic", "ReadRequested", "ReadInput");
        Hook(input, Gatt + "GattLocalCharacteristic", "SubscribedClientsChanged", "SubscribersChanged");
        Hook(bootInput, Gatt + "GattLocalCharacteristic", "SubscribedClientsChanged", "SubscribersChanged");
        var output = Characteristic(0x2A4D, 2 | 4 | 8, null, true);
        ReportReference(output, 2);
        var bootOutput = Characteristic(0x2A32, 2 | 4 | 8, null, true);
        var control = Characteristic(0x2A4C, 4, null, true);
        var mode = Characteristic(0x2A4E, 2 | 4, null, true);
        values["output"] = output; values["bootOutput"] = bootOutput; values["control"] = control; values["mode"] = mode;
        foreach (var c in new object[] { output, bootOutput, control, mode }) Hook(c, Gatt + "GattLocalCharacteristic", "WriteRequested", "WriteValue");
        foreach (var c in new object[] { output, bootOutput, mode }) Hook(c, Gatt + "GattLocalCharacteristic", "ReadRequested", "ReadValue");
        advertiser = new GattAdvertisingLifecycle(
            delegate { return Get(provider, Gatt + "GattServiceProvider", "AdvertisementStatus").ToString(); },
            delegate { return advertisementError; }, StartAdvertising,
            delegate { Call(provider, Gatt + "GattServiceProvider", "StopAdvertising"); },
            delegate(string text) { Console.Out.WriteLine("LOG|Advertising " + Clean(text)); },
            delegate { return Now; }, Thread.Sleep, 5000, UpdateAdvertisingParameters);
    }
    public void AdvertisementChanged(object sender, object args) {
        try {
            var next = Get(args, Gatt + "GattServiceProviderAdvertisementStatusChangedEventArgs", "Status").ToString();
            var error = Get(args, Gatt + "GattServiceProviderAdvertisementStatusChangedEventArgs", "Error").ToString();
            if (next == "Aborted") advertisementError = error;
            // A callback can arrive during Stop/Start, or after a newer callback.
            // Log the event, then read the current provider state on the worker.
            // Never take the advertising transition lock on the WinRT callback.
            Console.Out.WriteLine("LOG|Advertising native event: status=" + Clean(next) + "; error=" + Clean(error));
            if (initialized && !stopped) CheckConnection();
        } catch (Exception ex) { Console.Out.WriteLine("LOG|Advertising callback: " + Clean(ex.GetBaseException().Message)); }
    }
    object[] Clients(object characteristic) {
        var list = (System.Collections.IEnumerable)Get(characteristic, Gatt + "GattLocalCharacteristic", "SubscribedClients");
        return list.Cast<object>().ToArray();
    }
    string SessionId(object session) {
        var id = Get(session, Gatt + "GattSession", "DeviceId");
        return (string)Get(id, Bluetooth + "BluetoothDeviceId", "Id");
    }
    string SafeSessionId(object session) {
        try { return SessionId(session); }
        catch (Exception) { return null; } // A closed session must not block a paired-list refresh.
    }
    bool SessionActive(object session) {
        try { return Get(session, Gatt + "GattSession", "SessionStatus").ToString() == "Active"; }
        catch (Exception ex) {
            var cause = ex.GetBaseException();
            if (cause is ObjectDisposedException || cause.HResult == unchecked((int)0x80000013)) return false;
            throw;
        }
    }
    object[] ActiveClients(object characteristic) {
        return Clients(characteristic).Where(client => SessionActive(Get(client, Gatt + "GattSubscribedClient", "Session"))).ToArray();
    }
    void ReconcileConnection() {
        bool changed = false;
        lock (reconcileGate) {
            lock (gate) {
                if (stopped || disposing || input == null || bootInput == null || gamepadInput == null || consumerInput == null) return;
                var subscriptions = new List<ReceiverSubscription>();
                var reports = new List<string>();
                foreach (var characteristic in new object[] { input, bootInput, gamepadInput, consumerInput }) {
                    foreach (var client in ActiveClients(characteristic)) {
                        var session = Get(client, Gatt + "GattSubscribedClient", "Session");
                        reports.Add(Identity(SessionId(session)) + "/" + (characteristic == input ? "keyboard" :
                            characteristic == bootInput ? "boot" : characteristic == gamepadInput ? "gamepad" : "media"));
                        if (!sessions.ContainsKey(session)) sessions[session] = new Subscription(session, Gatt + "GattSession", "SessionStatusChanged", this, "SessionChanged");
                        subscriptions.Add(new ReceiverSubscription { Id = Identity(SessionId(session)), Session = session,
                            Keyboard = Object.ReferenceEquals(characteristic, input) || Object.ReferenceEquals(characteristic, bootInput) });
                    }
                }
                foreach (var session in sessions.Keys.ToArray()) {
                    if (subscriptions.Any(item => Object.ReferenceEquals(item.Session, session))) continue;
                    sessions[session].Dispose();
                    sessions.Remove(session);
                    // Drop our reference to a closed session. Do not close any
                    // active shared Windows link or touch other Bluetooth profiles.
                    try { if (!SessionActive(session) && session is IDisposable) ((IDisposable)session).Dispose(); } catch { }
                }
                bool wasReady = InputReady;
                changed = receiver.Update(subscriptions);
                if (wasReady && subscriptions.Count == 0)
                    TraceLink("Receiver left. Retaining the same provider and discovery deadline for reconnect.");
                subscribers = receiver.Ids.Length;
                string summary = reports.Count == 0 ? "none" : String.Join(", ", reports.OrderBy(v => v));
                bool reportChange = lastSubscriptions != summary;
                if (changed || reportChange) {
                    lastSubscriptions = summary;
                    TraceLink("HID subscriptions=" + summary + " protocol=" + protocol + " suspended=" + suspended);
                }
                if (changed) {
                    generation++; controlsMode = 0;
                    // Suspend and boot/report protocol belong to one connection.
                    // A reconnect must not inherit the previous host's Suspend.
                    last = new byte[8]; lastGamepad = NeutralGamepad();
                }
                foreach (var id in receiver.Ids) if (!peers.ContainsKey(id)) peers[id] = new ReceiverPeer { Id = id, Name = "Receiver (" + id + ")" };
                UpdateAdvertisingState();
                if (changed || reportChange) Emit();
            }
            if (changed) ReleaseReports();
        }
    }
    public void SubscribersChanged(object sender, object args) {
        Interlocked.Increment(ref subscriptionEvents);
        TraceLink("Input subscription event: " + (sender == input ? "keyboard" : sender == bootInput ?
            "boot" : sender == gamepadInput ? "gamepad" : sender == consumerInput ? "media" : "unknown"));
        CheckConnection();
        RefreshPeers();
    }
    public void SessionChanged(object sender, object args) {
        // Do not block a WinRT callback on enumeration or notification completion.
        CheckConnection();
        RefreshPeers();
    }
    void CheckConnection() {
        if (!initialized || stopped || !connectionChecks.Request()) return;
        ThreadPool.QueueUserWorkItem(delegate {
            do {
                try {
                    if (!stopped && advertiser != null) advertiser.Maintain();
                } catch (Exception ex) { TraceLink("Advertising refresh: " + ex.GetBaseException().Message); }
                // Advertisement failure must not hide a valid subscription.
                try { ReconcileConnection(); }
                catch (Exception ex) { TraceLink("Connection refresh: " + ex.GetBaseException().Message); }
                try { UpdateAdvertisingState(); }
                catch (Exception ex) { TraceLink("State refresh: " + ex.GetBaseException().Message); }
            } while (connectionChecks.More());
        });
    }
    public void ReadInput(object sender, object args) { RespondRead(args, last); }
    public void ReadGamepad(object sender, object args) { RespondRead(args, lastGamepad); }
    public void ReadConsumer(object sender, object args) { RespondRead(args, lastConsumer); }
    public void ReadValue(object sender, object args) { RespondRead(args, new byte[] { Object.ReferenceEquals(sender, values["mode"]) ? protocol : (byte)0 }); }
    void RespondRead(object args, byte[] bytes) {
        Interlocked.Exchange(ref lastHidActivity, Now);
        if (Interlocked.Increment(ref readCallbacks) == 1) TraceLink("First HID read callback");
        object deferral = null;
        try {
            deferral = Call(args, Gatt + "GattReadRequestedEventArgs", "GetDeferral");
            var request = Await(Call(args, Gatt + "GattReadRequestedEventArgs", "GetRequestAsync"), Gatt + "GattReadRequest");
            if (request == null) { TraceLink("Read callback ended without a request"); return; }
            if (Interlocked.Increment(ref reads) == 1) TraceLink("First HID read request");
            var offset = (uint)Get(request, Gatt + "GattReadRequest", "Offset");
            if (offset > bytes.Length) {
                Call(request, Gatt + "GattReadRequest", "RespondWithProtocolError", (byte)7);
                TraceLink("Report invalid read offset=" + offset);
            } else {
                uint length = (uint)Get(request, Gatt + "GattReadRequest", "Length");
                var chunk = HidLinkMonitor.ReadChunk(bytes, offset, length);
                Call(request, Gatt + "GattReadRequest", "RespondWithValue", Buffer(chunk));
            }
        } catch (Exception ex) { TraceLink("Report read failed: " + ex.GetBaseException().Message); }
        finally { if (deferral != null) Call(deferral, "Windows.Foundation.Deferral", "Complete"); }
    }
    public void WriteValue(object sender, object args) {
        Interlocked.Exchange(ref lastHidActivity, Now);
        if (Interlocked.Increment(ref writeCallbacks) == 1) TraceLink("First HID write callback");
        object deferral = null;
        try {
            deferral = Call(args, Gatt + "GattWriteRequestedEventArgs", "GetDeferral");
            var request = Await(Call(args, Gatt + "GattWriteRequestedEventArgs", "GetRequestAsync"), Gatt + "GattWriteRequest");
            if (request == null) { TraceLink("Write callback ended without a request"); return; }
            if (Interlocked.Increment(ref writes) == 1) TraceLink("First HID write request");
            var bytes = Bytes(Get(request, Gatt + "GattWriteRequest", "Value"));
            if (bytes.Length == 1 && (uint)Get(request, Gatt + "GattWriteRequest", "Offset") == 0) {
                bool resetInput = false;
                lock (gate) {
                    if (Object.ReferenceEquals(sender, values["mode"])) { var previous = protocol; receiver.NegotiateProtocol(Get(request, Gatt + "GattWriteRequest", "Session"), bytes[0]); if (protocol != previous) { generation++; resetInput = true; } }
                    if (Object.ReferenceEquals(sender, values["control"])) { receiver.SetSuspend(Get(request, Gatt + "GattWriteRequest", "Session"), bytes[0] == 0); if (suspended) { generation++; resetInput = true; } }
                }
                if (resetInput) { TraceLink("HID protocol=" + protocol + " suspended=" + suspended); ReleaseReports(); Emit(); }
                if (Get(request, Gatt + "GattWriteRequest", "Option").ToString() == "WriteWithResponse") Call(request, Gatt + "GattWriteRequest", "Respond");
            } else if (Get(request, Gatt + "GattWriteRequest", "Option").ToString() == "WriteWithResponse") Call(request, Gatt + "GattWriteRequest", "RespondWithProtocolError", (byte)13);
        } catch (Exception ex) { State("error", "Keyboard write failed: " + ex.Message); }
        finally { if (deferral != null) Call(deferral, "Windows.Foundation.Deferral", "Complete"); }
    }
    bool Notify(byte[] bytes, bool bestEffort, int reportId = 1, int expectedGeneration = -1) {
        object characteristic;
        lock (gate) {
            if (stopped || subscribers == 0 || (!bestEffort && (suspended || !InputReady)) || (expectedGeneration >= 0 && expectedGeneration != generation)) return false;
            if (reportId != 1 && protocol == 0) return false;
            characteristic = reportId == 3 ? consumerInput : reportId == 2 ? gamepadInput : protocol == 0 ? bootInput : input;
            if (reportId == 3) lastConsumer = bytes; else if (reportId == 2) lastGamepad = bytes; else last = bytes;
        }
        var clients = ActiveClients(characteristic);
        var identities = ActiveClients(input).Concat(ActiveClients(bootInput)).Concat(ActiveClients(gamepadInput)).Concat(ActiveClients(consumerInput)).Select(delegate(object client) {
            var session = Get(client, Gatt + "GattSubscribedClient", "Session");
            var deviceId = Get(session, Gatt + "GattSession", "DeviceId");
            return Identity(Get(deviceId, Bluetooth + "BluetoothDeviceId", "Id").ToString());
        }).Distinct().ToArray();
        // One receiver at a time: avoid sending typed text to multiple hosts.
        if (clients.Length == 0 || (!bestEffort && (clients.Length != 1 || identities.Length != 1))) return false;
        if (!bestEffort) {
            var target = Identity(SessionId(Get(clients[0], Gatt + "GattSubscribedClient", "Session")));
            lock (gate) {
                if (!InputReady || !receiver.Ids.Contains(target) || identities[0] != target ||
                    (expectedGeneration >= 0 && expectedGeneration != generation)) return false;
            }
        }
        // Best-effort calls only carry neutral release states. Release every
        // subscribed host, while live input remains restricted to one host.
        bool success = true;
        foreach (var client in clients) {
            var result = Await(Call(characteristic, Gatt + "GattLocalCharacteristic", "NotifyValueAsync", Buffer(bytes), client), Gatt + "GattClientNotificationResult");
            success &= Get(result, Gatt + "GattClientNotificationResult", "Status").ToString() == "Success";
        }
        // Count completed non-cleanup notifications, never report contents.
        if (success && !bestEffort && Interlocked.Increment(ref notifiedReports) == 1)
            TraceLink("First user report accepted by Windows for notification.");
        return success;
    }
    void SetTyping(byte usage, byte modifier, bool active, int token, int typingToken) {
        lock (keyboardGate) {
            lock (gate) {
                if (stopped || suspended || status != "connected" || controlsMode != 0 || token != generation || typingToken != typingGeneration)
                    throw new InvalidOperationException("The typing session ended.");
                typingUsage = usage; typingModifiers = modifier; typingActive = active;
            }
            if (!Notify(KeyboardReports.Merge(heldKeyboard, active ? (int)usage : 0, active ? (int)modifier : 0), false, 1, token))
                throw new InvalidOperationException("Bluetooth rejected keyboard input.");
        }
    }
    void Key(byte usage, byte modifier, int token, int typingToken) {
        try {
            SetTyping(usage, modifier, true, token, typingToken);
            Thread.Sleep(12);
            SetTyping(0, 0, false, token, typingToken);
            sent++; Thread.Sleep(8);
        } finally {
            bool current; lock (gate) { current = token == generation && typingToken == typingGeneration; }
            if (current) { try { SetTyping(0, 0, false, token, typingToken); } catch { } }
        }
    }
    void HeldState(int token, string hex, int consumer) {
        if (hex.Length != 16 || consumer < 0 || consumer > 32767) throw new InvalidOperationException("Invalid held-key report.");
        var bytes = new byte[8];
        for (int i = 0; i < 8; i++) bytes[i] = Convert.ToByte(hex.Substring(i * 2, 2), 16);
        KeyboardReports.Validate(bytes);
        lock (keyboardGate) {
            lock (gate) {
                if (stopped || suspended || controlsMode != 0 || token != generation || status != "connected") throw new InvalidOperationException("The keyboard session changed.");
                if (consumer != 0 && protocol == 0) throw new InvalidOperationException("Media keys need HID report mode. Reconnect the receiver.");
                heldKeyboard = bytes; heldConsumer = consumer; lastKeyboardTime = Now;
            }
            if (!Notify(KeyboardReports.Merge(heldKeyboard, typingActive ? (int)typingUsage : 0, typingActive ? (int)typingModifiers : 0), false, 1, token)) throw new InvalidOperationException("Bluetooth rejected held keys.");
            var media = ConsumerPacket(consumer);
            if (!media.SequenceEqual(lastConsumer) && !Notify(media, false, 3, token)) throw new InvalidOperationException("Receiver has not subscribed to media keys. Re-pair it after updating.");
        }
    }
    void KeyboardRelease(int token) {
        lock (keyboardGate) {
            lock (gate) { if (token != generation) return; }
            ReleaseReports();
        }
    }
    void ReleaseReports() {
        lock (keyboardGate) {
            lock (gate) { heldKeyboard = new byte[8]; heldConsumer = 0; typingActive = false; typingGeneration++; last = new byte[8]; lastGamepad = NeutralGamepad(); lastConsumer = new byte[20]; }
            try { Notify(new byte[8], true); } catch { }
            try { Notify(NeutralGamepad(), true, 2); } catch { }
            try { Notify(new byte[20], true, 3); } catch { }
        }
    }
    void EndControls() {
        lock (gate) { if (controlsMode == 0) return; controlsMode = 0; generation++; }
        ReleaseReports(); Emit();
    }
    static void Ack(int id, string error = null) {
        lock (OutputLock) { Console.Out.WriteLine("ACK|id=" + id + (error == null ? "|ok=1" : "|ok=0|message=" + Clean(error))); Console.Out.Flush(); }
    }
    void SendState(int token, int reportId, string hex) {
        lock (gate) {
            if (controlsMode == 0 || controlsMode != reportId || token != generation || status != "connected") throw new InvalidOperationException("The input session ended. Resume controls.");
        }
        int length = reportId == 1 ? 8 : 13;
        if (hex.Length != length * 2) throw new InvalidOperationException("Invalid report length.");
        var bytes = new byte[length];
        for (int i = 0; i < length; i++) bytes[i] = Convert.ToByte(hex.Substring(i * 2, 2), 16);
        if (reportId == 2 && bytes[2] > 8) throw new InvalidOperationException("Invalid D-pad value.");
        if (!Notify(bytes, false, reportId, token)) throw new InvalidOperationException("Receiver has not subscribed to this input mode, or the session ended.");
        lock (gate) { lastControlTime = Now; }
    }
    public static void Run(int parentId, string resume) {
        using (var keyboard = new BluetoothKeyboard()) {
            keyboard.resumeAddress = resume;
            keyboard.watchdog = new Timer(delegate {
                if (keyboard.initialized && !keyboard.stopped && Now - keyboard.lastConnectionCheck > 1000) {
                    keyboard.lastConnectionCheck = Now; keyboard.CheckConnection();
                }
                if (keyboard.adapterReady && !keyboard.stopped && Now - keyboard.lastPeerRefresh > 5000) {
                    keyboard.lastPeerRefresh = Now; keyboard.RefreshPeers();
                }
                bool expired; lock (keyboard.gate) { expired = keyboard.controlsMode != 0 && Now - keyboard.lastControlTime > 850; }
                if (expired) keyboard.EndControls();
                bool keyboardExpired;
                lock (keyboard.gate) {
                    keyboardExpired = (keyboard.heldConsumer != 0 || keyboard.heldKeyboard.Any(b => b != 0)) && Now - keyboard.lastKeyboardTime > 850;
                    if (keyboardExpired) keyboard.generation++;
                }
                if (keyboardExpired) { keyboard.ReleaseReports(); keyboard.Emit(); }
                try { if (!Process.GetProcessById(parentId).HasExited) return; } catch { }
                keyboard.Dispose(); Environment.Exit(0);
            }, null, 150, 150);
            try {
                keyboard.Initialize();
                var typingQueue = new BlockingCollection<Tuple<int, int, string>>();
                var worker = new Thread(delegate() {
                    foreach (var work in typingQueue.GetConsumingEnumerable()) {
                        int request = 0;
                        try {
                            var command = work.Item3.Substring(5).Split(new char[] { ' ' }, 3);
                            request = Int32.Parse(command[0]);
                            foreach (var part in command[2].Split(',')) {
                                var pair = part.Split(':');
                                if (pair.Length != 2) throw new InvalidOperationException("Invalid typing command.");
                                keyboard.Key(Byte.Parse(pair[0]), Byte.Parse(pair[1]), work.Item1, work.Item2);
                            }
                            keyboard.Emit(); Ack(request);
                        } catch (Exception ex) { Ack(request, ex.GetBaseException().Message); }
                    }
                });
                worker.IsBackground = true; worker.Start();
                string line;
                while ((line = Console.In.ReadLine()) != null && line != "STOP") {
                    int request = 0;
                    try {
                        if (line.StartsWith("HARDWARE ")) { request=Int32.Parse(line.Split(' ')[1]); CheckHardware(); Ack(request); continue; }
                        if (line.StartsWith("CONNECT ")) { var args=line.Split(' '); request=Int32.Parse(args[1]); keyboard.ConnectReceiver(args[2]); Ack(request); continue; }
                        if (line.StartsWith("DISCOVER ")) { var args = line.Split(' '); request = Int32.Parse(args[1]); Console.Out.WriteLine("LOG|ACTION DISCOVER id=" + request + "; enabled=" + args[2]); keyboard.SetDiscoverable(args[2] == "1"); Ack(request); continue; }
                        if (line.StartsWith("PEERS ")) { request = Int32.Parse(line.Split(' ')[1]); keyboard.RefreshPeers(); Ack(request); continue; }
                        if (line == "RELEASE") { lock (keyboard.gate) { keyboard.generation++; } keyboard.ReleaseReports(); keyboard.Emit(); continue; }
                        if (line == "END") { keyboard.EndControls(); continue; }
                        if (line.StartsWith("KRELEASE ")) { keyboard.KeyboardRelease(Int32.Parse(line.Split(' ')[1])); continue; }
                        if (line.StartsWith("HOLD ")) {
                            var args = line.Split(' '); request = Int32.Parse(args[1]);
                            keyboard.HeldState(Int32.Parse(args[2]), args[3], Int32.Parse(args[4])); Ack(request); continue;
                        }
                        if (line.StartsWith("BEGIN ")) {
                            var args = line.Split(' '); request = Int32.Parse(args[1]);
                            int mode = args[2] == "keyboard" ? 1 : args[2] == "gamepad" ? 2 : 0;
                            if (mode == 0) throw new InvalidOperationException("Invalid mode.");
                            lock (keyboard.gate) {
                                if (keyboard.status != "connected" || (mode == 2 && keyboard.protocol == 0)) throw new InvalidOperationException("Connect a report-mode HID receiver first.");
                                keyboard.controlsMode = mode; keyboard.generation++; keyboard.lastControlTime = Now;
                            }
                            keyboard.ReleaseReports(); keyboard.Emit(); Ack(request); continue;
                        }
                        if (line.StartsWith("STATE ")) {
                            var args = line.Split(' '); request = Int32.Parse(args[1]);
                            keyboard.SendState(Int32.Parse(args[2]), Int32.Parse(args[3]), args[4]); Ack(request); continue;
                        }
                        if (!line.StartsWith("KEYS ") || line.Length > 16384) continue;
                        var parts = line.Split(new char[] { ' ' }, 4);
                        request = Int32.Parse(parts[1]); int token = Int32.Parse(parts[2]);
                        int typingToken; lock (keyboard.gate) {
                            if (token != keyboard.generation) throw new InvalidOperationException("Receiver changed; unsent text was discarded.");
                            typingToken = keyboard.typingGeneration;
                        }
                        typingQueue.Add(Tuple.Create(token, typingToken, line));
                    } catch (Exception ex) { Ack(request, ex.GetBaseException().Message); }
                }
                typingQueue.CompleteAdding();
            } catch (NotSupportedException ex) { keyboard.State("unsupported", ex.Message); }
            catch (Exception ex) { keyboard.State("error", ex.GetBaseException().Message); }
        }
    }
    public void Dispose() {
        lock (gate) {
            if (stopped || disposing) return;
            disposing = true; controlsMode = 0; generation++;
        }
        ReleaseReports(); lock (gate) { stopped = true; }
        if (watchdog != null) watchdog.Dispose();
        if (advertiser != null) advertiser.Dispose();
        foreach (var hook in hooks) hook.Dispose();
        foreach (var session in sessions) { session.Value.Dispose(); try { (session.Key as IDisposable).Dispose(); } catch { } }
        hooks.Clear(); sessions.Clear(); provider = null; input = null; bootInput = null; gamepadInput = null; consumerInput = null;
    }
}
}

// Kept pure for native contract tests without a Bluetooth adapter.
public static class KeyboardReports {
    public static void Validate(byte[] held) {
        if (held.Length != 8 || held[1] != 0) throw new ArgumentException("Invalid keyboard report.");
        var keys = held.Skip(2).ToArray();
        if (keys.Any(k => k != 0 && k != 1 && (k < 4 || k > 115)) || (keys.Contains((byte)1) && keys.Any(k => k != 1))) throw new ArgumentException("Invalid keyboard usages.");
    }
    public static byte[] Merge(byte[] held, int usage, int modifiers) {
        Validate(held);
        var packet = new byte[8]; packet[0] = (byte)(held[0] | modifiers);
        var keys = held.Skip(2).Where(k => k != 0).Select(k => (int)k).ToList();
        if (usage != 0) keys.Add(usage);
        var distinct = keys.Distinct().OrderBy(k => k).ToArray();
        if (distinct.Contains(1) || distinct.Length > 6) for (int i = 2; i < 8; i++) packet[i] = 1;
        else for (int i = 0; i < distinct.Length; i++) packet[i + 2] = (byte)distinct[i];
        return packet;
    }
}

// Pure connection identity/state rules shared by native regression checks.
// Presentation only. Never merge HID sessions or route reports by a display name.
public sealed class ReceiverPeer {
    public string Id, Name, LeId;
    public string Address { get { return Id; } }
    public Guid Container;
    public bool? Linked;
    public bool Paired;
    public static ReceiverPeer SavedEndpoint(IEnumerable<ReceiverPeer> endpoints, string key) {
        if (String.IsNullOrEmpty(key) || !Regex.IsMatch(key, @"\A(?:[0-9A-F]{2}:){5}[0-9A-F]{2}\z")) return null;
        return endpoints.FirstOrDefault(p => p.Paired && !String.IsNullOrEmpty(p.LeId) && p.Id == key);
    }
    public static bool Generic(string name) {
        return String.IsNullOrWhiteSpace(name) || Regex.IsMatch(name.Trim(),
            @"^(?:bluetooth(?: le)?(?: device)?|(?:hid |bluetooth )?keyboard(?: device)?|paired bluetooth device|unknown(?: device)?)$", RegexOptions.IgnoreCase);
    }
    public static Dictionary<string,ReceiverPeer> Group(IEnumerable<ReceiverPeer> items, string[] active) {
        var entries = items.Where(p => !String.IsNullOrEmpty(p.Id)).ToList();
        foreach (var key in active)
            if (!entries.Any(p => p.Id == key)) entries.Add(new ReceiverPeer { Id = key });
        var result = new Dictionary<string,ReceiverPeer>();
        // Keep the LE address when Classic and LE share a Windows container.
        // Never infer a match between two different LE endpoints by name.
        foreach (var key in entries.Where(p => p.LeId != null).Select(p => p.Id).Concat(active).Distinct()) {
            var exact = entries.Where(p => p.Id == key).ToList();
            var containers = exact.Select(p => p.Container).Where(c => c != Guid.Empty).ToArray();
            var related = entries.Where(p => p.LeId == null && containers.Contains(p.Container)
                && !active.Contains(p.Id) && !entries.Any(q => q.Id == p.Id && q.LeId != null));
            var label = exact.Concat(related).Select(p => p.Name).FirstOrDefault(n => !Generic(n));
            result[key] = new ReceiverPeer {
                Linked = exact.Where(p => p.LeId != null).Select(p => p.Linked).FirstOrDefault(v => v.HasValue),
                Id = key, LeId = exact.Select(p => p.LeId).FirstOrDefault(id => id != null),
                Name = label ?? ("Receiver (" + key + ")"), Paired = exact.Any(p => p.Paired && p.LeId != null)
            };
        }
        foreach (var classic in entries.Where(p => p.LeId == null && p.Paired)) {
            if (result.ContainsKey(classic.Id) || (classic.Container != Guid.Empty &&
                entries.Any(p => p.LeId != null && p.Container == classic.Container))) continue;
            result[classic.Id] = new ReceiverPeer { Id = classic.Id, Paired = true,
                Name = Generic(classic.Name) ? "Bluetooth device (" + classic.Id + ")" : classic.Name };
        }
        return result;
    }
}

// A new row can reflect enumeration timing. Neither trust nor input routing
// depends on this observation. Only complete paired lists are compared.
public sealed class PairingTimeline {
    readonly Dictionary<string,string> origins = new Dictionary<string,string>();
    bool initialized;
    public string Origin(string id) {
        string value;
        if (String.IsNullOrEmpty(id)) return "none";
        return origins.TryGetValue(id, out value) ? value : "unobserved";
    }
    public List<string> Observe(IEnumerable<ReceiverPeer> peers) {
        var changes = new List<string>();
        var seen = new HashSet<string>(peers.Where(p => p.Paired && p.LeId != null).Select(p => p.Id));
        foreach (var key in origins.Keys.Where(k => !seen.Contains(k)).ToArray()) {
            changes.Add("left list " + key);
            origins.Remove(key);
        }
        foreach (var key in seen) {
            if (origins.ContainsKey(key)) continue;
            origins[key] = initialized ? "firstSeenLater" : "initialList";
            if (initialized) changes.Add("appeared " + key);
        }
        initialized = true;
        return changes;
    }
}

// At most one worker. A burst arriving during a snapshot schedules a fresh
// snapshot on that worker instead of waiting for the next watchdog poll.
public sealed class RefreshRequests {
    readonly object gate = new object();
    bool running, pending;
    public bool Request() {
        lock (gate) {
            if (running) { pending = true; return false; }
            running = true; return true;
        }
    }
    public bool More() {
        lock (gate) {
            if (pending) { pending = false; return true; }
            running = false; return false;
        }
    }
}

// Track only LE links established during this discovery window or explicitly
// selected. A mouse already connected when our controller starts is not a
// stalled HID receiver. Never promote link state into a subscription.
public sealed class HidLinkMonitor {
    readonly HashSet<string> previous = new HashSet<string>();
    readonly Dictionary<string,long> since = new Dictionary<string,long>();
    readonly HashSet<string> retried = new HashSet<string>();
    bool baseline;
    public void Observe(IEnumerable<ReceiverPeer> peers, bool visible, long now) {
        var linked = new HashSet<string>(peers.Where(p => p.Paired && p.LeId != null && p.Linked == true).Select(p => p.Id));
        foreach (var key in since.Keys.ToArray())
            if (!visible || !linked.Contains(key)) { since.Remove(key); retried.Remove(key); }
        if (baseline && visible)
            foreach (var key in linked)
                if (!previous.Contains(key) && !since.ContainsKey(key)) since[key] = now;
        previous.Clear(); previous.UnionWith(linked); baseline = true;
    }
    public void Select(ReceiverPeer peer, long now) {
        if (peer.Paired && peer.LeId != null && peer.Linked == true && !since.ContainsKey(peer.Id))
            since[peer.Id] = now;
    }
    public bool Linked(string key) { return key != null && since.ContainsKey(key); }
    public bool Stalled(string key, long now) { return Linked(key) && now - since[key] >= 10000; }
    public bool CanRetry(string key, long now) { return Stalled(key, now) && !Retried(key); }
    public bool Retried(string key) { return key != null && retried.Contains(key); }
    public void RecordRetry(string key) { if (Linked(key)) retried.Add(key); }
    public bool AnyStalled(long now) { return since.Keys.Any(key => CanRetry(key, now)); }
    public static byte[] ReadChunk(byte[] data, uint offset, uint capacity) {
        if (offset > data.Length) throw new ArgumentOutOfRangeException("offset");
        int count = data.Length - (int)offset;
        if (capacity > 0 && capacity < count) count = (int)capacity;
        byte[] part = new byte[count];
        Array.Copy(data, (int)offset, part, 0, count);
        return part;
    }
}

// A Connect request is an input filter, never evidence of a HID connection.
public sealed class ReceiverSelection {
    public string Target { get; private set; }
    public bool TimedOut { get; private set; }
    public string Outcome { get; private set; }
    long until, selectedAt;
    public long LinkDelay { get; private set; }
    bool preparing;
    public void Prepare(string key) {
        Target = key; preparing = true; TimedOut = false; LinkDelay = -1;
    }
    public void BeginWait(long now) {
        if (!preparing) return;
        preparing = false; selectedAt = now; until = now + 30000;
    }
    public void PublicationFailed() {
        if (!preparing) return;
        preparing = false; TimedOut = true;
        Outcome = "publication failed";
    }
    public void Select(string key, long now) { Prepare(key); BeginWait(now); }
    // A late LE link should get the same setup time as an immediate link.
    // Repeated samples, including a link which flaps, cannot extend it again.
    public bool ObserveLink(bool linked, long now) {
        if (preparing || !linked || Target == null || TimedOut || LinkDelay >= 0 || now < selectedAt || now > until) return false;
        LinkDelay = now - selectedAt;
        until = now + 30000;
        return true;
    }
    public void Clear() { Target = null; TimedOut = preparing = false; }
    public bool Accepts(string[] ids) { return Target == null || ids.Length == 0 || (ids.Length == 1 && ids[0] == Target); }
    public bool Resolve(ReceiverConnectionState receiver, long now) {
        if (Target == null) {
            if (receiver.Ready) TimedOut = false;
            return false;
        }
        if (receiver.Ready && Accepts(receiver.Ids)) {
            Outcome = "selected receiver subscribed"; Clear(); return true;
        }
        // Never unblock a different subscribed device just because time passed.
        if (preparing || now < until || TimedOut) return false;
        Outcome = "timed out waiting for HID subscription"; TimedOut = true;
        return true;
    }
}

public sealed class ReceiverSubscription {
    public string Id;
    public object Session;
    public bool Keyboard;
}
internal static class LocalBluetoothName {
    [StructLayout(LayoutKind.Sequential)]
    struct FindParameters { public uint Size; }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct RadioInfo {
        public uint Size; public ulong Address;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 248)] public string Name;
        public uint ClassOfDevice; public ushort LmpSubversion, Manufacturer;
    }
    [DllImport("bthprops.cpl")] static extern IntPtr BluetoothFindFirstRadio(ref FindParameters parameters, out IntPtr radio);
    [DllImport("bthprops.cpl")] [return: MarshalAs(UnmanagedType.Bool)] static extern bool BluetoothFindNextRadio(IntPtr find, out IntPtr radio);
    [DllImport("bthprops.cpl")] [return: MarshalAs(UnmanagedType.Bool)] static extern bool BluetoothFindRadioClose(IntPtr find);
    [DllImport("bthprops.cpl", CharSet = CharSet.Unicode)] static extern uint BluetoothGetRadioInfo(IntPtr radio, ref RadioInfo info);
    [DllImport("kernel32.dll")] [return: MarshalAs(UnmanagedType.Bool)] static extern bool CloseHandle(IntPtr handle);
    [DllImport("bthprops.cpl")] [return: MarshalAs(UnmanagedType.Bool)]
    static extern bool BluetoothIsDiscoverable(IntPtr radio);
    public static string DiscoveryState() {
        try { return BluetoothIsDiscoverable(IntPtr.Zero) ? "yes" : "no"; }
        catch { return "unknown"; }
    }
    public static string Read(ulong address) {
        var parameters = new FindParameters { Size = (uint)Marshal.SizeOf(typeof(FindParameters)) };
        IntPtr radio; var find = BluetoothFindFirstRadio(ref parameters, out radio);
        if (find == IntPtr.Zero) return null;
        try {
            do {
                try {
                    var info = new RadioInfo { Size = (uint)Marshal.SizeOf(typeof(RadioInfo)) };
                    if (BluetoothGetRadioInfo(radio, ref info) == 0 && info.Address == address) return info.Name;
                } finally { CloseHandle(radio); }
            } while (BluetoothFindNextRadio(find, out radio));
        } finally { BluetoothFindRadioClose(find); }
        return null;
    }
}
public sealed class ReceiverConnectionState {
    Dictionary<string, object> current = new Dictionary<string, object>();
    object protocolSession, suspendSession;
    public byte Protocol { get; private set; }
    public bool Suspended { get; private set; }
    public ReceiverConnectionState() { Protocol = 1; }
    public void NegotiateProtocol(object session, byte value) {
        if (value > 1) throw new ArgumentException("Invalid HID protocol.");
        protocolSession = session; Protocol = value;
    }
    public void SetSuspend(object session, bool suspended) { suspendSession = session; Suspended = suspended; }
    public string[] Ids { get { return current.Keys.OrderBy(id => id).ToArray(); } }
    public bool Ready { get; private set; }
    public bool ConnectionChanged { get; private set; }
    public bool Update(IEnumerable<ReceiverSubscription> subscriptions) {
        var list = subscriptions.ToArray();
        // Windows can expose distinct session objects for each report of
        // one phone. Track the keyboard session, never the last report to
        // arrive. Replacing that session still invalidates old input tokens.
        var next = list.GroupBy(s => s.Id).ToDictionary(g => g.Key, g => {
            object previous;
            var keys = g.Where(s => s.Keyboard).ToArray();
            if (current.TryGetValue(g.Key, out previous) &&
                keys.Any(s => Object.ReferenceEquals(s.Session, previous))) return previous;
            return (keys.FirstOrDefault() ?? g.First()).Session;
        });
        bool ready = next.Count == 1 && list.Any(s => s.Keyboard);
        ConnectionChanged = current.Count != next.Count ||
            next.Any(p => !current.ContainsKey(p.Key) || !Object.ReferenceEquals(current[p.Key], p.Value));
        bool changed = Ready != ready || ConnectionChanged;
        if (ConnectionChanged) {
            var session = next.Count == 1 ? next.Values.First() : null;
            if (session == null || !Object.ReferenceEquals(protocolSession, session)) Protocol = 1;
            if (session == null || !Object.ReferenceEquals(suspendSession, session)) Suspended = false;
        }
        current = next; Ready = ready; return changed;
    }
    public static string Identity(string id) {
        var matches = Regex.Matches(id ?? "", @"(?:[0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}");
        if (matches.Count != 0) return matches[matches.Count - 1].Value.ToUpperInvariant();
        var compact = Regex.Match(id ?? "", @"(?:Dev_|BluetoothDevice_)([0-9a-f]{12})(?:[^0-9a-f]|$)", RegexOptions.IgnoreCase);
        if (compact.Success) return String.Join(":", Enumerable.Range(0, 6).Select(i => compact.Groups[1].Value.Substring(i * 2, 2))).ToUpperInvariant();
        return (id ?? "").ToUpperInvariant();
    }
}

// Owns one GATT provider's advertising lifecycle. Injected transport functions
// allow delayed Windows transitions and competing UI/timer calls to be tested.
public sealed class GattAdvertisingLifecycle : IDisposable {
    public sealed class Snapshot {
        public readonly string NativeStatus, Error;
        public readonly bool Discoverable, Changing;
        public Snapshot(string state, bool visible, bool changing, string error) {
            NativeStatus = state; Discoverable = visible && IsActive(state) && !changing;
            Changing = changing; Error = error;
        }
    }
    readonly object transition = new object();
    readonly Func<string> readStatus, readError;
    readonly Action<bool> start;
    readonly Action stop;
    readonly Func<bool, bool> updateParameters;
    readonly Action<string> log;
    readonly Func<long> clock;
    readonly Action<int> delay;
    readonly int timeout;
    volatile Snapshot current = new Snapshot("Created", false, false, "");
    bool disposed, requested;
    bool? appliedDiscoverable;
    long deadline;
    public Snapshot Current { get { return current; } }
    public static bool IsActive(string state) {
        return state == "Started" || state == "StartedWithoutAllAdvertisementData";
    }
    public GattAdvertisingLifecycle(Func<string> readStatus, Func<string> readError,
        Action<bool> start, Action stop, Action<string> log, Func<long> clock,
        Action<int> delay, int timeoutMilliseconds, Func<bool, bool> updateParameters = null) {
        this.readStatus = readStatus; this.readError = readError; this.start = start;
        this.stop = stop; this.log = log; this.clock = clock; this.delay = delay;
        timeout = timeoutMilliseconds; this.updateParameters = updateParameters;
    }
    string WaitForActive() {
        long until = clock() + timeout;
        while (true) {
            string state = readStatus();
            if (IsActive(state)) return state;
            // Some Windows stacks report a transient Aborted before Started.
            // During startup wait for the bounded confirmation window; an abort
            // after establishment is still reported by Maintain.
            if (clock() >= until) {
                if (state == "Aborted") throw new InvalidOperationException("Windows aborted Bluetooth advertising: " + readError());
                throw new TimeoutException("Windows did not confirm Bluetooth advertising started (status=" + state + ").");
            }
            delay(10);
        }
    }
    public void SetDiscoverable(bool enabled) {
        lock (transition) { Change(enabled); }
    }
    // Do not confuse native Started with visible. After expiry the same
    // provider is still Started and connectable, with discovery switched off.
    public bool OpenForReceiver(Func<bool> eligibleForRetry) {
        lock (transition) {
            if (RetryInput(eligibleForRetry)) return true;
            Change(true);
            return false;
        }
    }
    void Change(bool enabled) {
        if (disposed) throw new ObjectDisposedException("Bluetooth advertising");
        string state = current.NativeStatus, phase = "read status";
        try {
            state = readStatus();
            current = new Snapshot(state, false, true, "");
            if (!IsActive(state)) {
                if (!enabled) {
                    deadline = 0; requested = false;
                    current = new Snapshot(state, false, false, "");
                    return;
                }
                phase = "start";
                log("start requested; discoverable=True; connectable=True; native=" + state);
                // Never submit a hidden initial StartAdvertising request. Some
                // Windows drivers accept it but remain Created indefinitely.
                start(true); appliedDiscoverable = true;
                WaitForActive();
            }
            if (appliedDiscoverable != enabled) {
                phase = "update parameters";
                log("parameter update requested; discoverable=" + enabled);
                // Do not stop a working HID advertisement to change visibility.
                // Unsupported updates leave the service running and visible.
                if (updateParameters == null || !updateParameters(enabled))
                    throw new NotSupportedException("Windows cannot change advertising visibility in place. " +
                        (enabled ? "Try the saved entry on the receiver or restart the controller." :
                        "The controller remains discoverable while enabled."));
                appliedDiscoverable = enabled;
                WaitForActive();
            }
            state = readStatus();
            if (!IsActive(state)) throw new InvalidOperationException("Bluetooth advertising stopped before confirmation.");
            current = new Snapshot(state, enabled, false, "");
            requested = enabled;
            deadline = enabled ? clock() + 300000 : 0;
            log("confirmed; native=" + current.NativeStatus + "; discoverable=" + enabled);
            if (current.NativeStatus == "StartedWithoutAllAdvertisementData")
                log("WARNING Windows could not include all requested advertisement data; receiver discovery still needs verification.");
        } catch (Exception ex) {
            var cause = ex.GetBaseException();
            if (phase == "start" && cause is TimeoutException && appliedDiscoverable.HasValue) {
                // Cancel a pending request before a retry so a late completion
                // cannot publish an unbounded advertisement in the background.
                try { stop(); appliedDiscoverable = null; } catch { }
                requested = false; deadline = 0;
            }
            try { state = readStatus(); } catch { state = "Unknown"; }
            string detail = "Bluetooth advertising " + phase + " failed (native=" + state +
                ", HRESULT=0x" + cause.HResult.ToString("X8") + "): " + cause.Message;
            current = new Snapshot(state, appliedDiscoverable == true, false, detail);
            log(detail);
            throw new InvalidOperationException(detail);
        }
    }
    public void Maintain() {
        // Timers and callbacks skip a transition owned by a UI command. The
        // status is re-read under the same lock before any automatic restart.
        if (!Monitor.TryEnter(transition)) return;
        try {
            if (disposed) return;
            // A freshly registered provider may report either Created or Stopped.
            // The watchdog must not publish it before an explicit user action.
            if (current.Changing || !appliedDiscoverable.HasValue) return;
            if (deadline != 0 && clock() >= deadline) {
                deadline = 0;
                requested = false;
                string expiredState = readStatus();
                if (!IsActive(expiredState)) {
                    current = new Snapshot(expiredState, false, false, expiredState == "Aborted" ? readError() : "");
                    return;
                }
                Change(false);
                return;
            }
            string state = readStatus();
            if (state == "Stopped" && !requested) {
                appliedDiscoverable = null; deadline = 0;
                current = new Snapshot(state, false, false, "");
                log("confirmed delayed stop");
            } else if (state == "Stopped" && requested && String.IsNullOrEmpty(current.Error)) {
                long remainingDeadline = deadline;
                Change(true);
                deadline = remainingDeadline;
            } else if (state != current.NativeStatus) {
                // Preserve unrelated warnings (for example a rejected hide).
                bool recovered = !IsActive(current.NativeStatus) && IsActive(state);
                string error = state == "Aborted" ? "Windows aborted Bluetooth advertising: " + readError() :
                    recovered ? "" : current.Error;
                current = new Snapshot(state, appliedDiscoverable == true, false, error);
                log("observed; native=" + state + "; error=" + error);
            }
        } finally { Monitor.Exit(transition); }
    }
    // Return true when a retry was handled, including the case where the
    // OS declined the live update and the receiver must reconnect. This is
    // never evidence of a subscription. Do not tear down the live provider.
    public bool RetryInput(Func<bool> eligible) {
        lock (transition) {
            if (disposed || current.Changing || !current.Discoverable || !IsActive(readStatus()) ||
                deadline <= clock() || !eligible()) return false;
            long started = clock();
            string result;
            try {
                result = updateParameters != null && updateParameters(true) ?
                    "live update requested" : "live update unavailable";
            } catch (Exception ex) {
                var cause = ex.GetBaseException();
                result = "live update declined HRESULT=0x" + cause.HResult.ToString("X8") + " " + cause.Message;
            }
            // Windows may deliver Aborted/Success immediately before Started
            // on a live parameter update. Use the same bounded wait as startup.
            string state;
            try {
                state = WaitForActive();
            } catch (Exception ex) {
                try { state = readStatus(); } catch { state = "Unknown"; }
                if (!IsActive(state)) {
                    var detail = "Advertising is no longer active. Choose Make discoverable to try again.";
                    log("input retry: " + result + " native=" + state + " confirmation failed: " + ex.GetBaseException().Message);
                    current = new Snapshot(state, false, false, detail);
                    throw new InvalidOperationException(detail);
                }
            }
            log("input retry: " + result + " native=" + state + " confirmedAfterMs=" + (clock() - started) + " original expiry retained");
            current = new Snapshot(state, true, false, "");
            return true;
        }
    }
    public void Dispose() {
        lock (transition) {
            if (disposed) return;
            disposed = true; deadline = 0;
            try { if (appliedDiscoverable.HasValue || IsActive(readStatus())) stop(); }
            catch (Exception ex) { log("shutdown: " + ex.GetBaseException().Message); }
            current = new Snapshot("Stopped", false, false, "");
        }
    }
}
