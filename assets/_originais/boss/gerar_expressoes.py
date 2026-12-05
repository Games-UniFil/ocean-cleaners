"""Gera as EXPRESSÕES novas da fábrica (Rei Petróleo, forma 2) a partir dos quadros de frente
(fab_idle, fab_boca), mexendo só nos olhos e na boca para manter o mesmo desenho:

  fab_olha_esq / fab_olha_dir  olhos seguindo o tubarão (8 quadros cada, com a fumaça do idle)
  fab_deboche                  pisca um olho e fecha o outro num "^" de deboche (quando acerta você)
  fab_grito                    boca escancarada + olhos arregalados e em brasa (ultra ataque)
  fab_boca (refeita)           ao carregar o jato os olhos se ESTREITAM (mira) enquanto a boca abre

Uso: python gerar_expressoes.py <pasta_do_projeto>   (roda o gerar_fab_boca.py junto)"""
import os
import sys
import numpy as np
from PIL import Image
from scipy import ndimage

PROJ = sys.argv[1] if len(sys.argv) > 1 else "."
FRAMES = os.path.join(PROJ, "assets", "boss", "frames")
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gerar_fab_boca as boca  # noqa: E402

W, H = 159, 158
CAIXA_OLHOS = (44, 84, 116, 116)          # x0, y0, x1, y1 (os olhos ficam aqui; janelas ficam fora)
COR_PALPEBRA = np.array([0.11, 0.11, 0.15])
COR_BORDA = np.array([0.26, 0.27, 0.36])
COR_ORBITA = np.array([0.05, 0.05, 0.07])
AMARELO = np.array([1.0, 0.84, 0.22])


def carregar(nome):
    return np.asarray(Image.open(os.path.join(FRAMES, nome)).convert("RGBA"), dtype=np.float32) / 255.0


def amarelidade(q):
    """0-1: quanto o pixel é 'luz amarela' (olho/janela), incluindo a borda em degradê."""
    r, g, b, a = q[..., 0], q[..., 1], q[..., 2], q[..., 3]
    return np.clip((r - b - 0.18) / 0.35, 0, 1) * np.clip((r - 0.3) / 0.3, 0, 1) * (a > 0.5)


def mascara_olhos(q):
    """Olho inteiro (com a borda em degradê e sem buracos)."""
    x0, y0, x1, y1 = CAIXA_OLHOS
    m = np.zeros(q.shape[:2], bool)
    m[y0:y1, x0:x1] = amarelidade(q[y0:y1, x0:x1]) > 0.12
    m = ndimage.binary_closing(m, iterations=2)
    m = ndimage.binary_fill_holes(m)
    # só as duas manchas maiores (os olhos)
    rot, n = ndimage.label(m)
    if n > 2:
        tam = ndimage.sum(m, rot, range(1, n + 1))
        manter = np.argsort(tam)[-2:] + 1
        m = np.isin(rot, manter)
    return m


def olhos(q):
    """Devolve as duas máscaras (esquerdo, direito) e suas caixas."""
    m = mascara_olhos(q)
    res = []
    for lado in (slice(0, 80), slice(80, None)):
        mm = np.zeros_like(m)
        mm[:, lado] = m[:, lado]
        ys, xs = np.nonzero(mm)
        res.append((mm, (xs.min(), ys.min(), xs.max(), ys.max())) if len(xs) else (mm, None))
    return res


def apagar(q, mm):
    q[mm, :3] = COR_ORBITA
    return q


def mover(q, dx, dy):
    """Olhos 'olhando' para um lado: a parte amarela anda dentro da órbita."""
    out = q.copy()
    m = mascara_olhos(q)
    amarelos = q[m].copy()
    ys, xs = np.nonzero(m)
    apagar(out, m)
    out[np.clip(ys + dy, 0, q.shape[0] - 1), np.clip(xs + dx, 0, q.shape[1] - 1)] = amarelos
    return out


def palpebra(q, fracao, so=None):
    """Pálpebra de cima desce `fracao` da altura de cada olho (olhar de mira / desconfiado)."""
    out = q.copy()
    for i, (mm, cx) in enumerate(olhos(q)):
        if cx is None or (so is not None and i != so):
            continue
        x0, y0, x1, y1 = cx
        for x in range(x0, x1 + 1):
            col = np.nonzero(mm[:, x])[0]
            if len(col) == 0:
                continue
            topo, base = col.min(), col.max()
            corte = int(round(topo + (base - topo + 1) * fracao))
            for y in col:
                if y < corte:
                    out[y, x, :3] = COR_PALPEBRA
            if topo <= corte <= base:
                out[corte, x, :3] = COR_BORDA      # borda da pálpebra
    return out


