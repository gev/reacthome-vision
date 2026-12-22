"""Generate an eLinux-only renderer from flutter_webrtc 1.8.0, leaving pub cache intact."""
from pathlib import Path
import sys

source = Path(sys.argv[1]).read_text()


def replace_once(before, after):
    global source
    if source.count(before) != 1:
        raise SystemExit("Unexpected flutter_webrtc renderer revision at " + repr(before))
    source = source.replace(before, after)


# Keep the plugin class layout identical across translation units.
source = "#include <chrono>\n#include <map>\n" + source
replace_once("FlutterVideoRenderer::~FlutterVideoRenderer() {}", """
namespace {
using Clock = std::chrono::steady_clock;
struct Pacing {
  Clock::time_point next{};
  Clock::time_point retry{};
  bool dirty = true;
};

// Acquire the frame mutex before this lock. Never hold the map lock
// during pixel conversion or while notifying Flutter.
std::mutex gate;
std::map<const FlutterVideoRenderer*, Pacing> pacing;
}  // namespace

FlutterVideoRenderer::~FlutterVideoRenderer() {
  std::lock_guard<std::mutex> lock(gate);
  pacing.erase(this);
}""")

replace_once("  if (pixel_buffer_.get() && frame_.get()) {", """  if (pixel_buffer_.get() && frame_.get()) {
    {
      std::lock_guard<std::mutex> lock(gate);
      auto& state = pacing[this];
      state.retry = {};
      // Other textures and UI changes can redraw this same frame.
      if (!state.dirty && pixel_buffer_->buffer) {
        mutex_.unlock();
        return pixel_buffer_.get();
      }
      state.dirty = false;
    }""")

replace_once("""  mutex_.lock();
  frame_ = frame;
  mutex_.unlock();
  registrar_->MarkTextureFrameAvailable(texture_id_);""", """  bool notify = false;
  {
    std::lock_guard<std::mutex> frame_lock(mutex_);
    frame_ = frame;
    std::lock_guard<std::mutex> lock(gate);
    auto& state = pacing[this];
    state.dirty = true;
    const auto now = Clock::now();
    // Coalesce updates until Flutter samples the texture. Retry if the
    // texture was hidden or the previous notification was missed.
    if (now >= state.next && now >= state.retry) {
      state.next = now + std::chrono::milliseconds(60);
      state.retry = now + std::chrono::milliseconds(500);
      notify = true;
    }
  }
  if (notify) registrar_->MarkTextureFrameAvailable(texture_id_);""")

Path(sys.argv[2]).write_text(source)
