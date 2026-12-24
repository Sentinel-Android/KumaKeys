#pragma once
#include <map>
#include <sstream>
#include <stdexcept>
#include <string>
#include <vector>
namespace peer_protocol {
// The saved value can only name one canonical Bluetooth address.
inline bool ValidAddress(const std::string& key) {
  if(key.size()!=17)return false;
  for(size_t i=0;i<key.size();i++){
    const char c=key[i];
    if(i%3==2 ? c!=':' : !((c>='0' && c<='9') || (c>='A' && c<='F')))return false;
  }
  return true;
}
struct Peer { std::string id, name, address; bool connected, classicOnly, linked; };
inline std::string Unhex(const std::string& text) {
  if(text.size()%2)throw std::runtime_error("Invalid peer text.");
  auto digit=[](char c)->int {if(c>='0'&&c<='9')return c-'0';if(c>='A'&&c<='F')return c-'A'+10;if(c>='a'&&c<='f')return c-'a'+10;throw std::runtime_error("Invalid peer encoding.");};
  std::string value;
  for(size_t i=0;i<text.size();i+=2)value+=static_cast<char>((digit(text[i])<<4)|digit(text[i+1]));
  return value;
}
inline std::vector<Peer> Parse(const std::string& text) {
  std::istringstream rows(text); std::string row;
  std::map<std::string,Peer> unique;
  while(std::getline(rows,row,';')) {
    std::istringstream stream(row); std::vector<std::string> fields;std::string field;
    while(std::getline(stream,field,','))fields.push_back(field);
    if(fields.size()!=4 || (fields[3]!="0"&&fields[3]!="1"&&fields[3]!="C"&&fields[3]!="L"))throw std::runtime_error("Invalid peer row.");
    Peer peer{Unhex(fields[0]),Unhex(fields[1]),Unhex(fields[2]),fields[3]=="1",fields[3]=="C",fields[3]=="L"};
    if(peer.id.empty())throw std::runtime_error("Missing peer identity.");
    unique[peer.id]=peer;
  }
  std::vector<Peer> out;for(const auto& item:unique)out.push_back(item.second);return out;
}
}