def arregalar(q, escala):
    """Olhos arregalados: a parte amarela estica na vertical a partir do centro do olho."""
    out = q.copy()
    for mm, cx in olhos(q):
        if cx is None:
            continue
        x0, y0, x1, y1 = cx
        cy = (y0 + y1) / 2.0
        for x in range(x0, x1 + 1):
            col = np.nonzero(mm[:, x])[0]
            if len(col) == 0:
                continue
            topo, base = col.min(), col.max()
            novo_t = int(round(cy - (cy - topo) * escala))
            novo_b = int(round(cy + (base - cy) * escala))
            for y in range(novo_t, novo_b + 1):
                src = int(round(cy + (y - cy) / escala))
                src = min(max(src, topo), base)
                out[y, x, :3] = q[src, x, :3]
                out[y, x, 3] = 1.0
    return out


def olho_fechado(q, i, curva=1.0):
    """Fecha o olho `i` num arco '^' amarelo (olho rindo/debochando)."""
    out = q.copy()
    mm, cx = olhos(q)[i]
    if cx is None:
        return out
    apagar(out, mm)
    out[mm, :3] = COR_PALPEBRA
    x0, y0, x1, y1 = cx
    cy = (y0 + y1) / 2.0 + 2
    for x in range(x0 + 1, x1):
        t = (x - x0) / max(x1 - x0, 1)
        y = cy - curva * 5.0 * np.sin(np.pi * t)
        for dy in (-1, 0, 1):
            yy = int(round(y + dy))
            out[yy, x, :3] = AMARELO * (0.85 if dy else 1.0)
            out[yy, x, 3] = 1.0
    return out


def aquecer(q, calor):
    """Olhos e janelas em brasa (amarelo -> laranja-vermelho incandescente), sem pontilhado."""
    out = q.copy()
    w = ndimage.gaussian_filter(amarelidade(q), 0.6)[..., None] * calor
    brasa = np.array([1.0, 0.45, 0.14]) * (0.75 + 0.25 * q[..., :3].mean(axis=2, keepdims=True))
    out[..., :3] = q[..., :3] * (1 - w) + brasa * w
    return out


def salvar(nome, quadros):
    h = max(q.shape[0] for q in quadros)
    tira = np.zeros((h, W * len(quadros), 4), np.float32)
    for i, q in enumerate(quadros):
        tira[: q.shape[0], i * W:(i + 1) * W] = q
    Image.fromarray((np.clip(tira, 0, 1) * 255).astype(np.uint8), "RGBA").save(os.path.join(FRAMES, nome + ".png"))
    print(nome, len(quadros), "quadros", tira.shape[1], "x", h)


def main():
    idle = carregar("fab_idle.png")
    n = idle.shape[1] // W
    qi = [idle[:, i * W:(i + 1) * W].copy() for i in range(n)]

    # Olhando para os lados (e um pouco para baixo: o tubarão sempre fica embaixo dela)
    salvar("fab_olha_esq", [mover(q, -3, 1) for q in qi])
    salvar("fab_olha_dir", [mover(q, 3, 1) for q in qi])

    # Deboche: estreita o olho direito, fecha o esquerdo num "^" e ri
    deb = []
    for i in range(8):
        q = qi[i % n]
        fechar = min(1.0, i / 2.0)
        q = palpebra(q, 0.45 * fechar, so=1)
        q = olho_fechado(q, 0, curva=0.4 + 0.6 * fechar) if i >= 1 else palpebra(q, 0.5, so=0)
        deb.append(q)
    salvar("fab_deboche", deb)

    # fab_boca refeita com os olhos estreitando enquanto carrega
    boca.main()
    tira = carregar("fab_boca.png")
    hb = tira.shape[0]
    qb = [tira[:, i * W:(i + 1) * W].copy() for i in range(tira.shape[1] // W)]
    nova = []
    for i, q in enumerate(qb):
        estreita = min(i, 7) / 7.0 * 0.42
        nova.append(palpebra(q, estreita))
    salvar("fab_boca", nova)

    # Grito (ultra): boca no máximo, olhos arregalados e em brasa, pulsando
    grito = []
    for i in range(8):
        q = qb[8 + i % 6].copy()
        q = arregalar(q, 1.35 + 0.08 * np.sin(i * np.pi / 2))
        q = aquecer(q, 0.55 + 0.25 * (i % 2))
        grito.append(q)
    assert hb == grito[0].shape[0]
    salvar("fab_grito", grito)


if __name__ == "__main__":
    main()
