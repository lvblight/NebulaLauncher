// Kerosene - entry point. Two script fibers: the UI fiber (input, menu, per-frame features, HUD) never
// waits; the worker fiber (jobs.cpp) runs anything that has to wait for the game. Only one copy of Kerosene runs a
// game (instance.cpp): any other copy's UI fiber waits in instance::waitForTurn and does nothing.
#include "kerosene.h"

#include <chrono>

HMODULE g_module = nullptr;
bool g_unloaded = false;

// The version, where update.bat and install.bat /list read it from Kerosene.asi without loading it (older builds are
// read by their "v<version>" string). Kept in the file by the linker's /include below.
extern "C" {
extern const char kerosene_version_marker[];
const char kerosene_version_marker[] = "KEROSENE-VERSION:" KEROSENE_VERSION_STRING ":";
}
#ifdef _MSC_VER
#pragma comment(linker, "/include:kerosene_version_marker")
#endif

namespace {
bool g_performancePanelKeyReady = true;

// VODKA assigns Insert to ViceHook's Reload Plugins command. Free just that keyboard key
// (after a sidecar backup) so the requested Zenix panel can use it; the controller combo remains.
void reserveVodkaPerformancePanelKey() {
    if (ui::layer() != ui::Layer::Vodka || ui::vhKey(1) != VK_INSERT) return;
    if (!ui::vhKeysChangeable()) {
        g_performancePanelKeyReady = false;
        util::notify("%s", i18n::tr("Zenix cannot use Insert because ViceHook keeps it for plugin reload; update ViceHook to enable the panel.").c_str());
        return;
    }
    const std::wstring ini = util::moduleDir() + L"ViceHook.ini";
    const std::wstring backup = ini + L".before-zenix-insert";
    if (util::fileExists(ini) && !util::fileExists(backup) && !CopyFileW(ini.c_str(), backup.c_str(), TRUE)) {
        g_performancePanelKeyReady = false;
        util::notify("%s", i18n::tr("Zenix could not back up ViceHook.ini; Insert was left unchanged.").c_str());
        return;
    }
    if (!ui::vhSetKey(1, 0)) {
        g_performancePanelKeyReady = false;
        util::notify("%s", i18n::tr("Zenix could not move ViceHook's keyboard reload key; Insert was left unchanged.").c_str());
        return;
    }
    util::notify("%s", i18n::tr("Insert now opens the Zenix performance panel. ViceHook keyboard reload is disabled; its pad combo still works.").c_str());
}

// ---- Per-frame timings (0.11.1, settings.ini perf_log=1) -------------------------------------------------------------
// What each of Kerosene's per-frame steps costs on the game's script thread, logged every 10 s (ViceHook.log, "perf:"):
// the whole frame's average and worst, and the five steps that took the most. Off: nothing is timed (one flag read a step).
namespace perf {
bool g_on = false;
struct Step { const char* name; double sum, worst; };
Step g_steps[64];
int g_count = 0;
double g_frameSum = 0, g_frameWorst = 0, g_since = -1;
int g_frames = 0;
std::chrono::steady_clock::time_point g_frameStart;
void addMs(const char* name, double ms) {
    for (int i = 0; i < g_count; ++i)
        if (g_steps[i].name == name) {
            g_steps[i].sum += ms;
            g_steps[i].worst = std::max(g_steps[i].worst, ms);
            return;
        }
    if (g_count < 64) g_steps[g_count++] = {name, ms, ms};
}
void add(const char* name, std::chrono::steady_clock::time_point t0) {
    addMs(name, std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count());
}
void frameStart() { if (g_on) g_frameStart = std::chrono::steady_clock::now(); }
void frameEnd(double now) {
    if (!g_on) return;
    const double ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - g_frameStart).count();
    g_frameSum += ms;
    g_frameWorst = std::max(g_frameWorst, ms);
    ++g_frames;
    if (g_since < 0) g_since = now;
    if (now - g_since < 10.0 || g_frames == 0) return;
    Step top[5] = {};
    for (int i = 0; i < g_count; ++i) {
        Step s = g_steps[i];
        for (int k = 0; k < 5; ++k)
            if (!top[k].name || s.sum > top[k].sum) std::swap(s, top[k]);
    }
    std::string line;
    for (const Step& t : top)
        if (t.name) line += util::fmt("%s%s %.3f ms avg, %.2f worst", line.empty() ? "" : "; ", t.name, t.sum / g_frames, t.worst);
    util::log("perf: %d frames in %.0f s (%.1f a second): Kerosene %.3f ms a frame on average, %.2f ms at worst. Most: %s", g_frames,
              now - g_since, g_frames / (now - g_since), g_frameSum / g_frames, g_frameWorst, line.c_str());
    g_count = 0;
    g_frameSum = g_frameWorst = 0;
    g_frames = 0;
    g_since = now;
}
}  // namespace perf
#define PERF(name, call) \
    do { \
        if (!perf::g_on) { call; break; } \
        const auto perfT0_ = std::chrono::steady_clock::now(); \
        call; \
        perf::add(name, perfT0_); \
    } while (0)

