// Zenix - Snapmatic (1.32.0): photos of the game, a filter, a caption, and a feed where the city answers.
// The picture is what your screen shows, without the menu. Everything stays on this PC (Kerosene\snapmatic): the likes
// and comments are the game's people, made up here; nothing is sent to the internet.
#include "kerosene.h"

#include <objidl.h>
#include <gdiplus.h>

#include <algorithm>
#include <atomic>
#include <cmath>
#include <ctime>
#include <mutex>

namespace snap {
namespace {
constexpr int kW = 960, kH = 540, kKeep = 60;
struct Post { std::string file, caption, place; int filter = 0, reach = 0; int64_t at = 0; bool out = false; };  // out: published
std::vector<Post> g_posts;  // newest first
int g_menu = -1, g_photoMenu = -1, g_feedMenu = -1, g_open = -1, g_filter = 0;
double g_takeAt = 0;
int g_frames = -1;
bool g_wasClean = false;
std::atomic<int> g_done{0};  // 1 saved, -1 failed (set by the thread)
std::string g_pending;
const char* const kFilters[] = {"None", "Black and White", "Vice Sunset", "Night Blue", "Old Tape"};
struct Tex { std::string file; int id; };
std::vector<Tex> g_tex;

std::wstring dir() { return util::dataDir() + L"snapmatic\\"; }
std::wstring listPath() { return dir() + L"posts.txt"; }
std::string shownFile(const Post& p) { return p.filter ? p.file + util::fmt("-f%d", p.filter) : p.file; }
std::string clean(std::string s) {
    for (char& c : s) if (c == '|' || c == '\n' || c == '\r') c = ' ';
    return s;
}
void save() {
    std::string t = "# Zenix Snapmatic: file|time|published|filter|reach|place|caption\r\n";
    for (const Post& p : g_posts)
        t += util::fmt("%s|%lld|%d|%d|%d|", p.file.c_str(), (long long)p.at, p.out ? 1 : 0, p.filter, p.reach) + clean(p.place) + "|" + clean(p.caption) + "\r\n";
    util::writeFileSoon(listPath(), t);
}
void load() {
    CreateDirectoryW(dir().c_str(), nullptr);
    for (const std::string& l : util::readLines(listPath())) {
        if (l.empty() || l[0] == '#') continue;
        const std::vector<std::string> f = util::split(l, '|');
        if (f.size() < 7 || f[0].find_first_of("\\/:.") != std::string::npos) continue;
        Post p;
        p.file = f[0];
        p.at = atoll(f[1].c_str());
        p.out = f[2] == "1";
        p.filter = std::clamp(atoi(f[3].c_str()), 0, 4);
        p.reach = atoi(f[4].c_str());
        p.place = f[5];
        p.caption = util::trim(f[6]);
        g_posts.push_back(p);
    }
}

// Likes come in over the first hours, faster at the start: always the same for the same photo at the same moment.
int likes(const Post& p) {
    if (!p.out) return 0;
    const double min = double(std::max<int64_t>(0, int64_t(time(nullptr)) - p.at)) / 60.0;
    return int(p.reach * (1.0 - std::exp(-min / 25.0)));
}
int followers() {
    int64_t n = 12;
    for (const Post& p : g_posts) n += likes(p) / 9;
    return int(n);
}
const char* const kPeople[] = {"@lucky_vice", "@mangrove.mia", "@el_tiburon", "@palmdrive_77", "@nightshift_jo", "@sunkid", "@keylento_ray", "@dockside.dan"};
const char* const kSays[] = {"Sick shot!", "Where is that?", "I was there yesterday!", "Best one so far", "The light in this one...", "Add me!", "Vice never sleeps", "Teach me how"};

bool pngEncoder(CLSID* out) {
    UINT n = 0, size = 0;
    Gdiplus::GetImageEncodersSize(&n, &size);
    if (!size) return false;
    std::vector<uint8_t> buf(size);
    auto* list = reinterpret_cast<Gdiplus::ImageCodecInfo*>(buf.data());
    Gdiplus::GetImageEncoders(n, size, list);
    for (UINT i = 0; i < n; ++i) if (!wcscmp(list[i].MimeType, L"image/png")) { *out = list[i].Clsid; return true; }
    return false;
}
void tint(uint8_t* px, int f, int x, int y) {  // BGRA
    float b = px[0], g = px[1], r = px[2];
    const float l = 0.114f * b + 0.587f * g + 0.299f * r;
    const auto set = [&](float R, float G, float B) {
        px[0] = uint8_t(std::clamp(B, 0.f, 255.f)); px[1] = uint8_t(std::clamp(G, 0.f, 255.f)); px[2] = uint8_t(std::clamp(R, 0.f, 255.f));
    };
    const float dx = float(x) / kW - 0.5f, dy = float(y) / kH - 0.5f, edge = 1.f - 0.9f * (dx * dx + dy * dy);
    switch (f) {
        case 1: { const float v = (l - 128.f) * 1.2f + 126.f; set(v * edge, v * edge, v * edge); break; }
        case 2: set(r * 1.12f + 22.f, g * 0.94f + 4.f, b * 0.98f + 18.f * (1.f - l / 255.f)); break;
        case 3: set((r * 0.7f + l * 0.1f) * edge, (g * 0.86f + 4.f) * edge, (b * 1.12f + 22.f) * edge); break;
        case 4: { const float n = float((x * 7919 + y * 104729) % 17) - 8.f, s = y % 3 ? 1.f : 0.86f;
                  set((r * 0.75f + l * 0.3f + 12.f + n) * s, (g * 0.8f + l * 0.18f + 6.f + n) * s, (b * 0.7f + l * 0.2f + 14.f + n) * s); break; }
        default: break;
    }
}
struct Work { std::wstring from, to; int filter; HMODULE self; };  // from empty: the screen
std::atomic<bool> g_busy{false};
bool shoot(const Work& w) {
    Gdiplus::Bitmap out(kW, kH, PixelFormat32bppRGB);
    if (w.from.empty()) {
        const HWND win = GetForegroundWindow();
        DWORD pid = 0;
        GetWindowThreadProcessId(win, &pid);
        if (pid != GetCurrentProcessId()) return false;  // another program is in front: its window is nobody's photo
        RECT r{};
        POINT o{};
        GetClientRect(win, &r);
        ClientToScreen(win, &o);
        HDC screen = GetDC(nullptr);
        {
            Gdiplus::Graphics g(&out);
            HDC dst = g.GetHDC();
            SetStretchBltMode(dst, HALFTONE);
            SetBrushOrgEx(dst, 0, 0, nullptr);
            StretchBlt(dst, 0, 0, kW, kH, screen, o.x, o.y, r.right, r.bottom, SRCCOPY);
            g.ReleaseHDC(dst);
        }
        ReleaseDC(nullptr, screen);
    } else {
        Gdiplus::Bitmap in(w.from.c_str());
        if (in.GetLastStatus() != Gdiplus::Ok) return false;
        Gdiplus::Graphics g(&out);
        g.DrawImage(&in, 0, 0, kW, kH);
    }
    Gdiplus::BitmapData d{};
    Gdiplus::Rect all(0, 0, kW, kH);
    if (out.LockBits(&all, Gdiplus::ImageLockModeRead | Gdiplus::ImageLockModeWrite, PixelFormat32bppRGB, &d) != Gdiplus::Ok) return false;
    int64_t sum = 0;
    for (int y = 0; y < kH; ++y) {
        uint8_t* row = static_cast<uint8_t*>(d.Scan0) + ptrdiff_t(d.Stride) * y;
        for (int x = 0; x < kW; ++x) { sum += row[x * 4 + 1]; if (w.filter) tint(row + x * 4, w.filter, x, y); }
    }
    out.UnlockBits(&d);
    if (sum < int64_t(kW) * kH / 4) return false;  // all black: Windows gave no picture
    CLSID png;
    return pngEncoder(&png) && out.Save(w.to.c_str(), &png, nullptr) == Gdiplus::Ok;
}
DWORD WINAPI threadMain(void* p) {
    Work* w = static_cast<Work*>(p);
    const HMODULE self = w->self;
    ULONG_PTR token = 0;
    Gdiplus::GdiplusStartupInput in;
    bool ok = false;
    if (Gdiplus::GdiplusStartup(&token, &in, nullptr) == Gdiplus::Ok) {
        ok = shoot(*w);
        Gdiplus::GdiplusShutdown(token);
    }
    delete w;
    g_done = ok ? 1 : -1;
    g_busy = false;
    FreeLibraryAndExitThread(self, 0);
}
bool start(const std::wstring& from, const std::wstring& to, int filter) {
    if (g_busy.exchange(true)) return false;
    Work* w = new Work{from, to, filter, nullptr};
    if (GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS, reinterpret_cast<LPCWSTR>(&threadMain), &w->self)) {
        if (HANDLE t = CreateThread(nullptr, 0, threadMain, w, 0, nullptr)) { CloseHandle(t); return true; }
        FreeLibrary(w->self);
    }
    delete w;
    g_busy = false;
    return false;
}
int texture(const std::string& file) {
    for (const Tex& t : g_tex) if (t.file == file) return t.id;
    const std::wstring path = dir() + util::toWide(file) + L".png";
    if (!util::fileExists(path)) return -1;  // being written: asked again
    const int id = createTexture(util::toUtf8(path).c_str());
    g_tex.push_back({file, id});
    return id;
}
bool g_applying = false;
void applyFilter() {
    if (g_open < 0 || g_open >= int(g_posts.size())) return;
    Post& p = g_posts[size_t(g_open)];
    const int before = p.filter;
    p.filter = g_filter;
    if (!p.filter || util::fileExists(dir() + util::toWide(shownFile(p)) + L".png")) return save();
    if (start(dir() + util::toWide(p.file) + L".png", dir() + util::toWide(shownFile(p)) + L".png", p.filter)) { g_applying = true; save(); }
    else { p.filter = before; util::notify("One moment: the last picture is still being written"); }
}
void publish() {
    if (g_open < 0 || g_open >= int(g_posts.size())) return;
    Post& p = g_posts[size_t(g_open)];
    if (p.out) return util::notify("Published already: %d likes", likes(p));
    p.out = true;
    p.at = int64_t(time(nullptr));
    p.reach = 40 + rand() % 160 + followers() * 2 + (p.caption.empty() ? 0 : 60) + (p.filter ? 30 : 0);
    save();
    ui::refresh();
    util::notify("Published on Snapmatic");
}
void openPost(int i) {
    g_open = i;
    g_filter = i >= 0 && i < int(g_posts.size()) ? g_posts[size_t(i)].filter : 0;
}
}  // namespace

