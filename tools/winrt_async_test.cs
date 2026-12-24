using System;
using System.IO;
using DeviceController;
public interface TestInfo { int Status { get; } Exception ErrorCode { get; } void Cancel(); void Close(); }
public interface TestOperation { string GetResults(); }
public sealed class FakeOperation : TestInfo, TestOperation {
    public int InitialStatus=0, FinalStatus=1, Reads=0, Closed=0, Cancelled=0, Results=0;
    public Exception ErrorCode { get; set; }
    public bool NeverComplete;
    public int Status { get { return NeverComplete || Reads++ < InitialStatus ? 0 : FinalStatus; } }
    public void Cancel() { Cancelled++; }
    public void Close() { Closed++; }
    public string GetResults() { Results++; return "result"; }
}
class WinRtAsyncTest {
    static object Wait(FakeOperation op,int timeout=100) { return BluetoothKeyboard.WaitForOperation(op,typeof(TestInfo),typeof(TestOperation),timeout); }
    static void Check(bool value) { if(!value)throw new Exception("Async operation contract failed"); }
    static void Main() {
        foreach(int reads in new int[]{0,2}) { var op=new FakeOperation { InitialStatus=reads };Check((string)Wait(op)=="result");Check(op.Results==1 && op.Closed==1 && op.Cancelled==0); }
        var cancelled=new FakeOperation { FinalStatus=2 };try{Wait(cancelled);throw new Exception("Cancellation ignored");}catch(OperationCanceledException){}Check(cancelled.Results==0 && cancelled.Closed==1);
        var expected=new IOException("native failure");var failed=new FakeOperation { FinalStatus=3,ErrorCode=expected };try{Wait(failed);throw new Exception("Failure ignored");}catch(IOException ex){Check(Object.ReferenceEquals(ex,expected));}Check(failed.Closed==1 && failed.Results==0);
        var stalled=new FakeOperation { NeverComplete=true };try{Wait(stalled,10);throw new Exception("Timeout ignored");}catch(TimeoutException){}Check(stalled.Cancelled==1 && stalled.Closed==0 && stalled.Results==0);
        Console.WriteLine("WinRT async success, pending completion, cancellation, error and timeout contracts passed without the bridge assembly.");
    }
}
