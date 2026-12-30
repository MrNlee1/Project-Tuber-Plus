// Thay thế tối thiểu cho <atlstr.h> khi Visual Studio không cài thành phần ATL.
// flutter_secure_storage_windows chỉ dùng hai lớp đổi mã CA2W và CW2A.
// CMakeLists.txt chỉ thêm thư mục này khi máy không có ATL thật.
#pragma once
#include <windows.h>
#include <string>
#include <vector>

class CA2W {
 public:
  explicit CA2W(LPCSTR s, UINT cp = CP_ACP) {
    int n = s ? MultiByteToWideChar(cp, 0, s, -1, nullptr, 0) : 0;
    buf_.assign(n > 0 ? n : 1, L'\0');
    if (n > 0) MultiByteToWideChar(cp, 0, s, -1, buf_.data(), n);
    m_psz = buf_.data();
  }
  CA2W(const CA2W&) = delete;
  CA2W& operator=(const CA2W&) = delete;
  operator LPWSTR() const { return m_psz; }
  LPWSTR m_psz;
 private:
  std::vector<wchar_t> buf_;
};

class CW2A {
 public:
  explicit CW2A(LPCWSTR s, UINT cp = CP_ACP) {
    int n = s ? WideCharToMultiByte(cp, 0, s, -1, nullptr, 0, nullptr, nullptr) : 0;
    buf_.assign(n > 0 ? n : 1, '\0');
    if (n > 0) WideCharToMultiByte(cp, 0, s, -1, buf_.data(), n, nullptr, nullptr);
    m_psz = buf_.data();
  }
  CW2A(const CW2A&) = delete;
  CW2A& operator=(const CW2A&) = delete;
  operator LPSTR() const { return m_psz; }
  LPSTR m_psz;
 private:
  std::vector<char> buf_;
};
