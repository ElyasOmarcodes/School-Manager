#ifndef RUNNER_SYSTEM_BRIDGE_H_
#define RUNNER_SYSTEM_BRIDGE_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>
#include <optional>
#include <string>

#include "startup.h"
#include "tray_icon.h"

// What the program asks of Windows, and what Windows tells the program:
// the tray icon, notifications, starting with Windows, shutdown and sleep.
// The Dart side is lib/core/platform/system_bridge.dart.
class SystemBridge {
 public:
  SystemBridge(flutter::BinaryMessenger* messenger, SingleInstance* instance);
  ~SystemBridge();

  void Attach(HWND window);

  std::optional<LRESULT> HandleMessage(HWND window, UINT message,
                                       WPARAM wparam, LPARAM lparam);

 private:
  void OnCall(const flutter::MethodCall<flutter::EncodableValue>& call,
              std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                  result);
  void Emit(const std::string& event);
  void EmitAndWait(const std::string& event);
  void SetBusy(const std::wstring& reason);

  SingleInstance* instance_;
  HWND window_ = nullptr;
  bool busy_ = false;
  TrayIcon tray_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
};

#endif  // RUNNER_SYSTEM_BRIDGE_H_
