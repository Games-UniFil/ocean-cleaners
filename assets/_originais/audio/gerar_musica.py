"""Gera as músicas do boss Rei Petróleo em assets/audio/musica/ (WAV estéreo, loop perfeito).
100% sintetizado: riffs, melodia e timbres originais (sem amostras nem trechos de terceiros).

Estilo: rock pesado de chefe de jogo de ação. 160 BPM, Dó menor (afinação em Dó dropado).
  - Guitarras base: corda simulada (Karplus-Strong) -> distorção de amplificador -> caixa de
    guitarra (filtros). Duas "gravações" diferentes, uma em cada lado (paredão estéreo).
    Abafadas (palm mute) em galope + power chords abertos no ritmo 3+3+2.
  - Guitarra solo: melodia com deslizes, vibrato largo, eco e reverb.
  - Baixo elétrico, bateria de rock (bumbo, caixa, pratos, tons nas viradas).
  boss_fase1.wav: gosma   - 32 compassos (48 s): riff -> tema -> variação -> parte lenta e subida
  boss_fase2.wav: fábrica - mais pesada: bumbo duplo, mais distorção, solo em duas vozes e mais agudo
Uso: python gerar_musica.py <pasta_do_projeto>
(Versões anteriores: gerar_musica_marcial.py e gerar_musica_chiptune.py.)"""
import os
import sys
import numpy as np
from scipy import signal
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
TAM = int(DURACAO * SR)
CAUDA = 3.0
N_TOTAL = int((DURACAO + CAUDA) * SR)

# Notas graves da guitarra (afinação em Dó dropado: a corda mais grave é o Dó de 65 Hz)
C, EB, F, G, AB, BB = 36, 39, 41, 43, 44, 46

# Um acorde por compasso: a nota base do power chord da guitarra (o baixo toca uma oitava abaixo)
ACORDES = (
    [C] * 8                                    # A: riff (o próprio riff anda pelas notas)
    + [C, AB, BB, C, C, AB, F, G]              # B: tema
    + [C, AB, BB, C, F, AB, BB, G]             # C: variação
    + [AB, BB, C, C, AB, BB, G, G]             # D: parte lenta e subida
)

# Riff da parte A (2 compassos, em semicolcheias): ("m", nota) = abafada, ("o", nota, duração) = aberta
RIFF_1 = {0: "m", 2: "m", 3: "m", 4: "m", 6: "m", 7: "m", 8: "m", 10: "m", 11: "m",
          12: ("o", EB, 2), 14: ("o", F + 1, 2)}   # Fá sustenido: trítono
RIFF_2 = {0: "m", 2: "m", 3: "m", 4: "m", 6: "m", 7: "m",
          8: ("o", C + 1, 3), 11: ("o", G, 3), 14: "m", 15: "m"}   # Ré bemol: segunda menor
RIFF_FIM = {0: ("o", BB, 6), 6: ("o", AB, 4), 10: ("o", G, 6)}   # último compasso: volta para o tema

# Melodias da guitarra solo, em colcheias: número = nota MIDI, "-" segura, None = pausa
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
SINCOPE = (0, 6, 12)   # 3+3+2 em semicolcheias dobradas (colcheias 0, 3 e 6)


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def env(n, a, d, s, r):
    t = np.arange(n) / SR
    e = np.where(t < a, t / max(a, 1e-4), s + (1 - s) * np.exp(-(t - a) / max(d, 1e-4)))
    k = int(r * SR)
    if 0 < k < n:
        e[-k:] *= np.linspace(1, 0, k)
    return e


def circular(fn, x):
    """Aplica um filtro no loop como se ele não tivesse começo nem fim (emenda sem estalo)."""
    return fn(np.tile(x, 3))[len(x): 2 * len(x)]


def dobrar(x):
    """O que passou do fim do loop volta para o começo."""
    y = x[:TAM].copy()
    y[: len(x) - TAM] += x[TAM:]
    return y


def por(buf, som, t, vol=1.0):
    i = int(t * SR)
    if i >= len(buf):
        return
    fim = min(len(buf), i + len(som))
    buf[i:fim] += som[: fim - i] * vol


# ---------------------------------------------------------------- guitarra
def corda(f, dur, g, brilho, rng):
    """Corda dedilhada (Karplus-Strong) com atraso fracionário: afinação exata."""
    n = int(dur * SR)
    P = SR / f
    N = int(np.floor(P - 0.6))
    d = P - N - 0.5
    c = (1 - d) / (1 + d)
    b = np.array([1.0, c])
    a = np.zeros(N + 3)
    a[0], a[1] = 1.0, c
    a[N] -= g * 0.5 * c
    a[N + 1] -= g * (0.5 + 0.5 * c)
    a[N + 2] -= g * 0.5
    exc = dsp.lp(rng.uniform(-1, 1, N), brilho)
    exc -= exc.mean()
    x = np.zeros(n)
    x[: min(N, n)] = exc[: min(N, n)]
    return signal.lfilter(b, a, x)


