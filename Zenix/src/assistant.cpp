// Zenix - the voice assistant (1.32.0): hold a key, speak, and it does it or answers aloud. Speech is understood by
// Windows' own offline engine from a list of sentences (listen.cpp, assistant_phrases.inc): not a chat AI, nothing is
// sent anywhere, and the microphone is open only while you hold the key. What it says is read from the game at that
// moment; what the game doesn't tell (a temperature) is called an estimate.
#include "kerosene.h"
#include "listen.h"
#include "assistant_phrases.inc"

#include <algorithm>
#include <cmath>

namespace assistant {
namespace {
constexpr int kPad = ui::kPadLT | 0x0004;  // L2 + Left
bool g_on = false, g_talk = true, g_autoDrive = true, g_started = false, g_held = false;
int g_volume = 90, g_blip = 0;
Vector3 g_to{};
std::string g_answer, g_heardText;
double g_answerAt = -100;

bool french() { return i18n::language().rfind("fr", 0) == 0; }
void say(const std::string& text) {
    g_answer = text;
    g_answerAt = util::now();
    util::log("assistant: %s", text.c_str());
    if (g_talk) { voice::hush(); voice::say(voice::Who::Assistant, text, g_volume); }
}
std::string tr(const char* s) { return i18n::tr(s); }

void mark(const Vector3& at) {
    if (g_blip) engine::blips::remove(g_blip);
    g_to = at;
    g_blip = engine::blips::addAt(toVec3(at), util::joaat("blip_style_objective"));
}
bool atWheel() {
    return game::driverSeat();
}
void go(const std::vector<locations::Place>& found) {
    if (found.empty()) return say(tr("I don't know any place like that."));
    const locations::Place& p = found.front();
    const Vector3 me = game::coords(game::me());
    const int metres = int(std::hypot(p.pos.x - me.x, p.pos.y - me.y));
    mark(p.pos);
    const std::string how = metres >= 1000 ? util::fmt(tr("%.1f kilometres").c_str(), metres / 1000.0) : util::fmt(tr("%d metres").c_str(), metres / 10 * 10);
    if (atWheel() && g_autoDrive) {
        say(util::fmt(tr("%s, %s away. I'm driving.").c_str(), p.name.c_str(), how.c_str()));
        vautodrive::to(p.pos, p.name);
    } else
        say(util::fmt(tr("%s, %s away. It's on your map: take the wheel and ask again, I'll drive.").c_str(), p.name.c_str(), how.c_str()));
}
std::vector<locations::Place> anyOf(std::initializer_list<const char*> words) {
    const Vector3 me = game::coords(game::me());
    std::vector<locations::Place> all;
    for (const char* w : words) for (auto& p : locations::find(w, me, 4)) all.push_back(p);
    std::sort(all.begin(), all.end(), [&](const locations::Place& a, const locations::Place& b) {
        return std::hypot(a.pos.x - me.x, a.pos.y - me.y) < std::hypot(b.pos.x - me.x, b.pos.y - me.y);
    });
    return all;
}
std::vector<locations::Place> in(const char* category) { return locations::findIn(category, game::coords(game::me()), 4); }

int estimate() {  // Florida's year-round day curve, less under cloud and rain
    int h = 12, m = 0;
    engine::world::clock(&h, &m);
    const double t = h + m / 60.0;
    double c = 26.0 + 5.0 * std::cos((t - 15.0) / 24.0 * 6.2831853);
    const std::string w = weather::nowLabel();
    const auto has = [&](std::initializer_list<const char*> words) { for (const char* x : words) if (w.find(x) != std::string::npos) return true; return false; };
    if (has({"snow", "blizzard", "frost"})) c -= 26.0;
    else if (has({"rain", "thunder", "shower", "tropical", "hurricane", "drizzle"})) c -= 4.0;
    else if (has({"overcast", "cloud", "fog", "smog", "mist"})) c -= 1.5;
    return int(std::lround(c));
}
void traffic() {
    int count = 0, still = 0;
    for (const Vehicle& x : game::nearbyVehicles(120.f, 60)) {
        if (!game::exists(toEntity(engine::vehicle::pedInSeat(toHandle(x), -1)))) continue;  // parked cars don't count
        ++count;
        still += ENTITY::GET_ENTITY_SPEED(x) < 1.5f ? 1 : 0;
    }
    const char* s = count >= 14 && still * 2 >= count ? "Yes, it's jammed around here: %d vehicles, %d of them standing still."
                    : count >= 9                    ? "Traffic is heavy but it moves: %d vehicles around, %d standing still."
                                                    : "No, the road is clear: %d vehicles around, %d standing still.";
    say(util::fmt(tr(s).c_str(), count, still));
}

void answer(int id) {
    const Vector3 me = game::coords(game::me());
    const Vehicle car = game::vehicle();
    switch (id) {
        case sGas: return go(in("Gas Stations"));
        case sHospital: return go(anyOf({"hospital", "medical center", "clinic"}));
        case sPolice: return go(anyOf({"police", "sheriff"}));
        case sGarage: return go(anyOf({"garage", "auto repair", "mechanic", "body shop"}));
        case sGuns: return go(anyOf({"ammu-nation", "gun"}));
        case sShop: return go(in("Shops"));
        case sHotel: return go(in("Hotels & Motels"));
        case sFood: return go(in("Food & Drink"));
        case sClub: return go(anyOf({"nightclub", "night club", "club"}));
        case sAirport: return go(anyOf({"international airport", "airport", "airfield"}));
        case sBeach: return go(anyOf({"beach"}));
        case sWaypoint: {
            engine::Vec3 at{};
            if (!engine::world::waypoint(&at)) return say(tr("Put a waypoint on the map first."));
            if (!atWheel()) return say(tr("Take the wheel first, then I'll drive."));
            say(tr("On our way to your waypoint."));
            return vautodrive::start();
        }
        case sStop:
            if (!vautodrive::active()) return say(tr("I'm not driving."));
            vautodrive::stop();
            return say(tr("The wheel is yours."));
        case sTime: {
            int h = 0, m = 0;
            engine::world::clock(&h, &m);
            return say(util::fmt(tr("It's %d:%02d.").c_str(), h, m));
        }
        case sWeather: return say(util::fmt(tr("The weather: %s. About %d degrees, by my estimate.").c_str(), weather::nowName().c_str(), estimate()));
        case sTemp: return say(util::fmt(tr("About %d degrees. It's an estimate from the hour and the sky: the game gives no temperature.").c_str(), estimate()));
        case sTraffic: return traffic();
        case sWhere: {
            const auto place = locations::find("", me, 1);
            const std::string area = locations::areaAt(me);
            if (place.empty()) return say(tr("I can't tell where we are."));
            return say(util::fmt(tr("We're in %s, near %s.").c_str(), area.c_str(), place.front().name.c_str()));
        }
        case sCar: {
            if (!car.valid()) return say(tr("You're not in a vehicle."));
            const std::string n = models::vehicleName(game::modelOf(car));
            return say(n.empty() ? tr("I don't know this model.") : util::fmt(tr("You're in a %s.").c_str(), n.c_str()));
        }
        case sSpeed:
            if (!car.valid()) return say(tr("You're not in a vehicle."));
            return say(util::fmt(tr("%d kilometres an hour.").c_str(), int(ENTITY::GET_ENTITY_SPEED(car) * 3.6f)));
        case sRepair:
            if (!car.valid()) return say(tr("You're not in a vehicle."));
            VEHICLE::SET_VEHICLE_FIXED(car);
            return say(tr("Your vehicle is repaired."));
        case sPlay: say(tr("Music on.")); return music::play();
        case sPause: return music::pause();
        case sNext: return music::next();
        case sPrevious: return music::previous();
        case sSong: {
            const std::string t = music::title();
            return say(t.empty() ? tr("Nothing is playing.") : t);
        }
        case sPhoto: say(tr("Smile!")); return snap::take(2);
        case sBackup: say(tr("Your team is on its way.")); return police::team(false);
        case sSwat: say(tr("The SWAT is on its way.")); return police::team(true);
        case sMoney: {
            int64_t cash = 0;
            if (wallet::read(&cash) != wallet::Result::Ok) return say(tr("I can't read your wallet."));
            return say(util::fmt(tr("You have %lld dollars in cash.").c_str(), (long long)cash));
        }
        case sHelp: return say(tr("Ask me for a gas station, a hospital, a garage or a hotel, the time, the weather, the traffic, where we are, or some music."));
        default: return say(tr("I didn't catch that."));
    }
}
bool begin() {
    if (g_started) return true;
    const std::vector<hearing::Phrase> list = french() ? std::vector<hearing::Phrase>(std::begin(kFrench), std::end(kFrench))
                                                       : std::vector<hearing::Phrase>(std::begin(kEnglish), std::end(kEnglish));
    g_started = hearing::start(french() ? 0x40C : 0x409, list);
    return g_started;
}
const char* stateText() {
    using hearing::State;
    switch (hearing::state()) {
        case State::Starting: return "Starting";
        case State::Ready: return "Ready";
        case State::Hearing: return "Listening";
        case State::Thinking: return "One moment";
        case State::NoEngine: return "Windows has no speech recognition for this language";
        case State::NoMicrophone: return "No microphone, or Windows blocks it";
        default: return "Off";
    }
}
}  // namespace

void tick(double) {
    if (g_blip) {
        const Vector3 p = game::coords(game::me());
        if (std::hypot(p.x - g_to.x, p.y - g_to.y) < 35.f) engine::blips::remove(g_blip);
    }
    if (!g_on) { if (g_held) { g_held = false; hearing::release(); } return; }
    if (!begin()) return;
    const bool want = !ui::isOpen() && !ui::textInputActive() && (ui::keyDown('B') || ui::padHeld(kPad));
    if (want != g_held) {
        g_held = want;
        if (want) { voice::hush(); hearing::press(); } else hearing::release();
    }
    hearing::Heard h;
    if (!hearing::take(&h)) return;
    g_heardText = util::toUtf8(h.text);
    util::log("assistant: heard \"%s\" (%d, %.2f)", g_heardText.c_str(), h.id, h.confidence);
    answer(h.id);
}

void draw() {
    if (!g_on || ui::hidden() || ui::isOpen()) return;
    using hearing::State;
    const State s = hearing::state();
    const double age = util::now() - g_answerAt;
    std::string text;
    if (g_held && s != State::Ready) text = tr(stateText()) + "...";
    else if (s == State::Thinking) text = tr(stateText()) + "...";
    else if (age >= 0 && age < 7.0) text = util::utf8Prefix(g_answer, 110);
    if (text.empty()) return;
    const float a = ui::winAspect(), w = 0.86f / a;
    ui::rect(0.5f - w * 0.5f, 0.755f, w, 0.046f, 0x0A0713D0);
    ui::rect(0.5f - w * 0.5f, 0.755f, ui::PX(3), 0.046f, ui::accent());
    ui::text(text, 0.5f, 0.779f, 0.018f, 0xFFFFFFFF, 1);
}

void shutdown() { hearing::shutdown(); }

int buildMenu() {
    const int ask = ui::create("Ask Without Speaking", "assistant_ask");
    struct Row { const char* name; int id; };
    static const Row kRows[] = {{"Nearest Gas Station", sGas}, {"Nearest Hospital", sHospital}, {"Nearest Police Station", sPolice}, {"Nearest Garage", sGarage},
                                {"Nearest Gun Shop", sGuns}, {"Nearest Restaurant", sFood}, {"Nearest Hotel", sHotel}, {"To the Waypoint", sWaypoint}, {"Stop Driving", sStop},
                                {"What Time Is It?", sTime}, {"The Weather", sWeather}, {"The Traffic", sTraffic}, {"Where Are We?", sWhere}, {"What Vehicle Is This?", sCar}};
    for (const Row& r : kRows) { const int id = r.id; ui::get(ask).action(r.name, "", [id] { ui::close(); answer(id); }); }
    const int id = ui::create("Voice Assistant", "assistant");
    ui::get(id)
        .toggle("Voice Assistant", &g_on, "Hold B, or L2 + Left on the pad, and speak: \"take me to the nearest gas station\". The microphone is open only while you hold.",
                [] { if (g_on) { begin(); util::notify("Hold B (L2 + Left on the pad) and speak"); } })
        .link("Ask Without Speaking", ask, "The same questions, from a list.")
        .toggle("It Drives", &g_autoDrive, "At the wheel, it takes you there. Off: it only marks the place on the map.")
        .toggle("Spoken Answers", &g_talk, "Off: the answer is only written.")
        .integer("Voice Volume", &g_volume, 10, 100, 10, "%d%%", "How loud it answers.")
        .info("Microphone", "Everything is understood on this PC, nothing is sent.", [] { return tr(stateText()); })
        .info("Last Heard", "What it understood.", [] { return g_heardText.empty() ? std::string("-") : util::utf8Prefix(g_heardText, 40); });
    ui::get(id).newIn = "1.32.0";
    return id;
}
}  // namespace assistant