// The menu (0.11.0 reorganized): eleven pages on one screen, in the order they're reached for. Player holds what's about
// you (Wardrobe, Model Changer and Animations too), Vehicle what's about the car you're in, Teleport every way to move
// yourself, Spawner every way to make someone or something appear, World the world (Time & Weather too). Each feature
// is in one place; Addons shows only while there's an addon.
void buildMenus() {
    const int home = ui::create("Zenix", "main_menu");  // id 0: where the menu opens
    const int wardrobeM = wardrobe::buildMenu();
    const int animsM = anims::buildMenu();
    const int modelChangerM = peds::buildMenu();
    const int playerM = player::buildMenu(wardrobeM, modelChangerM, animsM);
    const int weaponsM = weapons::buildMenu();
    const int vehicleM = vehicles::buildOptions();
    const int locs = locations::buildMenu();
    const int teleportM = bookmarks::buildMenu();
    const int vspawner = vehicles::buildSpawner();
    const int guardsM = bodyguards::buildMenu();
    const int spawnerM = ui::create("Spawner", "spawner");
    const int timeM = world::buildTime();
    const int worldM = world::buildWorld(timeM);
    const int npcM = npc::buildMenu();
    const int visualsM = visuals::buildMenu();
    const int creator = freecam::buildMenu();
    const int mission = world::buildMission();
    const int policeM = police::buildMenu();
    const int cartelM = cartel::buildMenu();
    const int asterM = aster::buildMenu();
    const int funM = fun::buildMenu();
    const int assistantM = assistant::buildMenu();
    const int musicM = music::buildMenu();
    const int snapM = snap::buildMenu();
    const int addonsM = addons::buildMenu();
    const int settingsM = settingsm::buildMenu();
    const int quickM = quick::buildMenu();
    ui::get(quickM).newIn = "1.21.0";
    (void)locs;

    ui::get(spawnerM)
        .link("Vehicle Spawner", vspawner, "Every vehicle in the game by category, police, coast guard, military and taxi versions, "
              "no trackers, spawn inside, despawn previous, placement.")
        .link("Yacht", yacht::buildMenu(), "Zenix's own 72 m yacht: walk its decks, land a helicopter, swim in its pool, take the helm.")
        .link("Motocross", sanchez::buildMenu(), "The game's off-road bikes in all their versions: try them and save the one you want.")
        .link("Market", market::buildMenu(), "Buy cars and homes with your story money, and trade made-up coins.")
        .link("Ped Spawner", peds::spawnerMenu(), "Any ped in front of you: story characters, police, gangs, animals, by "
              "category or by name, and dressed as you like.")
        .link("Bodyguards", guardsM, "Armed guards that follow you, ride with you and fight anyone who comes for you.");
    ui::get(creator)
        .toggle("Clean Recording Mode", &ui::settings.cleanMode,
                "For OBS: while the menu is closed, Kerosene draws nothing (no marker, freecam bar or notifications). Hotkey: "
                "Settings > Hotkeys.")
        .noSave();  // always starts off, so a fresh game never hides the menu's notifications
    ui::get(home).rebuild = [=](ui::Menu& m) {
        m.link("Quick Access", quickM, "Your favorites, a search over every option, what you used last, and profiles that bring "
               "all your options back at once.");
        m.link("Player", playerM, "God mode, health and abilities, the wanted level and heat, movement (noclip, run speed, super "
               "jump), your clothes, becoming anyone, animations, first person, cash, Jason and Lucia.")
            .link("Weapons", weaponsM, "Every weapon by name, loadouts, infinite ammo, explosive rounds and gun modes.")
            .link("Vehicle", vehicleM, "Repair and flip, Auto Drive, Vehicle Modifications (paint, presets, a police siren, nitrous), performance, "
                  "Grip, Vehicle Jump, fuel and keys, the speedometer.")
            .link("Teleport", teleportM, "The waypoint, Undo Last Teleport, 1,400+ named places, your saved locations, coordinates.")
            .link("Spawner", spawnerM, "Vehicles, peds and bodyguards.")
            .link("World", worldM, "Time and weather, clear the area, freeze traffic, riot mode, traffic and peds, gravity, "
                  "reveal the map.")
            .link("NPC Inspector", npcM, "Director mode: scan, select and mark the peds around you, then command them, give them "
                  "weapons or dress them.")
            .link("Visuals", visualsM, "ESP for peds and vehicles, waypoint marker, crosshair, game minimap blips, overlay radar, "
                  "info panel, hide from capture.")
            .link("Creator & Freecam", creator, "Ghost Observer, detached freecam, clean recording mode.")
            .link("Mission", mission, "Force a mission fail.")
            .link("Police Mode", policeM, "Go on duty, stop and search people, escort and book suspects, answer callouts, and use a station locker.")
            .link("Fun", funM, "Chaos roulette, dancing crowds, kangaroo traffic, one punch, human bowling.")
            .link("Aster", asterM, "Become an armoured energy fighter: transformations, a beam, throws and shockwaves on the pad.")
            .link("Mobile Lab", cartelM, "Buy a camper, cook your own recipe in the back, grow plants, sell to buyers, hire couriers. The police can find you.")
            .link("Voice Assistant", assistantM, "Speak to it: it drives you to a place, tells the time, the weather, the traffic, where you are and more.")
            .link("Car Radio: Spotify", musicM, "Your own music while you drive, from your Spotify account or any player on this PC.")
            .link("Snapmatic", snapM, "Take photos, add a filter and a caption, publish them and watch the likes come in.");
        if (addons::known() > 0)
            m.link("Addons", addonsM, "Pages added by other plugins that use Kerosene's addon API.");
        m.link("Settings", settingsM, "Appearance, language, hotkeys (keyboard and controller), "
               "Remember Options, NEW tags, experimental options, turn everything off.");
    };
}

