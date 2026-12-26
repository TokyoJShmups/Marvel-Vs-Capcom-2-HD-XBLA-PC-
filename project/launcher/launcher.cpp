// MvC2.exe - single-file launcher.
// The ReXGlue runtime is a program plus DLLs. They are appended to this EXE as a payload; on start
// the launcher unpacks them once to %LOCALAPPDATA%\MvC2\<build id>\ and runs the game from
// there. Settings, saves and logs stay beside this EXE (app.root), and the game files are looked
// for beside this EXE (MVC2_HOME).
//
// Payload layout, at the end of the file:
//   [entries...] [u64 payload_offset] [u32 build_id_len] [build_id] [8 bytes "RSPAYLD1"]
//   entry = [u32 name_len][name utf8][u64 size][data]

#include <windows.h>
#include <shlobj.h>

#include <cstdint>
#include <cstdio>
#include <string>
#include <vector>

namespace {

std::wstring Utf8ToWide(const std::string& s) {
  if (s.empty()) return {};
  int n = MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), nullptr, 0);
  std::wstring w(n, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), w.data(), n);
  return w;
}

void Fail(const std::wstring& msg) {
  MessageBoxW(nullptr, msg.c_str(), L"Marvel vs. Capcom 2", MB_ICONERROR | MB_OK);
  ExitProcess(1);
}

struct File {
  HANDLE h = INVALID_HANDLE_VALUE;
  ~File() {
    if (h != INVALID_HANDLE_VALUE) CloseHandle(h);
  }
  bool Read(uint64_t off, void* dst, size_t n) {
    LARGE_INTEGER li;
    li.QuadPart = (LONGLONG)off;
    if (!SetFilePointerEx(h, li, nullptr, FILE_BEGIN)) return false;
    char* p = (char*)dst;
    while (n) {
      DWORD chunk = (DWORD)(n > (1u << 30) ? (1u << 30) : n), got = 0;
      if (!ReadFile(h, p, chunk, &got, nullptr) || got == 0) return false;
      p += got;
      n -= got;
    }
    return true;
  }
};

bool WriteWholeFile(const std::wstring& path, const char* data, size_t n) {
  HANDLE h = CreateFileW(path.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
  if (h == INVALID_HANDLE_VALUE) return false;
  bool ok = true;
  while (n && ok) {
    DWORD chunk = (DWORD)(n > (1u << 30) ? (1u << 30) : n), put = 0;
    ok = WriteFile(h, data, chunk, &put, nullptr) && put == chunk;
    data += put;
    n -= put;
  }
  CloseHandle(h);
  return ok;
}

std::wstring Quote(const std::wstring& s) {
  return L"\"" + s + L"\"";
}

}  // namespace

int WINAPI wWinMain(HINSTANCE, HINSTANCE, PWSTR, int) {
  wchar_t selfBuf[32768];
  DWORD len = GetModuleFileNameW(nullptr, selfBuf, 32768);
  if (!len || len >= 32768) Fail(L"Could not find the program's own path.");
  std::wstring self(selfBuf, len);
  std::wstring home = self.substr(0, self.find_last_of(L"\\/"));

  File f;
  f.h = CreateFileW(self.c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING, 0, nullptr);
  if (f.h == INVALID_HANDLE_VALUE) Fail(L"Could not open the program file.");
  LARGE_INTEGER size;
  GetFileSizeEx(f.h, &size);
  const uint64_t fileSize = (uint64_t)size.QuadPart;

  char magic[8];
  if (fileSize < 32 || !f.Read(fileSize - 8, magic, 8) || memcmp(magic, "RSPAYLD1", 8) != 0)
    Fail(L"This MvC2.exe is incomplete (no runtime payload).");
  uint32_t idLen = 0;
  if (!f.Read(fileSize - 12, &idLen, 4) || idLen > 256) Fail(L"Bad payload header.");
  std::string buildId(idLen, '\0');
  f.Read(fileSize - 12 - idLen, buildId.data(), idLen);
  uint64_t payloadOff = 0;
  f.Read(fileSize - 20 - idLen, &payloadOff, 8);
  const uint64_t payloadEnd = fileSize - 20 - idLen;

  wchar_t* localAppData = nullptr;
  if (FAILED(SHGetKnownFolderPath(FOLDERID_LocalAppData, 0, nullptr, &localAppData)))
    Fail(L"Could not find the local application data folder.");
  std::wstring cacheRoot = std::wstring(localAppData) + L"\\MvC2";
  CoTaskMemFree(localAppData);
  std::wstring dir = cacheRoot + L"\\" + Utf8ToWide(buildId);
  std::wstring exe = dir + L"\\mvc2.exe";
  std::wstring doneMarker = dir + L"\\.complete";

  if (GetFileAttributesW(doneMarker.c_str()) == INVALID_FILE_ATTRIBUTES) {
    CreateDirectoryW(cacheRoot.c_str(), nullptr);
    CreateDirectoryW(dir.c_str(), nullptr);
    uint64_t off = payloadOff;
    std::vector<char> buf;
    while (off < payloadEnd) {
      uint32_t nameLen = 0;
      uint64_t dataLen = 0;
      if (!f.Read(off, &nameLen, 4) || nameLen == 0 || nameLen > 1024) Fail(L"Bad payload entry.");
      std::string name(nameLen, '\0');
      f.Read(off + 4, name.data(), nameLen);
      f.Read(off + 4 + nameLen, &dataLen, 8);
      buf.resize((size_t)dataLen);
      if (dataLen && !f.Read(off + 12 + nameLen, buf.data(), (size_t)dataLen)) Fail(L"Could not read the payload.");
      std::wstring out = dir + L"\\" + Utf8ToWide(name);
      if (!WriteWholeFile(out, buf.data(), buf.size()))
        Fail(L"Could not unpack the game runtime to\n" + dir);
      off += 12 + nameLen + dataLen;
    }
    WriteWholeFile(doneMarker, "ok", 2);
  }

  // Pass through our command line, and point the runtime at this folder.
  std::wstring args = GetCommandLineW();
  // Skip argv[0].
  size_t p = 0;
  if (!args.empty() && args[0] == L'"') {
    p = args.find(L'"', 1);
    p = (p == std::wstring::npos) ? args.size() : p + 1;
  } else {
    p = args.find(L' ');
    if (p == std::wstring::npos) p = args.size();
  }
  std::wstring rest = args.substr(p);
  std::wstring cmd = Quote(exe) + L" " + Quote(L"--app.root=" + home) + rest;

  SetEnvironmentVariableW(L"MVC2_HOME", home.c_str());
  STARTUPINFOW si = {sizeof(si)};
  PROCESS_INFORMATION pi = {};
  std::vector<wchar_t> cmdBuf(cmd.begin(), cmd.end());
  cmdBuf.push_back(0);
  if (!CreateProcessW(exe.c_str(), cmdBuf.data(), nullptr, nullptr, FALSE, 0, nullptr, home.c_str(), &si, &pi))
    Fail(L"Could not start the game runtime:\n" + exe);
  WaitForSingleObject(pi.hProcess, INFINITE);
  DWORD code = 0;
  GetExitCodeProcess(pi.hProcess, &code);
  CloseHandle(pi.hThread);
  CloseHandle(pi.hProcess);
  return (int)code;
}
