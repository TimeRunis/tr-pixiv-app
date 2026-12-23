#include <windows.h>
#include <shellapi.h>

#include <filesystem>
#include <stdexcept>
#include <string>
#include <vector>

namespace fs = std::filesystem;

namespace {
const fs::path kProgram = L"tr_pixiv.exe";

bool IsLink(const fs::path& path) {
  const auto attributes = GetFileAttributesW(path.c_str());
  return attributes != INVALID_FILE_ATTRIBUTES &&
         (attributes & FILE_ATTRIBUTE_REPARSE_POINT) != 0;
}

bool Restart(const fs::path& root) {
  STARTUPINFOW startup{};
  startup.cb = sizeof(startup);
  PROCESS_INFORMATION info{};
  if (!CreateProcessW((root / kProgram).c_str(), nullptr, nullptr, nullptr,
                      FALSE, 0, nullptr, root.c_str(), &startup, &info)) {
    return false;
  }
  CloseHandle(info.hThread);
  CloseHandle(info.hProcess);
  return true;
}

struct Move {
  fs::path from;
  fs::path to;
};

bool AllowedPath(const fs::path& path) {
  if (path == kProgram) return true;
  if (!path.has_parent_path()) {
    return path.extension() == L".dll" || path == L"data" ||
           path == L"licenses";
  }
  const auto root = path.begin()->wstring();
  return root == L"data" || root == L"licenses";
}

bool IgnoredPath(const fs::path& path) {
  const auto root = path.begin();
  if (root == path.end()) return false;
  return root->wstring() == L"previous" || root->wstring() == L"updates";
}

bool ReplaceBundle(const fs::path& root, const fs::path& stage) {
  const auto backup = stage / L"previous";
  std::vector<Move> moves;
  try {
    if (!root.is_absolute() || !stage.is_absolute() ||
        root == stage || IsLink(root) || IsLink(stage) ||
        !fs::is_regular_file(root / kProgram) ||
        !fs::is_regular_file(root / L"data/app.so") ||
        !fs::is_regular_file(stage / kProgram) ||
        !fs::is_regular_file(stage / L"data/app.so") ||
        !fs::create_directory(backup)) {
      return false;
    }

    std::vector<fs::path> files;
    for (const auto& entry : fs::recursive_directory_iterator(stage)) {
      const auto path = entry.path().lexically_relative(stage);
      if (IgnoredPath(path)) continue;
      if (IsLink(entry.path()) || !AllowedPath(path)) return false;
      if (entry.is_regular_file()) files.push_back(path);
    }

    const auto exe = root / kProgram;
    HANDLE guard = CreateFileW(exe.c_str(), GENERIC_WRITE, FILE_SHARE_DELETE,
                               nullptr, OPEN_EXISTING, 0, nullptr);
    if (guard == INVALID_HANDLE_VALUE) return false;
    auto move = [&moves](const fs::path& from, const fs::path& to) {
      fs::create_directories(to.parent_path());
      moves.push_back({from, to});
      if (!MoveFileW(from.c_str(), to.c_str())) {
        moves.pop_back();
        throw std::runtime_error("Cannot move application file");
      }
    };
    try {
      move(exe, backup / kProgram);
    } catch (...) {
      CloseHandle(guard);
      throw;
    }
    CloseHandle(guard);

    for (const auto& path : files) {
      if (path == kProgram) continue;
      if (fs::exists(root / path)) {
        if (!fs::is_regular_file(root / path)) {
          throw std::runtime_error("Unexpected application directory");
        }
        move(root / path, backup / path);
      }
      move(stage / path, root / path);
    }
    move(stage / kProgram, exe);
    if (!Restart(root)) throw std::runtime_error("Failed to launch");
  } catch (...) {
    for (auto it = moves.rbegin(); it != moves.rend(); ++it) {
      MoveFileW(it->to.c_str(), it->from.c_str());
    }
    return false;
  }

  std::error_code ec;
  fs::remove_all(backup, ec);
  fs::remove_all(stage, ec);
  return true;
}

bool WaitAndUpdate(const wchar_t* parent, const wchar_t* root,
                   const wchar_t* stage, const wchar_t* helper) {
  const auto pid = wcstoul(parent, nullptr, 10);
  if (pid == 0) return false;
  HANDLE process = OpenProcess(SYNCHRONIZE, FALSE, pid);
  if (process) {
    const auto wait = WaitForSingleObject(process, 30000);
    CloseHandle(process);
    if (wait != WAIT_OBJECT_0) return false;
  } else if (GetLastError() != ERROR_INVALID_PARAMETER) {
    return false;
  }
  const bool updated = ReplaceBundle(root, stage);
  if (!helper || helper[0] == L'\0') return updated;
  MoveFileExW(helper, nullptr, MOVEFILE_DELAY_UNTIL_REBOOT);
  return updated;
}
}  // namespace

int WINAPI wWinMain(HINSTANCE, HINSTANCE, PWSTR, int) {
  int argc = 0;
  auto args = CommandLineToArgvW(GetCommandLineW(), &argc);
  if (!args || argc != 5) return EXIT_FAILURE;
  const bool updated = WaitAndUpdate(args[1], args[2], args[3], args[4]);
  LocalFree(args);
  if (!updated) {
    MessageBoxW(nullptr,
                L"更新未完成。请关闭其他窗口后重新尝试，或从发布页下载 ZIP 并解压到新目录。",
                L"TR Pixiv", MB_OK | MB_ICONWARNING);
    return EXIT_FAILURE;
  }
  return EXIT_SUCCESS;
}
