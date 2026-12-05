"""Expande o mapa do cenário 1 mantendo a estrutura: insere "costuras" (linhas de 1 px)
só pela areia aberta (seam insertion, o contrário do seam carving). Pedras, navio, torre,
cristais e enfeites não são esticados: só os espaços entre eles crescem.

Também leva junto os polígonos de colisão, o portal e o ponto de início do jogador
(mesma transformação), e gera mapa_expandido.json com as coordenadas novas.

Uso: python expandir_mapa.py <imagem_original.png> <saida.png> <saida.json>"""
import json
import sys
import numpy as np
from PIL import Image
from scipy import ndimage

LARGURA_NOVA = 1950
ALTURA_NOVA = 1270
RODADAS = 6                      # alterna vertical/horizontal em cada rodada

# Polígonos de colisão do testmapa.tscn (coordenadas locais do Sprite2D, centro = 0,0)
POLIGONOS = {
    "PlataformaNavio": [(-632, -420.5), (-297, -420.5), (-302, -310.5), (-304, -205.5), (-314, -185.5), (-314, -120.5), (-332, -100.5), (-377, -80.5), (-407, -70.5), (-482, -48.5), (-532, -48.5), (-557, -120.5), (-562, -135.5), (-572, -48.5), (-632, -48.5)],
    "BordaCima": [(-297, -420.5), (632, -420.5), (632, -380.5), (468, -360.5), (433, -320.5), (388, -315.5), (335, -325.5), (308, -345.5), (168, -342.5), (158, -328.5), (128, -325.5), (75, -330.5), (68, -375.5), (-12, -385.5), (-132, -365.5), (-182, -350.5), (-232, -342.5), (-297, -335.5)],
    "PedraTopo": [(-232, -368.5), (-180, -368.5), (-180, -320.5), (-232, -320.5)],
    "PilarMeio": [(216, -325.5), (283, -335.5), (303, -280.5), (303, -240.5), (268, -228.5), (213, -238.5)],
    "Torre": [(463, -360.5), (632, -380.5), (632, -25.5), (583, -70.5), (573, -90.5), (518, -90.5), (498, -58.5), (428, -58.5), (400, -90.5), (398, -135.5), (423, -170.5), (463, -180.5), (458, -270.5)],
    "PedrasDireita": [(478, -0.5), (528, -15.5), (632, -15.5), (632, 184.5), (548, 184.5), (498, 169.5), (478, 119.5), (473, 49.5)],
    "PlatoCristais": [(-632, 99.5), (-492, 101.5), (-362, 119.5), (-332, 149.5), (-287, 179.5), (-267, 219.5), (-260, 279.5), (-240, 329.5), (-192, 349.5), (-112, 354.5), (-72, 324.5), (-52, 324.5), (-32, 339.5), (8, 324.5), (58, 339.5), (68, 420.5), (-632, 420.5)],
    "PedrasEsquerda": [(-632, -50.5), (-567, -48.5), (-570, -0.5), (-592, 4.5), (-592, 74.5), (-632, 74.5)],
    "Pedra1": [(345, 51.5), (388, 51.5), (388, 94.5), (345, 94.5)],
    "Pedra2": [(23, 221.5), (90, 221.5), (90, 257.5), (23, 257.5)],
    "Pedra3": [(-182, 201.5), (-142, 201.5), (-142, 229.5), (-182, 229.5)],
    "Pedra4": [(-125, 231.5), (-77, 231.5), (-77, 267.5), (-125, 267.5)],
    "Pedra5": [(430, 259.5), (490, 259.5), (490, 324.5), (505, 324.5), (505, 420.5), (398, 420.5), (398, 327.5), (430, 324.5)],
    "Pedra6": [(573, 227.5), (632, 227.5), (632, 284.5), (573, 284.5)],
    "Pedra7": [(555, 329.5), (632, 319.5), (632, 420.5), (555, 420.5)],
    "Pedra8": [(268, 391.5), (318, 391.5), (318, 420.5), (268, 420.5)],
}
# Pontos soltos (também em coordenadas locais do sprite)
PONTOS = {
    "PontoPortal": (546.0, -115.5),     # porta da torre
    "player": (1.5, -19.5),             # onde o tubarão começa
}


def energia(img, ja_inserido):
    """Custo de passar uma costura por cada pixel: alto em bordas/objetos, baixo na areia lisa."""
    rgb = img[..., :3].astype(np.float32)
    lum = rgb @ np.array([0.299, 0.587, 0.114], np.float32)
    lum = ndimage.gaussian_filter(lum, 1.2)
    grad = np.hypot(ndimage.sobel(lum, 1), ndimage.sobel(lum, 0))
    # objetos: borda forte, alargada para a costura passar longe deles
    objeto = ndimage.binary_dilation(grad > 60, iterations=5)
    # brilhos da água (cáusticas): esticá-los vira "cachoeira"; custo médio
    brilho = lum > ndimage.uniform_filter(lum, 15) + 10
    e = grad + 400.0 * objeto + 60.0 * ndimage.binary_dilation(brilho, iterations=2)
    # espalha: onde já foi inserido custa bem mais (não estica sempre o mesmo corredor)
    e += 900.0 * ndimage.binary_dilation(ja_inserido, iterations=4)
    return e


