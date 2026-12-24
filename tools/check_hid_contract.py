"""Parse and compare the real Android/Windows HID descriptors, without a radio."""
from pathlib import Path
import collections,re
root=Path(__file__).resolve().parents[1]
def values(text):return bytes(int(n,16) for n in re.findall(r'0x([0-9A-Fa-f]+)',text))
android=root/'android/app/src/main/kotlin/dev/aditusan/devicecontroller'
gamepad=values((android/'GamepadHid.kt').read_text().split('intArrayOf(',1)[1].split(').map',1)[0])
keyboard=values((android/'HidKeys.kt').read_text().split('intArrayOf(',1)[1].split(').map',1)[0])
consumer=values((android/'ConsumerHid.kt').read_text().split('val descriptor = intArrayOf(',1)[1].split(').map',1)[0])
windows=(root/'windows/runner/BluetoothKeyboard.cs').read_text()
assert consumer==values(windows.split('ConsumerMap = {',1)[1].split('};',1)[0])
assert gamepad==values(windows.split('GamepadMap = {',1)[1].split('};',1)[0])
assert keyboard==values(windows.split('var map = new byte[] {',1)[1].split('};',1)[0])
def parse(data):
    state={};report=0;size=0;count=0;bits=collections.Counter();fields=[];pos=0
    while pos<len(data):
        prefix=data[pos];pos+=1
        length=[0,1,2,4][prefix&3];kind=(prefix>>2)&3;tag=prefix>>4
        raw=data[pos:pos+length];assert len(raw)==length;pos+=length
        value=int.from_bytes(raw,'little')
        if kind==1:
            if tag==7:size=value
            elif tag==8:report=value
            elif tag==9:count=value
            state[tag]=value
        elif kind==0 and tag in (8,9,11):
            bits[report,tag]+=size*count
            fields.append((report,tag,size,count,value,dict(state)))
    return bits,fields
bits,fields=parse(keyboard+gamepad+consumer)
assert bits[1,8]==64 and bits[1,9]==8 and bits[2,8]==104 and bits[3,8]==160,bits
hat=[f for f in fields if f[:4]==(2,8,4,1) and f[4]&0x40]
assert len(hat)==1 and hat[0][5][2]==7
axes=[f for f in fields if f[:4]==(2,8,16,4)]
assert len(axes)==1 and axes[0][5][1]==0x8001 and axes[0][5][2]==32767
assert any(f[:4]==(2,8,8,2) and f[5][2]==255 for f in fields)
print('HID contract passed: identical descriptors; 8-byte keyboard, 13-byte gamepad, neutral hat, signed axes, independent triggers; ten 16-bit Consumer usage slots on report 3.')

# Validate the independent UI/native mapping and real array field semantics.
dart=(root/'lib/keyboard_model.dart').read_text()
ui=[int(n,16) for n in re.findall(r'0x([0-9a-f]+)',dart.split('const consumerUsages = [',1)[1].split('];',1)[0])]
kotlin=[int(n,16) for n in re.findall(r'0x([0-9A-Fa-f]+)',(android/'ConsumerHid.kt').read_text().split('val usages = intArrayOf(',1)[1].split(')',1)[0])]
cs=[int(n,16) for n in re.findall(r'0x([0-9A-Fa-f]+)',windows.split('ConsumerUsages = {',1)[1].split('};',1)[0])]
assert ui==kotlin==cs==[0xe2,0xea,0xe9,0xb6,0xcd,0xb5,0x224,0x221,0x223,0x192,0x19e,0x1a2,0x18a,0x70,0x6f]
assert any(f[:5]==(3,8,16,10,0) and f[5][1]==0 and f[5][2]==1023 for f in fields)
print('Consumer usage arrays carry standard commands, with matching Android/Windows/UI ownership maps.')
