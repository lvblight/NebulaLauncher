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
        m.link("Two-Stroke Extra", extra, "A two-stroke's kick for the bike you ride, and Zenix's own made-up sound if you want it.");
    };
    ui::get(extra).rebuild = [](ui::Menu& m) {
        m.action("Spawn the Two-Stroke Sanchez", "The game's Sanchez with a two-stroke's pull: little power low down, then all of it at once.", [] {
            vehicles::spawnWith(key(), "Sanchez 2T", "", [](const Vehicle& v) { g_bike = v; g_engine.reset(); });
        }).exp().markNew("1.26.0");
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