def power_chord(nota, dur, rng, abafado):
    """Nota base + quinta + oitava. Abafado = som curto e grave (palm mute)."""
    n = int(dur * SR)
    x = np.zeros(n)
    notas = (nota, nota + 7) if abafado else (nota, nota + 7, nota + 12)
    for k, m in enumerate(notas):
        atraso = int((0.004 * k if not abafado else 0.0015 * k) * SR)   # palhetada desce as cordas
        s = corda(hz(m), dur, 0.82 if abafado else 0.9975, 3200 if abafado else 6500, rng)
        x[atraso:] += s[: n - atraso]
    corte = int(0.012 * SR)
    x[-corte:] *= np.linspace(1, 0, corte)   # abafa a corda no fim (sem estalo)
    return x * (1.25 if abafado else 1.0)


def amplificador(x, ganho):
    """Amplificador de alto ganho em dois estágios + caixa 4x12 (filtros). Agressivo: graves
    apertados antes de distorcer (sem embolar), médios cavados e presença forte em 2-4 kHz."""
    x = dsp.hp(x, 160)                          # aperta os graves antes de distorcer
    x = x + 0.6 * dsp.bp(x, 1200, 3500)         # empurra os médios-agudos para a distorção
    y = np.tanh(ganho * x)                      # 1º estágio
    y = dsp.hp(y, 120)
    y = np.tanh(3.0 * y + 0.4 * y * np.abs(y))  # 2º estágio, assimétrico (mais harmônicos)
    y = dsp.lp(y, 7000, ordem=4)
    y = (y + 0.8 * dsp.bp(y, 85, 170)           # peso da caixa (ressonância grave)
         - 0.45 * dsp.bp(y, 350, 800)           # médios cavados (som de metal)
         + 0.4 * dsp.bp(y, 2200, 4500))         # presença: a "mordida" da palhetada
    return dsp.hp(y, 60)


def guitarra_solo(m, dur, deslize_de, puxar, rng):
    """Nota da guitarra solo (sinal limpo; a distorção vem no amplificador da trilha toda)."""
    n = int(dur * SR)
    t = np.arange(n) / SR
    f = np.full(n, hz(m))
    if puxar:
        # "Bend": começa um tom abaixo e sobe puxando a corda
        f = hz(m) * 2 ** (-2 / 12 * np.exp(-t / 0.05))
    elif deslize_de is not None and abs(deslize_de - m) <= 5:
        f = hz(m) + (hz(deslize_de) - hz(m)) * np.exp(-t / 0.02)
    vib = 1 + 0.012 * np.sin(2 * np.pi * 6.0 * t) * np.clip((t - 0.2) / 0.25, 0, 1)
    fase = np.cumsum(f * vib) / SR
    x = 2 * (fase % 1) - 1 + 0.5 * (2 * ((fase * 2 + 0.3) % 1) - 1)
    x += dsp.bp(ruido(n, rng), 1500, 5000) * np.exp(-t / 0.006) * 0.8   # palhetada
    return x * env(n, 0.003, 0.4, 0.8, 0.03) * 0.45


# ---------------------------------------------------------------- baixo e bateria
def baixo(m, dur, rng):
    n = int(dur * SR)
    t = np.arange(n) / SR
    f = hz(m)
    x = 2 * ((f * t) % 1) - 1 + 0.8 * np.sin(2 * np.pi * f * t)
    x = dsp.lp(x, 900)
    x = np.tanh(2.2 * x) + dsp.bp(ruido(n, rng), 800, 3000) * np.exp(-t / 0.005) * 0.3
    return x * env(n, 0.002, 0.15, 0.75, 0.015)


def bumbo(rng, forte=1.0):
    n = int(0.35 * SR)
    t = np.arange(n) / SR
    corpo = np.sin(dsp.fase(52 + 95 * np.exp(-t / 0.03))) * np.exp(-t / 0.18)
    batedor = dsp.bp(ruido(n, rng), 2000, 6000) * np.exp(-t / 0.003) * 0.9
    return np.tanh(1.8 * (corpo + batedor)) * forte


