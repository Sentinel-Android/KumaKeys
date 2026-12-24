using System;
using System.Linq;
class ReceiverConnectionTest {
    static void Check(bool ok, string detail) { if (!ok) throw new Exception(detail); }
    static ReceiverSubscription Sub(object session, string id, bool keyboard = true) {
        return new ReceiverSubscription { Session = session, Id = id, Keyboard = keyboard };
    }
    static void Main() {
        var queue = new RefreshRequests();
        Check(queue.Request(), "First event must schedule a worker");
        for(int i=0;i<20;i++) Check(!queue.Request(),"Burst must not run simultaneous workers");
        Check(queue.More() && !queue.More(), "Refresh once after in-flight events");
        Check(queue.Request() && !queue.More(), "Idle queue must rearm");

        // Simulate a successful phone joining keyboard, gamepad, media and
        // boot in quick succession with distinct per-report session objects.
        var burst = new ReceiverConnectionState();
        var key = Sub(new object(),"saved");
        var pad = Sub(new object(),"saved",false);
        var media = Sub(new object(),"saved",false);
        var boot = Sub(new object(),"saved");
        Check(burst.Update(new[]{key}) && burst.Ready,"Keyboard arms once");
        burst.NegotiateProtocol(key.Session,0);
        burst.SetSuspend(key.Session,true);
        Check(!burst.Update(new[]{key,pad}),"Gamepad must not invalidate active input");
        Check(!burst.Update(new[]{key,pad,media}),"Media must not invalidate active input");
        Check(!burst.Update(new[]{key,boot,pad,media}),"Boot must not invalidate active input");
        Check(!burst.Update(new[]{boot,key,media}) && burst.Protocol==0 && burst.Suspended,"Reordering keeps negotiated state");
        Check(burst.Update(new[]{Sub(new object(),"saved"),media}) && burst.Protocol==1 && !burst.Suspended,"A surviving media report must not mask keyboard replacement");
        Check(burst.Update(new[]{media}) && !burst.Ready,"Keyboard loss immediately disarms");
        Check(burst.Update(new ReceiverSubscription[0]) && burst.Ids.Length==0,"Disconnect clears all reports");
        Console.WriteLine("Subscription burst, report reordering, keyboard replacement and refresh queue passed.");
        var state = new ReceiverConnectionState();
        var first = new object(); var second = new object();
        var phone = "AA:BB:CC:DD:EE:FF";
        Check(!state.Update(new ReceiverSubscription[0]) && !state.Ready, "Initially disconnected");
        Check(state.Update(new[] { Sub(first, phone, false) }) && !state.Ready, "Media-only is not keyboard-ready");
        Check(state.Update(new[] { Sub(first, phone), Sub(first, phone, false) }) && state.Ready && !state.ConnectionChanged, "Keyboard subscription arms existing link");
        Check(!state.Update(new[] { Sub(first, phone), Sub(first, phone), Sub(first, phone, false) }) && state.Ids.Length == 1, "Composite reports are one receiver");
        state.NegotiateProtocol(first, 0); state.SetSuspend(first, true);
        Check(!state.Update(new[] { Sub(first, phone) }) && state.Protocol == 0 && state.Suspended, "Same connection preserves negotiated protocol and suspend");
        Check(state.Update(new ReceiverSubscription[0]) && !state.Ready && state.ConnectionChanged, "Disconnect disarms input");
        Check(state.Protocol == 1 && !state.Suspended, "Disconnect clears old boot protocol and Suspend");
        Check(state.Update(new[] { Sub(second, phone) }) && state.Ready && state.ConnectionChanged, "Reconnection to same phone is fresh session");
        Check(!state.Update(new[] { Sub(second, phone) }) && state.Ready, "Old close notification with current snapshot cannot clear new session");
        Check(state.Update(new[] { Sub(first, phone) }) && state.ConnectionChanged, "Replacement session invalidates old input tokens even with same address");
        Check(state.Update(new[] { Sub(first, phone), Sub(second, "11:22:33:44:55:66") }) && !state.Ready, "Two receivers block live input");
        Check(state.Update(new[] { Sub(second, phone) }) && state.Ready, "One receiver becomes ready again");
        for (int i=0;i<20;i++) {
            state.NegotiateProtocol(second, 0); state.SetSuspend(second, true);
            state.Update(new ReceiverSubscription[0]);
            Check(state.Update(new[] { Sub(new object(), phone) }) && state.Ready, "Repeated reconnect failed");
            Check(state.Protocol == 1 && !state.Suspended, "Reconnection inherited old connection state");
        }
        var negotiated = new ReceiverConnectionState();
        negotiated.NegotiateProtocol(second, 0);
        negotiated.Update(new[] { Sub(second, phone) });
        Check(negotiated.Protocol == 0, "Protocol negotiated before subscription must be preserved");
        var le = ReceiverConnectionState.Identity("BluetoothLE#BluetoothLE00:11:22:33:44:55-aa:bb:cc:dd:ee:ff");
        var classic = ReceiverConnectionState.Identity("Bluetooth#Bluetooth00:11:22:33:44:55-AA:BB:CC:DD:EE:FF");
        Check(le == phone && classic == phone, "Classic/LE enumeration deduplicates remote, not local adapter");
        Check(ReceiverConnectionState.Identity(@"\\?\BTHENUM#Dev_AABBCCDDEEFF#7&000") == phone, "Classic device-interface identity joins LE receiver");
        Check(ReceiverConnectionState.Identity("endpoint-without-address") == "ENDPOINT-WITHOUT-ADDRESS", "Unknown identities remain distinct");
        var group=Guid.NewGuid();var other="11:22:33:44:55:66";
        var items=new[]{
            new ReceiverPeer{Id=phone,LeId="le-1",Name="Keyboard Device",Paired=true,Container=group},
            new ReceiverPeer{Id="classic-alias",Name="Galaxy",Paired=true,Container=group},
            new ReceiverPeer{Id=other,Name="Galaxy",LeId="le-2",Paired=true},
            new ReceiverPeer{Id="normal",Name="OnePlus",Paired=true}
        };
        Check(ReceiverPeer.SavedEndpoint(items,phone)==items[0],"Resume exact paired receiver");
        Check(ReceiverPeer.SavedEndpoint(items, "Galaxy")==null,"No name match");
        Check(ReceiverPeer.SavedEndpoint(new[]{items[2]},phone)==null,"No fallback to other paired phone");
        Check(ReceiverPeer.SavedEndpoint(new[]{new ReceiverPeer{Id=phone,Paired=true}},phone)==null,"No Classic resume");
        Check(ReceiverPeer.SavedEndpoint(new[]{new ReceiverPeer{Id=phone,LeId="stale"}},phone)==null,"No unpaired resume");
        var rows=ReceiverPeer.Group(items,new string[0]);
        Check(rows.Count==3 && rows[phone].Name=="Galaxy" && rows[phone].LeId=="le-1","Resolve generic LE label through matching container");
        Check(rows[other].Name=="Galaxy" && rows[other].LeId=="le-2","Names do not merge two devices");
        Check(rows["normal"].LeId==null,"Classic only is not a saved BLE receiver");
        var same=ReceiverPeer.Group(new[]{items[0],new ReceiverPeer{Id=phone,Name="Samsung",Paired=true}},new[]{phone});
        Check(same.Count==1 && same[phone].Name=="Samsung","Address grouping with no common container");
        var resolved=ReceiverPeer.Group(new[]{items[0],new ReceiverPeer{Id=phone,Name="OnePlus 7",LeId="session",Paired=false}},new[]{phone});
        Check(resolved.Count==1 && resolved[phone].Name=="OnePlus 7" && resolved[phone].Paired,"Exact active session resolves a generic label without changing the bond");
        var pick=new ReceiverSelection();pick.Select(phone,50);
        var selectedState=new ReceiverConnectionState();
        selectedState.Update(new[]{Sub(first,other)});
        Check(!pick.Resolve(selectedState,51)&&!pick.Accepts(selectedState.Ids),"Wrong receiver never accepted");
        Check(pick.Resolve(selectedState,30050)&&pick.TimedOut&&!pick.Accepts(selectedState.Ids),"Timeout cannot arm the wrong receiver");
        selectedState.Update(new[]{Sub(second,phone,false)});
        Check(!pick.Resolve(selectedState,31000),"Media alone cannot confirm selected receiver");
        selectedState.Update(new[]{Sub(second,phone)});
        Check(pick.Resolve(selectedState,32000)&&!pick.TimedOut&&pick.Target==null,"Late selected HID subscription succeeds");
        Console.WriteLine("Classic/LE grouping, matching labels, selection, timeout isolation and late HID subscription passed.");
        Console.WriteLine("Receiver identity, readiness, multi-report subscriptions, stale close, input isolation, protocol/suspend ownership and 20 reconnect cycles passed.");
    }
}
