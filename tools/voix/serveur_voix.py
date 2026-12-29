"""Service local de transcription (outil de développement, voir debug/voice_text/).

Le jeu écoute sur 127.0.0.1 et lance : python serveur_voix.py <port> <dossier voix-bench>
Jeu -> service : octet type, longueur uint32 petit-boutiste, données.
  'A' : PCM 16 bits mono 16 kHz de la phrase en cours ; 'E' : fin de la phrase.
Service -> jeu : une ligne JSON par message.
  {"moteur", "etat"} puis {"moteur", "phrase", "texte", "final", "ms"}
Le service s'arrête quand le jeu ferme la connexion.
"""
import json
import os
import socket
import struct
import sys
import threading
import time
from pathlib import Path

RATE = 16000
THREADS = 4            # Le jeu garde le reste du processeur.
STEP = RATE * 3 // 10  # Son nouveau minimal entre deux textes provisoires (0,3 s).


class Phrase:
    def __init__(self, number):
        self.number = number
        self.pcm = bytearray()
        self.done = False


class Store:
    """Phrases partagées entre le réseau et les moteurs."""

    def __init__(self):
        self.cond = threading.Condition()
        self.phrases = [Phrase(0)]

    def add(self, data):
        with self.cond:
            self.phrases[-1].pcm += data
            self.cond.notify_all()

    def end(self):
        with self.cond:
            if self.phrases[-1].pcm:
                self.phrases[-1].done = True
                self.phrases.append(Phrase(len(self.phrases)))
                self.cond.notify_all()

    def next_job(self, number, seen):
        """Attend du nouveau son (ou la fin) pour la phrase ; renvoie (pcm, finale)."""
        with self.cond:
            while True:
                if number < len(self.phrases):
                    p = self.phrases[number]
                    if p.done or len(p.pcm) // 2 - seen >= STEP:
                        return bytes(p.pcm), p.done
                self.cond.wait()


def make_parakeet(root):
    import sherpa_onnx
    d = root / "modeles" / "parakeet"
    rec = sherpa_onnx.OfflineRecognizer.from_transducer(
        encoder=str(d / "encoder.int8.onnx"), decoder=str(d / "decoder.int8.onnx"),
        joiner=str(d / "joiner.int8.onnx"), tokens=str(d / "tokens.txt"),
        num_threads=THREADS, model_type="nemo_transducer")

    def run(audio):
        s = rec.create_stream()
        s.accept_waveform(RATE, audio)
        rec.decode_stream(s)
        return s.result.text.strip()
    return run, "processeur"


def make_whisper(root):
    """Turbo sur carte NVIDIA ; sinon « small » sur processeur (turbo y est trop lent)."""
    import numpy as np
    dll = Path(sys.prefix) / "Lib" / "site-packages" / "nvidia" / "cublas" / "bin"
    if dll.is_dir():
        os.add_dll_directory(str(dll))
        os.environ["PATH"] = str(dll) + os.pathsep + os.environ["PATH"]
    from faster_whisper import WhisperModel

    def build(name, **kw):
        m = WhisperModel(str(root / "modeles" / name), **kw)

        def run(audio):
            segs, _ = m.transcribe(audio, language="fr", beam_size=1, condition_on_previous_text=False,
                                   without_timestamps=True)
            return " ".join(s.text.strip() for s in segs)
        run(np.zeros(RATE, np.float32))
        return run
    try:
        return build("whisper-turbo", device="cuda", compute_type="int8_float16"), "turbo, carte graphique"
    except Exception as e:  # Pas de carte NVIDIA, pilote ou mémoire insuffisants.
        print("Whisper sans carte graphique :", e, file=sys.stderr, flush=True)
        return build("whisper-small", device="cpu", compute_type="int8", cpu_threads=THREADS), "small, processeur"


def main():
    port, root = int(sys.argv[1]), Path(sys.argv[2])
    sock = socket.create_connection(("127.0.0.1", port), timeout=10)
    sock.settimeout(None)
    sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
    lock = threading.Lock()
    store = Store()

    def send(**msg):
        with lock:
            try:
                sock.sendall((json.dumps(msg, ensure_ascii=False) + "\n").encode("utf-8"))
            except OSError:
                os._exit(0)

    def engine(name, make):
        import numpy as np
        try:
            run, info = make(root)
            run(np.zeros(RATE, np.float32))
            send(moteur=name, etat="prêt", info=info)
            number, seen = 0, 0
            while True:
                pcm, final = store.next_job(number, seen)
                audio = np.frombuffer(pcm, np.int16).astype(np.float32) / 32768.0
                t = time.perf_counter()
                text = run(audio)
                send(moteur=name, phrase=number, texte=text, final=final,
                     ms=round((time.perf_counter() - t) * 1000))
                seen = len(pcm) // 2
                if final:
                    number, seen = number + 1, 0
        except Exception as e:
            send(moteur=name, etat="erreur", info=str(e))

    for name, make in (("parakeet", make_parakeet), ("whisper", make_whisper)):
        threading.Thread(target=engine, args=(name, make), daemon=True).start()

    stream = sock.makefile("rb")
    while True:
        try:
            head = stream.read(5)
            if len(head) < 5:
                break
            kind, size = struct.unpack("<cI", head)
            data = stream.read(size)
        except OSError:
            break
        if kind == b"A":
            store.add(data)
        elif kind == b"E":
            store.end()
    os._exit(0)  # Jeu fermé : on n'attend pas les moteurs.


if __name__ == "__main__":
    main()
