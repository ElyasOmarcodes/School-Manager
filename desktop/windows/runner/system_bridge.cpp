#include "system_bridge.h"

#include <flutter/method_result_functions.h>
#include <flutter/standard_method_codec.h>

#include <vector>

#include "startup.h"
#include "utils.h"

namespace {

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;

constexpr wchar_t kAutostartName[] = L"SchoolManager";
constexpr wchar_t kHiddenArgument[] = L"--hidden";

std::wstring Wide(const std::string& utf8) {
  if (utf8.empty()) return L"";
  const int n = MultiByteToWideChar(CP_UTF8, 0, utf8.data(),
                                    static_cast<int>(utf8.size()), nullptr, 0);
  std::wstring out(static_cast<size_t>(n), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()),
                      &out[0], n);
  return out;
}

const EncodableValue* Find(const EncodableMap& map, const char* key) {
  const auto it = map.find(EncodableValue(key));
  return it == map.end() || it->second.IsNull() ? nullptr : &it->second;
}

std::string Text(const EncodableMap& map, const char* key) {
  const EncodableValue* v = Find(map, key);
  const auto* s = v ? std::get_if<std::string>(v) : nullptr;
  return s ? *s : std::string();
}

bool Flag(const EncodableMap& map, const char* key, bool fallback) {
  const EncodableValue* v = Find(map, key);
  const auto* b = v ? std::get_if<bool>(v) : nullptr;
  return b ? *b : fallback;
}

}  // namespace

SystemBridge::SystemBridge(flutter::BinaryMessenger* messenger,
                           SingleInstance* instance)
    : instance_(instance),
      tray_([this](const std::string& id) { Emit(id); }),
      channel_(std::make_unique<flutter::MethodChannel<EncodableValue>>(
          messenger, "school_manager/system",
          &flutter::StandardMethodCodec::GetInstance())) {
  channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) { OnCall(call, std::move(result)); });
}

SystemBridge::~SystemBridge() { SetBusy(L""); }

void SystemBridge::Attach(HWND window) {
  window_ = window;
  tray_.Attach(window);
}

void SystemBridge::Emit(const std::string& event) {
  channel_->InvokeMethod(event, nullptr);
}

// Windows ends the process as soon as WM_ENDSESSION returns, so the answer of
// the program is waited for here — two seconds at most of the five allowed.
void SystemBridge::EmitAndWait(const std::string& event) {
  const auto done = std::make_shared<bool>(false);
  channel_->InvokeMethod(
      event, nullptr,
      std::make_unique<flutter::MethodResultFunctions<EncodableValue>>(
          [done](const EncodableValue*) { *done = true; },
          [done](const std::string&, const std::string&,
                 const EncodableValue*) { *done = true; },
          [done]() { *done = true; }));
  const ULONGLONG deadline = GetTickCount64() + 2000;
  while (!*done && GetTickCount64() < deadline) {
    MsgWaitForMultipleObjects(0, nullptr, FALSE, 50, QS_ALLINPUT);
    MSG msg;
    while (PeekMessageW(&msg, nullptr, 0, 0, PM_REMOVE)) {
      TranslateMessage(&msg);
      DispatchMessageW(&msg);
    }
  }
}

// While a database file is being swapped, Windows shows [reason] on the
// shutdown screen instead of ending the program in the middle of it.
void SystemBridge::SetBusy(const std::wstring& reason) {
  if (busy_) ShutdownBlockReasonDestroy(window_);
  busy_ = !reason.empty() && window_ &&
          ShutdownBlockReasonCreate(window_, reason.c_str());
}

void SystemBridge::OnCall(
    const flutter::MethodCall<EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<EncodableValue>> result) {
  const std::string& name = call.method_name();
  static const EncodableMap kNone;
  const auto* given = call.arguments()
                          ? std::get_if<EncodableMap>(call.arguments())
                          : nullptr;
  const EncodableMap& args = given ? *given : kNone;

  if (name == "tray") {
    std::vector<TrayIcon::MenuItem> menu;
    const EncodableValue* items = Find(args, "menu");
    if (const auto* list = items ? std::get_if<EncodableList>(items) : nullptr) {
      for (const EncodableValue& entry : *list) {
        if (const auto* map = std::get_if<EncodableMap>(&entry)) {
          TrayIcon::MenuItem item;
          item.id = Text(*map, "id");
          item.label = Wide(Text(*map, "label"));
          item.enabled = Flag(*map, "enabled", true);
          item.bold = Flag(*map, "bold", false);
          menu.push_back(std::move(item));
        }
      }
    }
    result->Success(EncodableValue(tray_.Show(
        Wide(Text(args, "tooltip")), std::move(menu), Flag(args, "rtl", false))));
  } else if (name == "hideTray") {
    tray_.Hide();
    result->Success();
  } else if (name == "notify") {
    result->Success(EncodableValue(
        tray_.Notify(Wide(Text(args, "title")), Wide(Text(args, "body")))));
  } else if (name == "setAutostart") {
    result->Success(EncodableValue(SetAutostart(
        kAutostartName, Flag(args, "on", false), kHiddenArgument)));
  } else if (name == "autostart") {
    result->Success(EncodableValue(IsAutostart(kAutostartName)));
  } else if (name == "release") {
    // The user is leaving on purpose: Windows must not bring the program back.
    ::UnregisterApplicationRestart();
    if (instance_) instance_->Release();
    result->Success();
  } else if (name == "busy") {
    SetBusy(Wide(Text(args, "reason")));
    result->Success();
  } else if (name == "drive") {
    // Network and USB disks need other care than the computer's own.
    const std::wstring path = Wide(Text(args, "path"));
    wchar_t root[MAX_PATH + 1] = {};
    ULARGE_INTEGER free_bytes = {};
    const bool known =
        GetVolumePathNameW(path.c_str(), root, MAX_PATH) != FALSE;
    const bool sized =
        known && GetDiskFreeSpaceExW(root, &free_bytes, nullptr, nullptr);
    result->Success(EncodableValue(EncodableMap{
        {EncodableValue("root"), EncodableValue(Utf8FromUtf16(root))},
        // 2 removable, 3 fixed, 4 network (GetDriveType).
        {EncodableValue("type"),
         EncodableValue(
             static_cast<int32_t>(known ? GetDriveTypeW(root) : 0))},
        {EncodableValue("free"),
         sized ? EncodableValue(static_cast<int64_t>(free_bytes.QuadPart))
               : EncodableValue()},
    }));
  } else {
    result->NotImplemented();
  }
}

std::optional<LRESULT> SystemBridge::HandleMessage(HWND window, UINT message,
                                                   WPARAM wparam,
                                                   LPARAM lparam) {
  if (tray_.HandleMessage(window, message, wparam, lparam)) return 0;
  if (message == SingleInstance::WakeMessage()) {
    Emit("open");
    return 0;
  }

  switch (message) {
    case WM_QUERYENDSESSION:
      // Every change is already on the disk, so the answer is an immediate
      // yes — unless a restore is halfway.
      return busy_ ? FALSE : TRUE;
    case WM_ENDSESSION:
      if (wparam) {
        // A dead icon would stay until the mouse passes over it.
        tray_.Hide();
        EmitAndWait("ending");
      }
      return 0;
    case WM_POWERBROADCAST:
      if (wparam == PBT_APMRESUMEAUTOMATIC) Emit("resumed");
      return std::nullopt;
  }
  return std::nullopt;
}
