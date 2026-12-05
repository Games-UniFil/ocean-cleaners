"""(VERSÃO ANTERIOR, chiptune - substituída por gerar_musica.py) Gera as músicas do boss Rei Petróleo.
100% sintetizado: melodia, harmonia e timbres originais (sem amostras nem trechos de terceiros).

Estilo: música de chefe de jogo de ação/roguelike (energética, eletrônica com cara de chiptune):
160 BPM, Dó menor, baixo e acordes sincopados em 3+3+2, arpejos rápidos de onda quadrada com eco,
melodia principal em onda quadrada, bateria eletrônica forte.
  boss_fase1.wav: gosma   - 32 compassos (48 s): intro com arpejo -> tema -> variação aguda -> subida
  boss_fase2.wav: fábrica - mesma música mais pesada: bumbo dobrado, baixo distorcido, melodia em
                            terças e uma oitava acima, acordes de serra mais sujos
Uso: python gerar_musica.py <pasta_do_projeto>
(A versão marcial anterior está em gerar_musica_marcial.py.)"""
import os
import sys
import numpy as np
import dsp
from dsp import ruido

SR = dsp.SR
PASTA = os.path.join(sys.argv[1] if len(sys.argv) > 1 else ".", "assets", "audio", "musica")
os.makedirs(PASTA, exist_ok=True)

BPM = 160
BATIDA = 60.0 / BPM
COLCHEIA = BATIDA / 2
SEMI = BATIDA / 4
COMPASSO = 4 * BATIDA
COMPASSOS = 32
DURACAO = COMPASSOS * COMPASSO   # 48 s
CAUDA = 3.0

# Acordes (um por compasso): raiz do baixo + notas do acorde (para arpejo e acordes)
CM = (36, [60, 63, 67])
AB = (32, [56, 60, 63])
BB = (34, [58, 62, 65])
FM = (29, [53, 56, 60])
G = (31, [55, 59, 62])      # Sol maior (sensível Si natural puxa de volta para o Dó)
ACORDES = (
    [CM, CM, AB, BB] * 2                       # A: intro (arpejo + acordes)
    + [CM, AB, BB, CM, CM, AB, FM, G]          # B: tema
    + [CM, AB, BB, CM, FM, AB, BB, G]          # C: variação aguda
    + [AB, BB, CM, CM, AB, BB, G, G]           # D: subida para recomeçar
)

# Melodias em colcheias (8 por compasso): número = nota MIDI, "-" segura, None = pausa
TEMA_B = [
    72, "-", "-", 75, "-", 79, "-", 77,
    75, "-", 72, "-", 68, "-", 72, 75,
    74, "-", "-", 70, "-", 74, "-", 77,
    79, "-", "-", "-", 75, "-", 72, None,
    72, "-", "-", 75, "-", 79, "-", 84,
    82, "-", 80, "-", 79, "-", 75, None,
    77, "-", 80, "-", 84, "-", 82, 80,
    79, "-", "-", "-", 74, "-", 71, None,
]
TEMA_C = [
    84, "-", 82, 84, "-", 79, "-", 75,
    80, "-", 79, 80, "-", 75, "-", 72,
    82, "-", 79, 82, "-", 77, "-", 74,
    79, "-", 75, "-", 72, "-", 75, 79,
    77, "-", 80, 84, "-", 80, 77, None,
    80, "-", 84, 87, "-", 84, 80, None,
    86, "-", 84, 82, "-", 79, 77, None,
    83, "-", "-", "-", 86, "-", 83, 79,
]
# Parte D: notas longas que sobem (tensão antes de recomeçar)
TEMA_D = [
    80, "-", "-", "-", "-", "-", 79, "-",
    82, "-", "-", "-", "-", "-", 84, "-",
    84, "-", "-", "-", 87, "-", "-", "-",
    86, "-", "-", "-", 84, "-", 82, "-",
    80, "-", "-", "-", 84, "-", "-", "-",
    86, "-", "-", "-", 89, "-", "-", "-",
    91, "-", "-", "-", "-", "-", "-", "-",
    "-", "-", "-", "-", None, None, None, None,
]

# Ritmo sincopado 3+3+2 (em colcheias): acentos nas colcheias 0, 3 e 6
SINCOPE = (0, 3, 6)


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def env(n, a, d, s, r):
    t = np.arange(n) / SR
    e = np.where(t < a, t / max(a, 1e-4), s + (1 - s) * np.exp(-(t - a) / max(d, 1e-4)))
    k = int(r * SR)
    if 0 < k < n:
        e[-k:] *= np.linspace(1, 0, k)
    return e


