#include <jni.h>
#include <node.h>
#include <unistd.h>
#include <fcntl.h>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

// Runs in the non-exported :alaber_host service process, NEVER the Flutter/UI
// process. libnode has one lifetime per process; stopping kills only this host.
extern "C" JNIEXPORT jint JNICALL
Java_com_alaber_app_MobileHostService_runNode(JNIEnv* env, jobject,
    jstring directory, jstring configuration, jstring cache) {
  auto string = [env](jstring input) {
    const char* chars = env->GetStringUTFChars(input, nullptr);
    std::string result(chars); env->ReleaseStringUTFChars(input, chars); return result;
  };
  const std::string root = string(directory), config = string(configuration), tmp = string(cache);
  if (chdir(root.c_str()) != 0) return 70;
  for (const char* key : {"NODE_OPTIONS", "NODE_PATH", "NODE_EXTRA_CA_CERTS", "OPENSSL_CONF", "LD_PRELOAD"}) unsetenv(key);
  setenv("HOME", root.c_str(), 1); setenv("TMPDIR", tmp.c_str(), 1);
  setenv("NODE_OPTIONS", "--max-old-space-size=256", 1);
  // Drain no private credentials or paths to logcat. Health exposes redacted proof only.
  int sink = open("/dev/null", O_RDWR);
  if (sink >= 0) { dup2(sink, STDIN_FILENO); dup2(sink, STDOUT_FILENO); dup2(sink, STDERR_FILENO); if (sink > 2) close(sink); }
  std::vector<std::string> values = {"node", root + "/server/scripts/mobile-host-entry.mjs", config};
  size_t size = 0; for (const auto& value : values) size += value.size() + 1;
  std::vector<char> storage(size); std::vector<char*> arguments;
  char* cursor = storage.data();
  for (const auto& value : values) { arguments.push_back(cursor); std::memcpy(cursor, value.c_str(), value.size() + 1); cursor += value.size() + 1; }
  return node::Start(static_cast<int>(arguments.size()), arguments.data());
}
