#ifndef RUNNER_STARTUP_H_
#define RUNNER_STARTUP_H_

#include <windows.h>

#include <string>

// One copy of the program at a time. Two copies on one database file would
// each hold its own server, its own backup clock and its own idea of today.
class SingleInstance {
 public:
  // [name] is per user session, so two people signed in to one computer can
  // each run their own copy.
  explicit SingleInstance(const std::wstring& name);
  ~SingleInstance();

  SingleInstance(const SingleInstance&) = delete;
  SingleInstance& operator=(const SingleInstance&) = delete;

  bool is_first() const { return first_; }

  // Lets the next copy start: this one has closed its database and only its
  // last notification is still on the screen.
  void Release();

  // Asks the copy that already runs to show its window.
  void WakeFirst() const;

  // The message that WakeFirst sends.
  static UINT WakeMessage();

 private:
  HANDLE mutex_ = nullptr;
  bool first_ = true;
};

// Start with Windows: a value of the current user, no administrator needed,
// and visible to them in Task Manager › Startup apps.
bool SetAutostart(const std::wstring& name, bool on,
                  const std::wstring& arguments);
bool IsAutostart(const std::wstring& name);

#endif  // RUNNER_STARTUP_H_
