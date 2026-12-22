// The Two-Stroke Sanchez (1.32.1) is the game's own: the bike of the mission Child's Play. Its engine is one mod part,
// 0x56776C55, in the Sanchez's own part list in the game files; found by Jxnesy-27 (ugc-trainer), and the whole bike by
// undercoverboss/135 (save-garage). Zenix fits that part and that look on a plain Sanchez: engine and sound are the game's.
//
// Motocross (Spawner > Motocross, 1.29.0; Two-Stroke Sanchez since 1.26.0): the game's three off-road bikes in every
// version the game files hold (the one a mission lends you is one of them), to look through on the bike and save. The
// made-up two-stroke sound of 1.26.0 is an option, off unless asked for.
//
//   - The sound is made here (twostroke.h), played by soundmod.cpp. The game has no known way to silence one vehicle's
//     engine from a script, so its own four-stroke stays faintly underneath.
//   - The power band is SET_VEHICLE_CHEAT_POWER_INCREASE, held each frame from the estimated engine speed. Vehicle >
//     Engine Power wins when it isn't x1.
#include "kerosene.h"
#include "twostroke.h"

#include <algorithm>
#include <cmath>

namespace sanchez {
namespace {
bool g_every = false, g_band = true, g_sound = false;
int g_kick = 1;
constexpr float kKick[] = {1.4f, 1.8f, 2.4f};
Vehicle g_bike, g_powered;
twostroke::Engine g_engine;
double g_last = 0;

constexpr uint32_t kEngine = 0x56776C55u;
const uint32_t kLook[] = {
    0xA7D6341F, 0x232BE68A, 0xE0F0EC50, 0xAD145442, 0xA8770F49, 0x82EE83B8, 0x9FDFDD32, 0xC1C0B104, 0x5DBE22D4, 0x94C04466,
    0x9A1ABC91, 0x78389F46, 0x38928FEB, 0xEC366EEE, 0x63372268, 0xAE53DA7B, 0xD5CB132D, 0x68BC3B8F, 0xE1C1726C, 0x6245668D,
    0x91F603A7, 0x21F9822E, 0xD9452171, 0x785D7AF9, 0x1771567A, 0x13DFA405, 0xE4B53D8D, 0x05F50F71, 0xBBAC3E4D, 0x951D9C0C,
    0xD8882D17, 0xB6831B62, 0x1A0723F2, 0x89F88AB3, 0x674D1AA8, 0xBCF151CD, 0x19E54102, 0x78A686BB, 0x80A306CF, 0x9DBF0777,
    0xF95B2EB3, 0xD10FED8F, 0x173AA9AA, 0x09CEAFDC, 0xBC628EAF, 0x339ED6CC, 0xD3B84BBB, 0x5E3342E9, 0x6E48E7FB, 0x549F5634,
    0xEEEAE935, 0x702E66D0, 0xA6D967D0, 0x34D218D4, 0xC65B24B0, 0x158F6880, 0x6C59D549, 0xBC6158E3, 0x42BD327A, 0x6E1DFE0F,
    0x99F16C5D, 0xD8B99985, 0x073A6A55, 0xD5E959DB, 0x2E459899, 0x75BC8391, 0xB3C82C10, 0x2B2C47F5, 0xE04DB9F2, 0x16F1EE64,
    0x9AA0F688, 0x73070847, 0x6F2FDC35, 0xF3228B66, 0x65E4753E, 0xC002D4C4, 0xCB07350A, 0x69F4D17A, 0x8FC29830, 0x76E19C89,
    0x0722449E, 0x5E7B5550, 0x0F6F331D, 0xBC9E52E4, 0x582AE550, 0xC37BFB6B, 0x7A80631E, 0xCAD9C1BE, 0xFA8E4F07, 0xA4FFEB5F,
    0x549554C6, 0x24AA9D2C, 0x8A413687, 0x92693F2A, 0x1CCE7351, 0x19ACF96A, 0xEA503F3B, 0x5AD7B6F6, 0xD19B3A40, 0x1E729E47,
    0x5C7C0F63, 0x1EFF7CDE, 0x620D6C50, 0x8B5CA456, 0x8B0388F2, 0x23FE509B, 0x717F85BA, 0x4A46E8B7, 0x8DD00968, 0x538BB369,
    0x9E6BEFE3, 0xD063CED8, 0xCD483452, 0x26C65390, 0x7D72166D, 0xD9359958, 0x82B443E2, 0x0AE1DA74,
};
bool hasPart(const Vehicle& v, uint32_t item) {
    vmods::Info in;
    std::vector<vmods::Part> now;
    if (!vmods::inspect(v, &in) || !vmods::parts(in, &now)) return false;
    for (const vmods::Part& p : now) if (p.hash == item) return true;
    return false;
}
bool putEngine(const Vehicle& v) {  // worker fiber
    for (int i = 0; i < 6 && game::exists(v); ++i) {
        if (hasPart(v, kEngine)) return true;
        vshop::forgetCar();
        vshop::fitItem(v, kEngine);
        WAIT(400);
    }
    return game::exists(v) && hasPart(v, kEngine);
}
void makeReal(const Vehicle& v, bool look) {
    if (!jobs::post("Two-stroke Sanchez", [v, look] {
            WAIT(300);  // its own parts arrive over the first frames
            int put = 0, on = 0;
            if (look) {
                vshop::forgetCar();
                for (const uint32_t item : kLook) {
                    if (!game::exists(v)) return;
                    if (hasPart(v, item)) continue;
                    vshop::fitItem(v, item);
                    if (++put % 4 == 0) WAIT(0);
                }
                WAIT(600);
            }
            const bool engine = putEngine(v);  // last: nothing takes it off again
            if (look) for (const uint32_t item : kLook) on += hasPart(v, item) ? 1 : 0;
            util::log("sanchez: two-stroke engine %s, look %d of %d parts (%d changed)", engine ? "on" : "REFUSED", on, int(std::size(kLook)), put);
            util::notify(engine ? "The real two-stroke engine is on" : "The game refused the two-stroke engine: send ViceHook.log");
        }))
        util::notify("One moment: try again");
}

uint64_t key() { static const uint64_t k = util::modelKey("sanchez"); return k; }
bool isTwoStroke(const Vehicle& v) { return v.valid() && (v == g_bike || (g_every && game::modelOf(v) == key())); }
void stock() {
    if (g_powered.valid() && game::exists(g_powered) && !vehicles::powerHeld()) VEHICLE::SET_VEHICLE_CHEAT_POWER_INCREASE(g_powered, 1.0f);
    g_powered = Vehicle{};
}
}  // namespace

void tick(double now) {
    const float dt = float(now - g_last);
    g_last = now;
    const Vehicle v = game::me().valid() && game::driverSeat() ? game::vehicle() : Vehicle{};
    if (!isTwoStroke(v)) {
        if (g_powered.valid()) stock();
        g_engine.reset();
        soundmod::twoStroke(false, 0.f, 0.f);
        return;
    }
    const float gas = PAD::GET_CONTROL_NORMAL(0, 71);
    g_engine.step(ENTITY::GET_ENTITY_SPEED(v) * 3.6f, gas, ENTITY::IS_ENTITY_IN_AIR(v), now, dt);
    soundmod::twoStroke(g_sound && VEHICLE::GET_VEHICLE_ENGINE_HEALTH(v) > 0.f, g_engine.rpm, g_engine.throttle);
    if (g_powered.valid() && g_powered != v) stock();
    if (g_band && !vehicles::powerHeld()) {
        VEHICLE::SET_VEHICLE_CHEAT_POWER_INCREASE(v, twostroke::power(g_engine.rpm, gas, kKick[g_kick]));
        g_powered = v;
    } else if (g_powered.valid()) stock();
}

int buildMenu() {
    const int extra = ui::create("Two-Stroke Extra", "two_stroke_sanchez");
    const int id = ui::create("Motocross", "motocross");
    ui::get(id).rebuild = [extra](ui::Menu& m) {
        m.action("Two-Stroke Sanchez", "The game's real one, from the mission Child's Play: its engine, its sound and its look.", [] {
            vehicles::spawnWith(key(), "Sanchez 2T", "", [](const Vehicle& v) { makeReal(v, true); });
        }).markNew("1.32.1");
        m.action("Fit the Two-Stroke Engine", "Puts that same engine on the Sanchez you ride and keeps its look.", [] {
            const Vehicle v = game::vehicle();
            if (!v.valid() || game::modelOf(v) != key()) return util::notify("Get on a Sanchez first");
            makeReal(v, false);
        }).markNew("1.32.1");
        struct Bike { const char* model; const char* name; };
        for (const Bike b : {Bike{"sanchez", "Sanchez"}, Bike{"manchez", "Manchez"}, Bike{"enduro", "Enduro (1972)"}}) {
            int versions = 0;
            for (const vshop::Kit& k : vshop::kitsOf(b.model)) versions += int(k.presets.size());
            m.action(b.name, "The game's own bike, with its own engine and sound.", [b] {
                vehicles::spawnWith(util::modelKey(b.model), b.name, "", [](const Vehicle&) {});
            }).val([versions] { return util::fmt(i18n::tr("%d versions").c_str(), versions); }).markNew("1.29.0");
        }
        m.action("Next Version", "Sit on the bike: the next version the game holds for it, with its paint, plates and parts.",
                 [] { vehicles::cyclePreset(+1); }).markNew("1.29.0");
        m.action("Previous Version", "The one before.", [] { vehicles::cyclePreset(-1); }).markNew("1.29.0");
        m.action("Save This Bike", "Keeps the bike you're on, exactly as it is, in Vehicle > Saved Vehicles. Works on the one a mission lends you too.",
                 [] { vsaved::saveCurrent(); }).markNew("1.29.0");
        m.link("Two-Stroke Extra", extra, "Zenix's imitation for other motorcycles: a kick of power, and a made-up sound if you want it.");
    };
    ui::get(extra).rebuild = [](ui::Menu& m) {
        m.action("Convert the Bike You Ride", "Makes the motorcycle you're on the two-stroke instead.", [] {
            const Vehicle v = game::vehicle();
            if (!v.valid() || !game::driverSeat()) return util::notify("Get on a motorcycle first");
            if (!PED::IS_PED_ON_ANY_BIKE(game::me())) return util::notify("That isn't a motorcycle");
            g_bike = v;
            g_engine.reset();
            util::notify("Two-stroke engine fitted");
        }).exp();
        m.toggle("Every Sanchez", &g_every, "Every Sanchez you ride is a two-stroke, not only the one from this page.").saveAs("Two-Stroke Every Sanchez");
        m.toggle("Power Band", &g_band, "The kick when the engine comes on the pipe. Off: the game's own power, with the sound only. Vehicle > Engine Power wins over it.").saveAs("Two-Stroke Power Band");
        m.toggle("Made-Up Sound", &g_sound, "A two-stroke made by Zenix over the game's own engine. Off: only the game's sound.").saveAs("Two-Stroke Made-Up Sound").markNew("1.29.0");
        m.list("Kick", &g_kick, {"Soft", "Strong", "Brutal"}, "How much power arrives on the pipe.").saveAs("Two-Stroke Kick");
        m.integer("Two-Stroke Volume", &soundmod::twoStrokeVolume(), 0, 100, 5, "%d%%", "The volume of the two-stroke. The game's own engine stays faintly underneath.").saveAs("Two-Stroke Volume");
        m.info("Engine", "Estimated from the speed: the game doesn't give the real figure.", [] {
            if (g_last <= 0 || !isTwoStroke(game::vehicle())) return i18n::tr("Not riding it");
            return util::fmt(i18n::tr("%d rpm, %d").c_str(), int(g_engine.rpm / 100.f) * 100, g_engine.gear);
        });
    };
    return id;
}
}  // namespace sanchez
