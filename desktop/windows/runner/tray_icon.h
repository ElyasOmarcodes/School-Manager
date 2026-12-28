#ifndef RUNNER_TRAY_ICON_H_
#define RUNNER_TRAY_ICON_H_

#include <windows.h>
#include <shellapi.h>

#include <functional>
#include <string>
#include <vector>

// The icon next to the clock, its menu and its notifications. Plain Win32:
// it knows nothing about Flutter, so it can be compiled and driven on its own
// (see windows/check).
class TrayIcon {
 public:
  struct MenuItem {
    // Empty id: a separator. Empty label is never shown.
    std::string id;
    std::wstring label;
    bool enabled = true;
    bool bold = false;
  };

  using OnEvent = std::function<void(const std::string& id)>;

  explicit TrayIcon(OnEvent on_event) : on_event_(std::move(on_event)) {}
  ~TrayIcon() { Hide(); }

  TrayIcon(const TrayIcon&) = delete;
  TrayIcon& operator=(const TrayIcon&) = delete;

  void Attach(HWND window) { window_ = window; }

  // Shows the icon, or updates it when it is already there.
  bool Show(const std::wstring& tooltip, std::vector<MenuItem> menu,
            bool right_to_left);
  void Hide();
  bool visible() const { return visible_; }

  // A Windows notification from this icon (a toast on Windows 10 and 11).
  bool Notify(const std::wstring& title, const std::wstring& body);

  // Returns true when the message belonged to the icon.
  bool HandleMessage(HWND window, UINT message, WPARAM wparam, LPARAM lparam);

 private:
  bool Add();
  NOTIFYICONDATAW Data() const;
  void OpenMenu();

  OnEvent on_event_;
  HWND window_ = nullptr;
  bool wanted_ = false;
  bool visible_ = false;
  bool right_to_left_ = false;
  std::wstring tooltip_;
  std::vector<MenuItem> menu_;
};

#endif  // RUNNER_TRAY_ICON_H_
