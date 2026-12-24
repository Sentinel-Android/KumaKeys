using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Threading;
class AdvertisingLifecycleTest {
    sealed class Native {
        public string State="Created", Error="Success", StartedState="Started";
        public bool Visible, FailStart, StallStart, AbortStart, TransientAbort, SupportsUpdate=true, FailUpdate;
        public int Starts, HiddenStarts, Stops, Updates;
        public long Time;
        int pending; string target;
        public Action DuringDelay, DuringUpdate;
        public List<string> Logs=new List<string>();
        public GattAdvertisingLifecycle Create() {
            return new GattAdvertisingLifecycle(delegate{return State;},delegate{return Error;},Start,Stop,Logs.Add,delegate{return Time;},Delay,100,Update);
        }
        void Start(bool visible) {
            Starts++;
            if(FailStart||GattAdvertisingLifecycle.IsActive(State))throw new COMException("Unexpected time",unchecked((int)0x8000000E));
            // Regression model from the real PC: hidden Start returns normally
            // but never leaves Created. A longer timeout cannot fix that.
            if(!visible){HiddenStarts++;State="Created";return;}
            Visible=true;pending=StallStart?0:3;target=AbortStart?"Aborted":StartedState;
            if(AbortStart)Error="RadioNotAvailable";
        }
        bool Update(bool visible) {
            Updates++;
            if(DuringUpdate!=null)DuringUpdate();
            if(!SupportsUpdate)return false;
            if(FailUpdate)throw new COMException("Update rejected",unchecked((int)0x8000000E));
            Visible=visible;return true;
        }
        void Stop(){Stops++;pending=0;State="Stopped";Visible=false;}
        void Delay(int ms){Time+=ms;if(DuringDelay!=null)DuringDelay();if(pending>0){if(TransientAbort&&pending==3)State="Aborted";if(--pending==0)State=target;}}
    }
    static int checks;
    static void Check(bool ok,string detail){checks++;if(!ok)throw new Exception(detail);}
    static void Fails(Action work,string text){try{work();throw new Exception("Expected failure");}catch(InvalidOperationException ex){Check(ex.Message.Contains(text),ex.Message);}}
    static void Main(){
        var saved = new Native();
        var adv = saved.Create();
        Check(!adv.OpenForReceiver(()=>false) && saved.Starts == 1 && saved.Visible, "Connect from standby");
        saved.Time += 299990;
        Check(!adv.OpenForReceiver(()=>false) && saved.Updates == 0, "Connect renews without radio churn");
        saved.Time += 11;
        adv.Maintain();
        Check(adv.Current.Discoverable, "Saved Connect cannot expire mid-attempt");
        Check(adv.OpenForReceiver(()=>true) && saved.Updates == 1, "One live retry");
        saved.Time += 299989;
        adv.Maintain();
        Check(!adv.Current.Discoverable && saved.State == "Started" && !saved.Visible, "Retry kept original expiry");
        Check(!adv.OpenForReceiver(()=>true) && adv.Current.Discoverable && saved.Visible, "Hidden Started advertisement reopened");
        Check(saved.Starts == 1 && saved.Stops == 0 && saved.Updates == 3, "Same provider retained throughout");
        saved.Time += 300000;
        adv.Maintain();
        saved.SupportsUpdate = false;
        Fails(()=>adv.OpenForReceiver(()=>false),"saved entry");
        Check(!adv.Current.Discoverable && saved.Starts == 1 && saved.Stops == 0, "Failed update never claims visibility");
        adv.Dispose();
        foreach(var initial in new[]{"Created","Stopped"}){
            var idle=new Native{State=initial};var quiet=idle.Create();
            for(int i=0;i<10;i++){idle.Time+=60000;quiet.Maintain();}
            quiet.SetDiscoverable(false);
            Check(idle.Starts==0&&!quiet.Current.Discoverable,"Standby never broadcasts or starts hidden");
            quiet.SetDiscoverable(true);
            Check(idle.Starts==1&&quiet.Current.Discoverable,"Explicit discovery starts once");
            idle.State="Stopped";idle.Time+=300001;quiet.Maintain();quiet.Maintain();
            Check(idle.Starts==1&&!quiet.Current.Discoverable,"Expiry cannot restart a stopped provider");
        }
        // Replay a successful phone pairing and a series of receiver-side
        // disconnects without recreating the provider or renewing discovery.
        var radio=new Native();var service=radio.Create();
        var phone=new ReceiverConnectionState();
        service.SetDiscoverable(true);
        var firstOpen=radio.Time;
        for(int i=0;i<10;i++) {
            phone.Update(new[]{new ReceiverSubscription{Id="phone",Keyboard=true,Session=new object()}});
            service.Maintain();
            Check(phone.Ready&&radio.Starts==1,"Named input session on original provider");
            phone.Update(new ReceiverSubscription[0]);
            radio.Time+=6000;
            service.Maintain();
            Check(!phone.Ready&&service.Current.Discoverable&&radio.Stops==0&&radio.Updates==0,"Receiver departure leaves provider running");
        }
        radio.Time=firstOpen+300000;service.Maintain();
        Check(!service.Current.Discoverable&&radio.Stops==0&&radio.Updates==1&&radio.State=="Started","Original window closes with connectable provider retained");
        phone.Update(new[]{new ReceiverSubscription{Id="phone",Keyboard=true,Session=new object()}});
        service.Maintain();
        Check(phone.Ready&&!service.Current.Discoverable&&radio.Starts==1,"Subscribed input can resume outside pairing window");
        service.Dispose();Check(radio.Stops==1,"Explicit controller shutdown stops provider");
        // Regression: Windows kept reporting Started after StopAdvertising.
        foreach(var mode in new[]{"supported","unsupported","rejected"}) {
            var retry=new Native { SupportsUpdate=mode!="unsupported", FailUpdate=mode=="rejected" };
            var publication=retry.Create();
            Check(!publication.RetryInput(delegate{return true;})&&retry.Starts==0,"No retry in standby");
            publication.SetDiscoverable(true);
            var opened=retry.Time;retry.Time+=45000;
            Check(!publication.RetryInput(delegate{return false;})&&retry.Updates==0,"Live or busy input vetoes retry");
            Check(publication.RetryInput(delegate{return true;})&&retry.Updates==1,"Explicit retry uses in-place update");
            Check(retry.Starts==1&&retry.Stops==0&&retry.Time==opened+45000,"Retry never stops or waits for a restart");
            Check(publication.Current.Discoverable&&publication.Current.Error==""&&retry.Visible,"Working service retained");
            Check(retry.Logs.Exists(l=>l.Contains(mode=="supported"?"update requested":mode=="unsupported"?"unavailable":"0x8000000E")),"Retry outcome is logged");
            retry.SupportsUpdate=true;retry.FailUpdate=false;
            retry.Time=opened+299999;publication.Maintain();
            Check(publication.Current.Discoverable,"Retry preserves discovery window");
            retry.Time++;publication.Maintain();
            Check(!publication.Current.Discoverable,"Retry preserves original expiry");
            Check(!publication.RetryInput(delegate{return true;})&&retry.Starts==1,"Cannot make a hidden service public on retry");
        }
        var lost=new Native();var lostAd=lost.Create();lostAd.SetDiscoverable(true);
        lost.DuringUpdate=delegate{lost.State="Aborted";};
        Fails(delegate{lostAd.RetryInput(delegate{return true;});},"no longer active");
        Check(!lostAd.Current.Discoverable&&lostAd.Current.NativeStatus=="Aborted","Loss during update is visible");
        Check(lost.Time==130,"Persistent loss waits a bounded interval");
        lost.State="Started";lostAd.Maintain();
        Check(lostAd.Current.Error==""&&lostAd.Current.Discoverable,"Late recovery clears stale inactive error");
        foreach (var active in new[]{"Started","StartedWithoutAllAdvertisementData"}) {
            var live=new Native();var liveAd=live.Create();liveAd.SetDiscoverable(true);
            long original=live.Time;live.Time+=64996;
            live.DuringUpdate=delegate {live.State="Aborted";live.Error="Success";};
            long changed=live.Time;
            live.DuringDelay=delegate {
                if (live.Time-changed>=80)live.State=active;
            };
            Check(liveAd.RetryInput(()=>true),"Transient Aborted followed by Started succeeds");
            Check(liveAd.Current.Discoverable&&liveAd.Current.NativeStatus==active&&liveAd.Current.Error=="","Final live status wins");
            Check(live.Time==changed+80&&live.Starts==1&&live.Stops==0&&live.Updates==1,"Single bounded in-place update");
            live.DuringUpdate=null;live.Time=original+300000;liveAd.Maintain();
            Check(!liveAd.Current.Discoverable,"Delayed retry keeps original discovery expiry");
        }
        var delayedEvent=new Native();var nativeEvent=delayedEvent.Create();nativeEvent.SetDiscoverable(true);
        nativeEvent.RetryInput(()=>true);
        delayedEvent.State="Aborted";nativeEvent.Maintain();
        Check(!nativeEvent.Current.Discoverable,"A later native loss still reported");
        delayedEvent.State="Started";nativeEvent.Maintain();
        Check(nativeEvent.Current.Discoverable&&nativeEvent.Current.Error=="","Delayed native recovery clears obsolete warning");
        var bounded=new Native();var window=bounded.Create();window.SetDiscoverable(true);
        bounded.Time+=290000;bounded.State="Stopped";window.Maintain();bounded.Time+=10000;window.Maintain();
        Check(!window.Current.Discoverable&&bounded.Starts==2,"Unexpected restart cannot extend discovery");
        foreach(var active in new[]{"Started","StartedWithoutAllAdvertisementData"}){
            var n=new Native{StartedState=active};var a=n.Create();n.DuringDelay=a.Maintain;
            a.SetDiscoverable(true);
            Check(n.Starts==1&&n.HiddenStarts==0&&a.Current.Discoverable&&a.Current.NativeStatus==active,"Startup uses visible/connectable advertising");
            a.SetDiscoverable(true);Check(n.Starts==1&&n.Stops==0,"Make discoverable renews without restart");
            n.Time+=299999;a.Maintain();Check(a.Current.Discoverable,"Five-minute deadline retained");
            n.Time++;a.Maintain();Check(!a.Current.Discoverable&&!n.Visible&&n.Starts==1&&n.Stops==0,"Expiry updates live parameters without stopping HID");
            a.SetDiscoverable(true);Check(a.Current.Discoverable&&n.Starts==1&&n.Stops==0,"Reopen visibility without restart");
            n.State="Stopped";a.Maintain();Check(n.Starts==2&&a.Current.Discoverable,"Recover unexpected native stop");
            a.Dispose();a.Maintain();Check(n.Starts==2&&n.Stops==1,"Shutdown cannot restart");
        }
        var noApi=new Native{SupportsUpdate=false};var no=noApi.Create();no.SetDiscoverable(true);noApi.Time+=300000;
        Fails(no.Maintain,"remains discoverable");
        Check(no.Current.Discoverable&&noApi.Starts==1&&noApi.Stops==0&&noApi.Visible,"Unsupported hide preserves the working controller");
        int calls=noApi.Updates;no.Maintain();Check(noApi.Updates==calls,"No repeated failed expiry updates");
        no.SetDiscoverable(true);Check(no.Current.Discoverable&&no.Current.Error==""&&noApi.Starts==1,"Make discoverable still works without update API");
        var badUpdate=new Native();var u=badUpdate.Create();u.SetDiscoverable(true);badUpdate.FailUpdate=true;
        Fails(delegate{u.SetDiscoverable(false);},"update parameters failed");
        Check(u.Current.Discoverable&&badUpdate.Visible&&badUpdate.Stops==0,"Rejected parameter change keeps confirmed old mode");
        var transient=new Native{TransientAbort=true};var t=transient.Create();t.SetDiscoverable(true);
        Check(t.Current.Discoverable&&t.Current.NativeStatus=="Started","Transient Aborted during startup is not terminal");
        var aborted=new Native{AbortStart=true};var b=aborted.Create();Fails(delegate{b.SetDiscoverable(true);},"RadioNotAvailable");
        Check(!b.Current.Discoverable&&b.Current.NativeStatus=="Aborted","Persistent abort remains a failure");
        var stalled=new Native{StallStart=true};var s=stalled.Create();Fails(delegate{s.SetDiscoverable(true);},"did not confirm");
        Check(!s.Current.Discoverable&&s.Current.NativeStatus=="Stopped"&&s.Current.Error.Contains("status=Created"),"Never turn Created into success");
        Check(stalled.Stops==1,"Cancel a submitted start even when its state remains Created");
        stalled.StallStart=false;s.SetDiscoverable(true);Check(s.Current.Discoverable,"Retry after a timed-out start");s.Dispose();
        var failed=new Native{FailStart=true};var f=failed.Create();Fails(delegate{f.SetDiscoverable(true);},"0x8000000E");
        Check(!f.Current.Discoverable,"Native start exception is not success");
        failed.FailStart=false;f.SetDiscoverable(true);failed.State="Aborted";failed.Error="RadioNotAvailable";f.Maintain();
        Check(!f.Current.Discoverable&&f.Current.Error.Contains("RadioNotAvailable"),"Abort after establishment is reported immediately");
        var unreadable=new GattAdvertisingLifecycle(delegate{throw new COMException("Status unavailable");},delegate{return "Success";},delegate(bool v){},delegate{},delegate(string l){},delegate{return 0L;},delegate(int ms){},100);
        Fails(delegate{unreadable.SetDiscoverable(true);},"read status failed");
        // A timer must not issue a start/update while a UI parameter update owns
        // the provider. Input/GATT handles are never replaced by visibility work.
        var race=new Native();var r=race.Create();r.SetDiscoverable(true);
        var entered=new ManualResetEvent(false);var release=new ManualResetEvent(false);
        race.DuringUpdate=delegate{entered.Set();if(!release.WaitOne(2000))throw new Exception("Barrier timeout");};
        Exception error=null;var ui=new Thread(delegate(){try{r.SetDiscoverable(false);}catch(Exception ex){error=ex;}});
        ui.Start();Check(entered.WaitOne(2000),"UI reached native update");r.Maintain();release.Set();
        Check(ui.Join(2000)&&error==null,"Watchdog skips concurrent visibility update");
        Check(race.Starts==1&&race.Stops==0&&race.Updates==1&&!r.Current.Discoverable,"One update and no stop/start race");
        Console.WriteLine("Advertising lifecycle: "+checks+" checks passed (Created startup regression, live visibility, unsupported updates, aborts, failures, expiry and concurrency).");
    }
}
