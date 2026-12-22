// Zenix - the car radio plays your own music (1.32.0): Spotify, or any player Windows knows (a browser tab too).
// Nothing is streamed or decoded here and no account detail is ever asked: you sign in inside Spotify itself, and Zenix
// uses Windows' media controls (the ones of your keyboard's play key) to play, pause, change track and read the title.
// In the car the music plays; you get out, it stops, and comes back with the next car. One thread talks to Windows.
#include "kerosene.h"

#include <audiopolicy.h>
#include <mmdeviceapi.h>
#include <shellapi.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Media.Control.h>

#include <algorithm>
#include <atomic>
#include <deque>
#include <mutex>

namespace music {
namespace {
using namespace winrt::Windows::Media::Control;
enum class Do { Play, Pause, Toggle, Next, Previous, Open, Volume };
struct Order { Do what; std::wstring text; int value = 0; };
std::mutex g_mutex;
std::deque<Order> g_orders;
struct State { bool found = false, playing = false; std::string title, artist, app; } g_state;  // under g_mutex
std::atomic<bool> g_quit{false}, g_running{false};
bool g_on = false, g_stopOutside = true, g_show = true;
int g_volume = 80;
std::string g_link;           // the playlist to open
bool g_wasIn = false, g_pausedByUs = false;
double g_next = 0, g_shownAt = -100;
std::string g_shown;

std::wstring iniPath() { return util::dataDir() + L"settings.ini"; }

template <class T> struct Com {
    T* p = nullptr;
    ~Com() { if (p) p->Release(); }
    T** operator&() { return &p; }
    T* operator->() const { return p; }
};
std::wstring programOf(DWORD pid) {
    std::wstring name;
    if (HANDLE h = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid)) {
        wchar_t path[MAX_PATH];
        DWORD n = MAX_PATH;
        if (QueryFullProcessImageNameW(h, 0, path, &n)) name = path;
        CloseHandle(h);
    }
    for (wchar_t& c : name) c = wchar_t(towlower(c));
    return name.substr(name.find_last_of(L'\\') + 1);
}
// Spotify's own line in Windows' volume mixer; nobody else's is touched.
void setVolume(int percent) {
    Com<IMMDeviceEnumerator> all;
    Com<IMMDevice> dev;
    Com<IAudioSessionManager2> man;
    Com<IAudioSessionEnumerator> list;
    int n = 0;
    if (FAILED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL, __uuidof(IMMDeviceEnumerator), reinterpret_cast<void**>(&all))) ||
        FAILED(all->GetDefaultAudioEndpoint(eRender, eMultimedia, &dev)) ||
        FAILED(dev->Activate(__uuidof(IAudioSessionManager2), CLSCTX_ALL, nullptr, reinterpret_cast<void**>(&man))) ||
        FAILED(man->GetSessionEnumerator(&list)) || FAILED(list->GetCount(&n))) return;
    for (int i = 0; i < n; ++i) {
        Com<IAudioSessionControl> c;
        Com<IAudioSessionControl2> c2;
        Com<ISimpleAudioVolume> v;
        DWORD pid = 0;
        if (FAILED(list->GetSession(i, &c)) || FAILED(c->QueryInterface(__uuidof(IAudioSessionControl2), reinterpret_cast<void**>(&c2))) ||
            FAILED(c2->GetProcessId(&pid)) || !pid || programOf(pid) != L"spotify.exe") continue;
        if (SUCCEEDED(c->QueryInterface(__uuidof(ISimpleAudioVolume), reinterpret_cast<void**>(&v)))) v->SetMasterVolume(float(percent) / 100.f, nullptr);
    }
}
bool spotifyHere() {  // its link type is registered: the program is installed
    HKEY k = nullptr;
    if (RegOpenKeyExW(HKEY_CLASSES_ROOT, L"spotify", 0, KEY_READ, &k) != ERROR_SUCCESS) return false;
    RegCloseKey(k);
    return true;
}
bool safeId(const std::wstring& s) {
    return !s.empty() && s.size() < 64 && std::all_of(s.begin(), s.end(), [](wchar_t c) { return iswalnum(c) && c < 128; });
}
// "https://open.spotify.com/intl-fr/playlist/ID?si=..." or "spotify:playlist:ID" -> kind, ID. Nothing else is ever opened.
bool readLink(const std::string& typed, std::wstring* kind, std::wstring* id) {
    const std::wstring s = util::toWide(util::trim(typed));
    for (const wchar_t* k : {L"playlist", L"album", L"track", L"artist"})
        for (const wchar_t* sep : {L"/", L":"}) {
            const std::wstring mark = std::wstring(sep) + k + sep;
            const size_t p = s.find(mark);
            if (p == std::wstring::npos || s.find(L"spotify") == std::wstring::npos) continue;
            const size_t from = p + mark.size();
            *kind = k;
            *id = s.substr(from, s.find_first_of(L"?/&#", from) - from);
            return safeId(*id);
        }
    return false;
}

