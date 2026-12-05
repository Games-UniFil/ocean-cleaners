"""Gera assets/boss/frames/gosma_salto.png: a gosma (Rei Petróleo, forma 1) PULANDO em cima do tubarão.
Parte do quadro 0 da gosma_dir (mesmo desenho) e mexe só na parte de baixo:

  0  agachado (base)                    4  no ar: só pinguinhos caindo
  1  agachado, poça tremendo/espalhando 5  no ar: corpo limpo, 2 gotinhas
  2  decolando: fios de petróleo        6  caiu: SPLAT, poça bem larga
     esticados do corpo até o chão      7  splat + respingos subindo dos lados
  3  fios se soltando em gotas

O esticar/achatar do corpo inteiro continua no código (_squash); a tira só traz os detalhes.
Uso: python gerar_gosma_salto.py <pasta_do_projeto>"""
import os
import sys
import numpy as np
from PIL import Image

PROJ = sys.argv[1] if len(sys.argv) > 1 else "."
FRAMES = os.path.join(PROJ, "assets", "boss", "frames")
W, H = 267, 266
Y_CORTE = 226            # daqui para baixo é a poça/pé da gosma
PETROLEO = np.array([0.09, 0.09, 0.13, 1.0])
BRILHO = np.array([0.36, 0.38, 0.5, 1.0])


def base():
    tira = np.asarray(Image.open(os.path.join(FRAMES, "gosma_dir.png")).convert("RGBA"), np.float32) / 255.0
    return tira[:H, :W].copy()


def gota(q, cx, cy, rx, ry, brilho=True):
    """Gota/fio de petróleo (elipse) com um pontinho de brilho."""
    ys, xs = np.ogrid[:q.shape[0], :q.shape[1]]
    m = ((xs - cx) / max(rx, 0.5)) ** 2 + ((ys - cy) / max(ry, 0.5)) ** 2 <= 1.0
    q[m] = PETROLEO
    if brilho and rx >= 2 and ry >= 2:
        q[int(cy - ry * 0.4), int(cx - rx * 0.3)] = BRILHO


def sem_poca(q):
    """Tira a poça de baixo (o corpo saiu do chão)."""
    out = q.copy()
    out[Y_CORTE:] = 0.0
    # arredonda o fundo do corpo: uma barriga de petróleo no lugar da poça
    gota(out, 134, Y_CORTE - 2, 70, 9, brilho=False)
    return out


def esticar_poca(q, fator):
    """Poça mais larga (achatou no chão), esticada a partir do meio."""
    out = q.copy()
    baixo = q[Y_CORTE - 10:].copy()
    xs = np.arange(W)
    src = np.clip(np.round(134 + (xs - 134) / fator).astype(int), 0, W - 1)
    out[Y_CORTE - 10:] = baixo[:, src]
    return out


def main():
    q0 = base()
    fios = [(84, 4), (112, 5), (150, 5), (182, 4)]       # (x, grossura) dos fios
    quadros = []

    # 0-1: agachado (a poça treme e espalha um pouco)
    quadros.append(q0.copy())
    quadros.append(esticar_poca(q0, 1.12))

    # 2: decolando - fios do corpo até o chão
    q = sem_poca(q0)
    for x, g in fios:
        for y in range(Y_CORTE - 4, H - 6):
            t = (y - Y_CORTE) / (H - 6 - Y_CORTE)
            larg = g * (1.0 - 0.6 * np.sin(np.pi * np.clip(t, 0, 1)))   # afina no meio
            gota(q, x, y, larg / 2.0, 1.0, brilho=False)
        gota(q, x, H - 8, g * 1.4, 3)                                    # pinguinho no chão
    quadros.append(q)

    # 3: fios se soltando em gotas
    q = sem_poca(q0)
    for x, g in fios:
        gota(q, x, Y_CORTE + 6, g / 2.0, 6, brilho=False)               # resto preso no corpo
        gota(q, x, Y_CORTE + 24, g * 0.8, g * 1.3)                       # gota caindo
    quadros.append(q)

    # 4: só pinguinhos caindo, mais longe
    q = sem_poca(q0)
    for i, (x, g) in enumerate(fios):
        gota(q, x + (2 if i % 2 else -2), Y_CORTE + 30 + 6 * (i % 2), g * 0.6, g)
    quadros.append(q)

    # 5: corpo limpo no ar, 2 gotinhas
    q = sem_poca(q0)
    gota(q, 118, Y_CORTE + 14, 2.5, 4)
    gota(q, 160, Y_CORTE + 22, 2, 3)
    quadros.append(q)

    # 6: SPLAT - poça bem larga
    quadros.append(esticar_poca(q0, 1.45))

    # 7: splat + respingos subindo dos lados
    q = esticar_poca(q0, 1.3)
    for x, y, r in [(22, 214, 4), (36, 196, 3), (14, 186, 2.5), (245, 214, 4), (231, 196, 3), (253, 186, 2.5)]:
        gota(q, x, y, r, r * 1.3)
    quadros.append(q)

    tira = np.concatenate(quadros, axis=1)
    Image.fromarray((np.clip(tira, 0, 1) * 255).astype(np.uint8), "RGBA").save(os.path.join(FRAMES, "gosma_salto.png"))
    print("gosma_salto.png", tira.shape[1], "x", tira.shape[0], len(quadros), "quadros")


if __name__ == "__main__":
    main()
