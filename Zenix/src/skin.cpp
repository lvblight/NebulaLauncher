// Zenix - the Modern menu style's shapes and icons, drawn here rather than shipped as pictures.
//
// The overlay only knows rectangles, text and image files. A rounded corner, a page icon or the header is painted once
// with GDI+ at the exact size and colour it is needed in, saved as a small PNG in Zenix\ui_cache, and shown from then
// on; the next start finds the file and paints nothing. Painting and saving happen on a thread of this module's own, so
// the game's frame never waits: until a picture is ready its getter says -1 and the menu draws a plain rectangle.
#include "kerosene.h"

#ifdef _MSC_VER
#include <objidl.h>
#include <algorithm>
namespace Gdiplus { using std::max; using std::min; }
#include <gdiplus.h>
#pragma comment(lib, "gdiplus.lib")
#pragma comment(lib, "ole32.lib")
#include <condition_variable>
#include <deque>
#include <map>
#include <mutex>
#include <thread>

namespace skin {
namespace {
constexpr int kVersion = 7;      // part of every file's name: a change to the painting makes new files
constexpr int kMostTextures = 500;  // a texture stays with ViceHook for good, so a session makes only so many

struct Job { Kind kind; int w, h, r; uint32_t c1, c2; std::string file; };
std::map<std::string, int> g_ready;  // file -> texture; -1: being painted, -2: failed
std::deque<Job> g_jobs;
std::deque<std::string> g_done;
std::mutex g_lock;
bool g_running = false;
int g_made = 0;

Gdiplus::Color col(uint32_t rgba, float a = 1.f) {
    return Gdiplus::Color(BYTE(float(rgba & 0xFF) * a), BYTE(rgba >> 24), BYTE(rgba >> 16), BYTE(rgba >> 8));
}
void roundPath(Gdiplus::GraphicsPath& p, float x, float y, float w, float h, float r, int corners) {
    const float d = r * 2.f;
    p.StartFigure();
    if (corners & 1) p.AddArc(x, y, d, d, 180, 90); else p.AddLine(x, y, x, y);
    if (corners & 2) p.AddArc(x + w - d, y, d, d, 270, 90); else p.AddLine(x + w, y, x + w, y);
    if (corners & 4) p.AddArc(x + w - d, y + h - d, d, d, 0, 90); else p.AddLine(x + w, y + h, x + w, y + h);
    if (corners & 8) p.AddArc(x, y + h - d, d, d, 90, 90); else p.AddLine(x, y + h, x, y + h);
    p.CloseFigure();
}
void glow(Gdiplus::Graphics& g, float cx, float cy, float rx, float ry, uint32_t c, float a) {
    Gdiplus::GraphicsPath p;
    p.AddEllipse(cx - rx, cy - ry, rx * 2.f, ry * 2.f);
    Gdiplus::PathGradientBrush b(&p);
    b.SetCenterColor(col(c, a));
    Gdiplus::Color edge = col(c, 0.f);
    int n = 1;
    b.SetSurroundColors(&edge, &n);
    b.SetBlendBellShape(1.f, 1.f);
    g.FillPath(&b, &p);
}

// Page icons, on a 24 x 24 grid, two units thick: drawn for Zenix.
void paintIcon(Gdiplus::Graphics& g, int kind, uint32_t c) {
    using namespace Gdiplus;
    Pen pen(col(c), 2.f);
    pen.SetLineJoin(LineJoinRound);
    pen.SetStartCap(LineCapRound);
    pen.SetEndCap(LineCapRound);
    SolidBrush fill(col(c));
    auto line = [&](float a, float b, float d, float e) { g.DrawLine(&pen, a, b, d, e); };
    auto ring = [&](float x, float y, float r) { g.DrawEllipse(&pen, x - r, y - r, r * 2, r * 2); };
    auto dot = [&](float x, float y, float r) { g.FillEllipse(&fill, x - r, y - r, r * 2, r * 2); };
    auto poly = [&](std::initializer_list<PointF> pts, bool closed, bool filled = false) {
        std::vector<PointF> v(pts);
        if (filled) g.FillPolygon(&fill, v.data(), INT(v.size()));
        if (closed) g.DrawPolygon(&pen, v.data(), INT(v.size()));
        else g.DrawLines(&pen, v.data(), INT(v.size()));
    };
    auto box = [&](float x, float y, float w, float h, float r) { GraphicsPath p; roundPath(p, x, y, w, h, r, 15); g.DrawPath(&pen, &p); };
    switch (kind) {
    case Player: ring(12, 8, 4); g.DrawArc(&pen, 4.f, 14.f, 16.f, 14.f, 180.f, 180.f); break;
    case Weapons: ring(12, 12, 6.5f); line(12, 2.5f, 12, 7); line(12, 17, 12, 21.5f); line(2.5f, 12, 7, 12); line(17, 12, 21.5f, 12); dot(12, 12, 1.4f); break;
    case Vehicle: poly({{3, 16}, {3, 12}, {6, 11}, {8, 6.5f}, {16, 6.5f}, {18, 11}, {21, 12}, {21, 16}}, true); line(6, 11, 18, 11); dot(7.5f, 17, 2.4f); dot(16.5f, 17, 2.4f); break;
    case Teleport: {
        GraphicsPath p;
        p.AddArc(5.f, 3.f, 14.f, 14.f, 150.f, 240.f);
        p.AddLine(18.06f, 13.5f, 12.f, 21.5f);
        p.CloseFigure();
        g.DrawPath(&pen, &p);
        dot(12, 10, 2.3f);
        break;
    }
    case Spawner: box(3.5f, 3.5f, 17, 17, 4); line(12, 8, 12, 16); line(8, 12, 16, 12); break;
    case World: ring(12, 12, 9); line(3, 12, 21, 12); g.DrawEllipse(&pen, 8.f, 3.f, 8.f, 18.f); break;
    case Npc: ring(8.5f, 8.5f, 3.2f); g.DrawArc(&pen, 2.5f, 14.f, 12.f, 11.f, 180.f, 180.f); ring(17, 9.5f, 2.4f); g.DrawArc(&pen, 13.f, 14.5f, 9.f, 9.f, 235.f, 125.f); break;
    case Visuals: g.DrawArc(&pen, 2.f, 6.f, 20.f, 18.f, 205.f, 130.f); g.DrawArc(&pen, 2.f, 0.f, 20.f, 18.f, 25.f, 130.f); ring(12, 12, 3); break;
    case Camera: box(2.5f, 7, 13, 11, 2.5f); poly({{15.5f, 11}, {21.5f, 7.8f}, {21.5f, 17.2f}, {15.5f, 14}}, true); break;
    case Mission: line(6, 3, 6, 21); poly({{6, 4}, {19, 4}, {15.5f, 8.5f}, {19, 13}, {6, 13}}, true); break;
    case Police: poly({{12, 2.8f}, {20, 5.5f}, {20, 11.5f}, {17, 17.5f}, {12, 21.2f}, {7, 17.5f}, {4, 11.5f}, {4, 5.5f}}, true); poly({{8.5f, 11.5f}, {11, 14}, {15.5f, 9}}, false); break;
    case Lab: poly({{9.5f, 3}, {9.5f, 9.5f}, {4, 19.5f}, {5.2f, 21}, {18.8f, 21}, {20, 19.5f}, {14.5f, 9.5f}, {14.5f, 3}}, false); line(8, 3, 16, 3); line(7, 15.5f, 17, 15.5f); break;
    case Addons: box(3, 3, 7.5f, 7.5f, 2); box(13.5f, 3, 7.5f, 7.5f, 2); box(3, 13.5f, 7.5f, 7.5f, 2); line(17.25f, 14, 17.25f, 20.5f); line(14, 17.25f, 20.5f, 17.25f); break;
    case Settings: line(3, 7, 21, 7); line(3, 17, 21, 17); { SolidBrush b(col(c)); g.FillEllipse(&b, 12.5f, 3.8f, 6.4f, 6.4f); g.FillEllipse(&b, 5.1f, 13.8f, 6.4f, 6.4f); } break;
    case Star: poly({{12, 2.8f}, {14.8f, 8.9f}, {21.4f, 9.6f}, {16.5f, 14.1f}, {17.9f, 20.6f}, {12, 17.3f}, {6.1f, 20.6f}, {7.5f, 14.1f}, {2.6f, 9.6f}, {9.2f, 8.9f}}, true, true); break;
    case Clock: ring(12, 12, 9); poly({{12, 6.5f}, {12, 12}, {16, 14}}, false); break;
    case Search: ring(10.5f, 10.5f, 6.5f); line(15.5f, 15.5f, 21, 21); break;
    case Profile: box(4, 3, 16, 18, 3); line(8, 8.5f, 16, 8.5f); line(8, 12.5f, 16, 12.5f); line(8, 16.5f, 12.5f, 16.5f); break;
    case Plus: line(12, 4.5f, 12, 19.5f); line(4.5f, 12, 19.5f, 12); break;
    case Bolt: poly({{13.5f, 2.5f}, {5.5f, 13.5f}, {11, 13.5f}, {9.8f, 21.5f}, {18.5f, 10}, {12.8f, 10}}, true, true); break;
    case Mic: box(8.5f, 2.8f, 7, 11.5f, 3.5f); g.DrawArc(&pen, 5.f, 6.f, 14.f, 12.f, 0.f, 180.f); line(12, 18, 12, 21.5f); line(8.5f, 21.5f, 15.5f, 21.5f); break;
    case Note: line(9, 17.5f, 9, 5); line(9, 5, 19, 3); line(19, 3, 19, 15.5f); dot(6.5f, 17.8f, 2.9f); dot(16.5f, 15.8f, 2.9f); break;
    case Photo: box(2.5f, 6.5f, 19, 13.5f, 3); ring(12, 13.2f, 3.7f); poly({{8, 6.5f}, {9.5f, 3.8f}, {14.5f, 3.8f}, {16, 6.5f}}, false); break;
    case Boat: poly({{2.5f, 14}, {21.5f, 14}, {18, 19.5f}, {6, 19.5f}}, true); poly({{7, 14}, {9, 9.5f}, {16, 9.5f}, {17.5f, 14}}, false); line(12, 9.5f, 12, 4.5f); break;
    case Bike: ring(5.6f, 16, 3.6f); ring(18.4f, 16, 3.6f); poly({{5.6f, 16}, {10, 10.5f}, {15.5f, 10.5f}, {18.4f, 16}}, false); line(15.5f, 10.5f, 14, 6.5f); line(14, 6.5f, 17, 6.5f); line(7, 9.5f, 11, 9.5f); break;
    case Cart: poly({{2.5f, 4}, {5.5f, 4}, {8, 15}, {18, 15}, {20.5f, 7.5f}, {6.4f, 7.5f}}, false); dot(9.5f, 19, 1.9f); dot(16.5f, 19, 1.9f); break;
    case Shield: poly({{12, 2.8f}, {20, 5.5f}, {20, 11.5f}, {17, 17.5f}, {12, 21.2f}, {7, 17.5f}, {4, 11.5f}, {4, 5.5f}}, true); line(12, 7.5f, 12, 16.5f); line(8, 12, 16, 12); break;
    case Dice: box(3.5f, 3.5f, 17, 17, 4); dot(8, 8, 1.6f); dot(16, 8, 1.6f); dot(12, 12, 1.6f); dot(8, 16, 1.6f); dot(16, 16, 1.6f); break;
    default: dot(12, 12, 3); break;
    }
}

bool paint(const Job& j) {
    using namespace Gdiplus;
    Bitmap bmp(j.w, j.h, PixelFormat32bppARGB);
    Graphics g(&bmp);
    g.SetSmoothingMode(SmoothingModeAntiAlias);
    g.SetPixelOffsetMode(PixelOffsetModeHalf);
    g.Clear(Color(0, 0, 0, 0));
    const float w = float(j.w), h = float(j.h), r = float(j.r);
    switch (j.kind) {
    case Corner0: case Corner1: case Corner2: case Corner3: {  // a quarter of a disc: top left, top right, bottom right, bottom left
        const float cx = j.kind == Corner0 || j.kind == Corner3 ? w : 0.f, cy = j.kind == Corner0 || j.kind == Corner1 ? h : 0.f;
        SolidBrush b(col(j.c1));
        g.FillEllipse(&b, cx - w, cy - h, w * 2.f, h * 2.f);
        break;
    }
    case Header: {  // c1, c2: the theme's accents, over a near-black violet
        GraphicsPath p;
        roundPath(p, 0, 0, w, h, r, 3);
        g.SetClip(&p);
        LinearGradientBrush base(PointF(0, -1), PointF(0, h + 1), Color(255, 27, 20, 48), Color(255, 13, 11, 22));
        g.FillRectangle(&base, 0.f, 0.f, w, h);
        // The scenery (art\\menu.png, rendered in Blender: tools/models/art.py), covering the header, with the accents over it.
        Bitmap art((util::dataDir() + L"art\\menu.png").c_str());
        const bool has = art.GetLastStatus() == Ok && art.GetWidth() > 8 && art.GetHeight() > 8;
        if (has) {
            const float iw = float(art.GetWidth()), ih = float(art.GetHeight()), k = std::max(w / iw, h / ih), sw = w / k, sh = h / k;
            g.SetInterpolationMode(InterpolationModeHighQualityBicubic);
            g.DrawImage(&art, RectF(0, 0, w, h), (iw - sw) * 0.62f, (ih - sh) * 0.5f, sw, sh, UnitPixel);
            LinearGradientBrush dark(PointF(-1, 0), PointF(w * 0.62f + 1, 0), Color(190, 9, 7, 20), Color(0, 9, 7, 20));  // the name reads on it
            dark.SetWrapMode(WrapModeTileFlipXY);
            g.FillRectangle(&dark, 0.f, 0.f, w * 0.62f, h);
            LinearGradientBrush foot(PointF(0, h * 0.55f), PointF(0, h + 1), Color(0, 9, 7, 20), Color(190, 9, 7, 20));
            g.FillRectangle(&foot, 0.f, h * 0.56f, w, h * 0.44f);
        }
        glow(g, w * 0.08f, h * 0.1f, w * 0.46f, h * 1.25f, j.c1, has ? 0.22f : 0.44f);
        glow(g, w * 0.95f, h * 0.0f, w * 0.50f, h * 1.35f, j.c2, has ? 0.12f : 0.52f);
        LinearGradientBrush edge(PointF(-1, 0), PointF(w + 1, 0), col(j.c1, 0.9f), col(j.c2, 0.9f));
        g.FillRectangle(&edge, 0.f, h - std::max(1.f, h * 0.016f), w, std::max(1.f, h * 0.016f));
        g.ResetClip();
        // The clip has hard edges: the two corners again, smooth, by taking the outside away.
        GraphicsPath out(FillModeAlternate);
        out.AddRectangle(RectF(-2, -2, w + 4, h + 4));
        out.AddPath(&p, FALSE);
        g.SetCompositingMode(CompositingModeSourceCopy);
        SolidBrush none(Color(0, 0, 0, 0));
        g.FillPath(&none, &out);
        break;
    }
    case Selection: {
        GraphicsPath p;
        roundPath(p, 0.5f, 0.5f, w - 1.f, h - 1.f, r, 15);
        LinearGradientBrush b(PointF(-1, 0), PointF(w + 1, 0), col(j.c1, 0.62f), col(j.c2, 0.26f));
        g.FillPath(&b, &p);
        LinearGradientBrush e(PointF(-1, 0), PointF(w + 1, 0), col(j.c1, 0.95f), col(j.c2, 0.45f));
        LinearGradientBrush shine(PointF(0, -1), PointF(0, h * 0.55f), Color(46, 255, 255, 255), Color(0, 255, 255, 255));
        shine.SetWrapMode(WrapModeTileFlipXY);
        g.SetClip(&p);
        g.FillRectangle(&shine, 0.f, 0.f, w, h * 0.54f);
        g.ResetClip();
        Pen pen(&e, 1.f);
        g.DrawPath(&pen, &p);
        GraphicsPath bar;
        const float bw = std::max(3.f, h * 0.09f), bh = h * 0.46f;
        roundPath(bar, h * 0.13f, (h - bh) * 0.5f, bw, bh, bw * 0.5f, 15);
        SolidBrush s(col(j.c1));
        g.FillPath(&s, &bar);
        break;
    }
    case Emblem: {  // the Z of Zenix on a rounded tile
        GraphicsPath p;
        roundPath(p, 0.5f, 0.5f, w - 1.f, h - 1.f, w * 0.26f, 15);
        LinearGradientBrush b(PointF(0, 0), PointF(w, h), col(j.c1), col(j.c2));
        g.FillPath(&b, &p);
        PointF z[] = {{.27f * w, .26f * h}, {.74f * w, .26f * h}, {.74f * w, .38f * h}, {.47f * w, .62f * h}, {.74f * w, .62f * h},
                      {.74f * w, .75f * h}, {.26f * w, .75f * h}, {.26f * w, .63f * h}, {.53f * w, .39f * h}, {.27f * w, .39f * h}};
        SolidBrush s(Color(255, 12, 10, 22));
        g.FillPolygon(&s, z, 10);
        break;
    }
    case Icon:
        g.ScaleTransform(w / 24.f, h / 24.f);
        paintIcon(g, j.r, j.c1);
        break;
    case Tile: {  // a page's icon, white on a tile of its own colour
        GraphicsPath p;
        roundPath(p, 0.5f, 0.5f, w - 1.f, h - 1.f, w * 0.29f, 15);
        LinearGradientBrush b(PointF(0, -1), PointF(w * 0.35f, h + 1), col(j.c1), col(j.c2));
        b.SetWrapMode(WrapModeTileFlipXY);
        g.FillPath(&b, &p);
        LinearGradientBrush e(PointF(0, -1), PointF(0, h + 1), Color(120, 255, 255, 255), Color(20, 255, 255, 255));
        Pen pen(&e, 1.f);
        g.DrawPath(&pen, &p);
        g.TranslateTransform(w * 0.18f, h * 0.18f);
        g.ScaleTransform(w * 0.64f / 24.f, h * 0.64f / 24.f);
        paintIcon(g, j.r, 0xFFFFFFFF);
        break;
    }
    case Shadow:  // a soft dark halo, stretched behind the whole menu
        for (int i = 0; i < 22; ++i) {
            GraphicsPath p;
            const float in = w * 0.0085f * float(i);
            roundPath(p, in, in, w - in * 2.f, h - in * 2.f, w * 0.2f - in * 0.5f, 15);
            SolidBrush b(col(j.c1, 0.040f));
            g.FillPath(&b, &p);
        }
        break;
    case Sheen: {  // the accents' light falling from the header onto the page
        LinearGradientBrush b(PointF(-1, 0), PointF(w + 1, 0), col(j.c1), col(j.c2));
        g.FillRectangle(&b, 0.f, 0.f, w, h);
        BitmapData d;
        Rect all(0, 0, j.w, j.h);
        if (bmp.LockBits(&all, ImageLockModeRead | ImageLockModeWrite, PixelFormat32bppARGB, &d) == Ok) {
            for (int y = 0; y < j.h; ++y) {
                const float k = 1.f - float(y) / float(std::max(1, j.h - 1));
                for (int x = 0; x < j.w; ++x) reinterpret_cast<BYTE*>(d.Scan0)[y * d.Stride + x * 4 + 3] = BYTE(255.f * k * k);
            }
            bmp.UnlockBits(&d);
        }
        break;
    }
    }
    static const CLSID kPng = {0x557cf406, 0x1a04, 0x11d3, {0x9a, 0x73, 0x00, 0x00, 0xf8, 0x1e, 0xf3, 0x2e}};
    const std::wstring path = util::dataDir() + L"ui_cache\\" + util::toWide(j.file), part = path + L".part";
    if (bmp.Save(part.c_str(), &kPng, nullptr) != Ok) return false;
    return MoveFileExW(part.c_str(), path.c_str(), MOVEFILE_REPLACE_EXISTING) != 0;
}

void run(HMODULE self) {
    ULONG_PTR token = 0;
    Gdiplus::GdiplusStartupInput in;
    const bool ok = Gdiplus::GdiplusStartup(&token, &in, nullptr) == Gdiplus::Ok;
    for (;;) {
        Job j;
        {
            std::lock_guard<std::mutex> l(g_lock);
            if (g_jobs.empty()) { g_running = false; break; }
            j = g_jobs.front();
            g_jobs.pop_front();
        }
        const bool made = ok && paint(j);
        std::lock_guard<std::mutex> l(g_lock);
        g_done.push_back(made ? j.file : "!" + j.file);
    }
    if (ok) Gdiplus::GdiplusShutdown(token);
    FreeLibraryAndExitThread(self, 0);  // the module stays loaded until here, whatever the plugin host does meanwhile
}
DWORD WINAPI threadMain(LPVOID self) { run(static_cast<HMODULE>(self)); return 0; }
}  // namespace

void tick() {  // UI fiber: what the thread finished becomes textures, a few a frame
    for (int i = 0; i < 4; ++i) {
        std::string f;
        {
            std::lock_guard<std::mutex> l(g_lock);
            if (g_done.empty()) return;
            f = g_done.front();
            g_done.pop_front();
        }
        if (f[0] == '!') { g_ready[f.substr(1)] = -2; continue; }
        const int t = createTexture(util::toUtf8(util::dataDir() + L"ui_cache\\" + util::toWide(f)).c_str());
        g_ready[f] = t >= 0 ? t : -2;
    }
}

int get(Kind kind, int w, int h, int r, uint32_t c1, uint32_t c2) {
    if (w < 1 || h < 1 || w > 4096 || h > 1024) return -1;
    const std::string file = util::fmt("s%d_%d_%dx%d_%d_%08x_%08x.png", kVersion, int(kind), w, h, r, c1, c2);
    auto it = g_ready.find(file);
    if (it != g_ready.end()) return it->second;
    if (g_made >= kMostTextures) return -1;
    if (g_made++ == 0) CreateDirectoryW((util::dataDir() + L"ui_cache").c_str(), nullptr);
    g_ready[file] = -1;
    std::lock_guard<std::mutex> l(g_lock);
    if (util::fileExists(util::dataDir() + L"ui_cache\\" + util::toWide(file))) {
        g_done.push_back(file);
        return -1;
    }
    g_jobs.push_back({kind, w, h, r, c1, c2, file});
    if (g_running) return -1;
    HMODULE self = nullptr;
    GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS, reinterpret_cast<LPCWSTR>(&threadMain), &self);
    if (HANDLE t = CreateThread(nullptr, 0, threadMain, self, 0, nullptr)) {
        SetThreadPriority(t, THREAD_PRIORITY_BELOW_NORMAL);
        CloseHandle(t);
        g_running = true;
    } else if (self) FreeLibrary(self);
    return -1;
}
}  // namespace skin
#else  // the simulator on Linux: plain rectangles
namespace skin {
void tick() {}
int get(Kind, int, int, int, uint32_t, uint32_t) { return -1; }
}  // namespace skin
#endif
