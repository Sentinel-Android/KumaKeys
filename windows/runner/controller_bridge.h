#pragma once
#include <windows.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <atomic>
#include <deque>
#include <map>
#include <mutex>
#include <thread>
#include "hid_keys.h"
#include "peer_protocol.h"

class ControllerBridge {
 public:
  static constexpr UINT kReplies = WM_APP + 71;
  explicit ControllerBridge(HWND window);
  ~ControllerBridge();
  void Handle(const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void Drain();
 private:
  using Reply = flutter::MethodResult<flutter::EncodableValue>;
  HWND window_;
  bool fullscreen_ = false;
  LONG_PTR window_style_ = 0;
  WINDOWPLACEMENT window_placement_ = {sizeof(WINDOWPLACEMENT)};
  HANDLE process_ = nullptr, input_ = nullptr, job_ = nullptr;
  std::thread reader_;
  std::mutex mutex_;
  std::atomic<bool> stopping_{false};
  std::map<std::string,std::string> state_;
  std::vector<peer_protocol::Peer> peers_;
  std::deque<std::string> logs_, replies_;
  std::map<int,std::unique_ptr<Reply>> pending_;
  int next_ = 1;
  std::wstring directory_, log_path_;
  bool hardware_only_ = false;
  void Start(bool hardwareOnly = false, int request = 0, bool reconnect = false);
  void Stop();
  void Read(HANDLE pipe);
  void Write(const std::string& line);
  void Send(const std::vector<HidKey>& keys, std::unique_ptr<Reply>& result, int64_t session = -1);
  void Log(const std::string& line);
  std::string Diagnostics();
};
