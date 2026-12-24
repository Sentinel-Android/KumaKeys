#include "../windows/runner/peer_protocol.h"
#include <cassert>
#include <iostream>
int main() {
  using peer_protocol::Parse;
  assert(peer_protocol::ValidAddress("AA:BB:CC:DD:EE:FF"));
  for(const auto& key:{"","00:11","aa:bb:cc:dd:ee:ff","AA BB:CC:DD:EE:FF","AA:BB:CC:DD:EE:FF -x","ZZ:00:11:22:33:44"})
    assert(!peer_protocol::ValidAddress(key));
  assert(Parse("").empty());
  auto peers=Parse("6161,4f6e65506c75732037,41413a4242,1;6262,50686f6e657c3b2ce697a5,42423a4343,0");
  assert(peers.size()==2 && peers[0].name=="OnePlus 7" && peers[0].connected);
  assert(peers[1].name=="Phone|;,日" && !peers[1].connected);
  auto classic=Parse("6161,41,42,C").front();
  assert(classic.classicOnly && !classic.connected && !peers[0].classicOnly && !peers[1].classicOnly);
  auto linked=Parse("6161,41,42,L").front();
  assert(linked.linked && !linked.connected && !linked.classicOnly && !classic.linked);
  assert(Parse("6161,41,42,0;6161,43,42,1").size()==1);
  for(auto value:{"61,41,42,2","GG,41,42,1","61,4,42,0","61,41","",}) {
    if(std::string(value).empty())continue;
    bool rejected=false;try{Parse(value);}catch(const std::exception&){rejected=true;}assert(rejected);
  }
  std::cout<<"Peer wire format: UTF-8, separators, duplicates, empty list and malformed input passed.\n";
}
