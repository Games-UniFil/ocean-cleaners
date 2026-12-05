# Cenário 2 (arena): o verde (gosma tóxica, algas, chão) vira petróleo e poluição.
import sys, numpy as np, cv2
src, out = sys.argv[1], sys.argv[2]
bgr = cv2.imread(src)
hsv = cv2.cvtColor(bgr, cv2.COLOR_BGR2HSV).astype(np.float32)
H, S, V = hsv[..., 0] * 2, hsv[..., 1] / 255, hsv[..., 2] / 255
res = bgr.astype(np.float32) / 255
lum = 0.3 * res[..., 2] + 0.59 * res[..., 1] + 0.11 * res[..., 0]

def faixa(h, a, b, borda=10):
    return np.clip((h - a) / borda + 1, 0, 1) * np.clip((b - h) / borda + 1, 0, 1)

# amarelo-esverdeado até ciano (fica de fora o amarelo dos barris/placa e o azul/roxo das pedras)
verde = faixa(H, 62, 182) * np.clip((S - 0.04) / 0.1, 0, 1)
# amarelo-esverdeado claro só no chão (pouco saturado) — o dos barris é muito saturado
verde = np.maximum(verde, faixa(H, 50, 62, 4) * (S < 0.6) * (V < 0.75))
# água do topo (azul claro, raios de luz) fica como está
verde *= np.clip(1 - faixa(H, 185, 230, 1), 0, 1)

# gosma tóxica: verde saturado e claro
gosma = faixa(H, 74, 122, 8) * np.clip((S - 0.52) / 0.15, 0, 1) * np.clip((V - 0.32) / 0.15, 0, 1)
gosma = cv2.dilate(gosma, np.ones((3, 3), np.uint8))
gosma = cv2.GaussianBlur(gosma, (0, 0), 1.0)
resto = np.clip(verde - gosma, 0, 1)

# chão: fundo do mar turvo (azul-esverdeado escuro, como as bordas da arena) com um
# pouco de lodo acinzentado da poluição. Mantém o desenho (luminância) do original.
base = lum[..., None]
mar = np.concatenate([base * 1.02 + 0.03, base * 0.80 + 0.02, base * 0.40], -1)   # BGR azul-petróleo
lodo = np.concatenate([base * 0.66, base * 0.70, base * 0.70], -1)                # cinza sujo
sujo = mar * 0.75 + lodo * 0.25
# algas (verde escuro e saturado) ficam bem escuras, quase pretas de óleo
alga = (faixa(H, 120, 182) * np.clip((S - 0.5) / 0.15, 0, 1) * np.clip((0.62 - V) / 0.1, 0, 1))[..., None]
sujo = sujo * (1 - alga * 0.55)
# manchas: onde o chão é mais escuro que a vizinhança vira poça de óleo
viz = cv2.GaussianBlur(lum, (0, 0), 6)
mancha = np.clip((viz - lum - 0.025) / 0.05, 0, 1) * resto
mancha = cv2.GaussianBlur(mancha, (0, 0), 0.8)

# petróleo: preto com reflexo azul/roxo (iridescente) onde era mais claro
brilho = np.clip((lum - 0.68) / 0.3, 0, 1) ** 1.5
oleo = np.stack([0.06 + 0.60 * brilho, 0.05 + 0.40 * brilho, 0.06 + 0.48 * brilho], -1)

# Uma mistura só: o que era verde vira (chão sujo) ou (petróleo), na proporção certa
total = np.maximum(verde, gosma)[..., None]
frac_oleo = (gosma / np.maximum(np.maximum(verde, gosma), 1e-4))[..., None]
novo = sujo * (1 - frac_oleo) + oleo * frac_oleo
res = res * (1 - total) + novo * total
m = (mancha * 0.85)[..., None]
res = res * (1 - m) + np.stack([0.05, 0.045, 0.05], -1) * m
# luz vinda da superfície: mais claro em cima no meio, como os raios de sol da imagem
hh, ww = res.shape[:2]
yy, xx = np.mgrid[0:hh, 0:ww].astype(np.float32)
luz = np.exp(-(((xx - ww * 0.48) / (ww * 0.42)) ** 2 + ((yy - hh * 0.05) / (hh * 0.75)) ** 2))
res = res * (0.9 + 0.28 * luz)[..., None] + np.array([0.025, 0.02, 0.0]) * luz[..., None]
cv2.imwrite(out, np.clip(res * 255, 0, 255).astype(np.uint8))
