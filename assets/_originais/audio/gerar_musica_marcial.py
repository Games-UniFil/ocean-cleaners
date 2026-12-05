"""(VERSÃO ANTIGA, marcial - substituída por gerar_musica.py) Gera as músicas do boss Rei Petróleo em assets/audio/musica/ (WAV estéreo, loop perfeito).
100% sintetizado (sem amostras nem trechos de terceiros: sem copyright).

Clima: intimidador e marcial (não terror). Ré menor com cor frígia (Mi bemol).
  boss_fase1.wav: gosma - taikos, metais graves em quintas, drone sombrio, baixo em ostinato
  boss_fase2.wav: fábrica - mesma música mais pesada: baixo em semicolcheias distorcido,
                  percussão de metal industrial, caixa marcial e metais mais abertos
Uso: python gerar_musica.py <pasta_do_projeto>"""
import os
import sys
import numpy as np
import dsp
from dsp import ruido

SR = dsp.SR
PASTA = os.path.join(sys.argv[1] if len(sys.argv) > 1 else ".", "assets", "audio", "musica")
os.makedirs(PASTA, exist_ok=True)

BPM = 120
BATIDA = 60.0 / BPM
SEMI = BATIDA / 4
COMPASSOS = 16
DURACAO = COMPASSOS * 4 * BATIDA   # 32 s
CAUDA = 4.0

# Um acorde a cada 2 compassos. O último (Mi bemol) volta para o Ré: cadência frígia (bII -> i)
ACORDES = [
    (38, [50, 53, 57]),  # Ré menor
    (39, [51, 55, 58]),  # Mi bemol
    (38, [50, 53, 57]),  # Ré menor
    (36, [48, 52, 55]),  # Dó
    (34, [46, 50, 53]),  # Si bemol
    (33, [45, 49, 52]),  # Lá (dominante)
    (38, [50, 53, 57]),  # Ré menor
    (39, [51, 55, 58]),  # Mi bemol
]

# Tema dos metais (parte B, compassos 9-16), colcheias. "-" segura, None pausa.
TEMA = [
    65, "-", "-", "-", 62, "-", 65, "-",   70, "-", 69, "-", 65, "-", None, None,   # Sib
    64, "-", "-", "-", 61, "-", 64, "-",   69, "-", 67, "-", 65, "-", 64, "-",      # Lá
    62, "-", "-", "-", 65, "-", 69, "-",   74, "-", 72, "-", 69, "-", None, None,   # Rém
    70, "-", 67, "-", 63, "-", "-", "-",   62, "-", "-", "-", "-", "-", None, None,  # Mib -> Ré
]


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def hz_loop(f):
    """Arredonda a frequência para fechar ciclos inteiros no loop (sem estalo na emenda)."""
    return round(f * DURACAO) / DURACAO


def saw(f, n, ph=0.0):
    t = np.arange(n) / SR
    return 2 * ((f * t + ph) % 1) - 1


def env(n, a, d, s, r):
    t = np.arange(n) / SR
    e = np.where(t < a, t / max(a, 1e-4), s + (1 - s) * np.exp(-(t - a) / max(d, 1e-4)))
    k = int(r * SR)
    if 0 < k < n:
        e[-k:] *= np.linspace(1, 0, k)
    return e


class Mix:
    def __init__(self):
        n = int((DURACAO + CAUDA) * SR)
        self.L = np.zeros(n)
        self.R = np.zeros(n)
        self.rev = np.zeros(n)

    def por(self, som, t, vol=1.0, pan=0.0, rev=0.0):
        i = int(t * SR)
        fim = min(len(self.L), i + len(som))
        s = som[: fim - i] * vol
        self.L[i:fim] += s * np.cos((pan + 1) * np.pi / 4)
        self.R[i:fim] += s * np.sin((pan + 1) * np.pi / 4)
        if rev:
            self.rev[i:fim] += s * rev

    def por_estereo(self, L, R, t, vol=1.0, rev=0.0):
        i = int(t * SR)
        fim = min(len(self.L), i + len(L))
        self.L[i:fim] += L[: fim - i] * vol
        self.R[i:fim] += R[: fim - i] * vol
        if rev:
            self.rev[i:fim] += (L + R)[: fim - i] * vol * rev * 0.5


