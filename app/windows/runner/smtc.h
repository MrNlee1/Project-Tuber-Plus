#ifndef RUNNER_SMTC_H_
#define RUNNER_SMTC_H_

#include <flutter/binary_messenger.h>
#include <windows.h>

#include <memory>

// Nối Dart với Windows System Media Transport Controls.
class Smtc {
 public:
  static constexpr UINT kMessage = WM_APP + 0x51;
  Smtc(flutter::BinaryMessenger* messenger, HWND hwnd);
  ~Smtc();
  // Gọi trên luồng giao diện khi người dùng bấm phím media.
  void OnButton(int button);

 private:
  struct Impl;
  std::unique_ptr<Impl> impl_;
};

#endif  // RUNNER_SMTC_H_
