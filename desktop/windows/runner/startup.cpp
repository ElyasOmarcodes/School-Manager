#include "startup.h"

namespace {

constexpr wchar_t kRunKey[] =
    L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";
// Task Manager writes here when the user turns a startup app off.
constexpr wchar_t kApprovedKey[] =
    L"Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\StartupApproved"
    L"\\Run";

std::wstring ExecutablePath() {
  std::wstring path(MAX_PATH, L'\0');
  for (;;) {
    const DWORD n = GetModuleFileNameW(nullptr, &path[0],
                                       static_cast<DWORD>(path.size()));
    if (n == 0) return L"";
    if (n < path.size()) {
      path.resize(n);
      return path;
    }
    path.resize(path.size() * 2);
  }
}

}  // namespace

SingleInstance::SingleInstance(const std::wstring& name) {
  mutex_ = CreateMutexW(nullptr, FALSE, (L"Local\\" + name).c_str());
  first_ = mutex_ == nullptr || GetLastError() != ERROR_ALREADY_EXISTS;
}

SingleInstance::~SingleInstance() { Release(); }

void SingleInstance::Release() {
  if (mutex_) CloseHandle(mutex_);
  mutex_ = nullptr;
}

UINT SingleInstance::WakeMessage() {
  static const UINT message =
      RegisterWindowMessageW(L"af.schoolmanager.desktop.wake");
  return message;
}

void SingleInstance::WakeFirst() const {
  // Only the process the user just started may hand over the foreground.
  AllowSetForegroundWindow(ASFW_ANY);
  // Reaches hidden top-level windows too — that is where the first copy is.
  PostMessageW(HWND_BROADCAST, WakeMessage(), 0, 0);
}

bool SetAutostart(const std::wstring& name, bool on,
                  const std::wstring& arguments) {
  HKEY key = nullptr;
  if (RegCreateKeyExW(HKEY_CURRENT_USER, kRunKey, 0, nullptr, 0, KEY_SET_VALUE,
                      nullptr, &key, nullptr) != ERROR_SUCCESS) {
    return false;
  }
  LSTATUS result;
  if (on) {
    const std::wstring path = ExecutablePath();
    if (path.empty()) {
      RegCloseKey(key);
      return false;
    }
    std::wstring command = L"\"" + path + L"\"";
    if (!arguments.empty()) command += L" " + arguments;
    result = RegSetValueExW(
        key, name.c_str(), 0, REG_SZ,
        reinterpret_cast<const BYTE*>(command.c_str()),
        static_cast<DWORD>((command.size() + 1) * sizeof(wchar_t)));
  } else {
    result = RegDeleteValueW(key, name.c_str());
    if (result == ERROR_FILE_NOT_FOUND) result = ERROR_SUCCESS;
  }
  RegCloseKey(key);

  // Turning it on here overrides an earlier "Disabled" in Task Manager.
  if (on && RegOpenKeyExW(HKEY_CURRENT_USER, kApprovedKey, 0, KEY_SET_VALUE,
                          &key) == ERROR_SUCCESS) {
    RegDeleteValueW(key, name.c_str());
    RegCloseKey(key);
  }
  return result == ERROR_SUCCESS;
}

bool IsAutostart(const std::wstring& name) {
  DWORD size = 0;
  if (RegGetValueW(HKEY_CURRENT_USER, kRunKey, name.c_str(), RRF_RT_REG_SZ,
                   nullptr, nullptr, &size) != ERROR_SUCCESS) {
    return false;
  }
  // First byte even: enabled; odd (03): disabled in Task Manager.
  BYTE state[12] = {};
  size = sizeof(state);
  if (RegGetValueW(HKEY_CURRENT_USER, kApprovedKey, name.c_str(),
                   RRF_RT_REG_BINARY, nullptr, state,
                   &size) == ERROR_SUCCESS) {
    return (state[0] & 1) == 0;
  }
  return true;
}