# ---------------------------------------------------------------- percussão
def taiko(rng, forte=1.0, f=62):
    """Tambor grande japonês: pancada grave com 'pele' e ar."""
    n = int(1.1 * SR)
    t = np.arange(n) / SR
    fr = f * (1 + 0.5 * np.exp(-t / 0.02))
    corpo = np.sin(dsp.fase(fr)) * np.exp(-t / 0.28)
    pele = dsp.lp(ruido(n, rng), 500) * np.exp(-t / 0.05) * 0.8
    tapa = dsp.bp(ruido(n, rng), 900, 3000) * np.exp(-t / 0.008) * 0.4
    return np.tanh(1.6 * (corpo + pele + tapa)) * forte


def timpano(m, rng, forte=1.0):
    n = int(1.6 * SR)
    t = np.arange(n) / SR
    f = hz(m)
    x = (np.sin(2 * np.pi * f * t) + 0.5 * np.sin(2 * np.pi * f * 1.5 * t) * np.exp(-t / 0.3)
         + 0.3 * np.sin(2 * np.pi * f * 1.99 * t) * np.exp(-t / 0.2)) * np.exp(-t / 0.55)
    x += dsp.lp(ruido(n, rng), 600) * np.exp(-t / 0.03) * 0.5
    return x * forte


def caixa_marcial(rng, forte=1.0):
    n = int(0.3 * SR)
    t = np.arange(n) / SR
    corpo = np.sin(2 * np.pi * 175 * t) * np.exp(-t / 0.035)
    esteira = dsp.bp(ruido(n, rng), 1500, 8000) * np.exp(-t / 0.09)
    return np.tanh(1.4 * (corpo * 0.6 + esteira)) * forte


def bigorna(rng, forte=1.0):
    """Fase 2: martelada de fábrica (metal grave)."""
    return dsp.metal(rng.uniform(150, 175), 0.7, rng, forte, razoes=(1.0, 2.41, 3.9, 5.3, 7.2),
                     quedas=[0.35, 0.2, 0.1, 0.06, 0.04])


def pistao(rng):
    """Fase 2: chiado de vapor curto (máquina respirando)."""
    n = int(0.22 * SR)
    t = np.arange(n) / SR
    return dsp.hp(ruido(n, rng), 2500) * np.exp(-t / 0.06) * (1 - np.exp(-t / 0.01))


# ---------------------------------------------------------------- instrumentos
def baixo(m, dur, rng, sujo=False):
    n = int(dur * SR)
    f = hz(m)
    x = saw(f, n) * 0.7 + saw(f * 1.007, n) * 0.45 + np.sin(2 * np.pi * f / 2 * np.arange(n) / SR) * 0.7
    fc = 160 + (1500 if sujo else 800) * np.exp(-np.arange(n) / SR / 0.06)
    x = dsp.svf(x, fc, 1.8, "lp")
    x = np.tanh((3.2 if sujo else 1.8) * x)
    return x * env(n, 0.004, 0.12, 0.65, 0.02)


def metais(notas, dur, rng, brilho=1.0, ataque=0.09):
    """Metais graves (trompas/trombones sintéticos): serras desafinadas, filtro que 'abre' no sopro."""
    n = int(dur * SR)
    t = np.arange(n) / SR
    L = np.zeros(n)
    R = np.zeros(n)
    for m in notas:
        f = hz(m)
        vib = 1 + 0.003 * np.sin(2 * np.pi * 5.0 * t) * np.clip((t - 0.25) / 0.3, 0, 1)
        for k, d in enumerate((-0.006, 0.0, 0.006)):
            v = 2 * ((np.cumsum(f * (1 + d) * vib) / SR + rng.uniform()) % 1) - 1
            if k == 0:
                L += v
            elif k == 2:
                R += v
            else:
                L += v * 0.7
                R += v * 0.7
    sopro = np.clip(t / ataque, 0, 1)
    fc = (280 + 1500 * brilho * sopro * (0.75 + 0.25 * np.exp(-t / 0.4))) * (1 + 0.15 * np.sin(2 * np.pi * 3 * t))
    e = env(n, ataque, 0.4, 0.8, 0.12)
    k = 1.0 / (len(notas) * 2.4)
    L = np.tanh(1.3 * dsp.svf(L * k, fc, 1.1, "lp")) * e
    R = np.tanh(1.3 * dsp.svf(R * k, fc, 1.1, "lp")) * e
    return L, R


