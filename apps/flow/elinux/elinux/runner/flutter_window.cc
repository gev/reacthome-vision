// Copyright 2021 Sony Corporation. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

#include "flutter_window.h"

#include <algorithm>
#include <chrono>
#include <thread>

#include "flutter/generated_plugin_registrant.h"

FlutterWindow::FlutterWindow(
    const flutter::FlutterViewController::ViewProperties view_properties,
    const flutter::DartProject project)
    : view_properties_(view_properties), project_(project) {}

bool FlutterWindow::OnCreate() {
  flutter_view_controller_ = std::make_unique<flutter::FlutterViewController>(
      view_properties_, project_);

  // Ensure that basic setup of the controller was successful.
  if (!flutter_view_controller_->engine() ||
      !flutter_view_controller_->view()) {
    return false;
  }

  // Register Flutter plugins.
  RegisterPlugins(flutter_view_controller_->engine());

  return true;
}

void FlutterWindow::OnDestroy() {
  if (flutter_view_controller_) {
    flutter_view_controller_ = nullptr;
  }
}

void FlutterWindow::Run() {
  // On eLinux, the process crashed with a segmentation fault after libinput
  // reported 23–36 ms of mouse input lag and Flutter logged two invalid
  // TransformLayer matrices. A native backtrace is needed to locate the fault
  // and determine whether either warning is related.
  //
  // The runner previously dispatched platform events and then slept until
  // the next Flutter task or frame. Input arriving during that sleep could
  // only be read on the next loop iteration.
  // Cap the sleep at 8 ms to limit the delay added by the runner itself.
  constexpr std::chrono::nanoseconds max_dispatch_delay =
      std::chrono::milliseconds(8);
  auto* view = flutter_view_controller_->view();
  auto* engine = flutter_view_controller_->engine();
  while (view->DispatchEvent()) {
    // ProcessMessages runs ready tasks and returns the delay until the next
    // task, or nanoseconds::max() if none is scheduled. Honor sooner deadlines
    // without rounding away sub-millisecond waits.
    const auto next_task_delay = engine->ProcessMessages();
    std::this_thread::sleep_for(std::min(next_task_delay, max_dispatch_delay));
  }
}
