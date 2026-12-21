// Zenix - Quick Access: favorites, a search over every page, what was used last, and option profiles.
//
// A favorite is any row of any page (F on it, or Add a Favorite and then the row), named as Key Bindings names one: its
// page's name and its English label, so a language switch keeps it. Kept in settings.ini as
// favorite.N=<page>|<row>|<page title>. On the Quick Access page a favorite is the row itself, live: a switch shows its
// state, a slider moves. A row of a page that is built when opened is run there instead (its page may hold a list that
// has changed since). UI fiber only.
#include "kerosene.h"
#include <cstring>

namespace quick {
namespace {
constexpr const char* kPrefix = "favorite.";
constexpr int kMostFavorites = 30, kMostRecent = 12, kMostResults = 40;
struct Ref {
    std::string page, row, title;
    bool operator==(const Ref& o) const { return page == o.page && row == o.row; }
};
std::vector<Ref> g_favs, g_recent;
int g_page = -1, g_recentPage = -1, g_searchPage = -1, g_profilePage = -1;
std::string g_query;

std::wstring path() { return util::dataDir() + L"settings.ini"; }
std::string clean(std::string s) {
    for (char& c : s)
        if (c == '|' || c == '=' || c == '\n' || c == '\r') c = ' ';
    return s;
}
bool own(int menu) { return menu == g_page || menu == g_recentPage || menu == g_searchPage || menu == g_profilePage; }

void save() {
    util::Ini ini;
    ini.load(path());
    std::vector<std::pair<std::string, std::string>> kept;
    for (auto& kv : ini.kv)
        if (kv.first.rfind(kPrefix, 0) != 0) kept.push_back(kv);
    ini.kv = std::move(kept);
    for (size_t i = 0; i < g_favs.size(); ++i)
        ini.set(kPrefix + std::to_string(i + 1), g_favs[i].page + "|" + g_favs[i].row + "|" + g_favs[i].title);
    ini.saveSoon(path(), "# Kerosene settings (written by the menu; safe to edit while the game is closed)\n");
    settingsm::save();  // rewrites the file with its full header, keeping keys it doesn't own
}

// The page and row now; a page built when opened is built once if it never was.
std::pair<int, int> locate(const Ref& r) {
    for (int id = 0; id < ui::menuCount(); ++id) {
        if (own(id) || ui::pageName(id) != r.page || clean(ui::get(id).title) != r.title) continue;
        if (ui::get(id).items.empty() && ui::get(id).rebuild) ui::rebuildMenu(id);
        const auto& items = ui::get(id).items;
        for (size_t i = 0; i < items.size(); ++i)
            if (clean(items[i].key) == r.row) return {id, int(i)};
    }
    return {-1, -1};
}
Ref refOf(int menu, const ui::Item& it) { return {clean(ui::pageName(menu)), clean(it.key), clean(ui::get(menu).title)}; }

// The row `r` names, on page `m`.
void addRow(ui::Menu& m, const Ref& r) {
    const std::pair<int, int> at = locate(r);
    if (at.first < 0) {
        m.info(r.row, "This row isn't there right now: its page builds its list from what's around you, or this version "
                      "no longer has it. F takes it off your favorites.", [r] { return i18n::tr(r.title); });
        return;
    }
    const ui::Item& from = ui::get(at.first).items[size_t(at.second)];
    ui::Item it = from;
    if (ui::get(at.first).rebuild && it.type != ui::Type::Link) {
        // Its closures and pointers belong to its page's list: run the row there, found again at that moment.
        it.type = ui::Type::Action;
        it.b = nullptr, it.i = nullptr, it.f = nullptr;
        it.value = nullptr, it.onRight = nullptr, it.enter = nullptr;
        it.fn = [r] {
            const std::pair<int, int> now = locate(r);
            if (now.first < 0 || !ui::runRow(now.first, now.second)) util::notify("%s: not available right now", i18n::tr(r.row).c_str());
        };
    }
    it.desc = i18n::tr(r.title) + ": " + it.desc;
    it.remember = false;  // its own page remembers it
    it.newIn = nullptr;
    m.items.push_back(std::move(it));
}

// Lower case without accents, so "vehicule" finds "Vehicule" however it is written.
std::string fold(const std::string& s) {
    static const char* const kFold = "aaaaaaaceeeeiiiidnooooo*ouuuuypsaaaaaaaceeeeiiiidnooooo/ouuuuypy";
    std::string out;
    for (size_t i = 0; i < s.size(); ++i) {
        const unsigned char c = static_cast<unsigned char>(s[i]);
        if (c == 0xC3 && i + 1 < s.size()) {
            const unsigned char d = static_cast<unsigned char>(s[++i]);
            if (d >= 0x80 && d <= 0xBF) out += kFold[d - 0x80];
        } else out += c < 0x80 ? char(tolower(c)) : char(c);
    }
    return out;
}

void buildSearch(ui::Menu& m) {
    m.action("Search...", "Type part of an option's name, with or without accents: \"ammo\", \"paint\", \"speed\"...", [] { askSearch(); })
        .val([] { return g_query; });
    if (g_query.empty()) return;
    const std::string q = fold(g_query);
    struct Hit { int rank, menu, index; };
    std::vector<Hit> hits;
    for (int id = 0; id < ui::menuCount(); ++id) {
        if (own(id)) continue;
        const auto& items = ui::get(id).items;
        for (size_t i = 0; i < items.size(); ++i) {
            const ui::Item& it = items[i];
            if (!ui::runnable(it) || it.badge == ui::Badge::NA || it.key.empty()) continue;
            const std::string label = fold(it.label);
            const size_t at = label.find(q);
            const int rank = at == 0 ? 0 : at != std::string::npos ? 1 : fold(it.key).find(q) != std::string::npos ? 2
                             : fold(it.desc).find(q) != std::string::npos ? 3 : -1;
            if (rank >= 0) hits.push_back({rank, id, int(i)});
        }
    }
    std::stable_sort(hits.begin(), hits.end(), [](const Hit& a, const Hit& b) { return a.rank < b.rank; });
    if (hits.size() > size_t(kMostResults)) hits.resize(size_t(kMostResults));
    for (const Hit& h : hits) {
        const ui::Item& it = ui::get(h.menu).items[size_t(h.index)];
        const Ref r = refOf(h.menu, it);
        m.action(it.key, "", [r] {
            const std::pair<int, int> at = locate(r);
            if (at.first >= 0) ui::goTo(at.first, at.second);
        });
        ui::Item& row = m.items.back();
        row.label = it.label;
        row.desc = it.desc;
        row.value = [r] { return i18n::tr(r.title); };
    }
    if (hits.empty()) m.info("No option found", "Try a shorter word, or its English name.");
}

void buildProfiles(ui::Menu& m) {
    for (int n = 1; n <= remember::kProfiles; ++n) {
        const int count = remember::profileSize(n);
        const std::string name = remember::profileName(n);
        m.action(util::fmt("Profile %d", n), count < 0
                     ? "Empty. Press to keep how every option is set now, under a name of your own."
                     : "Press to use it: every option goes to what this profile holds, and the others back to their default. "
                       "Right: replace it with how your options are set now.",
                 [n, count] {
                     if (count < 0) return saveProfile(n);
                     remember::applyProfile(n);
                     ui::refresh();
                 })
            .val([name, count] { return count < 0 ? i18n::tr("Empty") : name + util::fmt(" (%d)", count); })
            .saveAs("Profile " + std::to_string(n));
        if (count >= 0) m.right([n] { saveProfile(n); }, "Replace");
    }
}
}  // namespace

void saveProfile(int n) {
    const std::string was = remember::profileName(n);
    ui::textInput("Profile name", was, [n](const std::string& v) {
        if (v.empty()) return util::notify("Not saved: a profile needs a name");
        const int count = remember::saveProfile(n, clean(v));
        util::notify("Profile saved: %s, %d option(s)", clean(v).c_str(), count);
        ui::refresh();
    });
}

void askSearch() {
    ui::textInput("Search every option", "", [](const std::string& v) {
        g_query = v;
        if (ui::currentMenu() != g_searchPage) ui::push(g_searchPage);
        else ui::refresh();
    });
}

void load() {
    util::Ini ini;
    ini.load(path());
    g_favs.clear();
    for (int i = 1; i <= kMostFavorites; ++i) {
        const std::vector<std::string> p = util::split(ini.get(kPrefix + std::to_string(i)), '|');
        if (p.size() >= 3 && !p[1].empty()) g_favs.push_back({p[0], p[1], p[2]});
    }
}

bool isFavorite(int menu, const ui::Item& it) {
    if (g_favs.empty() || it.key.empty()) return false;
    const std::string row = clean(it.key);
    for (const Ref& f : g_favs)
        if (f.row == row && (menu == g_page || f == refOf(menu, it))) return true;
    return false;
}

// F on a row, or Add a Favorite's pick. On Quick Access itself it takes the favorite off.
void toggleFavorite(int menu, int index) {
    if (menu < 0 || menu >= ui::menuCount()) return;
    const auto& items = ui::get(menu).items;
    if (index < 0 || index >= int(items.size())) return;
    const ui::Item it = items[size_t(index)];
    if (menu == g_page) {
        const int k = index - (int(items.size()) - int(g_favs.size()));
        if (k < 0 || k >= int(g_favs.size())) return;
        g_favs.erase(g_favs.begin() + k);
        util::notify("%s: taken off your favorites", it.label.c_str());
        save();
        return ui::refresh();
    }
    if (own(menu)) return util::notify("Open the option's own page to make it a favorite");
    if (!ui::runnable(it) || it.key.empty()) return util::notify("%s only shows something: it can't be a favorite", it.label.c_str());
    const Ref r = refOf(menu, it);
    const auto at = std::find(g_favs.begin(), g_favs.end(), r);
    if (at != g_favs.end()) {
        g_favs.erase(at);
        util::notify("%s: taken off your favorites", it.label.c_str());
    } else {
        if (int(g_favs.size()) >= kMostFavorites) return util::notify("At most %d favorites: take one off first", kMostFavorites);
        g_favs.push_back(r);
        util::notify("%s: added to your favorites", it.label.c_str());
    }
    save();
}

// A row was used in the menu: the newest first, each once. For this session only (nothing written for it).
void used(int menu, const ui::Item& it) {
    if (it.key.empty() || it.type == ui::Type::Link || it.type == ui::Type::Info) return;
    Ref r = refOf(menu, it);
    if (menu == g_page) {  // a favorite: the row it stands for
        const auto at = std::find_if(g_favs.begin(), g_favs.end(), [&](const Ref& f) { return f.row == r.row; });
        if (at == g_favs.end()) return;
        r = *at;
    } else if (own(menu)) return;
    if (!g_recent.empty() && g_recent.front() == r) return;
    g_recent.erase(std::remove(g_recent.begin(), g_recent.end(), r), g_recent.end());
    g_recent.insert(g_recent.begin(), r);
    if (int(g_recent.size()) > kMostRecent) g_recent.pop_back();
}

int buildMenu() {
    g_page = ui::create("Quick Access", "quick_access");
    g_recentPage = ui::create("Recently Used", "quick_recent");
    g_searchPage = ui::create("Search Options", "quick_search");
    g_profilePage = ui::create("Option Profiles", "quick_profiles");
    for (int id : {g_page, g_recentPage, g_searchPage, g_profilePage}) ui::get(id).remember = false;
    ui::get(g_page).rebuild = [](ui::Menu& m) {
        m.link("Search Options", g_searchPage, "Find any option of the menu by name and go straight to it.")
            .link("Recently Used", g_recentPage, "The last options you used since the game started.")
            .link("Option Profiles", g_profilePage, "Keep how every option is set under a name, and bring it all back in one press.")
            .action("Add a Favorite", "Then go to any row of the menu and press Enter: it's added to this page. On a keyboard, F on a "
                    "row does the same at any time.", [] {
                if (int(g_favs.size()) >= kMostFavorites) return util::notify("At most %d favorites: take one off first", kMostFavorites);
                util::notify("Go to the row you want, on any page, and press Enter (Right on a link adds its page)");
                ui::pickRow([](int menu, int index) {
                    const auto& items = ui::get(menu).items;
                    if (index < 0 || index >= int(items.size())) return;
                    if (isFavorite(menu, items[size_t(index)])) return util::notify("%s is already a favorite", items[size_t(index)].label.c_str());
                    toggleFavorite(menu, index);
                }, true);
            })
            .val([] { return util::fmt("%d", int(g_favs.size())); });
        for (const Ref& r : g_favs) addRow(m, r);
    };
    ui::get(g_recentPage).rebuild = [](ui::Menu& m) {
        for (const Ref& r : g_recent) addRow(m, r);
    };
    ui::get(g_searchPage).rebuild = buildSearch;
    ui::get(g_profilePage).rebuild = buildProfiles;
    return g_page;
}
}  // namespace quick
