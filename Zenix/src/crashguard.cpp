// Zenix - crash guard (1.32.0). The game (1.0.2.1) has a function that looks at the people around someone and reads a
// part of that someone (+0x62569D: test byte [rax+15h], 20h) without checking that they have one. Two sessions ended
// there (16 and 22 December), with rax at zero. The function it calls next does check: for it, a missing part means
// "not set". So does this guard: at that one instruction, with rax at zero, the game goes on as if the bit were clear.
// Nothing in the game's memory is changed, every other fault goes its usual way, and it only runs on the build it was
// written for: the bytes at the address are compared first.
#include "kerosene.h"

#include <atomic>
#include <cstring>

namespace crashguard {
namespace {
constexpr uint64_t kFault = 0x62569D, kGoOn = 0x6256BA;  // the test; the jump taken when the bit is clear (it wants rcx = rbx)
// test byte [rax+15h],20h / mov bpl,1 / jne ... / test byte [rax+0A1h],20h / mov rcx,rbx / jne ... / jmp ...
constexpr uint8_t kBytes[] = {0xF6, 0x40, 0x15, 0x20, 0x40, 0xB5, 0x01, 0x0F, 0x85};
uint64_t g_base = 0;
void* g_handler = nullptr;
std::atomic<uint32_t> g_saved{0};
uint32_t g_told = 0;

LONG CALLBACK onFault(EXCEPTION_POINTERS* e) {
    if (e->ExceptionRecord->ExceptionCode != EXCEPTION_ACCESS_VIOLATION) return EXCEPTION_CONTINUE_SEARCH;
    CONTEXT* c = e->ContextRecord;
    if (c->Rip != g_base + kFault || c->Rax != 0) return EXCEPTION_CONTINUE_SEARCH;
    c->Rcx = c->Rbx;
    c->Rip = g_base + kGoOn;
    g_saved.fetch_add(1, std::memory_order_relaxed);
    return EXCEPTION_CONTINUE_EXECUTION;
}
bool same(const void* at) {
    __try { return memcmp(at, kBytes, sizeof kBytes) == 0; } __except (EXCEPTION_EXECUTE_HANDLER) { return false; }
}
}  // namespace

void install() {
    if (g_handler) return;
    g_base = reinterpret_cast<uint64_t>(getGameBase());
    if (!g_base || !same(reinterpret_cast<const void*>(g_base + kFault)))
        return util::log("crashguard: off, this isn't the game build it was made for");
    g_handler = AddVectoredExceptionHandler(1, onFault);
    util::log("crashguard: %s", g_handler ? "on" : "Windows refused it");
}
void tick() {
    const uint32_t n = g_saved.load(std::memory_order_relaxed);
    if (n == g_told) return;
    if (!g_told || n / 100 != g_told / 100) util::log("crashguard: the game went on after its known fault (%u so far)", n);
    g_told = n;
}
void remove() {
    if (g_handler) RemoveVectoredExceptionHandler(g_handler);
    g_handler = nullptr;
}
}  // namespace crashguard