def pulso(f, n, largura=0.5, vib=0.0, ph=None):
    """Onda quadrada/pulso (cara de chiptune), com vibrato opcional. Um pouco suavizada."""
    t = np.arange(n) / SR
    fr = f * (1 + vib * np.sin(2 * np.pi * 5.5 * t) * np.clip((t - 0.12) / 0.15, 0, 1))
    fase = (np.cumsum(fr) / SR + (ph or 0.0)) % 1
    return dsp.lp(np.where(fase < largura, 1.0, -1.0), 10000)


def serra(f, n, ph=0.0):
    t = np.arange(n) / SR
    return 2 * ((f * t + ph) % 1) - 1


class Mix:
    def __init__(self):
        n = int((DURACAO + CAUDA) * SR)
        self.L = np.zeros(n)
        self.R = np.zeros(n)
        self.rev = np.zeros(n)

    def por(self, som, t, vol=1.0, pan=0.0, rev=0.0, eco=0.0):
        """Coloca um som mono. `eco` > 0 adiciona repetições em colcheia pontuada, alternando os lados."""
        self._por(som, t, vol, pan, rev)
        if eco:
            for k in range(1, 4):
                self._por(som, t + k * 3 * SEMI, vol * eco ** k, -0.6 if k % 2 else 0.6, rev)

    def _por(self, som, t, vol, pan, rev):
        i = int(t * SR)
        if i >= len(self.L):
            return
        fim = min(len(self.L), i + len(som))
        s = som[: fim - i] * vol
        self.L[i:fim] += s * np.cos((pan + 1) * np.pi / 4)
        self.R[i:fim] += s * np.sin((pan + 1) * np.pi / 4)
        if rev:
            self.rev[i:fim] += s * rev


# ---------------------------------------------------------------- bateria
def bumbo(rng, forte=1.0):
    n = int(0.32 * SR)
    t = np.arange(n) / SR
    f = 48 + 120 * np.exp(-t / 0.025)
    corpo = np.sin(dsp.fase(f)) * np.exp(-t / 0.16)
    clique = dsp.hp(ruido(n, rng), 2500) * np.exp(-t / 0.004) * 0.5
    return np.tanh(2.2 * (corpo + clique)) * forte


def caixa(rng, forte=1.0):
    n = int(0.28 * SR)
    t = np.arange(n) / SR
    tom = (np.sin(2 * np.pi * 190 * t) + 0.5 * np.sin(2 * np.pi * 330 * t)) * np.exp(-t / 0.04)
    chiado = dsp.bp(ruido(n, rng), 1200, 9000) * np.exp(-t / 0.075)
    return np.tanh(1.8 * (tom * 0.7 + chiado)) * forte


def chimbal(rng, aberto=False, forte=1.0):
    n = int((0.22 if aberto else 0.05) * SR)
    t = np.arange(n) / SR
    return dsp.hp(ruido(n, rng), 7000) * np.exp(-t / (0.08 if aberto else 0.012)) * forte


def prato(rng):
    n = int(1.6 * SR)
    t = np.arange(n) / SR
    return dsp.hp(ruido(n, rng), 4000) * np.exp(-t / 0.5) * (0.6 + 0.4 * np.exp(-t / 0.05))


# ---------------------------------------------------------------- instrumentos
_cache = {}


def baixo(m, dur, sujo=False, acento=False):
    chave = ("b", m, round(dur, 4), sujo, acento)
    if chave not in _cache:
        n = int(dur * SR)
        f = hz(m)
        x = serra(f, n) * 0.6 + pulso(f, n, 0.3) * 0.4 + np.sin(2 * np.pi * f * np.arange(n) / SR) * 0.45
        abre = (1800 if acento else 900) * (1.6 if sujo else 1.0)
        fc = 220 + abre * np.exp(-np.arange(n) / SR / 0.05)
        x = dsp.svf(x, fc, 1.6, "lp")
        x = np.tanh((3.5 if sujo else 2.0) * x)
        _cache[chave] = x * env(n, 0.003, 0.1, 0.7, 0.015)
    return _cache[chave]


