"""Gera assets/boss/frames/fab_boca.png: a fábrica DE FRENTE abrindo a boca (para o jato sair
da boca mirando no jogador, em vez de virar de lado).

Parte dos quadros de frente que já existem (fab_idle, que tem a fumaça animada) e:
  - abre a mandíbula: tudo abaixo da linha entre os dentes desce, mais no meio da boca e
    menos nos cantos (a boca abre em forma de lente);
  - o vão vira a garganta: escura, com uma fornalha laranja acendendo lá no fundo;
  - fios de petróleo ligam os dentes de cima e de baixo no começo (gosma esticando);
  - olhos e janelas esquentam (amarelo -> branco-alaranjado) conforme carrega.
Quadros 0-7: abrindo (carregando). Quadros 8-13: boca aberta pulsando (atirando, em loop).
Uso: python gerar_fab_boca.py <pasta_do_projeto>"""
import os
import sys
import numpy as np
from PIL import Image

PROJ = sys.argv[1] if len(sys.argv) > 1 else "."
FRAMES = os.path.join(PROJ, "assets", "boss", "frames")

W, H = 159, 158          # quadro do fab_idle
EXTRA = 26               # espaço a mais embaixo (a mandíbula desce)
Y_DENTES = 129           # linha entre os dentes de cima e os de baixo
BOCA_X0, BOCA_X1 = 44, 116
CENTRO_X = 80

# (abertura em px, brilho da fornalha 0-1, aquecimento dos olhos 0-1)
ROTEIRO = [(0, 0.0, 0.0), (1, 0.08, 0.05), (4, 0.18, 0.12), (7, 0.3, 0.22),
           (10, 0.45, 0.35), (13, 0.6, 0.5), (16, 0.75, 0.65), (19, 0.9, 0.8)]
ROTEIRO += [(20 + d, 1.0 - 0.12 * p, 0.85 + 0.1 * p) for d, p in
            ((0, 0.0), (1, 0.5), (1, 1.0), (0, 0.5), (-1, 0.0), (0, 0.6))]


def janela_boca(x):
    """1 no meio da boca, cai suave até 0 nos cantos."""
    t = np.clip((x - BOCA_X0) / (BOCA_X1 - BOCA_X0), 0, 1)
    return np.sin(np.pi * t) ** 0.7


def quadro(base, abertura, fornalha, calor, semente):
    rng = np.random.default_rng(semente)
    src = np.asarray(base, dtype=np.float32) / 255.0          # H x W x 4
    out = np.zeros((H + EXTRA, W, 4), np.float32)
    out[:H] = src
    xs = np.arange(W)
    desce = np.round(abertura * janela_boca(xs)).astype(int)
    # Mandíbula: abaixo dos dentes desce `desce[x]` px
    for x in range(W):
        d = desce[x]
        if d <= 0:
            continue
        col = src[Y_DENTES:, x].copy()
        out[Y_DENTES:, x] = 0
        out[Y_DENTES + d: Y_DENTES + d + len(col), x] = col[: H + EXTRA - Y_DENTES - d]
        # Garganta no vão
        for y in range(Y_DENTES, Y_DENTES + d):
            fy = (y - Y_DENTES + 0.5) / max(d, 1)                   # 0 em cima, 1 embaixo
            fx = abs(x - CENTRO_X) / ((BOCA_X1 - BOCA_X0) / 2)       # 0 no meio
            fundo = np.exp(-(fx ** 2) * 2.2) * np.exp(-((fy - 0.55) ** 2) * 6.0)
            g = fornalha * fundo
            cor = np.array([0.05, 0.03, 0.05]) * (1 - g) + np.array([1.0, 0.55, 0.12]) * g
            cor = np.minimum(cor + np.array([0.6, 0.45, 0.2]) * g ** 3, 1.0)  # miolo quase branco
            out[y, x, :3] = cor
            out[y, x, 3] = 1.0
    # Fios de gosma entre os dentes (só enquanto a boca está abrindo)
    if 2 <= abertura <= 15:
        for fx in (58, 71, 92, 103):
            d = desce[fx]
            esp = 1 if abertura > 10 else 2
            for y in range(Y_DENTES - 1, Y_DENTES + d + 1):
                meio = abs((y - Y_DENTES) / max(d, 1) - 0.5)
                largura = esp if meio > 0.25 else max(1, esp - 1)
                for xx in range(fx, fx + largura):
                    out[y, xx, :3] = [0.09, 0.09, 0.13]
                    out[y, xx, 3] = 1.0
            # brilho do petróleo no fio
            out[Y_DENTES + d // 3, fx, :3] = [0.35, 0.37, 0.5]
    # Olhos e janelas esquentam: amarelos viram branco-alaranjado
    rgb = out[..., :3]
    amarelo = (rgb[..., 0] > 0.7) & (rgb[..., 1] > 0.55) & (rgb[..., 2] < 0.45) & (out[..., 3] > 0.5)
    alvo = np.array([1.0, 0.93, 0.75])
    rgb[amarelo] = rgb[amarelo] * (1 - 0.6 * calor) + alvo * 0.6 * calor
    # leve tom avermelhado nas bordas dos amarelos (calor) - só nos olhos (meio, em cima da boca)
    out[..., :3] = np.clip(rgb, 0, 1)
    return Image.fromarray((out * 255).astype(np.uint8), "RGBA")


def main():
    idle = Image.open(os.path.join(FRAMES, "fab_idle.png")).convert("RGBA")
    n_idle = idle.size[0] // W
    quadros = []
    for i, (ab, fo, ca) in enumerate(ROTEIRO):
        base = idle.crop(((i % n_idle) * W, 0, (i % n_idle + 1) * W, H))
        quadros.append(quadro(base, ab, fo, ca, i))
    tira = Image.new("RGBA", (W * len(quadros), H + EXTRA))
    for i, q in enumerate(quadros):
        tira.paste(q, (i * W, 0))
    caminho = os.path.join(FRAMES, "fab_boca.png")
    tira.save(caminho)
    print(caminho, tira.size, len(quadros), "quadros")


if __name__ == "__main__":
    main()
