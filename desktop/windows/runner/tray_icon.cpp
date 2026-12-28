#include "tray_icon.h"

#include <strsafe.h>
#include <windowsx.h>

#include "resource.h"

namespace {

constexpr UINT kIconId = 1;
constexpr UINT kCallback = WM_APP + 71;
constexpr UINT kFirstCommand = 40100;

// Explorer sends this to every top-level window when the taskbar is created
// again (after a crash, or a DPI change). The icons are gone by then.
UINT TaskbarCreated() {
  static const UINT message = RegisterWindowMessageW(L"TaskbarCreated");
  return message;
}

}  // namespace

NOTIFYICONDATAW TrayIcon::Data() const {
  NOTIFYICONDATAW data = {};
  data.cbSize = sizeof(data);
  data.hWnd = window_;
  data.uID = kIconId;
  return data;
}

bool TrayIcon::Add() {
  NOTIFYICONDATAW data = Data();
  data.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP | NIF_SHOWTIP;
  data.uCallbackMessage = kCallback;
  data.hIcon = static_cast<HICON>(LoadImageW(
      GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
      GetSystemMetrics(SM_CXSMICON), GetSystemMetrics(SM_CYSMICON),
      LR_DEFAULTCOLOR | LR_SHARED));
  // szTip holds 127 characters; StringCchCopy cuts and terminates.
  StringCchCopyW(data.szTip, ARRAYSIZE(data.szTip), tooltip_.c_str());

  if (visible_) {
    visible_ = Shell_NotifyIconW(NIM_MODIFY, &data) != FALSE;
  }
  if (!visible_) {
    // An icon that a crashed copy left behind blocks NIM_ADD.
    Shell_NotifyIconW(NIM_DELETE, &data);
    visible_ = Shell_NotifyIconW(NIM_ADD, &data) != FALSE;
    if (visible_) {
      data.uVersion = NOTIFYICON_VERSION_4;
      Shell_NotifyIconW(NIM_SETVERSION, &data);
    }
  }
  return visible_;
}

bool TrayIcon::Show(const std::wstring& tooltip, std::vector<MenuItem> menu,
                    bool right_to_left) {
  tooltip_ = tooltip;
  menu_ = std::move(menu);
  right_to_left_ = right_to_left;
  wanted_ = true;
  return Add();
}

void TrayIcon::Hide() {
  wanted_ = false;
  if (!visible_) return;
  NOTIFYICONDATAW data = Data();
  Shell_NotifyIconW(NIM_DELETE, &data);
  visible_ = false;
}

bool TrayIcon::Notify(const std::wstring& title, const std::wstring& body) {
  if (!visible_) return false;
  NOTIFYICONDATAW data = Data();
  data.uFlags = NIF_INFO;
  // Silent, with our own icon, and withheld during the first hour of a new
  // user account or in presentation mode.
  data.dwInfoFlags =
      NIIF_USER | NIIF_LARGE_ICON | NIIF_NOSOUND | NIIF_RESPECT_QUIET_TIME;
  data.hBalloonIcon = static_cast<HICON>(LoadImageW(
      GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
      GetSystemMetrics(SM_CXICON), GetSystemMetrics(SM_CYICON),
      LR_DEFAULTCOLOR | LR_SHARED));
  // 63 and 255 characters at most.
  StringCchCopyW(data.szInfoTitle, ARRAYSIZE(data.szInfoTitle), title.c_str());
  StringCchCopyW(data.szInfo, ARRAYSIZE(data.szInfo), body.c_str());
  return Shell_NotifyIconW(NIM_MODIFY, &data) != FALSE;
}

void TrayIcon::OpenMenu() {
  HMENU menu = CreatePopupMenu();
  if (!menu) return;
  for (size_t i = 0; i < menu_.size(); ++i) {
    const MenuItem& item = menu_[i];
    if (item.id.empty()) {
      AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
      continue;
    }
    const UINT command = kFirstCommand + static_cast<UINT>(i);
    AppendMenuW(menu, MF_STRING | (item.enabled ? 0 : MF_GRAYED), command,
                item.label.c_str());
    if (item.bold) SetMenuDefaultItem(menu, command, FALSE);
  }

  POINT at = {};
  GetCursorPos(&at);
  // Without the foreground window the menu would not close on a click
  // elsewhere; the WM_NULL afterwards is the documented second half.
  SetForegroundWindow(window_);
  const UINT command = static_cast<UINT>(TrackPopupMenuEx(
      menu,
      TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON |
          (right_to_left_ ? TPM_LAYOUTRTL | TPM_RIGHTALIGN : 0),
      at.x, at.y, window_, nullptr));
  PostMessageW(window_, WM_NULL, 0, 0);
  DestroyMenu(menu);

  if (command >= kFirstCommand && command - kFirstCommand < menu_.size()) {
    on_event_(menu_[command - kFirstCommand].id);
  }
}

bool TrayIcon::HandleMessage(HWND window, UINT message, WPARAM wparam,
                             LPARAM lparam) {
  if (message == TaskbarCreated()) {
    visible_ = false;
    if (wanted_) Add();
    return true;
  }
  if (message != kCallback) return false;

  switch (LOWORD(lparam)) {
    case NIN_SELECT:
    case NIN_KEYSELECT:
    case NIN_BALLOONUSERCLICK:
      on_event_("open");
      break;
    case WM_CONTEXTMENU:
      OpenMenu();
      break;
  }
  return true;
}