def caixa(rng, forte=1.0):
    n = int(0.45 * SR)
    t = np.arange(n) / SR
    pele = (np.sin(2 * np.pi * 185 * t) + 0.6 * np.sin(2 * np.pi * 290 * t)) * np.exp(-t / 0.06)
    esteira = dsp.bp(ruido(n, rng), 1500, 9000) * np.exp(-t / 0.13)
    estalo = dsp.hp(ruido(n, rng), 3000) * np.exp(-t / 0.004)
    return np.tanh(1.6 * (pele * 0.8 + esteira + estalo * 0.6)) * forte


def tom(m, rng, forte=1.0):
    n = int(0.6 * SR)
    t = np.arange(n) / SR
    f = hz(m) * (1 + 0.25 * np.exp(-t / 0.04))
    x = np.sin(dsp.fase(f)) * np.exp(-t / 0.22) + dsp.lp(ruido(n, rng), 1500) * np.exp(-t / 0.02) * 0.4
    return np.tanh(1.4 * x) * forte


def prato(rng, forte=1.0):
    n = int(2.0 * SR)
    t = np.arange(n) / SR
    x = dsp.hp(ruido(n, rng), 3500) * np.exp(-t / 0.7)
    x += dsp.metal(rng.uniform(420, 480), 2.0, rng, 0.25, razoes=(1.0, 1.47, 2.09, 2.56, 3.13),
                   quedas=[0.9, 0.7, 0.6, 0.5, 0.4])[:n]
    return x * forte


def conducao(rng, forte=1.0):
    """Prato de condução (ride): 'ping' metálico curto."""
    n = int(0.5 * SR)
    t = np.arange(n) / SR
    x = dsp.metal(rng.uniform(780, 820), 0.5, rng, 0.5, razoes=(1.0, 1.51, 2.37, 3.1),
                  quedas=[0.3, 0.2, 0.15, 0.1])[:n]
    x += dsp.hp(ruido(n, rng), 6000) * np.exp(-t / 0.08) * 0.5
    return x * forte


def chimbal(rng, forte=1.0):
    n = int(0.06 * SR)
    t = np.arange(n) / SR
    return dsp.hp(ruido(n, rng), 7000) * np.exp(-t / 0.014) * forte


