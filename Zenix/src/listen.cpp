// Zenix - spoken commands, offline (listen.h).
#include "listen.h"

#include <windows.h>
#include <sapi.h>

#include <atomic>
#include <mutex>

namespace hearing {
namespace {
std::mutex g_mutex;
Heard g_heard;                  // under g_mutex
bool g_has = false;             // under g_mutex
std::vector<Phrase> g_phrases;  // set before the thread starts
unsigned short g_lang = 0;
std::atomic<State> g_state{State::Off};
std::atomic<bool> g_quit{false}, g_held{false}, g_running{false};
const ULONGLONG kGrammar = 1;

template <class T> struct Com {
    T* p = nullptr;
    ~Com() { if (p) p->Release(); }
    T** operator&() { return &p; }
    T* operator->() const { return p; }
};
struct Engine {
    Com<ISpRecognizer> rec;
    Com<ISpRecoContext> ctx;
    Com<ISpRecoGrammar> gram;
};

bool token(const wchar_t* category, const wchar_t* want, ISpObjectToken** out) {
    Com<ISpObjectTokenCategory> cat;
    Com<IEnumSpObjectTokens> list;
    return SUCCEEDED(CoCreateInstance(__uuidof(SpObjectTokenCategory), nullptr, CLSCTX_ALL, __uuidof(ISpObjectTokenCategory), reinterpret_cast<void**>(&cat))) &&
           SUCCEEDED(cat->SetId(category, FALSE)) && SUCCEEDED(cat->EnumTokens(want, nullptr, &list)) && list.p && list->Next(1, out, nullptr) == S_OK;
}
bool make(Engine& e, unsigned short lang, const std::vector<Phrase>& phrases) {
    wchar_t want[32];
    swprintf_s(want, L"Language=%X", lang);
    Com<ISpObjectToken> t;
    if (!token(SPCAT_RECOGNIZERS, want, &t)) return false;
    if (FAILED(CoCreateInstance(__uuidof(SpInprocRecognizer), nullptr, CLSCTX_ALL, __uuidof(ISpRecognizer), reinterpret_cast<void**>(&e.rec))) ||
        FAILED(e.rec->SetRecognizer(t.p)) || FAILED(e.rec->CreateRecoContext(&e.ctx)) || FAILED(e.ctx->SetNotifyWin32Event()) ||
        FAILED(e.ctx->SetInterest(SPFEI(SPEI_RECOGNITION) | SPFEI(SPEI_FALSE_RECOGNITION) | SPFEI(SPEI_END_SR_STREAM),
                                  SPFEI(SPEI_RECOGNITION) | SPFEI(SPEI_FALSE_RECOGNITION) | SPFEI(SPEI_END_SR_STREAM))) ||
        FAILED(e.ctx->CreateGrammar(kGrammar, &e.gram)) || FAILED(e.gram->ResetGrammar(lang))) return false;
    // One rule per meaning: [anything] one of its sentences [anything].
    for (const Phrase& p : phrases) {
        SPSTATEHANDLE first = nullptr, a = nullptr, b = nullptr;
        const std::wstring name = L"c" + std::to_wstring(p.id);
        if (FAILED(e.gram->GetRule(name.c_str(), DWORD(p.id), SPRAF_TopLevel | SPRAF_Active, TRUE, &first))) return false;
        if (FAILED(e.gram->CreateNewState(first, &a)) || FAILED(e.gram->CreateNewState(first, &b)) ||
            FAILED(e.gram->AddWordTransition(first, a, nullptr, nullptr, SPWT_LEXICAL, 1.f, nullptr)) ||
            FAILED(e.gram->AddRuleTransition(first, a, SPRULETRANS_WILDCARD, 0.2f, nullptr)) ||
            (lang == 0x40C && (FAILED(e.gram->AddWordTransition(first, a, L"genre", L" ", SPWT_LEXICAL, 1.f, nullptr)) ||
                               FAILED(e.gram->AddWordTransition(first, a, L"ouais", L" ", SPWT_LEXICAL, 1.f, nullptr)) ||
                               FAILED(e.gram->AddWordTransition(first, a, L"dis-moi", L" ", SPWT_LEXICAL, 1.f, nullptr)) ||
                               FAILED(e.gram->AddWordTransition(b, nullptr, L"s'il te plaît", L" ", SPWT_LEXICAL, 1.f, nullptr)))) ||
            FAILED(e.gram->AddWordTransition(a, b, p.text, L" ", SPWT_LEXICAL, 1.f, nullptr)) ||
            FAILED(e.gram->AddWordTransition(b, nullptr, nullptr, nullptr, SPWT_LEXICAL, 1.f, nullptr)) ||
            FAILED(e.gram->AddRuleTransition(b, nullptr, SPRULETRANS_WILDCARD, 0.2f, nullptr))) return false;
    }
    return SUCCEEDED(e.gram->Commit(0));
}
// Events that wait. True when the stream ended (a file).
bool collect(Engine& e, Heard* best, bool* any) {
    bool ended = false;
    SPEVENT ev{};
    ULONG n = 0;
    while (e.ctx->GetEvents(1, &ev, &n) == S_OK && n) {
        if (ev.eEventId == SPEI_END_SR_STREAM) ended = true;
        if (ev.elParamType == SPET_LPARAM_IS_OBJECT && ev.lParam) {
            ISpRecoResult* r = reinterpret_cast<ISpRecoResult*>(ev.lParam);
            SPPHRASE* p = nullptr;
            if (SUCCEEDED(r->GetPhrase(&p)) && p) {
                Heard h;
                h.id = ev.eEventId == SPEI_RECOGNITION && p->Rule.Confidence > SP_LOW_CONFIDENCE ? int(p->Rule.ulId) : 0;
                h.confidence = p->Rule.SREngineConfidence;
                wchar_t* text = nullptr;
                if (SUCCEEDED(r->GetText(ULONG(SP_GETWHOLEPHRASE), ULONG(SP_GETWHOLEPHRASE), TRUE, &text, nullptr)) && text) { h.text = text; CoTaskMemFree(text); }
                if (!*any || (h.id && (!best->id || h.confidence > best->confidence))) *best = h;
                *any = true;
                CoTaskMemFree(p);
            }
            r->Release();
        }
        ev = {};
    }
    return ended;
}

void work() {
    if (FAILED(CoInitializeEx(nullptr, COINIT_MULTITHREADED))) { g_state = State::NoEngine; return; }
    {
        Engine e;
        if (!make(e, g_lang, g_phrases)) g_state = State::NoEngine;
        else {
            g_state = State::Ready;
            while (!g_quit.load()) {
                if (!g_held.load()) { Sleep(20); continue; }
                Com<ISpObjectToken> mic;  // the default microphone, asked each time: it may have been plugged in since
                Com<ISpObjectTokenCategory> cat;
                wchar_t* id = nullptr;
                bool ok = SUCCEEDED(CoCreateInstance(__uuidof(SpObjectTokenCategory), nullptr, CLSCTX_ALL, __uuidof(ISpObjectTokenCategory), reinterpret_cast<void**>(&cat))) &&
                          SUCCEEDED(cat->SetId(SPCAT_AUDIOIN, FALSE)) && SUCCEEDED(cat->GetDefaultTokenId(&id)) && id &&
                          SUCCEEDED(CoCreateInstance(__uuidof(SpObjectToken), nullptr, CLSCTX_ALL, __uuidof(ISpObjectToken), reinterpret_cast<void**>(&mic))) &&
                          SUCCEEDED(mic->SetId(nullptr, id, FALSE));
                if (id) CoTaskMemFree(id);
                ok = ok && SUCCEEDED(e.rec->SetInput(mic.p, TRUE)) && SUCCEEDED(e.gram->SetRuleState(nullptr, nullptr, SPRS_ACTIVE)) && SUCCEEDED(e.rec->SetRecoState(SPRST_ACTIVE));
                if (!ok) {
                    e.rec->SetRecoState(SPRST_INACTIVE);
                    e.rec->SetInput(nullptr, TRUE);
                    g_state = State::NoMicrophone;
                    while (g_held.load() && !g_quit.load()) Sleep(20);
                    continue;
                }
                g_state = State::Hearing;
                Heard best;
                bool any = false;
                const ULONGLONG from = GetTickCount64();
                while (g_held.load() && !g_quit.load() && GetTickCount64() - from < 12000) { collect(e, &best, &any); Sleep(20); }
                g_state = State::Thinking;
                // The end of the sentence: the engine needs a little silence to be sure it's over.
                const ULONGLONG stop = GetTickCount64() + 1600;
                while (!best.id && GetTickCount64() < stop && !g_quit.load()) { collect(e, &best, &any); Sleep(20); }
                e.rec->SetRecoState(SPRST_INACTIVE);
                collect(e, &best, &any);
                e.gram->SetRuleState(nullptr, nullptr, SPRS_INACTIVE);
                e.rec->SetInput(nullptr, TRUE);  // the microphone is let go
                {
                    std::lock_guard<std::mutex> lock(g_mutex);
                    g_heard = best;
                    g_has = true;
                }
                while (g_held.load() && !g_quit.load()) Sleep(20);
                g_state = State::Ready;
            }
        }
    }
    CoUninitialize();
}
DWORD WINAPI threadMain(void* self) {
    work();
    g_running = false;
    FreeLibraryAndExitThread(static_cast<HMODULE>(self), 0);
}
}  // namespace

bool start(unsigned short lang, const std::vector<Phrase>& phrases) {
    if (g_running.load()) return true;
    HMODULE self = nullptr;
    if (!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS, reinterpret_cast<LPCWSTR>(&threadMain), &self)) return false;
    g_phrases = phrases;
    g_lang = lang;
    g_quit = false;
    g_running = true;
    g_state = State::Starting;
    HANDLE t = CreateThread(nullptr, 0, threadMain, self, 0, nullptr);
    if (!t) { FreeLibrary(self); g_running = false; g_state = State::Off; return false; }
    SetThreadPriority(t, THREAD_PRIORITY_BELOW_NORMAL);
    CloseHandle(t);
    return true;
}
void press() { g_held = true; }
void release() { g_held = false; }
State state() { return g_state.load(); }
bool take(Heard* out) {
    std::lock_guard<std::mutex> lock(g_mutex);
    if (!g_has) return false;
    g_has = false;
    *out = g_heard;
    return true;
}
void shutdown() { g_held = false; g_quit = true; }

Heard fromFile(const wchar_t* wav, unsigned short lang, const std::vector<Phrase>& phrases) {
    Heard best;
    best.id = -1;  // the engine or the file didn't open
    Engine e;
    if (!make(e, lang, phrases)) return best;
    Com<ISpStream> s;
    if (FAILED(CoCreateInstance(__uuidof(SpStream), nullptr, CLSCTX_ALL, __uuidof(ISpStream), reinterpret_cast<void**>(&s))) ||
        FAILED(s->BindToFile(wav, SPFM_OPEN_READONLY, nullptr, nullptr, 0)) || FAILED(e.rec->SetInput(s.p, TRUE)) ||
        FAILED(e.gram->SetRuleState(nullptr, nullptr, SPRS_ACTIVE))) return best;
    bool any = false;
    best = Heard{};
    const ULONGLONG stop = GetTickCount64() + 20000;
    while (GetTickCount64() < stop) {
        e.ctx->WaitForNotifyEvent(200);
        if (collect(e, &best, &any)) break;
    }
    e.rec->SetRecoState(SPRST_INACTIVE);
    return best;
}
}  // namespace hearing