void take(int delay) {
    if (g_frames >= 0 || g_takeAt > 0) return;
    ui::close();
    g_takeAt = util::now() + delay;
    if (delay) util::toast("Photo in %d s", delay);
}

void tick(double now) {
    if (g_takeAt > 0 && now >= g_takeAt) {
        g_takeAt = 0;
        g_wasClean = ui::settings.cleanMode;
        ui::settings.cleanMode = true;  // a few frames without anything of ours, then the picture
        g_frames = 0;
    }
    if (g_frames >= 0) {
        ++g_frames;
        if (g_frames == 12) {
            const time_t t = time(nullptr);
            tm lt{};
            localtime_s(&lt, &t);
            char name[40];
            strftime(name, sizeof name, "photo-%Y%m%d-%H%M%S", &lt);
            g_pending = name;
            g_applying = false;
            g_done = 0;
            if (!start(L"", dir() + util::toWide(g_pending) + L".png", 0)) g_done = -1;
        }
        if (g_frames > 12 && (g_done.load() || g_frames > 240)) {
            ui::settings.cleanMode = g_wasClean;
            g_frames = -1;
            if (g_done.exchange(0) == 1) {
                Post p;
                p.file = g_pending;
                p.at = int64_t(time(nullptr));
                p.place = locations::areaAt(game::coords(game::me()));
                g_posts.insert(g_posts.begin(), p);
                if (int(g_posts.size()) > kKeep) g_posts.resize(kKeep);  // the list forgets it; the picture stays on the disk
                save();
                openPost(0);
                util::notify("Photo taken: Snapmatic > Last Photo to publish it");
            } else util::notify("The photo couldn't be taken: keep the game in front, in borderless window");
        }
        return;
    }
    if (g_applying && g_done.load()) {
        g_applying = false;
        if (g_done.exchange(0) < 0 && g_open >= 0 && g_open < int(g_posts.size())) { g_posts[size_t(g_open)].filter = g_filter = 0; save(); }
    }
}

