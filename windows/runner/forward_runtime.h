#pragma once
#include <flutter/method_channel.h>
#include <memory>

class ForwardRuntime {
 public:
  ForwardRuntime(flutter::BinaryMessenger* messenger, const char* name);
  ~ForwardRuntime();

 private:
  struct Job;
  flutter::MethodChannel<flutter::EncodableValue> channel_;
  std::shared_ptr<Job> current_;
};
