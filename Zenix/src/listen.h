// Zenix - spoken commands, offline (1.32.0): Windows' own desktop speech engine, given a fixed list of sentences. The
// microphone is open only between press() and release(), and no sound leaves the PC. One thread; no game code in here
// (tools\test_listen.cpp runs the same grammar on sound files).
#pragma once
#include <string>
#include <vector>

namespace hearing {
struct Phrase { int id; const wchar_t* text; };           // what may be said; words around it are allowed
enum class State { Off, Starting, Ready, Hearing, Thinking, NoEngine, NoMicrophone };
struct Heard { int id = 0; float confidence = 0; std::wstring text; };  // id 0: heard, not understood
bool start(unsigned short lang, const std::vector<Phrase>& phrases);
void press();
void release();
State state();
bool take(Heard* out);  // a result since the last call
void shutdown();
// The test: the whole of a 16-bit mono WAV file as one command.
Heard fromFile(const wchar_t* wav, unsigned short lang, const std::vector<Phrase>& phrases);
}  // namespace hearing