# ---------------------------------------------------------------- arranjo
def compor(fase2):
    rng = np.random.default_rng(1600 if fase2 else 610)
    # Trilhas separadas (cada uma é processada inteira e depois mixada)
    gtr_L = np.zeros(N_TOTAL)     # guitarra base, gravação 1 (esquerda)
    gtr_R = np.zeros(N_TOTAL)     # guitarra base, gravação 2 (direita)
    solo = np.zeros(N_TOTAL)
    solo2 = np.zeros(N_TOTAL)     # segunda voz do solo
    bx = np.zeros(N_TOTAL)
    bat_L = np.zeros(N_TOTAL)
    bat_R = np.zeros(N_TOTAL)
    sala = np.zeros(N_TOTAL)      # o que vai para o reverb da bateria

    def bateria(som, t, vol, pan=0.0, rev=0.15):
        por(bat_L, som, t, vol * np.cos((pan + 1) * np.pi / 4) * 1.414)
        por(bat_R, som, t, vol * np.sin((pan + 1) * np.pi / 4) * 1.414)
        por(sala, som, t, vol * rev)

    def guitarra(passo_t, item, raiz, nota_base_compasso):
        """Toca um evento do riff nas duas gravações (cada uma com sua palhetada)."""
        if item == "m":
            for buf in (gtr_L, gtr_R):
                por(buf, power_chord(nota_base_compasso, SEMI * 0.95, rng, True), passo_t + rng.uniform(0, 0.004))
        else:
            _, nota, dur = item
            for buf in (gtr_L, gtr_R):
                por(buf, power_chord(nota, dur * SEMI * 0.97, rng, False), passo_t + rng.uniform(0, 0.006))

    for c in range(COMPASSOS):
        t0 = c * COMPASSO
        raiz = ACORDES[c]
        parte = "ABCD"[c // 8]
        c_parte = c % 8

        # ---------------- guitarras base
        if parte == "A":
            riff = RIFF_FIM if c_parte == 7 else (RIFF_1 if c_parte % 2 == 0 else RIFF_2)
            for passo, item in riff.items():
                guitarra(t0 + passo * SEMI, item, raiz, C)
        elif parte == "B":
            # Power chords abertos no 3+3+2, abafadas preenchendo
            for passo, dur in zip(SINCOPE, (6, 6, 4)):
                guitarra(t0 + passo * SEMI, ("o", raiz, dur), raiz, raiz)
            if fase2:
                for passo in (4, 10):
                    guitarra(t0 + passo * SEMI, "m", raiz, raiz)
        elif parte == "C":
            # Abafadas em semicolcheias sem parar, com acentos abertos no 3+3+2
            for passo in range(16):
                if passo in SINCOPE:
                    guitarra(t0 + passo * SEMI, ("o", raiz, 2), raiz, raiz)
                elif passo not in (1, 7, 13):
                    guitarra(t0 + passo * SEMI, "m", raiz, raiz)
        else:
            if c_parte < 6:
                # Parte lenta: acorde aberto soando o compasso todo
                guitarra(t0, ("o", raiz, 16), raiz, raiz)
            else:
                # Subida: abafadas em colcheias e depois semicolcheias
                passo_n = 2 if c_parte == 6 else 1
                for passo in range(0, 16, passo_n):
                    guitarra(t0 + passo * SEMI, "m" if passo else ("o", raiz, passo_n), raiz, raiz)

        # ---------------- baixo (segue a guitarra uma oitava abaixo, em colcheias)
        nota_bx = (C if parte == "A" else raiz) - 12
        if parte == "D" and c_parte < 6:
            por(bx, baixo(nota_bx, COMPASSO * 0.95, rng), t0, 0.9)
        else:
            for s in range(8):
                por(bx, baixo(nota_bx, COLCHEIA * 0.9, rng), t0 + s * COLCHEIA, 1.0 if s in (0, 3, 6) else 0.8)

        # ---------------- bateria
        if c_parte == 0 or (parte == "C" and c_parte % 2 == 0):
            bateria(prato(rng), t0, 0.7, -0.4, 0.2)
        if parte == "D" and c_parte < 6:
            # Meio-tempo pesado: bumbo no 1, caixa no 3, pratos marcando
            bateria(bumbo(rng), t0, 1.0)
            bateria(bumbo(rng), t0 + 1.5 * BATIDA, 0.8)
            bateria(caixa(rng), t0 + 2 * BATIDA, 0.85, 0.05, 0.3)
            if c_parte % 2 == 1:
                bateria(prato(rng, 0.7), t0, 0.4, 0.4, 0.2)
            for b in range(4):
                bateria(conducao(rng), t0 + b * BATIDA, 0.28, 0.4)
        else:
            if fase2 and parte in "AC":
                for s in range(16):   # bumbo duplo
                    bateria(bumbo(rng, 0.85 if s % 2 else 1.0), t0 + s * SEMI, 0.75)
            else:
                for s in (0, 3, 6) if parte != "C" else range(8):
                    bateria(bumbo(rng), t0 + s * COLCHEIA, 0.9)
            for b in (1, 3):
                bateria(caixa(rng), t0 + b * BATIDA, 0.85, 0.05, 0.25)
            for s in range(8):
                if parte == "B":
                    bateria(conducao(rng, 1.0 if s % 2 == 0 else 0.7), t0 + s * COLCHEIA, 0.4, 0.4)
                else:
                    bateria(chimbal(rng, 1.0 if s % 2 == 0 else 0.6), t0 + s * COLCHEIA, 0.55, 0.35)
        # Viradas: tons no fim das partes A, B e C; caixa acelerando no fim da música
        if c_parte == 7 and parte != "D":
            for i, (m, pan) in enumerate(((52, -0.3), (52, -0.3), (47, 0.0), (47, 0.0), (43, 0.3), (43, 0.3), (40, 0.4), (40, 0.4))):
                bateria(tom(m, rng, 0.6 + 0.05 * i), t0 + 2 * BATIDA + i * SEMI, 0.7, pan, 0.2)
        if parte == "D" and c_parte >= 6:
            passos = 8 if c_parte == 6 else 16
            for s in range(passos):
                fr = (s + (0 if c_parte == 6 else 8)) / 24
                bateria(caixa(rng, 0.35 + 0.65 * fr), t0 + s * COMPASSO / passos, 0.7, 0.05, 0.2)
            for s in range(0, 16, 2 if c_parte == 6 else 1):
                bateria(bumbo(rng), t0 + s * SEMI, 0.7)

    # ---------------- guitarra solo
    def tocar(tema, compasso_ini, oitava=0, voz2=False, volume=1.0):
        i, anterior = 0, None
        while i < len(tema):
            m = tema[i]
            j = i + 1
            while j < len(tema) and tema[j] == "-":
                j += 1
            if isinstance(m, int):
                ini = compasso_ini * COMPASSO + i * COLCHEIA
                dur = (j - i) * COLCHEIA * 0.96
                nota = m + oitava
                puxar = (j - i) >= 4 and rng.uniform() < 0.6   # notas longas às vezes entram "puxadas"
                por(solo, guitarra_solo(nota, dur, anterior, puxar, rng), ini, volume)
                if voz2:
                    escala = [0, 2, 3, 5, 7, 8, 10]
                    grau = (nota - 60) % 12
                    abaixo = next(nota - d for d in (3, 4) if (grau - d) % 12 in escala)
                    por(solo2, guitarra_solo(abaixo, dur, None, puxar, rng), ini, volume)
                anterior = nota
            else:
                anterior = None
            i = j

    tocar(TEMA_B, 8, oitava=12 if fase2 else 0, voz2=fase2)
    tocar(TEMA_C, 16, voz2=fase2)
    tocar(TEMA_D, 24, voz2=True)

    # ---------------- processamento e mixagem (tudo circular: o loop emenda sem estalo)
    ganho_base = 45 if fase2 else 35
    gL = circular(lambda x: amplificador(x, ganho_base), dobrar(gtr_L))
    gR = circular(lambda x: amplificador(x, ganho_base), dobrar(gtr_R))
    s1 = circular(lambda x: amplificador(x, 25), dobrar(solo))
    s2 = circular(lambda x: amplificador(x, 25), dobrar(solo2))
    baixo_f = circular(lambda x: dsp.hp(dsp.lp(x, 2500), 40), dobrar(bx))
    bL, bR, sala_l = dobrar(bat_L), dobrar(bat_R), dobrar(sala)

    def eco(x, passos, fb):
        y = x.copy()
        atraso = int(passos * SEMI * SR)
        for k in range(1, 4):
            y += np.roll(x, k * atraso) * fb ** k
        return y

    def reverb_circ(x, dur, corte, semente):
        r = dsp.reverb(x, dur, 1.0, corte, np.random.default_rng(semente))
        return dobrar(np.concatenate([r, np.zeros(max(0, N_TOTAL - len(r)))])[:N_TOTAL]) if len(r) <= N_TOTAL else \
            _dobrar_longo(r)

    solo_mix = s1 + 0.6 * s2
    solo_L = solo_mix + 0.35 * eco(solo_mix, 3, 0.4) * 0.8
    solo_R = solo_mix + 0.35 * np.roll(eco(solo_mix, 3, 0.4), int(SEMI * SR)) * 0.8
    rev_solo = reverb_circ(solo_mix, 2.2, 5000, 11)
    rev_sala = reverb_circ(sala_l, 1.2, 6000, 12)

    def nivel(x):
        return x / (np.sqrt(np.mean(x ** 2)) + 1e-9)

    gL, gR = nivel(gL), nivel(gR)
    sl, sr_ = nivel(solo_L), nivel(solo_R)
    norma_solo = np.sqrt(np.mean(solo_L ** 2)) + 1e-9
    bxn = nivel(baixo_f)
    norma_bat = np.sqrt(np.mean(((bL + bR) / 2) ** 2)) + 1e-9

    L = (0.58 * gL + 0.15 * gR + 0.36 * sl + 0.22 * bxn + 0.62 * bL / norma_bat
         + 0.10 * rev_solo / norma_solo + 0.12 * rev_sala / norma_bat)
    R = (0.15 * gL + 0.58 * gR + 0.36 * sr_ + 0.22 * bxn + 0.62 * bR / norma_bat
         + 0.10 * rev_solo / norma_solo + 0.12 * rev_sala / norma_bat)
    return L, R


def _dobrar_longo(r):
    y = np.zeros(TAM)
    for i in range(0, len(r), TAM):
        pedaco = r[i: i + TAM]
        y[: len(pedaco)] += pedaco
    return y


def finalizar(L, R):
    L = circular(lambda x: dsp.lp(dsp.hp(x, 45), 14000), L)
    R = circular(lambda x: dsp.lp(dsp.hp(x, 45), 14000), R)
    pico = max(np.max(np.abs(L)), np.max(np.abs(R)))
    # Compressão forte (som 'na cara', alto como música de rock gravada)
    L, R = np.tanh(2.6 * L / pico) / np.tanh(2.6), np.tanh(2.6 * R / pico) / np.tanh(2.6)
    return np.stack([L, R]) * 10 ** (-1.0 / 20)


def main():
    for nome, f2 in (("boss_fase1", False), ("boss_fase2", True)):
        x = finalizar(*compor(f2))
        dsp.salvar_wav(os.path.join(PASTA, nome + ".wav"), x, SR)
        rms = 20 * np.log10(np.sqrt(np.mean(x ** 2)))
        salto = np.max(np.abs(x[:, 0] - x[:, -1]))
        print(f"{nome}.wav  {x.shape[1] / SR:.2f}s  rms {rms:.1f} dB  emenda {salto:.3f}")


if __name__ == "__main__":
    main()