void uiMain() {
    // One UI per copy: a host that starts this script twice gets one menu, not two that both act on every key.
    static bool started = false;
    if (started) {
        util::log("UI script started a second time in this copy: the second one stops");
        return;
    }
    started = true;
    instance::waitForTurn();  // another copy of Kerosene may already run this game: then nothing below runs
    srand(GetTickCount());
    settingsm::load();
    reserveVodkaPerformancePanelKey();
    {
        util::Ini ini;
        ini.load(util::dataDir() + L"settings.ini");
        perf::g_on = ini.geti("perf_log", 0) != 0;
        if (perf::g_on) {
            util::log("perf: perf_log=1: Kerosene's per-frame steps are timed and logged every 10 s");
            // ViceHook 0.3.4 times its own share too (the overlay's repaints, keys and pads): one switch for both.
            if (HMODULE vh = GetModuleHandleW(L"ViceHook.dll"))
                if (auto on = reinterpret_cast<void (*)(BOOL)>(reinterpret_cast<void*>(GetProcAddress(vh, "setPerfLog"))))
                    on(TRUE);
        }
    }
    keybinds::load();
    quick::load();
    remember::load();
    speedometer::load();
    visuals::load();
    crashguard::install();
    models::load();
    soundmod::load();
    bookmarks::load();
    locations::load();
    buildMenus();
    remember::snapshotDefaults();  // every module has loaded its own settings: what the rows hold now is their default

    // One log line for the start (the notification says the same, so it isn't logged a second time).
    const uint32_t ver = getGameVersion();
    const std::string key = ui::keyName(ui::hotkey(ui::Hotkey::Menu));
    util::log("v%s ready (game %u, ViceHook %06X, %s): %s opens the menu", KEROSENE_VERSION_STRING, ver, getHookVersion(),
              ui::layerName(), key.c_str());
    if (ver != KEROSENE_GAME_BUILD)
        util::toast("Zenix v%s: untested game build %u (made for " KEROSENE_GAME_BUILD_STR ")", KEROSENE_VERSION_STRING, ver);
    else
        util::toast("Zenix v%s ready: %s opens the menu (pad: %s)", KEROSENE_VERSION_STRING, key.c_str(),
                    ui::padComboName(ui::padCombo(ui::Hotkey::Menu)).c_str());

    bool recovered = false;
    double last = util::now();
    for (;;) {
        const double now = util::now();
        const float dt = float(std::min(0.1, std::max(0.0, now - last)));
        last = now;
        if (!instance::heartbeat(now)) {  // another copy took this game over: stand by until it's ours again
            instance::waitForTurn();
            last = util::now();
            continue;
        }
        if (!g_unloaded) {
            perf::frameStart();
            if (!recovered && game::me().valid()) {
                freecam::recoverAfterReload();
                noclip::recoverAfterReload();
                recovered = true;
            }
            PERF("pads::tick", pads::tick());       // the pad reader's log lines; the game's GameInput filter (pads.cpp)
            PERF("ui::tick", ui::tick(now, dt));  // input first: features below read this frame's keys
            if (ui::layer() == ui::Layer::Vodka && g_performancePanelKeyReady && ui::keyPressed(VK_INSERT) &&
                !ui::textInputActive() && !ui::capturingKey()) {
                const bool swallowed = pads::blockKey(VK_INSERT);
                visuals::togglePerformancePanel();
                if (!swallowed) util::notify("%s", i18n::tr("Zenix could not capture Insert from this runtime; another Insert listener may also react").c_str());
            }
            if (ui::hotkeyPressed(ui::Hotkey::CleanMode)) {
                ui::settings.cleanMode = !ui::settings.cleanMode;
                if (!ui::settings.cleanMode) util::notify("Clean recording mode off");
            }
            // Reload Plugins' pad combo (0.11.0): its key is ViceHook's own, which reloads by itself.
            if (ui::hotkeyPressed(ui::Hotkey::ReloadPlugins)) {
                util::log("hotkeys: Reload Plugins (pad)");
                if (!ui::vhReload())
                    util::notify("This ViceHook.dll can't reload on a pad combo: install Kerosene 0.11.0's ViceHook.dll (update.bat)");
            }
            PERF("keybinds::tick", keybinds::tick(now));  // Key Bindings (0.11.0): after the menu, which had this frame's keys first
            PERF("bookmarks::tickHotkeys", bookmarks::tickHotkeys());
            PERF("models::validateSome", models::validateSome(40));
            PERF("game::learnRotationUnits", game::learnRotationUnits());
            PERF("game::trackAim", game::trackAim(now));
            PERF("player::tick", player::tick(now));
            PERF("criminal::tick", criminal::tick(now));
            PERF("relation::tick", relation::tick(now));
            PERF("heat::tick", heat::tick(now));
            PERF("remember::tick", remember::tick(now));
            PERF("updates::tick", updates::tick(now));
            PERF("weapons::tick", weapons::tick(now));
            PERF("vehicles::tick", vehicles::tick(now));
            PERF("yacht::tick", yacht::tick(now));
            PERF("sanchez::tick", sanchez::tick(now));
            PERF("market::tick", market::tick(now));
            PERF("soundmod::tick", soundmod::tick(now));
            PERF("wardrobe::tick", wardrobe::tick(now));
            PERF("teleport::tick", teleport::tick(now));
            PERF("speedometer::tick", speedometer::tick(now));
            PERF("visuals::tick", visuals::tick(now));
            PERF("peds::tick", peds::tick(now));
            PERF("wearlook::tick", wearlook::tick(now));  // Wear Their Look: the look put back when the game dresses Jason or Lucia again (0.11.0)
            PERF("game::transformTick", game::transformTick(now));
            PERF("npc::tick", npc::tick(now));
            PERF("bodyguards::tick", bodyguards::tick(now));
            PERF("world::tick", world::tick(now));
            PERF("police::tick", police::tick(now));
            PERF("cartel::tick", cartel::tick(now));
            PERF("aster::tick", aster::tick(now));
            PERF("fun::tick", fun::tick(now));
            PERF("gestures::tick", gestures::tick(now));
            PERF("assistant::tick", assistant::tick(now));
            PERF("music::tick", music::tick(now));
            PERF("snap::tick", snap::tick(now));
            crashguard::tick();
            PERF("noclip::tick", noclip::tick(now, dt));
            PERF("animals::tick", animals::tick(now));
            PERF("freecam::tick", freecam::tick(now, dt));
            PERF("firstperson::tick", firstperson::tick(now));
            PERF("selftest::tick", selftest::tick(now));
            PERF("lab::tick", lab::tick(now));
            PERF("bodyshape::tick", bodyshape::tick(now));
            PERF("addons::tick", addons::tick(now, dt));
            PERF("aster::draw", aster::draw());  // under the menu and the HUD lines
            PERF("npc::drawHud", npc::drawHud());
            PERF("freecam::drawHud", freecam::drawHud());
            PERF("noclip::drawHud", noclip::drawHud());
            PERF("visuals::draw", visuals::draw());
            PERF("speedometer::draw", speedometer::draw());
            PERF("police::draw", police::draw());
            PERF("cartel::draw", cartel::draw());
            PERF("fun::draw", fun::draw());
            PERF("music::draw", music::draw());
            PERF("snap::draw", snap::draw());
            PERF("assistant::draw", assistant::draw());
            perf::frameEnd(now);
        } else soundmod::shutdown();
        WAIT(0);
    }
}
}  // namespace

namespace perflog {
bool on() { return perf::g_on; }
void add(const char* name, double ms) { if (perf::g_on) perf::addMs(name, ms); }
}  // namespace perflog

BOOL APIENTRY DllMain(HMODULE module, DWORD reason, LPVOID reserved) {
    switch (reason) {
    case DLL_PROCESS_ATTACH:
        g_module = module;
        DisableThreadLibraryCalls(module);
        scriptRegister(module, uiMain);
        scriptRegister(module, jobs::workerMain);
        keyboardHandlerRegister(ui::onKeyboard);
        break;
    case DLL_PROCESS_DETACH:
        crashguard::remove();
        assistant::shutdown();
        music::shutdown();
        alarm::stop();
        soundmod::shutdown();      // no callback into the module; release the optional Windows audio stream
        pads::shutdown();         // the game gets every pad button back; the HID reader ends (no natives)
        bodyshape::shutdown(reserved != nullptr);  // our pose callbacks off, once no game thread is inside them (no natives)
        firstperson::shutdown();  // puts the game's camera call and view request back (no natives)
        keyboardHandlerUnregister(ui::onKeyboard);
        scriptUnregister(module);
        instance::release();      // a copy that waits can take the game over (no natives)
        break;
    }
    return TRUE;
}