def acorde_serra(notas, dur, sujo=False):
    """Acorde de serras desafinadas (power chord), filtro que fecha: o 'TÃ' sincopado."""
    chave = ("a", tuple(notas), round(dur, 4), sujo)
    if chave not in _cache:
        n = int(dur * SR)
        x = np.zeros(n)
        for m in notas:
            for d in (-0.008, 0.0, 0.008):
                x += serra(hz(m) * (1 + d), n, ph=abs(d) * 37 % 1)
        x /= len(notas) * 3
        fc = 900 + 5000 * np.exp(-np.arange(n) / SR / (0.12 if sujo else 0.08))
        x = dsp.svf(x, fc, 1.2, "lp")
        x = np.tanh((3.0 if sujo else 1.8) * x)
        _cache[chave] = x * env(n, 0.004, 0.18, 0.45, 0.04)
    return _cache[chave]


def arpejo_nota(m, dur, largura=0.25):
    chave = ("p", m, round(dur, 4), largura)
    if chave not in _cache:
        n = int(dur * SR)
        _cache[chave] = pulso(hz(m), n, largura) * env(n, 0.002, 0.06, 0.3, 0.01)
    return _cache[chave]


def lider(m, dur, largura=0.5, deslize_de=None):
    """Melodia principal: onda quadrada com vibrato e um deslize curto vindo da nota anterior."""
    n = int(dur * SR)
    t = np.arange(n) / SR
    f = np.full(n, hz(m))
    if deslize_de is not None and abs(deslize_de - m) <= 7:
        f = hz(m) + (hz(deslize_de) - hz(m)) * np.exp(-t / 0.018)
    fr = f * (1 + 0.006 * np.sin(2 * np.pi * 5.5 * t) * np.clip((t - 0.15) / 0.2, 0, 1))
    fase = np.cumsum(fr) / SR % 1
    x = np.where(fase < largura, 1.0, -1.0) * 0.7 + np.where((fase * 2.002) % 1 < 0.5, 1.0, -1.0) * 0.3
    x = dsp.lp(x, 9000)
    return x * env(n, 0.006, 0.25, 0.75, 0.03)


def tocar_melodia(mx, tema, compasso_ini, vol, oitava=0, terca=False, eco=0.32, largura=0.5):
    i = 0
    anterior = None
    while i < len(tema):
        m = tema[i]
        j = i + 1
        while j < len(tema) and tema[j] == "-":
            j += 1
        if isinstance(m, int):
            ini = compasso_ini * COMPASSO + i * COLCHEIA
            dur = (j - i) * COLCHEIA * 0.95
            nota = m + oitava
            mx.por(lider(nota, dur, largura, anterior), ini, vol, 0.05, rev=0.25, eco=eco)
            if terca:
                # Segunda voz uma terça (do acorde/escala de Dó menor) abaixo
                escala = [0, 2, 3, 5, 7, 8, 10]
                grau = (nota - 60) % 12
                abaixo = next(nota - d for d in (3, 4) if (grau - d) % 12 in escala)
                mx.por(lider(abaixo, dur, 0.35), ini, vol * 0.5, -0.25, rev=0.25)
            anterior = nota
        else:
            anterior = None
        i = j