GlobalSystemMediaTransportControlsSession pick(const GlobalSystemMediaTransportControlsSessionManager& man) {
    for (const auto& s : man.GetSessions()) {
        std::wstring id(s.SourceAppUserModelId());
        for (wchar_t& c : id) c = wchar_t(towlower(c));
        if (id.find(L"spotify") != std::wstring::npos) return s;
    }
    return man.GetCurrentSession();
}

void work() {
    winrt::init_apartment(winrt::apartment_type::multi_threaded);
    try {
        const auto man = GlobalSystemMediaTransportControlsSessionManager::RequestAsync().get();
        for (int beat = 0; !g_quit.load(); ++beat) {
            Order o;
            bool got = false;
            {
                std::lock_guard<std::mutex> lock(g_mutex);
                if (!g_orders.empty()) { o = g_orders.front(); g_orders.pop_front(); got = true; }
            }
            if (!got && beat % 10) { Sleep(100); continue; }
            try {
                if (got && o.what == Do::Open) { ShellExecuteW(nullptr, L"open", o.text.c_str(), nullptr, nullptr, SW_SHOWMINNOACTIVE); continue; }
                if (got && o.what == Do::Volume) { setVolume(o.value); continue; }
                const auto s = pick(man);
                if (got && s) switch (o.what) {
                    case Do::Play: s.TryPlayAsync().get(); break;
                    case Do::Pause: s.TryPauseAsync().get(); break;
                    case Do::Toggle: s.TryTogglePlayPauseAsync().get(); break;
                    case Do::Next: s.TrySkipNextAsync().get(); break;
                    case Do::Previous: s.TrySkipPreviousAsync().get(); break;
                    default: break;
                }
                State now;
                if (s) {
                    now.found = true;
                    now.playing = s.GetPlaybackInfo().PlaybackStatus() == GlobalSystemMediaTransportControlsSessionPlaybackStatus::Playing;
                    const auto p = s.TryGetMediaPropertiesAsync().get();
                    if (p) { now.title = winrt::to_string(p.Title()); now.artist = winrt::to_string(p.Artist()); }
                    now.app = winrt::to_string(s.SourceAppUserModelId());
                }
                std::lock_guard<std::mutex> lock(g_mutex);
                g_state = now;
            } catch (const winrt::hresult_error&) { Sleep(300); }  // the player closed meanwhile: asked again
        }
    } catch (const winrt::hresult_error& e) { util::log("music: Windows' media controls aren't available (0x%08X)", unsigned(e.code())); }
    winrt::uninit_apartment();
    g_running = false;
}
DWORD WINAPI threadMain(void* self) {
    work();
    FreeLibraryAndExitThread(static_cast<HMODULE>(self), 0);
}
void ensure() {
    if (g_running.load()) return;
    HMODULE self = nullptr;
    if (!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS, reinterpret_cast<LPCWSTR>(&threadMain), &self)) return;
    g_quit = false;
    g_running = true;
    if (HANDLE t = CreateThread(nullptr, 0, threadMain, self, 0, nullptr)) CloseHandle(t);
    else { g_running = false; FreeLibrary(self); }
}
void order(Do what, std::wstring text = {}, int value = 0) {
    ensure();
    std::lock_guard<std::mutex> lock(g_mutex);
    if (g_orders.size() < 8) g_orders.push_back({what, std::move(text), value});
}
State state() {
    std::lock_guard<std::mutex> lock(g_mutex);
    return g_state;
}
void openSpotify() {
    if (spotifyHere()) { order(Do::Open, L"spotify:"); return util::notify("Spotify opens: sign in there once, then start a song"); }
    order(Do::Open, L"https://open.spotify.com/");
    util::notify("Spotify isn't installed on this PC: its web player opens in your browser. Sign in there and start a song");
}
void openLink() {
    std::wstring kind, id;
    if (!readLink(g_link, &kind, &id)) return util::notify("That isn't a Spotify link (Share > Copy link)");
    order(Do::Open, spotifyHere() ? L"spotify:" + kind + L":" + id : L"https://open.spotify.com/" + kind + L"/" + id);
    util::notify("Opened in Spotify");
}
bool need() {
    if (state().found) return true;
    util::notify("No music player is open: use Open Spotify first and start a song");
    return false;
}
}  // namespace