void draw() {
    if (!ui::isOpen() || ui::currentMenu() != g_photoMenu || g_open < 0 || g_open >= int(g_posts.size()) || g_applying) return;
    const Post& p = g_posts[size_t(g_open)];
    const int tex = texture(shownFile(p));
    const float a = ui::winAspect(), h = 0.46f, w = h * float(kW) / float(kH) / a, x = 0.62f - w * 0.5f, y = 0.20f;
    ui::rect(x - 0.012f / a, y - 0.052f, w + 0.024f / a, h + 0.16f, 0x0E0B16F0);
    ui::rect(x - 0.012f / a, y - 0.052f, w + 0.024f / a, ui::PY(3), ui::accent());
    ui::text("Snapmatic   " + p.place, x, y - 0.026f, 0.019f, 0xFFFFFFFF, 0);
    if (tex >= 0) drawImage(tex, x, y, w, h, 1.f);
    else ui::text(i18n::tr("Picture missing"), x + w * 0.5f, y + h * 0.5f, 0.02f, 0xFFFFFFFF, 1);
    ui::text(p.caption.empty() ? i18n::tr("No caption") : util::utf8Prefix(p.caption, 70), x, y + h + 0.026f, 0.018f, 0xFFFFFFFF, 0);
    if (!p.out) return ui::text(i18n::tr("Not published"), x, y + h + 0.056f, 0.016f, 0xB8B4C8FF, 0);
    const int n = likes(p);
    std::string line = util::fmt(i18n::tr("%d likes").c_str(), n);
    if (n > 15) {
        const size_t s = size_t(p.reach);
        line += util::fmt("   %s: ", kPeople[s % 8]) + i18n::tr(kSays[(s / 8) % 8]);
    }
    ui::text(line, x, y + h + 0.056f, 0.016f, 0xFF9FC0FF, 0);
}

