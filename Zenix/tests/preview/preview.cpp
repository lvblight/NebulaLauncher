// preview.exe <Zenix.asi> <out folder> <steps...>: runs the menu without the game (fake_vicehook.cpp).
// Steps: a key name (up down left right enter back menu), xN after it to repeat; +N frames; =name saves a picture list
// and prints its draw count; "text:abc" types; "find:abc" fails unless the last frame has that text.
#include <windows.h>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <map>
#include <sstream>
#include <string>

int main(int argc, char** argv) {
    if (argc < 3) return 2;
    HMODULE vh = LoadLibraryA("ViceHook.dll");
    auto frame = reinterpret_cast<int (*)()>(GetProcAddress(vh, "previewFrame"));
    auto key = reinterpret_cast<void (*)(int, BOOL)>(GetProcAddress(vh, "previewKey"));
    auto save = reinterpret_cast<BOOL (*)(const char*)>(GetProcAddress(vh, "previewSave"));
    if (!frame || !key || !save || !LoadLibraryA(argv[1])) { printf("load failed %lu\n", GetLastError()); return 3; }
    const std::string out = argv[2];
    int drawn = 0, bad = 0;
    auto run = [&](int n) { for (int i = 0; i < n; ++i) { drawn = frame(); Sleep(8); } };
    auto press = [&](int vk) { key(vk, FALSE); run(2); key(vk, TRUE); run(3); };
    run(40);
    static const std::map<std::string, int> kKeys = {{"up", VK_UP}, {"down", VK_DOWN}, {"left", VK_LEFT}, {"right", VK_RIGHT},
        {"enter", VK_RETURN}, {"back", VK_BACK}, {"menu", VK_F7}, {"fav", 'F'}, {"esc", VK_ESCAPE}};
    for (int a = 3; a < argc; ++a) {
        std::string s = argv[a];
        if (s[0] == '+') { run(atoi(s.c_str() + 1)); continue; }
        if (s[0] == '=') { run(30); save((out + "\\" + s.substr(1) + ".txt").c_str()); printf("%s: %d draws\n", s.c_str() + 1, drawn); continue; }
        if (s.rfind("text:", 0) == 0) { for (char c : s.substr(5)) press(c == '_' ? VK_SPACE : toupper(c)); continue; }
        if (s.rfind("find:", 0) == 0) {
            run(10);
            const std::string p = out + "\\_find.txt";
            save(p.c_str());
            std::stringstream b; b << std::ifstream(p).rdbuf();
            const bool ok = b.str().find(s.substr(5)) != std::string::npos;
            printf("%s %s\n", ok ? "PASS" : "FAIL", s.c_str());
            bad += !ok;
            continue;
        }
        int n = 1;
        const size_t x = s.rfind('x');
        if (x != std::string::npos && x > 0 && kKeys.count(s.substr(0, x))) { n = atoi(s.c_str() + x + 1); s = s.substr(0, x); }
        if (!kKeys.count(s)) { printf("unknown step %s\n", s.c_str()); return 4; }
        while (n--) press(kKeys.at(s));
    }
    fflush(stdout);
    TerminateProcess(GetCurrentProcess(), UINT(bad ? 1 : 0));  // the plugin's threads need no goodbye here
}
