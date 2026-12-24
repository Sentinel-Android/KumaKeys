#include "controller_bridge.h"
#include <shellapi.h>
#include <shlobj.h>
#include <chrono>
#include <filesystem>
#include <fstream>
#include <sstream>
#include <stdexcept>

namespace {
using Value = flutter::EncodableValue;
using Map = flutter::EncodableMap;
std::map<std::string,std::string> Fields(const std::string& line) {
  std::map<std::string,std::string> out;
  std::istringstream stream(line); std::string part;
  while (std::getline(stream,part,'|')) {
    const auto pos = part.find('=');
    if (pos != std::string::npos) out[part.substr(0,pos)] = part.substr(pos+1);
  }
  return out;
}
const Value* Arg(const Map* args,const std::string& key) {
  if (!args) return nullptr;
  const auto it=args->find(Value(key)); return it==args->end() ? nullptr : &it->second;
}
int Number(const Map* args,const std::string& key) {
  const auto v=Arg(args,key); if (!v) return 0;
  if (auto i=std::get_if<int32_t>(v)) return *i;
  if (auto i=std::get_if<int64_t>(v)) { if (*i < 0 || *i > 4096) throw std::runtime_error("Invalid input length."); return static_cast<int>(*i); }
  throw std::runtime_error("Invalid numeric argument.");
}
std::string Text(const Map* args,const std::string& key) {
  const auto v=Arg(args,key); if (!v) return {};
  if (auto text=std::get_if<std::string>(v)) return *text;
  throw std::runtime_error("Invalid text argument.");
}
}
ControllerBridge::ControllerBridge(HWND window):window_(window) {
  wchar_t path[32768]; GetModuleFileNameW(nullptr,path,32768);
  directory_=std::filesystem::path(path).parent_path().wstring();
  wchar_t local[MAX_PATH];
  if (SUCCEEDED(SHGetFolderPathW(nullptr,CSIDL_LOCAL_APPDATA,nullptr,0,local))) {
    auto folder=std::filesystem::path(local)/L"DeviceController";
    std::filesystem::create_directories(folder); log_path_=(folder/L"controller-diagnostics.txt").wstring();
  }
  wchar_t name[MAX_COMPUTERNAME_LENGTH+1]; DWORD size=MAX_COMPUTERNAME_LENGTH+1;
  GetComputerNameW(name,&size);
  state_={{"status","idle"},{"message","Enable the keyboard to begin."},{"deviceName",std::string(name,name+size)},{"sentCount","0"},{"session","0"}};
  if(!log_path_.empty()) {
    std::ifstream file(std::filesystem::path(log_path_).parent_path()/L"last-receiver.txt",std::ios::binary);
    char bytes[18];
    file.read(bytes,sizeof(bytes));
    const std::string key(bytes,static_cast<size_t>(file.gcount()));
    if(peer_protocol::ValidAddress(key))state_["lastReceiverAddress"]=key;
  }
  Log("KumaKeys 0.2.47+49 · Windows connectivity preview");
}
ControllerBridge::~ControllerBridge() { Stop(); }
void ControllerBridge::Log(const std::string& line) {
  std::lock_guard<std::mutex> lock(mutex_);
  logs_.push_back(line); while(logs_.size()>800) logs_.pop_front();
  if (!log_path_.empty()) {
    std::ofstream file(std::filesystem::path(log_path_),std::ios::binary|std::ios::trunc);
    file<<"KumaKeys 0.2.47+49\n";
    for (const auto& field:state_) file<<field.first<<"="<<field.second<<"\n";
    for (const auto& log:logs_) file<<log<<"\n";
  }
}
std::string ControllerBridge::Diagnostics() {
  std::lock_guard<std::mutex> lock(mutex_);
  std::string text="KumaKeys 0.2.47+49\n";
  for(const auto& p:state_)text+=p.first+"="+p.second+"\n";
  for(const auto& l:logs_)text+=l+"\n";
  return text;
}
void ControllerBridge::Write(const std::string& line) {
  DWORD count=0;
  const auto data=line+"\n";
  if (!input_ || !WriteFile(input_,data.data(),static_cast<DWORD>(data.size()),&count,nullptr) || count!=data.size())
    throw std::runtime_error("The Bluetooth helper is unavailable. Stop and enable the keyboard again.");
}
void ControllerBridge::Start(bool hardwareOnly, int request, bool reconnect) {
  std::string resume;
  if(reconnect) {
    std::lock_guard<std::mutex> lock(mutex_);
    resume=state_["lastReceiverAddress"];
    if(!peer_protocol::ValidAddress(resume))throw std::runtime_error("Enable the controller and choose a paired receiver.");
  }
  Stop(); stopping_=false; hardware_only_=hardwareOnly;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    state_["status"]=hardwareOnly?"idle":"starting"; state_["message"]=hardwareOnly?"Checking PC Bluetooth hardware…":"Checking Bluetooth LE peripheral support…";
    state_["sentCount"]="0";
    state_["peerName"]="";state_["discoverable"]="0";state_["targetAddress"]="";state_["inputRetryAddress"]="";
    state_["advertisementStatus"]="Stopped";state_["advertisementError"]="";
    state_["notifiedReports"]="0";state_["confirmedReceiver"]="";state_["subscriptionSummary"]="";state_["peerListMessage"]="Loading paired Bluetooth devices…";
    state_["hidReads"]="0";state_["hidWrites"]="0";state_["hidInfoReads"]="n/a";state_["reportMapReads"]="n/a";state_["hidMetadata"]="inactive";state_["hidReadCallbacks"]="0";state_["hidWriteCallbacks"]="0";state_["subscriptionEvents"]="0";
    peers_.clear();
  }
  SECURITY_ATTRIBUTES security{sizeof(SECURITY_ATTRIBUTES),nullptr,TRUE};
  HANDLE childIn=nullptr, childOut=nullptr, parentOut=nullptr;
  if (!CreatePipe(&childIn,&input_,&security,65536) || !CreatePipe(&parentOut,&childOut,&security,65536)) {
    if(childIn)CloseHandle(childIn); if(childOut)CloseHandle(childOut); if(parentOut)CloseHandle(parentOut);
    if(input_)CloseHandle(input_);input_=nullptr; throw std::runtime_error("Could not create the Bluetooth helper pipes.");
  }
  SetHandleInformation(input_,HANDLE_FLAG_INHERIT,0); SetHandleInformation(parentOut,HANDLE_FLAG_INHERIT,0);
  wchar_t system[MAX_PATH];GetSystemDirectoryW(system,MAX_PATH);
  const auto exe=std::wstring(system)+L"\\WindowsPowerShell\\v1.0\\powershell.exe";
  auto command=L"\""+exe+L"\" -NoLogo -NoProfile -NonInteractive -Mta -ExecutionPolicy Bypass -File \""+directory_+L"\\bluetooth_keyboard.ps1\" -ParentProcessId "+std::to_wstring(GetCurrentProcessId());
  if(!resume.empty()) command+=L" -ResumeAddress "+std::wstring(resume.begin(),resume.end());
  if(hardwareOnly) command+=L" -HardwareOnly -RequestId "+std::to_wstring(request);
  STARTUPINFOW startup{};startup.cb=sizeof(startup);startup.dwFlags=STARTF_USESTDHANDLES;
  startup.hStdInput=childIn;startup.hStdOutput=childOut;startup.hStdError=childOut;
  PROCESS_INFORMATION process{};
  bool ok=CreateProcessW(exe.c_str(),command.data(),nullptr,nullptr,TRUE,CREATE_NO_WINDOW|CREATE_SUSPENDED,nullptr,directory_.c_str(),&startup,&process);
  CloseHandle(childIn);CloseHandle(childOut);
  if(!ok) {CloseHandle(parentOut);CloseHandle(input_);input_=nullptr;throw std::runtime_error("Windows PowerShell could not start the Bluetooth helper.");}
  process_=process.hProcess;
  job_=CreateJobObjectW(nullptr,nullptr);
  JOBOBJECT_EXTENDED_LIMIT_INFORMATION limits{};limits.BasicLimitInformation.LimitFlags=JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
  if(job_ && SetInformationJobObject(job_,JobObjectExtendedLimitInformation,&limits,sizeof(limits))) AssignProcessToJobObject(job_,process_);
  ResumeThread(process.hThread);CloseHandle(process.hThread);
  reader_=std::thread([this,parentOut]{Read(parentOut);});
}
void ControllerBridge::Read(HANDLE pipe) {
  char bytes[2048];DWORD count=0;std::string buffer;
  while(ReadFile(pipe,bytes,sizeof(bytes),&count,nullptr) && count) {
    buffer.append(bytes,count);
    std::size_t pos;
    while((pos=buffer.find('\n'))!=std::string::npos) {
      auto line=buffer.substr(0,pos);buffer.erase(0,pos+1);
      if(!line.empty()&&line.back()=='\r')line.pop_back();
      if(line.rfind("STATE|",0)==0) {
        auto fields=Fields(line);
        std::lock_guard<std::mutex> lock(mutex_);
        for(auto& pair:fields) state_[pair.first]=pair.second;
        const auto& key=fields["confirmedReceiver"];
        if(fields["status"]=="connected" && peer_protocol::ValidAddress(key)) {
          state_["lastReceiverName"]=fields["peerName"];
          if(state_["lastReceiverAddress"]!=key) {
            state_["lastReceiverAddress"]=key;
            if(!log_path_.empty()) {
              const auto path=std::filesystem::path(log_path_).parent_path()/L"last-receiver.txt";
              std::ofstream file(path,std::ios::binary|std::ios::trunc);
              file<<key;
            }
          }
        }
      } else if(line.rfind("PEERS|",0)==0) {
        try {
          const auto fields=Fields(line);
          auto peers=peer_protocol::Parse(fields.count("items")?fields.at("items"):"");
          std::lock_guard<std::mutex> lock(mutex_);peers_=std::move(peers);
        } catch(const std::exception&) {Log("Invalid paired-device update from Bluetooth helper.");}
      } else if(line.rfind("ACK|",0)==0) {
        {std::lock_guard<std::mutex> lock(mutex_);replies_.push_back(line);}
        PostMessageW(window_,kReplies,0,0);
      }
      // Keep the radio timeline useful during long tests. Device names and
      // addresses in the hex-encoded peer list do not need a second disk copy.
      if(line.rfind("PEERS|",0)==0)continue;
      // No raw input text or HID payloads are recorded.
      if(line.rfind("ACK|",0)!=0 || line.find("|ok=0")!=std::string::npos)Log(line.substr(0,4096));
    }
    if(buffer.size()>65536)buffer.clear();
  }
  CloseHandle(pipe);
  {
    std::lock_guard<std::mutex> lock(mutex_);
    if(!hardware_only_ && !stopping_ && state_["status"]!="error" && state_["status"]!="unsupported") {
      state_["status"]="error";state_["message"]="The Bluetooth helper stopped. Copy diagnostics, then stop and enable the keyboard again.";
    }
    state_["peerName"]="";state_["discoverable"]="0";state_["targetAddress"]="";state_["inputRetryAddress"]="";
    state_["advertisementStatus"]="Stopped";state_["advertisementError"]="";
    state_["notifiedReports"]="0";state_["confirmedReceiver"]="";state_["subscriptionSummary"]="";state_["peerListMessage"]="Loading paired Bluetooth devices…";
    state_["hidReads"]="0";state_["hidWrites"]="0";state_["hidInfoReads"]="n/a";state_["reportMapReads"]="n/a";state_["hidMetadata"]="inactive";state_["hidReadCallbacks"]="0";state_["hidWriteCallbacks"]="0";state_["subscriptionEvents"]="0";
    peers_.clear();
    replies_.push_back("EXIT");
  }
  PostMessageW(window_,kReplies,0,0);
}
void ControllerBridge::Stop() {
  stopping_=true;
  if(input_) {try{Write("STOP");}catch(...){} CloseHandle(input_);input_=nullptr;}
  if(process_) {if(WaitForSingleObject(process_,1500)==WAIT_TIMEOUT)TerminateProcess(process_,0);CloseHandle(process_);process_=nullptr;}
  if(job_){CloseHandle(job_);job_=nullptr;}
  if(reader_.joinable())reader_.join();
  for(auto& p:pending_)p.second->Error("stopped","Keyboard stopped. Unsent input was discarded.");
  pending_.clear();
  {
    std::lock_guard<std::mutex> lock(mutex_);replies_.clear();
    state_["status"]="idle";state_["message"]="Keyboard stopped. Enable it when you want to connect again.";state_["peerName"]="";
    peers_.clear();
    state_["discoverable"]="0";state_["targetAddress"]="";state_["inputRetryAddress"]="";
    state_["advertisementStatus"]="Stopped";state_["advertisementError"]="";
    state_["notifiedReports"]="0";state_["confirmedReceiver"]="";state_["subscriptionSummary"]="";state_["peerListMessage"]="Loading paired Bluetooth devices…";
    state_["hidReads"]="0";state_["hidWrites"]="0";state_["hidInfoReads"]="n/a";state_["reportMapReads"]="n/a";state_["hidMetadata"]="inactive";state_["hidReadCallbacks"]="0";state_["hidWriteCallbacks"]="0";state_["subscriptionEvents"]="0";
  }
}
void ControllerBridge::Drain() {
  std::deque<std::string> list;
  {std::lock_guard<std::mutex> lock(mutex_);list.swap(replies_);}
  for(const auto& line:list) {
    if(line=="EXIT") {
      for(auto& p:pending_)p.second->Error("disconnected","The Bluetooth helper stopped. Unsent input was discarded.");
      pending_.clear();continue;
    }
    const auto fields=Fields(line);const auto id=fields.find("id");if(id==fields.end())continue;
    int number=0;try{number=std::stoi(id->second);}catch(...){continue;}
    auto found=pending_.find(number);if(found==pending_.end())continue;
    if(fields.count("ok") && fields.at("ok")=="1")found->second->Success();
    else found->second->Error("input",fields.count("message")?fields.at("message"):"Keyboard input was rejected.");
    pending_.erase(found);
  }
}
void ControllerBridge::Send(const std::vector<HidKey>& keys,std::unique_ptr<Reply>& result,int64_t session) {
  {std::lock_guard<std::mutex> lock(mutex_);if(state_["status"]!="connected")throw std::runtime_error("Connect a receiving device before typing.");}
  if(pending_.size()>=4)throw std::runtime_error("The keyboard queue is full. Pause typing and try again.");
  if(keys.empty()){result->Success();return;}
  auto id=next_++;
  if(session<0) {std::lock_guard<std::mutex> lock(mutex_);session=std::stoll(state_["session"]);}
  std::string line="KEYS "+std::to_string(id)+" "+std::to_string(session)+" ";
  for(std::size_t i=0;i<keys.size();i++) {if(i)line+=",";line+=std::to_string(keys[i].usage)+":"+std::to_string(keys[i].modifier);}
  // Store after successful pipe write; the reader only queues responses and
  // the UI message loop cannot drain them until this handler returns.
  Write(line);pending_[id]=std::move(result);
}
void ControllerBridge::Handle(const flutter::MethodCall<Value>& call,std::unique_ptr<Reply> result) {
  const Map* args=call.arguments()?std::get_if<Map>(call.arguments()):nullptr;
  const auto& method=call.method_name();
  try {
    if(method=="setControllerFullscreen") {
      const auto value = Arg(args,"enabled");
      const bool enabled = value && std::get_if<bool>(value) && std::get<bool>(*value);
      const HWND window = GetAncestor(window_,GA_ROOT);
      if(enabled && !fullscreen_) {
        window_style_=GetWindowLongPtr(window,GWL_STYLE);
        GetWindowPlacement(window,&window_placement_);
        MONITORINFO info={sizeof(info)};
        if(!GetMonitorInfo(MonitorFromWindow(window,MONITOR_DEFAULTTONEAREST),&info)) throw std::runtime_error("Cannot get display bounds.");
        SetWindowLongPtr(window,GWL_STYLE,window_style_ & ~(WS_CAPTION|WS_THICKFRAME));
        SetWindowPos(window,HWND_TOP,info.rcMonitor.left,info.rcMonitor.top,info.rcMonitor.right-info.rcMonitor.left,info.rcMonitor.bottom-info.rcMonitor.top,SWP_FRAMECHANGED);
        fullscreen_=true;
      } else if(!enabled && fullscreen_) {
        SetWindowLongPtr(window,GWL_STYLE,window_style_);
        SetWindowPlacement(window,&window_placement_);
        SetWindowPos(window,nullptr,0,0,0,0,SWP_NOMOVE|SWP_NOSIZE|SWP_NOZORDER|SWP_FRAMECHANGED);
        fullscreen_=false;
      }
      result->Success();return;
    }
    if(method=="getState") {
      Map value;std::lock_guard<std::mutex> lock(mutex_);
      for(const auto& field:state_) {
        if(field.first=="sentCount" || field.first=="session") {int64_t n=0;try{n=std::stoll(field.second);}catch(...){}value[Value(field.first)]=Value(n);}
        else if(field.first=="discoverable")value[Value(field.first)]=Value(field.second=="1");
        else value[Value(field.first)]=Value(field.second);
      }
      flutter::EncodableList peers;
      for(const auto& peer:peers_)peers.emplace_back(Map{{Value("id"),Value(peer.id)},{Value("name"),Value(peer.name)},{Value("address"),Value(peer.address)},{Value("connected"),Value(peer.connected)},{Value("classicOnly"),Value(peer.classicOnly)},{Value("linked"),Value(peer.linked)}});
      value[Value("pairedDevices")]=Value(peers);result->Success(Value(value));return;
    }
    if(method=="checkBluetoothHardware") {
      const auto id=next_++;
      bool live=false; {std::lock_guard<std::mutex> lock(mutex_);if(state_["status"]=="starting")throw std::runtime_error("Wait for controller startup before checking hardware.");DWORD exitCode=0;live=process_ && !hardware_only_ && GetExitCodeProcess(process_,&exitCode) && exitCode==STILL_ACTIVE;}
      Log("ACTION automatic PC hardware check");
      if(live) Write("HARDWARE "+std::to_string(id)); else Start(true,id);
      pending_[id]=std::move(result);return;
    }
    if(method=="start" || method=="resumeReceiver") {Start(false,0,method=="resumeReceiver");result->Success();return;}
    if(method=="stop") {Stop();Log("Keyboard stopped by user");result->Success();return;}
    if(method=="discoverable" || method=="hideController" || method=="refreshPairedDevices" || method=="connect") {
      {std::lock_guard<std::mutex> lock(mutex_);if(state_["status"]!="waiting" && state_["status"]!="connecting" && state_["status"]!="advertising" && state_["status"]!="connected")throw std::runtime_error("Enable the controller first.");}
      if(method=="connect") {
        const auto address=Text(args,"address");bool known=false;
        {std::lock_guard<std::mutex> lock(mutex_);for(const auto& peer:peers_)if(!peer.classicOnly && peer.address==address && address.find_first_of(" \r\n\t")==std::string::npos)known=true;}
        if(!known)throw std::runtime_error("Refresh the paired-device list and try again.");
      }
      const auto id=next_++;
      if(method=="refreshPairedDevices")Write("PEERS "+std::to_string(id));
      else if(method=="connect")Write("CONNECT "+std::to_string(id)+" "+Text(args,"address"));
      else Write("DISCOVER "+std::to_string(id)+(method=="discoverable"?" 1":" 0"));
      pending_[id]=std::move(result);return;
    }
    if(method=="releaseAll") {if(input_)Write("RELEASE");result->Success();return;}
    if(method=="endControls") {if(input_)Write("END");result->Success();return;}
    if(method=="keyboardRelease") {if(input_)Write("KRELEASE "+std::to_string(Number(args,"session")));result->Success();return;}
    if(method=="keyboardState") {
      const auto data=Arg(args,"bytes");const auto bytes=data?std::get_if<std::vector<uint8_t>>(data):nullptr;
      const auto media=Number(args,"consumer"),token=Number(args,"session");
      if(!bytes || bytes->size()!=8 || media<0 || media>32767)throw std::runtime_error("Invalid keyboard report.");
      if(pending_.size()>=4)throw std::runtime_error("Input is busy.");
      const char hex[]="0123456789abcdef";std::string encoded;for(const auto b:*bytes){encoded+=hex[b>>4];encoded+=hex[b&15];}
      const auto id=next_++;Write("HOLD "+std::to_string(id)+" "+std::to_string(token)+" "+encoded+" "+std::to_string(media));pending_[id]=std::move(result);return;
    }
    if(method=="beginControls" || method=="inputState") {
      {std::lock_guard<std::mutex> lock(mutex_);if(state_["status"]!="connected")throw std::runtime_error("Connect a receiver first.");}
      if(pending_.size()>=4)throw std::runtime_error("Input is busy. Pause and try again.");
      const auto id=next_++;std::string command;
      if(method=="beginControls") {
        const auto mode=Text(args,"mode");if(mode!="keyboard" && mode!="gamepad")throw std::runtime_error("Unsupported mode.");
        command="BEGIN "+std::to_string(id)+" "+mode;
      } else {
        const auto report=Number(args,"reportId"), token=Number(args,"session");const auto data=Arg(args,"bytes");
        const auto bytes=data?std::get_if<std::vector<uint8_t>>(data):nullptr;
        if(!bytes || (report!=1 && report!=2) || bytes->size()!=(report==1?8u:13u))throw std::runtime_error("Invalid controller report.");
        const char hex[]="0123456789abcdef";std::string encoded;for(const auto b:*bytes){encoded+=hex[b>>4];encoded+=hex[b&15];}
        command="STATE "+std::to_string(id)+" "+std::to_string(token)+" "+std::to_string(report)+" "+encoded;
      }
      Write(command);pending_[id]=std::move(result);return;
    }
    if(method=="getThemeMode" || method=="setThemeMode") {
      if(log_path_.empty())throw std::runtime_error("Local appearance storage is unavailable.");
      const auto path=std::filesystem::path(log_path_).parent_path()/L"appearance.txt";
      if(method=="getThemeMode") {
        std::string mode="system";
        if(std::filesystem::exists(path)) {
          if(std::filesystem::file_size(path)>16)throw std::runtime_error("Invalid appearance setting.");
          std::ifstream file(path,std::ios::binary);
          mode=std::string(std::istreambuf_iterator<char>(file),{});
          if(!file && !file.eof())throw std::runtime_error("Could not read the appearance setting.");
          if(mode!="system" && mode!="light" && mode!="dark")mode="system";
        }
        result->Success(Value(mode));return;
      }
      const auto mode=Text(args,"mode");
      if(mode!="system" && mode!="light" && mode!="dark")throw std::runtime_error("Invalid appearance setting.");
      auto temp=path;temp+=L".tmp";
      {std::ofstream file(temp,std::ios::binary|std::ios::trunc);file<<mode;file.flush();if(!file)throw std::runtime_error("Could not write the appearance setting.");}
      if(!MoveFileExW(temp.c_str(),path.c_str(),MOVEFILE_REPLACE_EXISTING|MOVEFILE_WRITE_THROUGH))throw std::runtime_error("Could not save the appearance setting.");
      result->Success();return;
    }
    if(method=="loadProfiles" || method=="saveProfiles" || method=="loadPcGamepadProfiles" || method=="savePcGamepadProfiles") {
      if(log_path_.empty())throw std::runtime_error("Local profile storage is unavailable.");
      const bool pcGamepad=method=="loadPcGamepadProfiles" || method=="savePcGamepadProfiles";
      const auto path=std::filesystem::path(log_path_).parent_path()/(pcGamepad?L"pc-gamepad-profiles.json":L"profiles.json");
      if(method=="loadProfiles" || method=="loadPcGamepadProfiles") {
        if(!std::filesystem::exists(path)){result->Success(Value(std::string{}));return;}
        if(std::filesystem::file_size(path)>1048576)throw std::runtime_error("Profile file is too large.");
        std::ifstream file(path,std::ios::binary);std::string json((std::istreambuf_iterator<char>(file)),std::istreambuf_iterator<char>());
        result->Success(Value(json));return;
      }
      const auto json=Text(args,"json");if(json.empty() || json.size()>1048576)throw std::runtime_error("Profile data is too large.");
      auto backup=path;backup+=(pcGamepad?L".before-0.2.23":L".before-0.2.5");
      if(std::filesystem::exists(path) && !std::filesystem::exists(backup))std::filesystem::copy_file(path,backup,std::filesystem::copy_options::skip_existing);
      auto temp=path;temp+=L".tmp";
      {std::ofstream file(temp,std::ios::binary|std::ios::trunc);file.write(json.data(),json.size());file.flush();if(!file)throw std::runtime_error("Could not write profiles.");}
      if(!MoveFileExW(temp.c_str(),path.c_str(),MOVEFILE_REPLACE_EXISTING|MOVEFILE_WRITE_THROUGH))throw std::runtime_error("Could not commit profiles.");
      result->Success();return;
    }
    if(method=="openBluetoothSettings") {
      if(reinterpret_cast<INT_PTR>(ShellExecuteW(nullptr,L"open",L"ms-settings:bluetooth",nullptr,nullptr,SW_SHOWNORMAL))<=32)throw std::runtime_error("Could not open Bluetooth settings.");
      result->Success();return;
    }
    if(method=="openDeviceNameSettings") {
      if(reinterpret_cast<INT_PTR>(ShellExecuteW(nullptr,L"open",L"ms-settings:about",nullptr,nullptr,SW_SHOWNORMAL))<=32)throw std::runtime_error("Could not open Windows PC name settings.");
      result->Success();return;
    }
    if(method=="getDiagnostics") {result->Success(Value(Diagnostics()));return;}
    if(method=="edit" || method=="key") {
      std::vector<HidKey> keys;
      if(method=="key") {
        const auto usage=Number(args,"usage");
        if(usage<4 || usage>115)throw std::runtime_error("Unsupported test key.");
        keys.push_back({usage});
      } else {
        auto deletes=Number(args,"deletes");auto text=Text(args,"text");
        if(deletes<0 || deletes>1024 || text.size()>1024)throw std::runtime_error("Typing edit is too large.");
        keys.assign(deletes,{42});
        for(unsigned char c:text) {auto key=HidFromChar(c);if(!key)throw std::runtime_error("Use the English (US) keyboard layout; that character is unsupported.");keys.push_back(*key);}
      }
      const auto modifiers=Arg(args,"modifiers")?Number(args,"modifiers"):0;
      if(modifiers<0 || modifiers>255)throw std::runtime_error("Invalid modifiers.");
      for(auto& key:keys)key.modifier |= modifiers;
      Send(keys,result,Arg(args,"session")?Number(args,"session"):-1);return;
    }
    result->NotImplemented();
  } catch(const std::exception& ex) {if(result)result->Error("bluetooth",ex.what());}
}
