"""Gera todos os efeitos sonoros em assets/audio/sfx/ (WAV mono 44.1 kHz).
Uso: python gerar_sfx.py <pasta_do_projeto>
Sons com variações saem como nome_1.wav, nome_2.wav... (o jogo sorteia uma)."""
import os
import zlib
import sys
import numpy as np
from dsp import *

PASTA = os.path.join(sys.argv[1] if len(sys.argv) > 1 else ".", "assets", "audio", "sfx")
os.makedirs(PASTA, exist_ok=True)
SONS = {}


def som(nome, variacoes=1):
    def reg(func):
        SONS[nome] = (func, variacoes)
        return func
    return reg


def bolhinhas(buf, rng, qtd, ini, fim, fmin, fmax, amp=0.3, dur=(0.02, 0.06)):
    for _ in range(qtd):
        f = rng.uniform(fmin, fmax)
        colocar(buf, bolha(f, f * rng.uniform(1.3, 2.0), rng.uniform(*dur), amp * rng.uniform(0.4, 1.0)), rng.uniform(ini, fim))
    return buf


# ============================================================== JOGADOR / ATAQUES
@som("corte_agua", 3)
def corte_agua(rng):
    d = 0.5
    n = int(d * SR)
    buf = np.zeros(n)
    # Rasgo d'água: ruído com filtro varrendo do agudo pro grave
    w = int(0.26 * SR)
    fc = varredura(rng.uniform(3800, 4600), rng.uniform(600, 800), w)
    rasgo = svf(ruido(w, rng), fc, q=2.2, modo="bp") * env_ad(w, 0.025, 0.05, 0.18)
    colocar(buf, rasgo * 1.3, 0.0)
    # Corpo grave do golpe
    colocar(buf, lp(ruido(int(0.12 * SR), rng), 500) * env_exp(int(0.12 * SR), 0.005, 0.04) * 0.9, 0.02)
    # Respingo: chiado agudo + gotinhas
    sp = int(0.3 * SR)
    colocar(buf, hp(ruido(sp, rng), 2500) * env_exp(sp, 0.004, 0.07) * 0.35, 0.07)
    bolhinhas(buf, rng, 9, 0.06, 0.3, 1400, 3200, 0.25)
    return reverb(buf, 0.5, 0.18, 5000, rng)


@som("bolha_disparo", 3)
def bolha_disparo(rng):
    buf = np.zeros(int(0.35 * SR))
    f = rng.uniform(300, 380)
    colocar(buf, bolha(f, f * 3.2, 0.16, 1.0, 0.06), 0.0)
    colocar(buf, bolha(f * 2, f * 5, 0.08, 0.45, 0.03), 0.035)
    sopro = int(0.08 * SR)
    colocar(buf, lp(ruido(sopro, rng), 900) * env_exp(sopro, 0.005, 0.025) * 0.4, 0.0)
    return reverb(buf, 0.35, 0.15, 3500, rng)


@som("bolha_estouro", 3)
def bolha_estouro(rng):
    buf = np.zeros(int(0.3 * SR))
    colocar(buf, hp(ruido(int(0.006 * SR), rng), 2000) * 0.8, 0.0)
    f = rng.uniform(1300, 1700)
    colocar(buf, bolha(f, f * 0.35, 0.05, 0.9, 0.018), 0.0)
    bolhinhas(buf, rng, 6, 0.005, 0.09, 1800, 4200, 0.3, (0.012, 0.03))
    sp = int(0.12 * SR)
    colocar(buf, hp(ruido(sp, rng), 3000) * env_exp(sp, 0.002, 0.03) * 0.3, 0.003)
    return reverb(buf, 0.3, 0.15, 6000, rng)


@som("pulso")
def pulso(rng):
    d = 1.0
    n = int(d * SR)
    t = np.arange(n) / SR
    sub = np.sin(fase(varredura(120, 38, n))) * env_exp(n, 0.01, 0.3)
    fc = 200 + 1300 * np.sin(np.pi * np.clip(t / 0.55, 0, 1)) ** 2
    sopro = svf(ruido(n, rng), fc, 1.5, "lp") * env_ad(n, 0.05, 0.25, 0.4) * 0.7
    brilho = np.sin(2 * np.pi * 660 * t + 3 * np.sin(2 * np.pi * 5 * t)) * env_exp(n, 0.02, 0.18) * 0.12
    buf = sub + sopro + brilho
    bolhinhas(buf, rng, 10, 0.05, 0.5, 250, 700, 0.25, (0.04, 0.09))
    return reverb(buf, 1.0, 0.3, 2500, rng)


@som("agua_viva_lanca")
def agua_viva_lanca(rng):
    n = int(0.4 * SR)
    t = np.arange(n) / SR
    w = svf(ruido(n, rng), varredura(500, 2200, n), 2.0, "bp") * env_ad(n, 0.03, 0.06, 0.2) * 0.8
    bamba = np.sin(fase(480 + 90 * np.sin(2 * np.pi * 17 * t))) * env_exp(n, 0.02, 0.1) * 0.35
    return reverb(w + bamba, 0.4, 0.2, 4000, rng)


