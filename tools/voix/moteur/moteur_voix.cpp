// Moteur voix -> texte du jeu : Parakeet v3 (sherpa-onnx), lancé et piloté par net/voice/text/speech_engine.gd.
// Aucun port réseau : tout passe par l'entrée et la sortie standard ; il s'arrête quand le jeu les ferme.
//   moteur_voix.exe <dossier du modèle> <nombre de fils>
// Entrée : octet type, longueur uint32 petit-boutiste, données.
//   'A' : PCM 16 bits mono 16 kHz de la phrase en cours ; 'E' : fin de la phrase.
// Sortie, une ligne UTF-8 par message, champs séparés par des tabulations :
//   PRET | ERREUR <message> | P <phrase> <ms> <texte provisoire> | F <phrase> <ms> <texte définitif>
#include <windows.h>
#include <fcntl.h>
#include <io.h>

#include <chrono>
#include <condition_variable>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <deque>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

#include "sherpa-onnx/c-api/c-api.h"

namespace {

constexpr int kRate = 16000;
constexpr size_t kStep = kRate * 3 / 10;     // Son nouveau entre deux textes provisoires (0,3 s).
constexpr uint32_t kMaxPacket = 4u << 20;

struct Phrase {
  std::vector<float> samples;
  bool done = false;
};

std::mutex g_mutex;
std::condition_variable g_cond;
std::deque<Phrase> g_phrases(1);  // La dernière est en cours ; la première est celle qu'on transcrit.

void Say(const std::string &line) {
  if (std::fputs((line + "\n").c_str(), stdout) < 0 || std::fflush(stdout) != 0) std::_Exit(0);
}

void ReadInput() {
  std::vector<int16_t> pcm;
  unsigned char head[5];
  while (std::fread(head, 1, 5, stdin) == 5) {
    uint32_t size = head[1] | head[2] << 8 | head[3] << 16 | static_cast<uint32_t>(head[4]) << 24;
    if (size > kMaxPacket) break;
    pcm.resize((size + 1) / 2);
    if (size > 0 && std::fread(pcm.data(), 1, size, stdin) != size) break;
    std::lock_guard<std::mutex> lock(g_mutex);
    Phrase &p = g_phrases.back();
    if (head[0] == 'A') {
      for (size_t i = 0; i < size / 2; ++i) p.samples.push_back(pcm[i] / 32768.0f);
    } else if (head[0] == 'E' && !p.samples.empty()) {
      p.done = true;
      g_phrases.emplace_back();
    }
    g_cond.notify_one();
  }
  std::_Exit(0);  // Jeu fermé (ou planté) : on ne lui survit pas.
}

std::string Transcribe(const SherpaOnnxOfflineRecognizer *rec, const std::vector<float> &samples) {
  const SherpaOnnxOfflineStream *stream = SherpaOnnxCreateOfflineStream(rec);
  SherpaOnnxAcceptWaveformOffline(stream, kRate, samples.data(), static_cast<int32_t>(samples.size()));
  SherpaOnnxDecodeOfflineStream(rec, stream);
  const SherpaOnnxOfflineRecognizerResult *r = SherpaOnnxGetOfflineStreamResult(stream);
  std::string text = r && r->text ? r->text : "";
  SherpaOnnxDestroyOfflineRecognizerResult(r);
  SherpaOnnxDestroyOfflineStream(stream);
  for (char &c : text)
    if (c == '\n' || c == '\r' || c == '\t') c = ' ';
  size_t a = text.find_first_not_of(' ');
  return a == std::string::npos ? "" : text.substr(a, text.find_last_not_of(' ') - a + 1);
}

}  // namespace

int wmain(int argc, wchar_t **argv) {
  _setmode(_fileno(stdin), _O_BINARY);
  _setmode(_fileno(stdout), _O_BINARY);
  // Personne ne lit la sortie d'erreur : on évite qu'elle se remplisse et bloque.
  FILE *ignored = nullptr;
  _wfreopen_s(&ignored, L"NUL", L"w", stderr);
  // Chemins relatifs ensuite : sherpa-onnx ne lit pas les dossiers accentués.
  if (argc < 3 || !SetCurrentDirectoryW(argv[1])) {
    Say("ERREUR\tdossier du modèle introuvable");
    return 1;
  }
  for (const char *f : {"encoder.int8.onnx", "decoder.int8.onnx", "joiner.int8.onnx", "tokens.txt"}) {
    if (_access(f, 4) != 0) {
      Say(std::string("ERREUR\tfichier absent : ") + f);
      return 1;
    }
  }

  // Windows 11 bride les programmes sans fenêtre (cœurs économes) : le texte arriverait en retard.
  PROCESS_POWER_THROTTLING_STATE power = {};
  power.Version = PROCESS_POWER_THROTTLING_CURRENT_VERSION;
  power.ControlMask = PROCESS_POWER_THROTTLING_EXECUTION_SPEED;
  SetProcessInformation(GetCurrentProcess(), ProcessPowerThrottling, &power, sizeof(power));

  SherpaOnnxOfflineRecognizerConfig config = {};
  config.feat_config.sample_rate = kRate;
  config.feat_config.feature_dim = 80;
  config.model_config.transducer.encoder = "encoder.int8.onnx";
  config.model_config.transducer.decoder = "decoder.int8.onnx";
  config.model_config.transducer.joiner = "joiner.int8.onnx";
  config.model_config.tokens = "tokens.txt";
  config.model_config.num_threads = _wtoi(argv[2]) > 0 ? _wtoi(argv[2]) : 2;
  config.model_config.provider = "cpu";
  config.model_config.model_type = "nemo_transducer";
  config.decoding_method = "greedy_search";

  std::thread(ReadInput).detach();
  const SherpaOnnxOfflineRecognizer *rec = SherpaOnnxCreateOfflineRecognizer(&config);
  if (!rec) {
    Say("ERREUR\tmodèle illisible");
    std::_Exit(1);
  }
  Transcribe(rec, std::vector<float>(kRate, 0.0f));  // Premier passage, plus lent.
  Say("PRET");

  size_t seen = 0;
  for (int number = 0;;) {
    std::vector<float> samples;
    bool done;
    {
      std::unique_lock<std::mutex> lock(g_mutex);
      g_cond.wait(lock, [&] { return g_phrases.front().done || g_phrases.front().samples.size() >= seen + kStep; });
      samples = g_phrases.front().samples;
      done = g_phrases.front().done;
    }
    auto start = std::chrono::steady_clock::now();
    std::string text = Transcribe(rec, samples);
    auto ms = std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::steady_clock::now() - start).count();
    Say(std::string(done ? "F" : "P") + "\t" + std::to_string(number) + "\t" + std::to_string(ms) + "\t" + text);
    seen = samples.size();
    if (done) {
      std::lock_guard<std::mutex> lock(g_mutex);
      g_phrases.pop_front();
      ++number;
      seen = 0;
    }
  }
}
