// The assistant's grammar on sound files: test_listen.exe <list.txt>  (lines: expected id|file.wav|what is said). UTF-8.
#include "../src/listen.h"
#include <windows.h>
#include <cstdio>
#include "../src/assistant_phrases.inc"
int main(int n, char** a) {
    if (n < 2) return 2;
    CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    const std::vector<hearing::Phrase> fr(std::begin(kFrench), std::end(kFrench));
    FILE* f = nullptr;
    if (fopen_s(&f, a[1], "rb") || !f) return 2;
    char l[600];
    int ok = 0, all = 0;
    while (fgets(l, sizeof l, f)) {
        int id = 0;
        char file[300] = {}, text[300] = {};
        if (sscanf_s(l, "%d|%[^|]|%[^\r\n]", &id, file, 300u, text, 300u) != 3) continue;
        wchar_t w[300];
        MultiByteToWideChar(CP_UTF8, 0, file, -1, w, 300);
        const hearing::Heard h = hearing::fromFile(w, 0x40C, fr);
        char u[600] = {};
        WideCharToMultiByte(CP_UTF8, 0, h.text.c_str(), -1, u, 600, nullptr, nullptr);
        ++all;
        ok += h.id == id;
        printf("%s want %d got %d  %.2f  [%s] -> [%s]\n", h.id == id ? "ok  " : "FAIL", id, h.id, h.confidence, text, u);
    }
    printf("%d of %d\n", ok, all);
    return ok == all ? 0 : 1;
}