@som("agua_viva_pousa")
def agua_viva_pousa(rng):
    n = int(0.6 * SR)
    t = np.arange(n) / SR
    buf = np.zeros(n)
    sq = svf(ruido(n, rng), varredura(2600, 280, n), 1.8, "lp") * env_exp(n, 0.004, 0.11)
    sq *= 1 + 0.6 * np.sin(2 * np.pi * 23 * t)
    buf += sq * 1.2
    buf += np.sin(fase(varredura(260, 85, n))) * env_exp(n, 0.003, 0.08) * 0.8
    # Faísca no final (a zona elétrica ligando)
    for _ in range(7):
        k = int(rng.uniform(0.008, 0.02) * SR)
        colocar(buf, hp(ruido(k, rng), 3000) * 0.35, rng.uniform(0.08, 0.35))
    bolhinhas(buf, rng, 8, 0.02, 0.3, 500, 1500, 0.3)
    return reverb(buf, 0.6, 0.22, 3500, rng)


@som("choque", 4)
def choque(rng):
    d = rng.uniform(0.16, 0.24)
    n = int(d * SR)
    t = np.arange(n) / SR
    f = rng.uniform(95, 130)
    zumbido = np.sign(np.sin(2 * np.pi * f * t)) * 0.5 + (2 * ((f * 2 * t) % 1) - 1) * 0.5
    portao = np.repeat(rng.random(n // 220 + 1) > 0.35, 220)[:n].astype(float)
    portao = lp(portao, 600)
    estalos = np.zeros(n)
    for _ in range(int(d * 90)):
        k = int(rng.uniform(0.001, 0.004) * SR)
        colocar(estalos, ruido(k, rng), rng.uniform(0, d * 0.9))
    x = hp(zumbido * portao * 0.6 + bp(estalos, 2500, 9000) * 0.9, 250)
    return x * env_exp(n, 0.002, d * 0.45)


@som("lula_jato")
def lula_jato(rng):
    n = int(0.35 * SR)
    w = svf(ruido(n, rng), varredura(350, 1700, n), 1.6, "bp") * env_ad(n, 0.01, 0.12, 0.2)
    buf = w * 1.1
    bolhinhas(buf, rng, 7, 0.0, 0.25, 600, 1600, 0.25)
    return reverb(buf, 0.35, 0.18, 4000, rng)


@som("lula_tinta")
def lula_tinta(rng):
    n = int(0.7 * SR)
    t = np.arange(n) / SR
    am = 1 + 0.7 * np.sin(fase(np.full(n, 1.0) * rng.uniform(16, 24) + 6 * np.sin(2 * np.pi * 3 * t)))
    sp = svf(ruido(n, rng), varredura(1900, 220, n), 2.0, "lp") * env_exp(n, 0.006, 0.18) * am
    buf = sp * 1.2
    for _ in range(6):
        f = rng.uniform(150, 380)
        colocar(buf, bolha(f, f * 2, rng.uniform(0.06, 0.12), 0.45), rng.uniform(0.03, 0.4))
    return reverb(buf, 0.8, 0.28, 2000, rng)


@som("ourico_hit", 3)
def ourico_hit(rng):
    n = int(0.12 * SR)
    t = np.arange(n) / SR
    f = rng.uniform(2300, 2900)
    x = (np.sin(2 * np.pi * f * t) + 0.5 * np.sin(2 * np.pi * f * 1.52 * t)) * np.exp(-t / 0.02)
    x += hp(ruido(n, rng), 4000) * np.exp(-t / 0.003)
    return x * 0.7


@som("player_dano", 2)
def player_dano(rng):
    n = int(0.5 * SR)
    buf = np.zeros(n)
    buf += np.sin(fase(varredura(170, 52, n))) * env_exp(n, 0.002, 0.07) * 1.0
    k = int(0.08 * SR)
    colocar(buf, lp(ruido(k, rng), 700) * env_exp(k, 0.002, 0.02) * 0.8, 0.0)
    # Bolhas escapando (perdeu o fôlego)
    for i in range(6):
        f = rng.uniform(220, 520)
        colocar(buf, bolha(f, f * 2.2, rng.uniform(0.05, 0.09), 0.4), 0.05 + i * rng.uniform(0.03, 0.05))
    return reverb(buf, 0.6, 0.25, 2500, rng)


@som("game_over")
def game_over(rng):
    d = 4.2
    buf = np.zeros(int(d * SR))
    notas = [(440.0, 0.0, 0.5), (349.23, 0.42, 0.5), (293.66, 0.84, 0.5), (220.0, 1.26, 2.6)]
    for f, ini, dur in notas:
        n = int(dur * SR)
        t = np.arange(n) / SR
        tri = 2 * np.abs(2 * ((f * t) % 1) - 1) - 1
        x = (tri * 0.6 + np.sin(2 * np.pi * f * t) * 0.6 + np.sin(2 * np.pi * f / 2 * t) * 0.3)
        x *= 1 + 0.004 * np.sin(2 * np.pi * 5 * t)
        colocar(buf, lp(x, 1800) * env_ad(n, 0.02, dur * 0.4, dur * 0.6) * 0.55, ini)
    bolhinhas(buf, rng, 22, 0.1, 3.0, 300, 900, 0.18, (0.05, 0.1))
    return reverb(buf, 2.2, 0.4, 2200, rng)


# ============================================================== INIMIGOS
@som("lata_hit", 3)
def lata_hit(rng):
    n = int(0.3 * SR)
    x = metal(rng.uniform(560, 760), 0.3, rng, 1.0)
    x += lp(ruido(n, rng), 1500) * env_exp(n, 0.001, 0.012) * 0.5
    return x


@som("lata_morte", 3)
def lata_morte(rng):
    d = 0.9
    buf = np.zeros(int(d * SR))
    # Lata amassando: vários estalos metálicos em sequência
    tt = 0.0
    for i in range(rng.integers(6, 10)):
        colocar(buf, metal(rng.uniform(380, 900), 0.12, rng, rng.uniform(0.4, 0.8)), tt)
        tt += rng.uniform(0.012, 0.03)
    k = int(0.25 * SR)
    colocar(buf, bp(ruido(k, rng), 900, 3500) * env_exp(k, 0.002, 0.06) * 0.7, 0.0)
    colocar(buf, bumbo(140, 55, 0.25, 0.7), 0.0)
    # Bolhas de ar saindo da lata
    for i in range(9):
        f = rng.uniform(300, 900)
        colocar(buf, bolha(f, f * 2.3, rng.uniform(0.04, 0.09), 0.35), rng.uniform(0.12, 0.6))
    return reverb(buf, 0.6, 0.2, 4000, rng)


@som("suco_hit", 3)
def suco_hit(rng):
    n = int(0.2 * SR)
    t = np.arange(n) / SR
    x = lp(ruido(n, rng), rng.uniform(700, 1100)) * env_exp(n, 0.002, 0.03) * 1.1
    f = rng.uniform(800, 1000)
    x += np.sin(2 * np.pi * f * t) * np.exp(-t / 0.018) * 0.4 + np.sin(2 * np.pi * f * 1.6 * t) * np.exp(-t / 0.01) * 0.25
    colocar(x, bolha(600, 1300, 0.05, 0.3), 0.02)
    return x


@som("suco_morte", 3)
def suco_morte(rng):
    d = 0.8
    n = int(d * SR)
    buf = np.zeros(n)
    sp = svf(ruido(n, rng), varredura(3200, 380, n), 1.8, "lp") * env_exp(n, 0.003, 0.09)
    buf += sp * 1.1
    k = int(0.25 * SR)
    colocar(buf, bp(ruido(k, rng), 2500, 6000) * env_ad(k, 0.005, 0.06, 0.15) * 0.35, 0.03)
    colocar(buf, bumbo(160, 70, 0.18, 0.5), 0.0)
    bolhinhas(buf, rng, 14, 0.03, 0.5, 600, 1600, 0.3)
    return reverb(buf, 0.6, 0.22, 3500, rng)


@som("suco_tiro", 2)
def suco_tiro(rng):
    n = int(0.18 * SR)
    x = bp(ruido(n, rng), 900, 2200) * env_exp(n, 0.003, 0.03) * 0.8
    colocar(x, bolha(480, 1200, 0.07, 0.6), 0.005)
    return x


@som("gota_splat", 3)
def gota_splat(rng):
    n = int(0.25 * SR)
    x = lp(ruido(n, rng), 1600) * env_exp(n, 0.002, 0.035)
    f = rng.uniform(700, 1000)
    colocar(x, bolha(f, f * 0.5, 0.05, 0.4), 0.0)
    bolhinhas(x, rng, 3, 0.01, 0.08, 1500, 3000, 0.2)
    return x


@som("elite_pulo")
def elite_pulo(rng):
    n = int(0.55 * SR)
    t = np.arange(n) / SR
    w = svf(ruido(n, rng), varredura(250, 2600, n), 1.4, "bp") * env_ad(n, 0.25, 0.1, 0.18)
    k = int(0.22 * SR)
    saw = 2 * ((np.cumsum(varredura(95, 70, k)) / SR) % 1) - 1
    grunhido = lp(saw, 500) * env_exp(k, 0.01, 0.08)
    buf = w * 0.9
    colocar(buf, grunhido * 0.7, 0.0)
    return reverb(buf, 0.5, 0.2, 3500, rng)


@som("elite_aviso")
def elite_aviso(rng):
    n = int(0.9 * SR)
    t = np.arange(n) / SR
    fr = varredura(200, 330, n)
    x = np.sin(fase(fr)) + 0.35 * np.sin(fase(fr * 2.01))
    x *= 0.55 + 0.45 * np.sin(2 * np.pi * 9 * t)
    x = lp(x, 1600) * env_ad(n, 0.05, 0.6, 0.25)
    return reverb(x * 0.7, 0.8, 0.3, 2500, rng)


@som("elite_impacto")
def elite_impacto(rng):
    d = 1.4
    n = int(d * SR)
    buf = np.zeros(n)
    colocar(buf, bumbo(95, 30, 0.8, 1.2), 0.0)
    cr = int(0.9 * SR)
    colocar(buf, svf(ruido(cr, rng), varredura(4500, 260, cr), 1.2, "lp") * env_exp(cr, 0.003, 0.2) * 1.0, 0.0)
    colocar(buf, hp(ruido(int(0.4 * SR), rng), 2500) * env_exp(int(0.4 * SR), 0.004, 0.1) * 0.35, 0.03)
    bolhinhas(buf, rng, 16, 0.05, 0.6, 400, 2500, 0.3)
    return reverb(np.tanh(buf * 1.3), 1.2, 0.3, 2500, rng)


@som("elite_morte")
def elite_morte(rng):
    d = 1.8
    buf = np.zeros(int(d * SR))
    colocar(buf, bumbo(80, 28, 1.0, 1.1), 0.0)
    tt = 0.0
    for i in range(12):
        colocar(buf, metal(rng.uniform(200, 520), 0.25, rng, rng.uniform(0.4, 0.8)), tt)
        tt += rng.uniform(0.02, 0.06)
    k = int(1.0 * SR)
    colocar(buf, svf(ruido(k, rng), varredura(3000, 200, k), 1.0, "lp") * env_exp(k, 0.003, 0.3) * 0.9, 0.0)
    bolhinhas(buf, rng, 25, 0.1, 1.2, 200, 1200, 0.3, (0.05, 0.12))
    return reverb(np.tanh(buf), 1.4, 0.3, 2500, rng)


@som("elite_chegada")
def elite_chegada(rng):
    """Ferroada de música: acorde menor pesado + tímpano (o chefinho chegou)."""
    d = 3.2
    n = int(d * SR)
    t = np.arange(n) / SR
    buf = np.zeros(n)
    # Subida de prato invertido antes do golpe
    k = int(0.6 * SR)
    colocar(buf, hp(ruido(k, rng), 3000) * np.linspace(0, 1, k) ** 3 * 0.35, 0.0)
    m = int(2.6 * SR)
    tm = np.arange(m) / SR
    acorde = np.zeros(m)
    for f in (73.42, 110.0, 146.83, 174.61, 220.0):
        for desafina in (-0.006, 0.0, 0.007):
            acorde += 2 * ((f * (1 + desafina) * tm + rng.uniform()) % 1) - 1
    fc = 300 + 2200 * np.exp(-tm / 0.25)
    acorde = svf(acorde / 12, fc, 1.2, "lp") * env_ad(m, 0.01, 1.2, 1.3)
    colocar(buf, acorde * 1.6, 0.6)
    tim = int(1.2 * SR)
    ttim = np.arange(tim) / SR
    timpano = np.sin(fase(varredura(80, 62, tim))) * np.exp(-ttim / 0.35) + lp(ruido(tim, rng), 400) * np.exp(-ttim / 0.05) * 0.5
    colocar(buf, timpano * 1.0, 0.6)
    return reverb(np.tanh(buf * 1.2), 2.0, 0.35, 3000, rng)


# ============================================================== BOSS (petróleo: grave e viscoso)
def caverna(x, rng, dur=3.6, mix=0.45):
    """Eco de caverna submarina: reflexões distintas + cauda longa e abafada."""
    pre = int(0.03 * SR)
    seco = np.concatenate([np.zeros(pre), x])
    buf = np.concatenate([seco, np.zeros(int(0.8 * SR))])
    for atraso, ganho, corte in ((0.17, 0.42, 1400), (0.31, 0.3, 1000), (0.52, 0.2, 700)):
        k = int(atraso * SR)
        eco = lp(x, corte) * ganho
        buf[pre + k: pre + k + len(eco)] += eco[: len(buf) - pre - k]
    return reverb(buf, dur, mix, 1500, rng)


def rugido(rng, d=2.0, contorno=(42, 55, 38), abre=(0.0, 0.35, 1.0), formantes_fim=(420, 820), amp=1.0, fry=34.0):
    """Rugido grave e intimidador: fundamental 35-55 Hz, sub-oitava, 'vocal fry',
    distorção leve e formantes que ABREM (boca abrindo) e fecham no fim."""
    n = int(d * SR)
    s_ = np.linspace(0, 1, n)
    f0 = np.interp(s_, abre, contorno)
    jitter = 1 + 0.025 * lp(ruido(n, rng), 25) * 8
    fr = f0 * jitter
    saw = 2 * ((np.cumsum(fr) / SR) % 1) - 1
    pulso = np.where((np.cumsum(fr * 1.003) / SR) % 1 < 0.3, 1.0, -1.0)
    sub = np.sin(fase(fr / 2))
    fonte = saw * 0.8 + pulso * 0.35 + 0.08 * lp(ruido(n, rng), 900)
    # Vocal fry: pulsos irregulares de garganta (o que dá a "aspereza" do rugido)
    fry_am = 1 + 0.38 * np.sin(fase(fry + 8 * lp(ruido(n, rng), 6) * 25))
    fonte *= fry_am
    f1 = np.interp(s_, [0, 0.3, 0.75, 1], [300, 760, 650, formantes_fim[0]])
    f2 = np.interp(s_, [0, 0.3, 0.75, 1], [650, 1300, 1100, formantes_fim[1]])
    voz = svf(fonte, f1, 4.0, "bp") + 0.6 * svf(fonte, f2, 5.0, "bp") + 0.25 * svf(fonte, 2500, 6.0, "bp")
    corpo = lp(fonte, 220) * 0.9 + sub * 0.7  # peito: o grave que "empurra" o ar
    x = np.tanh(1.7 * (voz * 1.3 + corpo))
    return x * env_ad(n, 0.18, d * 0.5, d * 0.4) * amp


@som("boss_rugido")
def boss_rugido(rng):
    """Rugido curto: quando ele começa a lutar."""
    buf = rugido(rng, 1.7, (40, 54, 36))
    for i in range(4):
        colocar(buf, gloop(rng.uniform(60, 110), rng.uniform(0.15, 0.3), 0.35, rng), rng.uniform(0.0, 1.3))
    return caverna(buf, rng, 3.0, 0.4)


@som("boss_rugido_grande")
def boss_rugido_grande(rng):
    """Rugido enorme da transformação: dois fôlegos, o segundo mais alto e mais longo."""
    d = 4.6
    buf = np.zeros(int(d * SR))
    colocar(buf, rugido(rng, 1.3, (38, 46, 34), amp=0.7), 0.0)
    colocar(buf, rugido(rng, 3.0, (36, 55, 33), abre=(0.0, 0.4, 1.0), amp=1.0, fry=29.0), 1.1)
    for i in range(8):
        colocar(buf, gloop(rng.uniform(55, 100), rng.uniform(0.2, 0.4), 0.35, rng), rng.uniform(0.2, 3.8))
    return caverna(buf, rng, 4.0, 0.45)


@som("boss_rosnado", 3)
def boss_rosnado(rng):
    """Rosnado baixo e contínuo de vez em quando durante a luta (ameaça, não susto)."""
    d = rng.uniform(1.8, 2.4)
    x = rugido(rng, d, (rng.uniform(36, 40), rng.uniform(41, 45), rng.uniform(34, 37)),
               formantes_fim=(320, 700), amp=0.8, fry=rng.uniform(22, 28))
    n = len(x)
    t = np.arange(n) / SR
    x = lp(x, 900) * (0.75 + 0.25 * np.sin(2 * np.pi * rng.uniform(4.5, 6.5) * t))  # boca fechada, pulsando
    return caverna(x, rng, 3.0, 0.4)


@som("boss_surgir")
def boss_surgir(rng):
    d = 2.4
    n = int(d * SR)
    t = np.arange(n) / SR
    ronco = svf(ruido(n, rng), varredura(70, 650, n), 1.5, "lp") * env_ad(n, 1.6, 0.3, 0.5) * 1.3
    sub = np.sin(fase(varredura(30, 55, n))) * env_ad(n, 1.5, 0.4, 0.5) * 0.8
    buf = ronco + sub
    for i in range(14):
        colocar(buf, gloop(rng.uniform(60, 160), rng.uniform(0.15, 0.35), 0.5, rng), rng.uniform(0.2, 2.0))
    colocar(buf, bumbo(90, 30, 0.8, 1.0), 1.75)
    return reverb(np.tanh(buf), 1.8, 0.3, 2000, rng)


@som("boss_impacto", 3)
def boss_impacto(rng):
    d = 1.1
    n = int(d * SR)
    t = np.arange(n) / SR
    buf = np.zeros(n)
    colocar(buf, bumbo(85, 28, 0.7, 1.1), 0.0)
    am = 1 + 0.6 * np.sin(2 * np.pi * rng.uniform(18, 28) * t)
    colocar(buf, svf(ruido(n, rng), varredura(2200, 250, n), 1.6, "lp") * env_exp(n, 0.003, 0.14) * am * 0.9, 0.0)
    for i in range(4):
        colocar(buf, gloop(rng.uniform(80, 150), rng.uniform(0.12, 0.25), 0.5, rng), rng.uniform(0.03, 0.4))
    return reverb(np.tanh(buf * 1.2), 1.1, 0.28, 2000, rng)


@som("boss_peteleco")
def boss_peteleco(rng):
    n = int(0.4 * SR)
    w = svf(ruido(n, rng), varredura(700, 3200, n), 2.0, "bp") * env_ad(n, 0.01, 0.04, 0.12)
    buf = w * 1.0
    colocar(buf, gloop(130, 0.18, 0.7, rng), 0.02)
    return reverb(buf, 0.5, 0.2, 3000, rng)


@som("boss_agarrar")
def boss_agarrar(rng):
    n = int(0.6 * SR)
    t = np.arange(n) / SR
    sq = lp(ruido(n, rng), 900) * env_exp(n, 0.01, 0.12) * (1 + 0.8 * np.sin(2 * np.pi * 21 * t))
    buf = sq * 1.1
    colocar(buf, gloop(70, 0.35, 0.8, rng), 0.0)
    colocar(buf, gloop(110, 0.2, 0.5, rng), 0.15)
    return reverb(buf, 0.7, 0.25, 2000, rng)


@som("boss_tapa")
def boss_tapa(rng):
    d = 0.8
    n = int(d * SR)
    buf = np.zeros(n)
    w = int(0.4 * SR)
    colocar(buf, svf(ruido(w, rng), varredura(2400, 350, w), 1.5, "bp") * env_ad(w, 0.12, 0.08, 0.2) * 1.1, 0.0)
    k = int(0.3 * SR)
    colocar(buf, lp(ruido(k, rng), 1400) * env_exp(k, 0.002, 0.05) * 1.0, 0.3)
    colocar(buf, bumbo(110, 45, 0.3, 0.6), 0.3)
    colocar(buf, gloop(100, 0.2, 0.5, rng), 0.32)
    return reverb(buf, 0.8, 0.25, 2500, rng)


@som("boss_onda")
def boss_onda(rng):
    d = 2.0
    n = int(d * SR)
    t = np.arange(n) / SR
    fc = 180 + 1500 * np.sin(np.pi * np.clip(t / 1.3, 0, 1)) ** 2
    mar = svf(ruido(n, rng), fc, 1.3, "lp") * (0.7 + 0.3 * np.sin(2 * np.pi * 3 * t)) * env_ad(n, 0.4, 0.7, 0.8)
    buf = mar * 1.3 + np.sin(fase(np.full(n, 42.0))) * env_ad(n, 0.5, 0.6, 0.8) * 0.5
    for i in range(10):
        colocar(buf, gloop(rng.uniform(70, 140), rng.uniform(0.15, 0.3), 0.4, rng), rng.uniform(0.2, 1.6))
    k = int(0.8 * SR)
    colocar(buf, hp(ruido(k, rng), 1200) * env_exp(k, 0.01, 0.2) * 0.4, 1.0)
    return reverb(np.tanh(buf), 1.4, 0.3, 2000, rng)


@som("boss_carga")
def boss_carga(rng):
    """Máquina ligando (começo da transformação em fábrica)."""
    d = 2.4
    n = int(d * SR)
    t = np.arange(n) / SR
    fr = varredura(38, 170, n)
    motor = 2 * ((np.cumsum(fr) / SR) % 1) - 1
    motor = svf(motor, varredura(200, 2200, n), 2.0, "lp") * np.linspace(0.3, 1, n)
    apito = np.sin(fase(varredura(300, 1300, n))) * np.linspace(0, 0.18, n)
    buf = motor * 0.7 + apito
    # Catraca acelerando
    tt, passo = 0.0, 0.16
    while tt < d - 0.1:
        colocar(buf, metal(rng.uniform(900, 1300), 0.06, rng, 0.35), tt)
        tt += passo
        passo = max(0.03, passo * 0.9)
    vapor = hp(ruido(n, rng), 3000) * np.linspace(0, 0.3, n) ** 2
    return reverb(np.tanh((buf + vapor) * 1.4), 1.2, 0.25, 3000, rng)


@som("boss_transforma")
def boss_transforma(rng):
    d = 3.0
    buf = np.zeros(int(d * SR))
    colocar(buf, bumbo(80, 26, 1.2, 1.2), 0.0)
    colocar(buf, metal(110, 2.6, rng, 1.0, razoes=(1.0, 2.24, 3.56, 5.1, 6.9), quedas=[1.4, 1.0, 0.7, 0.5, 0.3]), 0.0)
    k = int(1.6 * SR)
    colocar(buf, hp(ruido(k, rng), 2200) * env_exp(k, 0.01, 0.5) * 0.5, 0.05)
    colocar(buf, rugido(rng, 1.6, (40, 52, 36), amp=0.6), 0.2)
    return reverb(np.tanh(buf * 1.2), 2.2, 0.35, 2500, rng)


@som("boss_jato")
def boss_jato(rng):
    d = 1.1
    n = int(d * SR)
    t = np.arange(n) / SR
    gorgolejo = lp(ruido(n, rng), 500) * (1 + 0.8 * np.sin(fase(22 + 14 * lp(ruido(n, rng), 6) * 30)))
    pressao = bp(ruido(n, rng), 1800, 4200) * 0.35
    buf = (gorgolejo * 1.2 + pressao) * env_ad(n, 0.06, 0.65, 0.35)
    for i in range(8):
        colocar(buf, gloop(rng.uniform(80, 170), rng.uniform(0.1, 0.22), 0.45, rng), rng.uniform(0.0, 0.8))
    return reverb(np.tanh(buf), 0.9, 0.25, 2500, rng)


@som("boss_chuva")
def boss_chuva(rng):
    d = 1.2
    buf = np.zeros(int(d * SR))
    for i in range(14):
        k = int(0.08 * SR)
        colocar(buf, lp(ruido(k, rng), rng.uniform(900, 1800)) * env_exp(k, 0.002, 0.018) * rng.uniform(0.4, 0.9), rng.uniform(0.0, 1.0))
        if rng.random() < 0.5:
            colocar(buf, gloop(rng.uniform(140, 260), 0.1, 0.3, rng), rng.uniform(0.0, 1.0))
    return reverb(buf, 0.9, 0.3, 3000, rng)


@som("boss_meteoro")
def boss_meteoro(rng):
    n = int(0.8 * SR)
    t = np.arange(n) / SR
    fr = varredura(1500, 320, n) * (1 + 0.01 * np.sin(2 * np.pi * 7 * t))
    apito = np.sin(fase(fr)) * env_ad(n, 0.05, 0.55, 0.2) * 0.35
    rajada = svf(ruido(n, rng), varredura(400, 2000, n), 1.2, "lp") * np.linspace(0.1, 0.6, n)
    return reverb(apito + rajada, 0.5, 0.2, 3500, rng)


@som("boss_gota", 3)
def boss_gota(rng):
    d = 0.55
    n = int(d * SR)
    buf = np.zeros(n)
    k = int(0.3 * SR)
    colocar(buf, lp(ruido(k, rng), 1300) * env_exp(k, 0.002, 0.05) * 1.0, 0.0)
    colocar(buf, gloop(rng.uniform(90, 140), 0.22, 0.7, rng), 0.0)
    colocar(buf, bumbo(120, 50, 0.2, 0.5), 0.0)
    return reverb(buf, 0.6, 0.25, 2500, rng)


@som("boss_coluna", 2)
def boss_coluna(rng):
    d = 1.3
    n = int(d * SR)
    buf = np.zeros(n)
    r = int(0.35 * SR)
    colocar(buf, lp(ruido(r, rng), 250) * np.linspace(0, 1, r) ** 2 * 1.0, 0.0)
    e = int(0.9 * SR)
    te = np.arange(e) / SR
    erupcao = bp(ruido(e, rng), 500, 2400) * env_exp(e, 0.005, 0.25) * (1 + 0.5 * np.sin(2 * np.pi * 24 * te))
    colocar(buf, erupcao * 1.1, 0.33)
    colocar(buf, bumbo(100, 35, 0.5, 0.8), 0.33)
    for i in range(6):
        colocar(buf, gloop(rng.uniform(90, 170), 0.15, 0.4, rng), rng.uniform(0.35, 1.0))
    return reverb(np.tanh(buf), 1.0, 0.28, 2500, rng)


@som("boss_hit", 3)
def boss_hit(rng):
    n = int(0.2 * SR)
    x = lp(ruido(n, rng), 1100) * env_exp(n, 0.001, 0.02) * 0.8
    colocar(x, gloop(rng.uniform(110, 170), 0.12, 0.6, rng), 0.0)
    return x


@som("boss_morte")
def boss_morte(rng):
    d = 5.0
    buf = np.zeros(int(d * SR))
    colocar(buf, bumbo(75, 24, 1.6, 1.3), 0.0)
    k = int(2.0 * SR)
    colocar(buf, svf(ruido(k, rng), varredura(3500, 120, k), 1.1, "lp") * env_exp(k, 0.003, 0.6) * 1.0, 0.0)
    # Gemido descendo: a voz perde força e afunda (formantes fechando)
    colocar(buf, rugido(rng, 3.6, (55, 48, 24), abre=(0.0, 0.15, 1.0), formantes_fim=(260, 560), amp=0.85, fry=20.0), 0.15)
    # Máquina desligando
    m = int(2.5 * SR)
    fr = varredura(170, 25, m)
    motor = lp(2 * ((np.cumsum(fr) / SR) % 1) - 1, 900) * np.linspace(0.6, 0, m)
    colocar(buf, motor * 0.6, 0.6)
    for i in range(8):
        colocar(buf, metal(rng.uniform(150, 400), 0.5, rng, 0.5), 0.5 + i * rng.uniform(0.15, 0.3))
    bolhinhas(buf, rng, 40, 0.3, 3.8, 150, 900, 0.3, (0.06, 0.14))
    return caverna(np.tanh(buf), rng, 3.6, 0.4)


# ============================================================== INTERFACE / PORTAL
def sino(f, dur, amp=1.0):
    n = int(dur * SR)
    t = np.arange(n) / SR
    return (np.sin(2 * np.pi * f * t) * np.exp(-t / (dur * 0.35))
            + 0.4 * np.sin(2 * np.pi * f * 2.76 * t) * np.exp(-t / (dur * 0.12))
            + 0.2 * np.sin(2 * np.pi * f * 5.4 * t) * np.exp(-t / (dur * 0.05))) * amp


@som("level_up")
def level_up(rng):
    d = 1.8
    buf = np.zeros(int(d * SR))
    for i, f in enumerate([587.33, 739.99, 880.0, 1174.66, 1479.98]):
        colocar(buf, sino(f, 0.9, 0.55), i * 0.065)
    colocar(buf, sino(1174.66, 1.4, 0.4), 0.33)
    for i in range(18):
        f = rng.uniform(500, 1400)
        colocar(buf, bolha(f, f * 2.2, rng.uniform(0.03, 0.07), 0.2), rng.uniform(0.0, 0.9))
    return reverb(buf, 1.4, 0.3, 6000, rng)


@som("escolha")
def escolha(rng):
    buf = np.zeros(int(0.7 * SR))
    colocar(buf, sino(880.0, 0.4, 0.5), 0.0)
    colocar(buf, sino(1318.5, 0.5, 0.45), 0.07)
    colocar(buf, bolha(500, 1300, 0.08, 0.5), 0.0)
    return reverb(buf, 0.7, 0.25, 6000, rng)


@som("clique")
def clique(rng):
    buf = bolha(700, 1500, 0.06, 0.6, 0.02)
    return reverb(buf, 0.2, 0.1, 6000, rng)


@som("sonar")
def sonar(rng):
    """Aviso na tela: o 'ping' de sonar (tema de fundo do mar)."""
    n = int(0.5 * SR)
    t = np.arange(n) / SR
    ping = np.sin(2 * np.pi * 1180 * t) * np.exp(-t / 0.12) * env_ad(n, 0.004, 0.4, 0.1)
    buf = np.zeros(int(1.6 * SR))
    colocar(buf, ping * 0.6, 0.0)
    colocar(buf, ping * 0.18, 0.32)
    return reverb(buf, 1.4, 0.4, 3000, rng)


@som("portal_abre")
def portal_abre(rng):
    d = 2.8
    n = int(d * SR)
    t = np.arange(n) / SR
    buf = np.zeros(n)
    for f in (293.66, 440.0, 587.33, 659.25, 880.0):
        for dt in (-0.004, 0.005):
            buf += np.sin(2 * np.pi * f * (1 + dt) * t + rng.uniform(0, 6)) * (0.6 + 0.4 * np.sin(2 * np.pi * rng.uniform(3, 7) * t))
    buf = buf / 10 * env_ad(n, 1.0, 0.8, 1.0)
    buf += svf(ruido(n, rng), varredura(400, 4000, n), 2.0, "bp") * env_ad(n, 1.0, 0.5, 1.2) * 0.4
    for i in range(30):
        f = rng.uniform(1500, 4000)
        colocar(buf, sino(f, 0.2, 0.08), rng.uniform(0.3, 2.3))
    return reverb(buf, 1.8, 0.35, 6000, rng)


@som("portal_entra")
def portal_entra(rng):
    n = int(1.1 * SR)
    t = np.arange(n) / SR
    w = svf(ruido(n, rng), varredura(250, 4500, n), 2.0, "bp") * env_ad(n, 0.5, 0.2, 0.35)
    glide = np.sin(fase(varredura(180, 1400, n))) * env_ad(n, 0.4, 0.3, 0.35) * 0.4
    buf = w + glide
    bolhinhas(buf, rng, 20, 0.1, 0.9, 400, 2500, 0.25)
    return reverb(buf, 1.2, 0.35, 5000, rng)


@som("vitoria")
def vitoria(rng):
    d = 4.0
    buf = np.zeros(int(d * SR))
    seq = [(293.66, 0.0), (369.99, 0.15), (440.0, 0.3), (587.33, 0.45)]
    for f, ini in seq:
        colocar(buf, sino(f, 0.8, 0.5), ini)
    m = int(2.8 * SR)
    tm = np.arange(m) / SR
    acorde = sum(2 * ((f * tm * (1 + dt)) % 1) - 1 for f in (293.66, 369.99, 440.0, 587.33) for dt in (-0.004, 0.004))
    colocar(buf, lp(acorde / 8, 2500) * env_ad(m, 0.05, 1.5, 1.2) * 0.8, 0.6)
    colocar(buf, sino(1174.66, 2.0, 0.4), 0.6)
    bolhinhas(buf, rng, 30, 0.6, 3.0, 600, 1800, 0.2)
    return reverb(buf, 2.0, 0.35, 5000, rng)


def main():
    filtro = sys.argv[2:]  # opcional: gerar só alguns
    for nome, (func, variacoes) in SONS.items():
        if filtro and nome not in filtro:
            continue
        for v in range(variacoes):
            rng = np.random.default_rng(zlib.crc32(f"{nome}{v}".encode()))
            x = func(rng)
            x = cortar_silencio(x, -55)
            x = suavizar_bordas(normalizar(x, -1.0), 0.0005, 0.03)
            arq = f"{nome}_{v + 1}.wav" if variacoes > 1 else f"{nome}.wav"
            salvar_wav(os.path.join(PASTA, arq), x)
            print(f"{arq:24s} {len(x) / SR:5.2f}s")


if __name__ == "__main__":
    main()
