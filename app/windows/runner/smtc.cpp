#include "smtc.h"

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <systemmediatransportcontrolsinterop.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Media.h>

#include <chrono>
#include <string>

namespace wm = winrt::Windows::Media;
using flutter::EncodableMap;
using flutter::EncodableValue;

namespace {
template <typename T>
T Get(const EncodableMap& m, const char* key, T fallback) {
  auto it = m.find(EncodableValue(key));
  if (it == m.end()) return fallback;
  if (auto* v = std::get_if<T>(&it->second)) return *v;
  return fallback;
}
int64_t GetInt(const EncodableMap& m, const char* key) {
  auto it = m.find(EncodableValue(key));
  return it == m.end() || it->second.IsNull() ? 0 : it->second.LongValue();
}
}  // namespace

struct Smtc::Impl {
  std::unique_ptr<flutter::MethodChannel<EncodableValue>> channel;
  wm::SystemMediaTransportControls controls{nullptr};
  winrt::event_token token{};

  void Update(const EncodableMap& m) {
    if (!Get<bool>(m, "active", false)) {
      controls.PlaybackStatus(wm::MediaPlaybackStatus::Closed);
      controls.DisplayUpdater().ClearAll();
      controls.DisplayUpdater().Update();
      controls.IsEnabled(false);
      return;
    }
    controls.IsEnabled(true);
    auto d = controls.DisplayUpdater();
    d.Type(wm::MediaPlaybackType::Video);
    d.VideoProperties().Title(winrt::to_hstring(Get<std::string>(m, "title", "")));
    d.VideoProperties().Subtitle(winrt::to_hstring(Get<std::string>(m, "artist", "")));
    d.Update();
    controls.PlaybackStatus(Get<bool>(m, "playing", false) ? wm::MediaPlaybackStatus::Playing : wm::MediaPlaybackStatus::Paused);
    wm::SystemMediaTransportControlsTimelineProperties t;
    const auto end = std::chrono::milliseconds(GetInt(m, "durationMs"));
    t.StartTime(std::chrono::milliseconds(0));
    t.MinSeekTime(std::chrono::milliseconds(0));
    t.MaxSeekTime(end);
    t.EndTime(end);
    t.Position(std::chrono::milliseconds(GetInt(m, "positionMs")));
    controls.UpdateTimelineProperties(t);
  }
};

Smtc::Smtc(flutter::BinaryMessenger* messenger, HWND hwnd) : impl_(std::make_unique<Impl>()) {
  try {
    auto interop = winrt::get_activation_factory<wm::SystemMediaTransportControls, ISystemMediaTransportControlsInterop>();
    winrt::check_hresult(interop->GetForWindow(hwnd, winrt::guid_of<wm::SystemMediaTransportControls>(), winrt::put_abi(impl_->controls)));
    auto& c = impl_->controls;
    c.IsPlayEnabled(true);
    c.IsPauseEnabled(true);
    c.IsStopEnabled(true);
    c.IsRewindEnabled(true);
    c.IsFastForwardEnabled(true);
    c.IsEnabled(false);
    // Sự kiện đến từ luồng khác; chuyển về luồng giao diện qua hàng đợi cửa sổ.
    impl_->token = c.ButtonPressed([hwnd](auto&&, const wm::SystemMediaTransportControlsButtonPressedEventArgs& a) {
      PostMessage(hwnd, kMessage, static_cast<WPARAM>(a.Button()), 0);
    });
  } catch (const winrt::hresult_error&) {
    impl_->controls = nullptr;
  }
  impl_->channel = std::make_unique<flutter::MethodChannel<EncodableValue>>(messenger, "tuber/smtc", &flutter::StandardMethodCodec::GetInstance());
  impl_->channel->SetMethodCallHandler([this](const auto& call, auto result) {
    const auto* args = call.arguments() ? std::get_if<EncodableMap>(call.arguments()) : nullptr;
    if (call.method_name() != "update" || !args) return result->NotImplemented();
    if (!impl_->controls) return result->Error("unavailable", "SMTC không khả dụng");
    try {
      impl_->Update(*args);
      result->Success();
    } catch (const winrt::hresult_error& e) {
      result->Error("smtc", winrt::to_string(e.message()));
    }
  });
}

Smtc::~Smtc() {
  if (impl_->controls) impl_->controls.ButtonPressed(impl_->token);
  impl_->channel->SetMethodCallHandler(nullptr);
}

void Smtc::OnButton(int button) {
  auto send = [this](const char* m, int v = 0) { impl_->channel->InvokeMethod(m, std::make_unique<EncodableValue>(v)); };
  switch (static_cast<wm::SystemMediaTransportControlsButton>(button)) {
    case wm::SystemMediaTransportControlsButton::Play: return send("play");
    case wm::SystemMediaTransportControlsButton::Pause:
    case wm::SystemMediaTransportControlsButton::Stop: return send("pause");
    case wm::SystemMediaTransportControlsButton::Rewind: return send("seekBy", -10);
    case wm::SystemMediaTransportControlsButton::FastForward: return send("seekBy", 10);
    default: return;
  }
}