def achar_costuras(E, k):
    """k costuras verticais de menor custo (removendo uma a uma numa cópia).
    Devolve, para cada costura, a coluna ORIGINAL em cada linha."""
    H, W = E.shape
    idx = np.tile(np.arange(W), (H, 1))
    Ec = E.copy()
    costuras = []
    linhas = np.arange(H)
    for _ in range(k):
        w = Ec.shape[1]
        M = Ec.copy()
        volta = np.zeros((H, w), np.int8)
        cols = np.arange(w)
        for y in range(1, H):
            ant = M[y - 1]
            esq = np.concatenate(([np.inf], ant[:-1]))
            dir_ = np.concatenate((ant[1:], [np.inf]))
            pilha = np.stack([esq, ant, dir_])
            a = pilha.argmin(0)
            M[y] += pilha[a, cols]
            volta[y] = a - 1
        x = int(M[-1].argmin())
        caminho = np.empty(H, int)
        for y in range(H - 1, -1, -1):
            caminho[y] = x
            if y > 0:
                x += int(volta[y, x])
        costuras.append(idx[linhas, caminho].copy())
        # vizinhos da costura ficam mais caros (espalha as próximas)
        for d in (-1, 1):
            c = np.clip(caminho + d, 0, w - 1)
            Ec[linhas, c] += 60.0
        manter = np.ones((H, w), bool)
        manter[linhas, caminho] = False
        Ec = Ec[manter].reshape(H, w - 1)
        idx = idx[manter].reshape(H, w - 1)
    return costuras


def inserir_vertical(img, ja, k):
    """Insere k colunas (costuras). Devolve imagem, máscara 'já inserido' e a contagem
    de duplicações por pixel original (para levar os pontos junto)."""
    H, W = img.shape[:2]
    costuras = achar_costuras(energia(img, ja), k)
    dup = np.zeros((H, W), np.int32)
    for c in costuras:
        dup[np.arange(H), c] += 1
    reps = 1 + dup
    nova = np.stack([np.repeat(img[y], reps[y], axis=0) for y in range(H)])
    nova_ja = np.stack([np.repeat(ja[y] | (dup[y] > 0), reps[y]) for y in range(H)])
    return nova, nova_ja, dup


def mover_x(pontos_img, dup):
    """Leva pontos (x, y em pixels da imagem) para a imagem nova (colunas inseridas)."""
    H, W = dup.shape
    acum = np.concatenate([np.zeros((H, 1), np.int32), np.cumsum(dup, axis=1)], axis=1)  # H x (W+1)
    res = []
    for x, y in pontos_img:
        yy = int(np.clip(round(y), 0, H - 1))
        res.append((x + float(np.interp(x, np.arange(W + 1), acum[yy])), y))
    return res


def main():
    ent, saida_png, saida_json = sys.argv[1], sys.argv[2], sys.argv[3]
    img = np.asarray(Image.open(ent).convert("RGBA"))
    H0, W0 = img.shape[:2]
    ja = np.zeros((H0, W0), bool)

    # todos os pontos em pixels da imagem (origem no canto)
    nomes, pts = [], []
    for nome, poli in POLIGONOS.items():
        for x, y in poli:
            nomes.append(nome)
            pts.append((x + W0 / 2.0, y + H0 / 2.0))
    for nome, (x, y) in PONTOS.items():
        nomes.append(nome)
        pts.append((x + W0 / 2.0, y + H0 / 2.0))

    falta_w = LARGURA_NOVA - W0
    falta_h = ALTURA_NOVA - H0
    for r in range(RODADAS):
        kw = falta_w // (RODADAS - r)
        kh = falta_h // (RODADAS - r)
        img, ja, dup = inserir_vertical(img, ja, kw)
        pts = mover_x(pts, dup)
        falta_w -= kw
        # horizontal = vertical na imagem transposta
        imgT, jaT, dupT = inserir_vertical(img.transpose(1, 0, 2), ja.T, kh)
        img, ja = imgT.transpose(1, 0, 2), jaT.T
        pts = [(x, y) for y, x in mover_x([(y, x) for x, y in pts], dupT)]
        falta_h -= kh
        print("rodada", r + 1, img.shape[1], "x", img.shape[0])

    Image.fromarray(img).save(saida_png)
    H, W = img.shape[:2]
    # de volta para coordenadas locais do sprite (centro = 0,0)
    local = [(round(x - W / 2.0, 1), round(y - H / 2.0, 1)) for x, y in pts]
    poli_novos = {n: [] for n in POLIGONOS}
    pontos_novos = {}
    for n, p in zip(nomes, local):
        if n in poli_novos:
            poli_novos[n].append(p)
        else:
            pontos_novos[n] = p
    json.dump({"tamanho": [W, H], "poligonos": poli_novos, "pontos": pontos_novos,
               "pintura_inserida": None}, open(saida_json, "w"), indent=1)
    Image.fromarray((ja * 255).astype(np.uint8)).save(saida_png.replace(".png", "_costuras.png"))


if __name__ == "__main__":
    main()