# ---------------------------------------------------------------- arranjo
def compor(fase2):
    rng = np.random.default_rng(160 if fase2 else 61)
    mx = Mix()

    for c in range(COMPASSOS):
        t0 = c * COMPASSO
        raiz, notas = ACORDES[c]
        parte = "ABCD"[c // 8]
        ultimo_d = parte == "D" and c >= 30

        # ---- Bateria
        if c % 8 == 0 and (c > 0 or fase2):
            mx.por(prato(rng), t0, 0.35, 0.3, rev=0.2)
        if parte == "A" and c < 2 and not fase2:
            # Começo: só bumbo marcando (a música "liga")
            for b in range(4):
                mx.por(bumbo(rng), t0 + b * BATIDA, 0.6)
        else:
            # Bumbo no ritmo 3+3+2 + tempo 4; fase 2 dobra em semicolcheias no fim do compasso
            bumbos = [s * COLCHEIA for s in SINCOPE] + [7 * COLCHEIA]
            if fase2:
                bumbos += [6.5 * COLCHEIA, 7.5 * COLCHEIA]
            for t in bumbos:
                mx.por(bumbo(rng), t0 + t, 0.6)
            # Caixa nos tempos 2 e 4
            for b in (1, 3):
                mx.por(caixa(rng), t0 + b * BATIDA, 0.6, 0.05, rev=0.25)
            # Chimbal em semicolcheias (aberto nos contratempos)
            for s in range(16):
                aberto = s % 4 == 2
                mx.por(chimbal(rng, aberto, 0.9 if s % 2 == 0 else 0.55), t0 + s * SEMI,
                       0.4 if aberto else 0.3, 0.35)
        if ultimo_d or (c % 8 == 7 and c != 31):
            # Virada de caixa no fim de cada parte (mais longa e acelerando no fim da música)
            passos = 16 if ultimo_d and c == 31 else 8
            ini = 0 if passos == 16 else 2 * BATIDA
            for s in range(passos):
                mx.por(caixa(rng, 0.4 + 0.6 * s / passos), t0 + ini + s * SEMI, 0.45, 0.1 * (s % 2 * 2 - 1), rev=0.2)

        # ---- Baixo: colcheias, acentuadas (e uma oitava acima) no 3+3+2
        for s in range(8):
            acento = s in SINCOPE
            m = raiz + (12 if s in (2, 5) else 0)
            if fase2 and s % 2 == 1:
                m = raiz + 12
            mx.por(baixo(m, COLCHEIA * 0.92, fase2, acento), t0 + s * COLCHEIA, 0.36 if acento else 0.27)

        # ---- Acordes de serra sincopados (não nos 2 primeiros compassos)
        if c >= 2:
            power = [raiz + 24, raiz + 31, raiz + 36]
            for s, dur in zip(SINCOPE, (3, 3, 2)):
                mx.por(acorde_serra(power, dur * COLCHEIA * 0.85, fase2), t0 + s * COLCHEIA,
                       0.32 if parte in "AD" else 0.22, -0.35 if s == 3 else 0.35, rev=0.2)

        # ---- Arpejo em semicolcheias (onda de pulso fina, com eco)
        if parte in "AC" or fase2:
            seq = notas + [notas[0] + 12, notas[1] + 12, notas[2] + 12, notas[0] + 24, notas[2] + 12]
            for s in range(16):
                m = seq[s % len(seq)] + (12 if parte == "C" and not fase2 else 0)
                mx.por(arpejo_nota(m, SEMI * 0.9, 0.125 if fase2 else 0.25), t0 + s * SEMI,
                       0.26 if parte == "A" else 0.17, 0.5 * (1 if s % 2 else -1), rev=0.3, eco=0.3)

    # ---- Melodias
    tocar_melodia(mx, TEMA_B, 8, 0.55, oitava=12 if fase2 else 0, terca=fase2)
    tocar_melodia(mx, TEMA_C, 16, 0.5, oitava=0, terca=fase2, largura=0.35 if fase2 else 0.5)
    tocar_melodia(mx, TEMA_D, 24, 0.5, oitava=0, terca=True, eco=0.25)
    return mx


def finalizar(mx):
    n = len(mx.L)
    for canal, semente in ((mx.L, 3), (mx.R, 4)):
        r = dsp.reverb(mx.rev, 1.6, 1.0, 5000, np.random.default_rng(semente))[:n]
        canal += r * 0.35
    # Fecha o loop: o rabo que passou do fim entra no começo
    tam = int(DURACAO * SR)
    for canal in (mx.L, mx.R):
        canal[: n - tam] += canal[tam:]
    L = mx.L[:tam]
    R = mx.R[:tam]
    # Filtro do master aplicado de forma circular (sem estalo na emenda do loop)
    L = dsp.lp(dsp.hp(np.tile(L, 3), 30), 12000)[tam: 2 * tam]
    R = dsp.lp(dsp.hp(np.tile(R, 3), 30), 12000)[tam: 2 * tam]
    pico = max(np.max(np.abs(L)), np.max(np.abs(R)))
    L, R = np.tanh(1.1 * L / pico) / np.tanh(1.1), np.tanh(1.1 * R / pico) / np.tanh(1.1)
    return np.stack([L, R]) * 10 ** (-1.0 / 20)


def main():
    for nome, f2 in (("boss_fase1", False), ("boss_fase2", True)):
        x = finalizar(compor(f2))
        dsp.salvar_wav(os.path.join(PASTA, nome + ".wav"), x, SR)
        rms = 20 * np.log10(np.sqrt(np.mean(x ** 2)))
        salto = np.max(np.abs(x[:, 0] - x[:, -1]))
        print(f"{nome}.wav  {x.shape[1] / SR:.2f}s  rms {rms:.1f} dB  emenda {salto:.3f}")


if __name__ == "__main__":
    main()
