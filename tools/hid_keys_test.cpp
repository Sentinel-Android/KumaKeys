#include "../windows/runner/hid_keys.h"
#include <cassert>
int main() {
  for (int c=32;c<=126;c++) assert(HidFromChar(static_cast<unsigned char>(c)));
  assert(HidFromChar('A')->usage==4 && HidFromChar('A')->modifier==2);
  assert(HidFromChar('a')->modifier==0);
  assert(HidFromChar('0')->usage==39);
  assert(HidFromChar('!')->usage==30 && HidFromChar('!')->modifier==2);
  assert(HidFromChar('"')->usage==52 && HidFromChar('"')->modifier==2);
  assert(HidFromChar('\n')->usage==40);
  assert(!HidFromChar(0) && !HidFromChar(127) && !HidFromChar(255));
}