int buildMenu() {
    load();
    g_photoMenu = ui::create("Photo", "snapmatic_photo");
    ui::get(g_photoMenu).rebuild = [](ui::Menu& m) {
        if (g_open < 0 || g_open >= int(g_posts.size())) { m.info("No photo yet", "Use Take a Photo first."); return; }
        m.list("Filter", &g_filter, {std::begin(kFilters), std::end(kFilters)}, "The original picture is kept.", [] { applyFilter(); }).noSave();
        m.action("Caption...", "What you write under the photo.", [] {
            ui::textInput("Caption:", g_posts[size_t(g_open)].caption, [](const std::string& s) {
                if (g_open < 0 || g_open >= int(g_posts.size())) return;
                g_posts[size_t(g_open)].caption = util::utf8Prefix(util::trim(s), 120);
                save();
            });
        });
        m.action("Publish", "On your Snapmatic feed, for the people of the city. Nothing leaves this PC.", [] { publish(); })
            .val([] { return g_open >= 0 && g_open < int(g_posts.size()) && g_posts[size_t(g_open)].out ? i18n::tr("Published") : std::string(); });
        m.action("Remove from the Feed", "The picture file stays in the snapmatic folder.", [] {
            if (g_open < 0 || g_open >= int(g_posts.size())) return;
            g_posts.erase(g_posts.begin() + g_open);
            g_open = -1;
            save();
            ui::pop();
        });
    };
    g_feedMenu = ui::create("My Feed", "snapmatic_feed");
    ui::get(g_feedMenu).rebuild = [](ui::Menu& m) {
        if (g_posts.empty()) m.info("No photo yet", "Use Take a Photo first.");
        for (int i = 0; i < int(g_posts.size()); ++i) {
            const Post& p = g_posts[size_t(i)];
            m.link(p.caption.empty() ? p.file.substr(6) : util::utf8Prefix(p.caption, 28), g_photoMenu, p.place, [i] { openPost(i); });
            m.val([i] {
                if (i >= int(g_posts.size())) return std::string();
                return g_posts[size_t(i)].out ? util::fmt(i18n::tr("%d likes").c_str(), likes(g_posts[size_t(i)])) : i18n::tr("Not published");
            });
        }
    };
    g_menu = ui::create("Snapmatic", "snapmatic");
    ui::get(g_menu)
        .action("Take a Photo", "The menu closes and the picture is what your screen shows. Freecam works too.", [] { take(0); })
        .action("Take a Photo in 5 s", "Time to strike a pose.", [] { take(5); })
        .link("Last Photo", g_photoMenu, "Filter, caption, publish.", [] { openPost(g_posts.empty() ? -1 : 0); })
        .link("My Feed", g_feedMenu, "Your photos and their likes.")
        .info("Followers", "They come with the likes.", [] { return util::fmt("%d", followers()); });
    ui::get(g_menu).newIn = "1.32.0";
    return g_menu;
}
}  // namespace snap
