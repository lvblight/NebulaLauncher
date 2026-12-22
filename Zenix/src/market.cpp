// Zenix - Market (1.28.0): cars and homes you buy with your story money, and a made-up crypto market.
//
//   - Money: the story's own, through wallet.cpp. A purchase comes out of your cash when it covers it, else out of BuckMe;
//     a sale goes to BuckMe. Nothing is handed over unless the game confirmed the payment.
//   - Cars: data\vehicles.txt. Prices are Zenix's own (the game has none a script can read): by name for the best known,
//     else from the category and the model, always the same. A bought car is yours for good and comes when you call it.
//   - Homes: the places data\locations.txt marks enterable. Their inside isn't known to Zenix (the list has a point on the
//     building), so the first time you walk in yourself and save the spot; from then on Enter takes you there.
//   - Crypto: five coins that exist only here. Their prices are a random walk around a base price, kept between sessions.
// Kept in Zenix\market.ini.
#include "kerosene.h"

#include <algorithm>
#include <cmath>
#include <cstdlib>

namespace market {
namespace {
constexpr const char* kHeader = "# Zenix market: your cars, homes and coins (written by the menu)\n";
std::wstring path() { return util::dataDir() + L"market.ini"; }

struct Car { std::string category, model, setup, name; uint64_t key = 0; int64_t price = 0; bool owned = false; };
struct Home { std::string id, name, area; Vector3 at{}; int64_t price = 0; bool owned = false, inside = false; Vector3 in{}; float heading = 0; };
struct Coin { const char* code; const char* name; double base, swing; double price = 0, before = 0, held = 0, paid = 0; };

std::vector<Car> g_cars;
std::vector<Home> g_homes;
Coin g_coins[] = {{"VCN", "Vicecoin", 41250.0, 0.006}, {"LEO", "Leonidium", 2380.0, 0.009}, {"GTR", "Gatorium", 164.0, 0.013},
                  {"FLM", "Flamingo", 3.85, 0.020}, {"SUN", "Sunburn", 0.092, 0.034}};
constexpr int kCoins = int(sizeof g_coins / sizeof *g_coins);
constexpr double kStep = 10.0;   // seconds between two prices
constexpr double kFee = 0.01;    // on every trade
bool g_loaded = false;
double g_nextStep = 0;
std::string g_category;
int g_carsPage = -1, g_amount = 1;
constexpr int64_t kAmounts[] = {100, 1000, 10000, 100000, 1000000};

struct Known { const char* model; int64_t price; };
constexpr Known kKnown[] = {
    {"emerus", 2750000}, {"furia", 2740000}, {"tempesta", 1329000}, {"thrax", 2325000}, {"vitello", 1850000}, {"zorrusso", 1925000},
    {"coquette4", 1510000}, {"coquette", 138000}, {"coquette2", 665000}, {"banshee", 105000}, {"carbonizzare", 195000}, {"comet7", 1878000},
    {"cometretro", 645000}, {"elegy", 904000}, {"growler", 1627000}, {"italirsx", 3465000}, {"jugular", 1225000}, {"neon", 1500000},
    {"cheetah2", 865000}, {"infernus2", 915000}, {"mambagt", 995000}, {"dominator", 35000}, {"dominator9", 1870000}, {"gauntlet4", 745000},
    {"gauntlet5", 815000}, {"sanchez", 8000}};

int64_t rounded(double v) {
    const double unit = v >= 1e6 ? 25000 : v >= 1e5 ? 5000 : v >= 1e4 ? 500 : 50;
    return int64_t(std::llround(v / unit) * unit);
}
// 0..1, always the same for a name.
double fixed(const std::string& name) { return double(util::joaat(name.c_str()) % 10007) / 10006.0; }

int64_t carPrice(const std::string& category, const std::string& model) {
    for (const Known& k : kKnown) if (model == k.model) return k.price;
    struct Range { const char* category; double lo, hi; };
    static constexpr Range kRanges[] = {{"Super", 9e5, 2.6e6}, {"Sports", 9e4, 9e5}, {"Sports Classics", 6e4, 7e5}, {"Muscle", 2.4e4, 1.8e5},
        {"Coupes & Sedans", 1.2e4, 1.1e5}, {"SUVs & Pickups", 1.8e4, 1.4e5}, {"Off-Road", 1.5e4, 1.6e5}, {"Vans & Buses", 1.4e4, 9e4},
        {"Motorcycles & Bicycles", 4e3, 6e4}, {"Boats", 2.5e4, 6e5}, {"Helicopters", 6e5, 2.4e6}, {"Planes", 3e5, 3.2e6}};
    for (const Range& r : kRanges)
        if (category == r.category) return rounded(r.lo * std::pow(r.hi / r.lo, fixed(model)));
    return 0;  // not for sale: police, military, trailers, trains
}

std::string field(const std::string& extra, const char* name) {
    for (const std::string& part : util::split(extra, ';')) {
        const size_t eq = part.find('=');
        if (eq != std::string::npos && util::trim(part.substr(0, eq)) == name) return util::trim(part.substr(eq + 1));
    }
    return {};
}
std::string carId(const Car& c) { return c.model + "/" + c.name; }

void loadCars() {
    for (const std::string& line : util::readLines(util::dataDir() + L"vehicles.txt")) {
        if (line.empty() || line[0] == '#') continue;
        const std::vector<std::string> f = util::split(line, '|');
        if (f.size() < 4) continue;
        Car c;
        c.category = util::trim(f[0]);
        c.model = util::lower(util::trim(f[1]));
        c.price = carPrice(c.category, c.model);
        if (!c.price) continue;
        const std::string key = util::trim(f[2]);
        c.key = key.empty() ? util::modelKey(c.model) : strtoull(key.c_str(), nullptr, 16);
        c.setup = util::trim(f[3]);
        c.name = field(c.setup, "name");
        if (c.name.empty()) c.name = field(c.setup, "title");
        if (c.name.empty()) c.name = c.model;
        g_cars.push_back(std::move(c));
    }
}

void loadHomes() {
    for (const std::string& line : util::readLines(util::dataDir() + L"locations.txt")) {
        if (line.empty() || line[0] == '#') continue;
        const std::vector<std::string> f = util::split(line, '|');
        if (f.size() < 10 || f[6] != "Homes & Apartments" || f[7].find("enterable") == std::string::npos) continue;
        Home h;
        h.id = util::trim(f[0]);
        h.at.x = float(atof(f[1].c_str()));
        h.at.y = float(atof(f[2].c_str()));
        h.at.z = float(atof(f[3].c_str()));
        h.name = util::trim(f[8]);
        h.area = util::trim(f[9]);
        const double base = f[4] == "Vice Beach" ? 1.4e6 : f[4] == "Vice City" ? 6.5e5 : 1.3e5;
        h.price = rounded(base * (1.0 + 2.2 * fixed(h.id)));
        g_homes.push_back(std::move(h));
    }
    std::sort(g_homes.begin(), g_homes.end(), [](const Home& a, const Home& b) { return a.price < b.price; });
}

void save() {
    util::Ini ini;
    ini.load(path());
    std::string cars, homes;
    for (const Car& c : g_cars) if (c.owned) cars += (cars.empty() ? "" : "|") + carId(c);
    for (const Home& h : g_homes) {
        if (h.owned) homes += (homes.empty() ? "" : "|") + h.id;
        if (h.inside) ini.set("inside." + h.id, util::fmt("%.2f,%.2f,%.2f,%.4f", h.in.x, h.in.y, h.in.z, h.heading));
    }
    ini.set("cars", cars);
    ini.set("homes", homes);
    for (const Coin& c : g_coins) ini.set(std::string("coin.") + c.code, util::fmt("%.10g,%.10g,%.10g,%.10g", c.price, c.before, c.held, c.paid));
    ini.saveSoon(path(), kHeader);
}

void ensure() {
    if (g_loaded) return;
    g_loaded = true;
    loadCars();
    loadHomes();
    util::Ini ini;
    ini.load(path());
    const std::vector<std::string> cars = util::split(ini.get("cars"), '|'), homes = util::split(ini.get("homes"), '|');
    for (Car& c : g_cars) c.owned = std::find(cars.begin(), cars.end(), carId(c)) != cars.end();
    for (Home& h : g_homes) {
        h.owned = std::find(homes.begin(), homes.end(), h.id) != homes.end();
        h.inside = sscanf(ini.get("inside." + h.id).c_str(), "%f,%f,%f,%f", &h.in.x, &h.in.y, &h.in.z, &h.heading) == 4;
    }
    for (Coin& c : g_coins) {
        double v[4] = {};
        const bool ok = sscanf(ini.get(std::string("coin.") + c.code).c_str(), "%lf,%lf,%lf,%lf", v, v + 1, v + 2, v + 3) == 4 && v[0] > 0;
        c.price = ok ? v[0] : c.base;
        c.before = ok ? v[1] : c.base;
        c.held = ok ? std::max(0.0, v[2]) : 0;
        c.paid = ok ? std::max(0.0, v[3]) : 0;
    }
}

// ---- money -----------------------------------------------------------------------------------------------------------
std::string dollars(int64_t v) {
    std::string s = std::to_string(v < 0 ? -v : v);
    for (int i = int(s.size()) - 3; i > 0; i -= 3) s.insert(size_t(i), ",");
    return (v < 0 ? "-$" : "$") + s;
}
std::string quote(double v) { return v >= 1000 ? dollars(int64_t(std::llround(v))) : util::fmt(v >= 1 ? "$%.2f" : "$%.4f", v); }

// Out of your cash when it covers it, else out of BuckMe. The game keeps at least $1 in either. True: the game took it.
bool pay(int64_t amount) {
    using wallet::Result;
    for (const wallet::Bucket b : {wallet::Bucket::Wallet, wallet::Bucket::Bank}) {
        int64_t have = 0;
        if (wallet::readBucket(b, &have) != Result::Ok || have <= amount) continue;
        const Result r = wallet::set(have - amount, nullptr, nullptr, b);
        if (r == Result::Ok) return true;
        util::notify("Payment refused: %s", i18n::tr(wallet::text(r)).c_str());
        return false;
    }
    util::notify("Not enough money: %s needed", dollars(amount).c_str());
    return false;
}
bool earn(int64_t amount) {
    const wallet::Result r = wallet::add(amount, nullptr, nullptr, wallet::Bucket::Bank);
    if (r != wallet::Result::Ok) util::notify("The money could not be added: %s", i18n::tr(wallet::text(r)).c_str());
    return r == wallet::Result::Ok;
}

// ---- what the pages do ------------------------------------------------------------------------------------------------
void deliver(const Car& c) { vehicles::spawnWith(c.key, c.name, c.setup, [](const Vehicle&) {}); }

void buyCar(size_t i) {
    Car& c = g_cars[i];
    if (!c.owned) {
        if (!pay(c.price)) return;
        c.owned = true;
        save();
        util::notify("%s is yours for %s", c.name.c_str(), dollars(c.price).c_str());
        ui::refresh();
    }
    deliver(c);
}

void visit(const Home& h) {
    teleport::Request r;
    r.to = h.inside ? h.in : h.at;
    r.mode = h.inside ? teleport::Mode::Exact : teleport::Mode::Ground;
    r.heading = h.inside;
    r.headingRad = h.heading;
    r.label = h.name;
    teleport::go(r);
}

void buyHome(size_t i) {
    Home& h = g_homes[i];
    if (h.owned) return visit(h);
    if (!pay(h.price)) return;
    h.owned = true;
    save();
    util::notify("%s is yours for %s", h.name.c_str(), dollars(h.price).c_str());
    ui::refresh();
}

void saveInside(size_t i) {
    Home& h = g_homes[i];
    const Ped me = game::me();
    if (!me.valid()) return;
    const Vector3 p = game::coords(me);
    if (std::hypot(p.x - h.at.x, p.y - h.at.y) > 150.f) return util::notify("You're too far from %s: walk in first", h.name.c_str());
    h.in = p;
    h.heading = ENTITY::GET_ENTITY_HEADING(me);
    h.inside = true;
    save();
    util::notify("Saved: Enter brings you here from now on");
    ui::refresh();
}

void trade(int i, bool buy, bool all) {
    Coin& c = g_coins[i];
    if (buy) {
        const int64_t spend = kAmounts[g_amount];
        if (!pay(spend)) return;
        c.held += double(spend) * (1 - kFee) / c.price;
        c.paid += double(spend);
    } else {
        const double worth = c.held * c.price, sell = all ? worth : std::min(worth, double(kAmounts[g_amount]));
        const int64_t get = int64_t(sell * (1 - kFee));
        if (get < 1) return util::notify("You hold no %s", c.name);
        if (!earn(get)) return;
        const double part = all ? 1.0 : sell / worth;
        c.held = part >= 1 ? 0 : c.held * (1 - part);
        c.paid = part >= 1 ? 0 : c.paid * (1 - part);
    }
    save();
    ui::refresh();
}

double gauss() {
    double s = 0;
    for (int i = 0; i < 12; ++i) s += double(rand()) / RAND_MAX;
    return s - 6;
}

std::vector<std::string> categories() {
    std::vector<std::string> out;
    for (const Car& c : g_cars) if (std::find(out.begin(), out.end(), c.category) == out.end()) out.push_back(c.category);
    return out;
}
}  // namespace

// One step of a coin's price: a random move, and a pull back to its base that grows with the distance.
double nextPrice(double price, double base, double swing, double chance) {
    const double pull = 0.004 * std::log(base / price);
    return std::min(base * 20, std::max(base / 20, price * std::exp(swing * chance + pull)));
}
int64_t priceOf(const std::string& category, const std::string& model) { return carPrice(category, model); }

void tick(double now) {
    if (!g_loaded || now < g_nextStep) return;
    const bool first = g_nextStep <= 0;
    g_nextStep = now + kStep;
    if (first) return;
    for (Coin& c : g_coins) {
        c.before = c.price;
        c.price = nextPrice(c.price, c.base, c.swing, gauss());
    }
}

int buildMenu() {
    const int id = ui::create("Market", "market"), cars = ui::create("Buy a Car", "market_cars"), garage = ui::create("My Garage", "market_garage"),
              homes = ui::create("Homes", "market_homes"), crypto = ui::create("Crypto", "market_crypto");
    g_carsPage = ui::create("Cars", "market_list");
    ui::get(id)
        .link("Buy a Car", cars, "Pay with your story money: the car is yours for good and is delivered to you.")
        .link("My Garage", garage, "The cars you bought: call one and it's delivered.")
        .link("Homes", homes, "Buy a home, then go there or walk straight in.")
        .link("Crypto", crypto, "Five coins that exist only in Zenix, bought and sold with your story money.")
        .info("Your Money", "Cash, and BuckMe. A purchase comes out of your cash when it covers it, else out of BuckMe.", [] {
            int64_t cash = 0, bank = 0;
            if (wallet::readBucket(wallet::Bucket::Wallet, &cash) != wallet::Result::Ok) cash = 0;
            if (wallet::readBucket(wallet::Bucket::Bank, &bank) != wallet::Result::Ok) bank = 0;
            return dollars(cash) + " / " + dollars(bank);
        });
    ui::get(cars).rebuild = [](ui::Menu& m) {
        ensure();
        for (const std::string& c : categories())
            m.link(i18n::name("category", c, c), g_carsPage, "Every model on sale, with its price.", [c] { g_category = c; });
    };
    ui::get(g_carsPage).rebuild = [](ui::Menu& m) {
        ensure();
        m.title = i18n::name("category", g_category, g_category);
        for (size_t i = 0; i < g_cars.size(); ++i) {
            if (g_cars[i].category != g_category) continue;
            m.action(g_cars[i].name, "Buys it, and has it delivered next to you. Already yours: delivered for free.", [i] { buyCar(i); })
                .val([i] { return g_cars[i].owned ? i18n::tr("Yours") : dollars(g_cars[i].price); });
        }
    };
    ui::get(garage).rebuild = [](ui::Menu& m) {
        ensure();
        bool any = false;
        for (size_t i = 0; i < g_cars.size(); ++i)
            if (g_cars[i].owned) any = true, m.action(g_cars[i].name, "Has it delivered next to you.", [i] { deliver(g_cars[i]); });
        if (!any) m.info("Your garage is empty", "Buy a Car fills it.");
    };
    ui::get(homes).rebuild = [](ui::Menu& m) {
        ensure();
        for (size_t i = 0; i < g_homes.size(); ++i) {
            const Home& h = g_homes[i];
            m.action(h.name, h.owned ? i18n::tr(h.inside ? "Takes you inside." : "Takes you to the building. Walk in once, then press Right on this row: "
                                                                                "from then on you arrive inside.")
                                     : h.area, [i] { buyHome(i); })
                .val([i] { return !g_homes[i].owned ? dollars(g_homes[i].price) : i18n::tr(g_homes[i].inside ? "Enter" : "Yours"); });
            if (h.owned) m.right([i] { saveInside(i); }, "Save Inside");
        }
    };
    ui::get(crypto).rebuild = [](ui::Menu& m) {
        ensure();
        m.list("Amount", &g_amount, {"$100", "$1,000", "$10,000", "$100,000", "$1,000,000"}, "What one purchase or sale is worth. Each trade costs 1%.").noSave();
        for (int i = 0; i < kCoins; ++i) {
            m.action(util::fmt("%s (%s)", g_coins[i].name, g_coins[i].code), "Enter buys, Right sells, for the amount above. A new price every 10 seconds.",
                     [i] { trade(i, true, false); })
                .val([i] {
                    const Coin& c = g_coins[i];
                    return util::fmt("%s  %+.2f%%", quote(c.price).c_str(), c.before > 0 ? (c.price / c.before - 1) * 100 : 0.0);
                })
                .right([i] { trade(i, false, false); }, "Sell");
            if (g_coins[i].held > 0)
                m.action(util::fmt(i18n::tr("Sell all %s").c_str(), g_coins[i].name), "The whole holding, paid into BuckMe.", [i] { trade(i, false, true); }).val([i] {
                    const Coin& c = g_coins[i];
                    const double worth = c.held * c.price;
                    return dollars(int64_t(worth)) + " (" + (worth >= c.paid ? "+" : "") + dollars(int64_t(worth - c.paid)) + ")";
                });
        }
    };
    ui::get(id).newIn = "1.28.0";
    return id;
}
}  // namespace market