def drone(n, rng):
    """Cama sombria contínua: Ré, Mi bemol (segunda menor) e Lá bemol (trítono) bem graves,
    batimento lento. Frequências fecham ciclos inteiros no loop: emenda sem estalo."""
    t = np.arange(n) / SR
    L = np.zeros(n)
    R = np.zeros(n)
    for m, vol in ((26, 1.0), (38, 0.6), (39, 0.35), (44, 0.3)):
        f = hz_loop(hz(m))
        for d, lado in ((-0.25, 0), (0.25, 1)):
            fd = hz_loop(f + d)
            v = np.sin(2 * np.pi * fd * t) + 0.35 * np.sin(2 * np.pi * fd * 2 * t) + 0.15 * np.sin(2 * np.pi * fd * 3 * t)
            (L if lado == 0 else R)[:] += v * vol
    respira = 0.75 + 0.25 * np.sin(2 * np.pi * hz_loop(1 / 8.0) * t)
    ar = dsp.lp(ruido(n, rng), 300) * 0.5
    return dsp.lp(L * respira + ar, 700) * 0.18, dsp.lp(R * respira + ar, 700) * 0.18


# ---------------------------------------------------------------- arranjo
def compor(fase2):
    rng = np.random.default_rng(42 if fase2 else 7)
    mx = Mix()
    n_loop = int(DURACAO * SR)

    # Drone por baixo de tudo (o loop inteiro)
    dl, dr = drone(n_loop, rng)
    mx.L[:n_loop] += dl
    mx.R[:n_loop] += dr

    for c in range(COMPASSOS):
        t0 = c * 4 * BATIDA
        raiz, notas = ACORDES[c // 2]
        parte_b = c >= 8
        troca_acorde = c % 2 == 0

        # Taikos: marcha pesada  BUM . . BUM | BUM . BUM .  (+ rufada no fim de cada 4 compassos)
        for b in (0.0, 1.5, 2.0) if not parte_b else (0.0, 1.0, 1.5, 2.0, 3.0):
            mx.por(taiko(rng, 1.0 if b in (0.0, 2.0) else 0.7), t0 + b * BATIDA, 0.75, rng.uniform(-0.2, 0.2), rev=0.3)
        if c % 4 == 3:
            for i in range(8):
                mx.por(taiko(rng, 0.35 + i * 0.07, 75), t0 + 3 * BATIDA + i * SEMI / 2, 0.5, 0.3 * (i % 2 * 2 - 1), rev=0.3)
        # Tímpano na troca de acorde (afinado na fundamental)
        if troca_acorde:
            mx.por(timpano(raiz + 12, rng), t0, 0.55, 0.0, rev=0.4)

        # Caixa marcial no 3º tempo (meio-tempo = pesado); fase 2 / parte B: tempos 2 e 4 + rufo
        if fase2 or parte_b:
            for b in (1, 3):
                mx.por(caixa_marcial(rng), t0 + b * BATIDA, 0.32, 0.1, rev=0.35)
            if fase2 and c % 2 == 1:
                for i in range(4):
                    mx.por(caixa_marcial(rng, 0.4 + i * 0.12), t0 + 3.5 * BATIDA + i * SEMI / 2, 0.25, 0.1, rev=0.3)
        else:
            mx.por(caixa_marcial(rng), t0 + 2 * BATIDA, 0.28, 0.1, rev=0.5)

        # Fábrica (fase 2): bigorna, chiado de vapor nos contratempos
        if fase2:
            mx.por(bigorna(rng), t0 + 0.5 * BATIDA, 0.4, -0.35, rev=0.4)
            mx.por(bigorna(rng, 0.8), t0 + 2.75 * BATIDA, 0.35, 0.35, rev=0.4)
            for b in (1.5, 3.5):
                mx.por(pistao(rng), t0 + b * BATIDA, 0.22, 0.5)

        # Baixo em ostinato com a segunda menor (cor frígia): R R R b2 | R R R b7
        padrao = [0, 0, 0, 1, 0, 0, 0, -2]
        if fase2:
            padrao = [0, 0, 12, 0, 0, 1, 0, 0, 0, 0, 12, 0, -2, 0, 1, 0]
        passo_b = 4 * BATIDA / len(padrao)
        for i, s in enumerate(padrao):
            mx.por(baixo(raiz + s, passo_b * 0.9, rng, sujo=fase2), t0 + i * passo_b, 0.5 if fase2 else 0.55, 0.0)

        # Metais em quintas: golpes marciais na parte A ("TA . . ta-TAAA")
        if not parte_b and c >= 2:
            quinta = [raiz + 12, raiz + 19, raiz + 24]
            for b, dur, forte in ((0.0, 0.45, 1.0), (2.5, 0.2, 0.7), (3.0, 0.9, 1.0)):
                L, R = metais(quinta, dur * BATIDA * 2, rng, brilho=forte * (1.3 if fase2 else 1.0), ataque=0.04)
                mx.por_estereo(L, R, t0 + b * BATIDA, 0.5 * forte, rev=0.35)

        # Parte B: acorde de metais sustentado por baixo do tema
        if parte_b and troca_acorde:
            L, R = metais([n - 12 for n in notas], 8 * BATIDA, rng, brilho=0.7, ataque=0.6)
            mx.por_estereo(L, R, t0, 0.38, rev=0.4)

    # Tema dos metais (parte B): melodia dobrada em QUINTA abaixo e uma oitava abaixo
    i = 0
    while i < len(TEMA):
        m = TEMA[i]
        j = i + 1
        while j < len(TEMA) and TEMA[j] == "-":
            j += 1
        if isinstance(m, int):
            ini = 8 * 4 * BATIDA + i * 2 * SEMI
            dur = (j - i) * 2 * SEMI * 0.97
            L, R = metais([m - 12, m - 19], dur, rng, brilho=1.25 if fase2 else 1.0, ataque=0.07)
            mx.por_estereo(L, R, ini, 0.55, rev=0.45)
        i = j
    return mx


def finalizar(mx):
    n = len(mx.L)
    # Salão grande e abafado (fundo do mar), estéreo
    for canal, semente in ((mx.L, 3), (mx.R, 4)):
        r = dsp.reverb(mx.rev, 3.0, 1.0, 2200, np.random.default_rng(semente))[:n]
        canal += r * 0.4
    # Fecha o loop: o rabo que passou do fim entra no começo
    tam = int(DURACAO * SR)
    for canal in (mx.L, mx.R):
        canal[: n - tam] += canal[tam:]
    L = mx.L[:tam]
    R = mx.R[:tam]
    # Filtro do master aplicado de forma CIRCULAR (3 cópias, fica a do meio): filtrar o
    # loop já cortado fazia o filtro "partir do zero" no começo e dava estalo na emenda
    L = dsp.lp(dsp.hp(np.tile(L, 3), 25), 9000)[tam: 2 * tam]
    R = dsp.lp(dsp.hp(np.tile(R, 3), 25), 9000)[tam: 2 * tam]
    pico = max(np.max(np.abs(L)), np.max(np.abs(R)))
    L, R = np.tanh(1.5 * L / pico) / np.tanh(1.5), np.tanh(1.5 * R / pico) / np.tanh(1.5)
    return np.stack([L, R]) * 10 ** (-1.0 / 20)


def main():
    for nome, f2 in (("boss_fase1", False), ("boss_fase2", True)):
        x = finalizar(compor(f2))
        dsp.salvar_wav(os.path.join(PASTA, nome + ".wav"), x, SR)
        rms = 20 * np.log10(np.sqrt(np.mean(x ** 2)))
        print(f"{nome}.wav  {x.shape[1] / SR:.2f}s  rms {rms:.1f} dB")


if __name__ == "__main__":
    main()