void next() { if (need()) order(Do::Next); }
void previous() { if (need()) order(Do::Previous); }
void playPause() { if (need()) order(Do::Toggle); }
void play() { if (need()) order(Do::Play); }
void pause() { if (need()) order(Do::Pause); }
std::string title() {
    const State s = state();
    if (!s.found || s.title.empty()) return {};
    return s.artist.empty() ? s.title : s.title + " - " + s.artist;
}

void tick(double now) {
    if (!g_on) return;
    ensure();
    const bool in = engine::ped::inAnyVehicle(toHandle(game::me()));
    if (in && !ui::isOpen()) {
        if (ui::padComboPressed(0x0200 | 0x0002)) next();  // R1 + Down
    }
    if (now < g_next) return;
    g_next = now + 0.5;
    const State s = state();
    if (in != g_wasIn) {
        g_wasIn = in;
        if (in && g_pausedByUs) { order(Do::Play); g_pausedByUs = false; }
        else if (!in && g_stopOutside && s.playing) { order(Do::Pause); g_pausedByUs = true; }
        if (in) g_shownAt = now;
    }
    const std::string t = title();
    if (t != g_shown) { g_shown = t; g_shownAt = now; }
}

void draw() {
    if (!g_on || !g_show || !g_wasIn || ui::hidden() || ui::isOpen() || g_shown.empty()) return;
    const double age = util::now() - g_shownAt;
    if (age < 0 || age > 6.0) return;
    const float a = ui::winAspect(), w = 0.40f / a;
    ui::rect(0.5f - w * 0.5f, 0.075f, w, 0.052f, 0x0A0713C8);
    ui::rect(0.5f - w * 0.5f, 0.075f, ui::PX(3), 0.052f, 0x1ED760FF);
    ui::text(util::utf8Prefix(g_shown, 46), 0.5f, 0.102f, 0.018f, 0xFFFFFFFF, 1);
}

void shutdown() { g_quit = true; }

int buildMenu() {
    util::Ini ini;
    if (ini.load(iniPath())) g_link = ini.get("music_link");
    const int id = ui::create("Car Radio: Spotify", "car_music");
    ui::get(id)
        .toggle("My Music in the Car", &g_on, "Your music plays while you're in a vehicle and stops when you get out. Set the game's own radio to Off in its wheel, or you hear both.",
                [] { if (g_on) { ensure(); util::notify("Set the game's own radio to Off in the radio wheel"); } })
        .action("Open Spotify", "Signing in happens in Spotify itself, once: Zenix never sees your account or your password.", [] { openSpotify(); })
        .info("Now Playing", "What your player says.", [] {
            if (!g_on && !g_running.load()) return std::string("-");
            const std::string t = title();
            return t.empty() ? i18n::tr("Nothing") : util::utf8Prefix(t, 34);
        })
        .action("Play / Pause", "", [] { playPause(); })
        .action("Next Song", "In a vehicle: hold R1 (RB) and press Down.", [] { next(); })
        .action("Previous Song", "", [] { previous(); })
        .action("Play a Playlist...", "Paste a Spotify link (playlist, album, artist or song: Share > Copy link).", [] {
            ui::textInput("Spotify link:", g_link, [](const std::string& s) {
                g_link = util::trim(s);
                util::Ini f;
                f.load(iniPath());
                f.set("music_link", g_link);
                f.save(iniPath(), nullptr);
                openLink();
            });
        })
        .integer("Spotify Volume", &g_volume, 0, 100, 5, "%d%%", "Spotify's own line in Windows' volume mixer.", [] { order(Do::Volume, {}, g_volume); }).quietRestore()
        .toggle("Stop Outside the Car", &g_stopOutside, "On: the music pauses when you get out. Off: it goes on.")
        .toggle("Show the Song", &g_show, "The title appears for a few seconds when the song changes.");
    ui::get(id).newIn = "1.32.0";
    return id;
}
}  // namespace music
