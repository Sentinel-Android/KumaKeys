using System;
using System.Linq;
class KeyboardReportsTest {
    static void Equal(byte[] actual, params byte[] expected) { if (!actual.SequenceEqual(expected)) throw new Exception("Keyboard merge contract failed: " + BitConverter.ToString(actual)); }
    static void Main() {
        var held = new byte[] { 1,0,4,0,0,0,0,0 };
        Equal(KeyboardReports.Merge(held,6,2),3,0,4,6,0,0,0,0);
        Equal(KeyboardReports.Merge(held,0,0),1,0,4,0,0,0,0,0);
        Equal(KeyboardReports.Merge(new byte[8],6,2),2,0,6,0,0,0,0,0);
        Equal(KeyboardReports.Merge(held,4,0),1,0,4,0,0,0,0,0);
        Equal(KeyboardReports.Merge(new byte[]{0,0,4,5,6,7,8,9},10,0),0,0,1,1,1,1,1,1);
        Equal(KeyboardReports.Merge(new byte[]{8,0,1,1,1,1,1,1},0,0),8,0,1,1,1,1,1,1);
        Equal(KeyboardReports.Merge(new byte[8],69,0),0,0,69,0,0,0,0,0);
        foreach(var value in new byte[][] { new byte[7], new byte[]{0,1,0,0,0,0,0,0}, new byte[]{0,0,1,0,0,0,0,0}, new byte[]{0,0,224,0,0,0,0,0} }) {
            bool rejected=false;try { KeyboardReports.Validate(value); } catch(ArgumentException) {rejected=true;}
            if(!rejected)throw new Exception("Invalid held report accepted");
        }
        var usages = new int[] { 0xE2,0xEA,0xE9,0xB6,0xCD,0xB5,0x224,0x221,0x223,0x192,0x19E,0x1A2,0x18A,0x70,0x6F };
        for(int bit=0;bit<usages.Length;bit++) {
            var packet = DeviceController.BluetoothKeyboard.ConsumerPacket(1 << bit);
            if(packet.Length!=20 || (packet[0] | (packet[1]<<8))!=usages[bit] || packet.Skip(2).Any(b=>b!=0)) throw new Exception("Consumer usage encoding failed");
        }
        var both = DeviceController.BluetoothKeyboard.ConsumerPacket(20);
        if(both[0]!=0xE9 || both[1]!=0 || both[2]!=0xCD || both[3]!=0 || both.Skip(4).Any(b=>b!=0)) throw new Exception("Simultaneous media encoding failed");
        if(DeviceController.BluetoothKeyboard.ConsumerPacket(0).Any(b=>b!=0)) throw new Exception("Consumer release failed");
        var bright = DeviceController.BluetoothKeyboard.ConsumerPacket(24580);
        if(bright[0]!=0xE9 || bright[2]!=0x70 || bright[4]!=0x6F || bright.Skip(6).Any(b=>b!=0)) throw new Exception("Brightness high-bit encoding corrupted existing media keys");
        foreach(int mask in new int[] {-1,32768,32767}) {
            bool rejected=false;try { DeviceController.BluetoothKeyboard.ConsumerPacket(mask); }catch(ArgumentException){rejected=true;}
            if(!rejected)throw new Exception("Invalid consumer mask accepted");
        }
        Console.WriteLine("Windows helper C# 5 compiled; 11 keyboard merge/validation checks and all consumer usage/neutral checks passed.");
    }
}
