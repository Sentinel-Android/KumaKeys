using System;
using System.Linq;
using System.Collections.Generic;
class HidLinkTest {
    static int tests;
    static void Check(bool ok, string label) { tests++; if (!ok) throw new Exception(label); }
    static ReceiverPeer Peer(string id, bool le, bool link, Guid group) {
        return new ReceiverPeer {Id=id, Name=id, Paired=true, LeId=le?id:null, Linked=link, Container=group};
    }
    static void Main() {
        var phone=Guid.NewGuid();
        var mouse=Peer("mouse",true,true,Guid.NewGuid());
        var le=Peer("phone",true,true,phone);
        var classic=Peer("classic",false,false,phone);
        var timeline=new PairingTimeline();
        Check(timeline.Origin(null)=="none"&&timeline.Origin("phone")=="unobserved","Unknown pairing");
        Check(timeline.Observe(new[]{mouse,classic}).Count==0&&timeline.Origin("mouse")=="initialList","Initial list baseline");
        Check(timeline.Origin("classic")=="unobserved","Classic pairing cannot substitute for LE");
        Check(timeline.Observe(new[]{mouse,le,classic}).Count==1&&timeline.Origin("phone")=="firstSeenLater","New LE row after startup");
        Check(timeline.Observe(new[]{mouse,le}).Count==0,"Stable endpoint list");
        Check(timeline.Observe(new[]{le}).Count==1&&timeline.Origin("mouse")=="unobserved","Removed endpoints leave list");
        Check(timeline.Observe(new[]{mouse,le}).Count==1&&timeline.Origin("mouse")=="firstSeenLater","Pairing reappeared after startup");
        var monitor=new HidLinkMonitor();
        // Reproduce the reported timeline with synthetic endpoint identifiers.
        monitor.Observe(new[]{mouse},false,0);
        var pair=ReceiverPeer.Group(new[]{mouse,le,classic},new string[0]);
        Check(pair.Count==2 && pair["phone"].Linked==true,"Use the BLE link, independent of Classic");
        monitor.Observe(pair.Values,true,15000);
        Check(!monitor.Stalled("phone",15000),"Allow time to subscribe");
        classic.Linked=true;
        monitor.Observe(ReceiverPeer.Group(new[]{mouse,le,classic},new string[0]).Values,true,20000);
        classic.Linked=false;
        monitor.Observe(ReceiverPeer.Group(new[]{mouse,le,classic},new string[0]).Values,true,25000);
        Check(!monitor.Stalled("mouse",60000),"Pre-existing mouse is not a stalled receiver");
        Check(monitor.Stalled("phone",60000),"Classic drop cannot erase LE stall");
        monitor.Select(pair["phone"],60500);
        Check(monitor.Stalled("phone",60500),"Selection retains link age");
        Check(monitor.CanRetry("phone",60500),"Stalled link eligible");
        monitor.RecordRetry("phone");
        Check(monitor.Retried("phone")&&!monitor.CanRetry("phone",60501)&&!monitor.AnyStalled(60501),"Guide receiver after one retry");
        le.Linked=false; classic.Linked=true;
        pair=ReceiverPeer.Group(new[]{mouse,le,classic},new string[0]);
        Check(pair["phone"].Linked==false,"Classic audio cannot mark BLE linked");
        monitor.Observe(pair.Values,true,61000);
        Check(!monitor.AnyStalled(71000),"Lost LE link clears stall");
        le.Linked=true;
        monitor.Observe(new[]{mouse,le},true,75000);
        Check(!monitor.Stalled("phone",84999) && monitor.Stalled("phone",85000),"New connection restarts grace period");
        monitor.Observe(new[]{mouse,le},false,87000);
        Check(!monitor.AnyStalled(98000),"Paused discovery clears candidates");
        Check(!monitor.Retried("phone"),"Dropping link resets retry");
        var selection = new ReceiverSelection();
        var idle = new ReceiverConnectionState();
        selection.Prepare("phone");
        Check(!selection.Accepts(new[]{"other"}) && !selection.ObserveLink(true,50000), "Gate immediately while preparing");
        Check(!selection.Resolve(idle,50000) && !selection.TimedOut, "No timeout during slow service startup");
        selection.BeginWait(50000);
        Check(!selection.Resolve(idle,79999) && selection.Resolve(idle,80000), "Full wait begins after advertising");
        selection.Prepare("phone");
        selection.PublicationFailed();
        Check(selection.TimedOut && !selection.Accepts(new[]{"other"}), "Failed publication retains receiver gate");
        selection.Prepare("phone");
        var early = new ReceiverConnectionState();
        early.Update(new[]{new ReceiverSubscription{Id="phone",Keyboard=true,Session=new object()}});
        Check(selection.Resolve(early,1000),"Early matching subscription resolves during preparation");
        selection.BeginWait(2000);
        Check(selection.Target==null && !selection.TimedOut,"Late completion cannot resurrect a resolved attempt");
        selection.Select("phone",0);
        Check(!selection.ObserveLink(false,15000),"Classic or unrelated links never grant extra time");
        Check(selection.ObserveLink(true,25217)&&selection.LinkDelay==25217,"Delayed first selected LE observation");
        Check(!selection.Resolve(idle,30060)&&!selection.TimedOut,"Old timeout no longer fires after 4.843 seconds");
        Check(!selection.ObserveLink(true,44200)&&!selection.ObserveLink(false,45000)&&!selection.ObserveLink(true,50000),"No extension for polling or flapping");
        Check(!selection.Resolve(idle,55216)&&selection.Resolve(idle,55217)&&selection.TimedOut,"Second phase lasts exactly 30 seconds");
        Check(!selection.ObserveLink(true,55220)&&!selection.Accepts(new[]{"other"}),"Timeout retains address gate");
        selection.Select("phone",60000);
        Check(!selection.ObserveLink(false,89999)&&selection.Resolve(idle,90000),"No LE still times out at 30 seconds");
        Check(!selection.ObserveLink(true,90001),"Expired attempt does not restart on sighting");
        selection.Select("phone",100000);
        Check(selection.ObserveLink(true,100000)&&selection.Resolve(idle,130000),"Immediate link has a bounded wait");
        var map=Enumerable.Range(0,341).Select(n=>(byte)n).ToArray();
        foreach(int size in new[]{22,63,184,512}) {
            var copy=new List<byte>();
            while(copy.Count<map.Length)copy.AddRange(HidLinkMonitor.ReadChunk(map,(uint)copy.Count,(uint)size));
            Check(copy.SequenceEqual(map),"Chunk reconstruction failed");
        }
        Check(HidLinkMonitor.ReadChunk(map,341,22).Length==0,"Read at end");
        Check(HidLinkMonitor.ReadChunk(map,5,0).SequenceEqual(map.Skip(5)),"Unspecified capacity");
        bool rejected=false;
        try { HidLinkMonitor.ReadChunk(map,UInt32.MaxValue,22); } catch(ArgumentOutOfRangeException) { rejected=true; }
        Check(rejected,"Invalid offset");
        Console.WriteLine("HID link timeline and report-map reads: "+tests+" checks passed.");
    }
}
