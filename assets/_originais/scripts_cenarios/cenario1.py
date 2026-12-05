# Cenário 1: vira pixel art de verdade mantendo o desenho (e a posição de tudo).
import sys, numpy as np, cv2
src, out, prev = sys.argv[1], sys.argv[2], sys.argv[3]
PX = 2           # tamanho do "pixel" da arte em pixels da imagem
CORES = 128       # paleta
rgba = cv2.imread(src, cv2.IMREAD_UNCHANGED)
H0, W0 = rgba.shape[:2]
img = rgba[..., :3].copy()

# 1) tira a marca d'água (estrelinha do Gemini no canto de baixo à direita)
# Só os pixels da estrela (claros e acinzentados) dentro da região; a pedra embaixo fica
regiao = np.zeros((H0, W0), np.uint8)
cv2.circle(regiao, (1212, 787), 28, 255, -1)
hsv0 = cv2.cvtColor(img, cv2.COLOR_BGR2HSV)
estrela = ((hsv0[..., 2] > 150) & (hsv0[..., 1] < 90)).astype(np.uint8) * 255
mask = cv2.dilate(cv2.bitwise_and(estrela, regiao), np.ones((5, 5), np.uint8))
img = cv2.inpaint(img, mask, 5, cv2.INPAINT_NS)

# 1b) mais nitidez (tira o borrado) antes de reduzir
borrado = cv2.GaussianBlur(img, (0, 0), 1.6)
img = cv2.addWeighted(img, 1.7, borrado, -0.7, 0)

# 2) reduz para a grade de pixels
w, h = W0 // PX, H0 // PX
small = cv2.resize(img, (w, h), interpolation=cv2.INTER_AREA).astype(np.float32) / 255
detalhe = cv2.resize(img, (w, h), interpolation=cv2.INTER_AREA)

# 3) chão liso (areia): pouca variação local -> ganha textura de pixel art
g = cv2.cvtColor((small * 255).astype(np.uint8), cv2.COLOR_BGR2GRAY).astype(np.float32) / 255
media = cv2.blur(g, (7, 7))
var = cv2.blur(g * g, (7, 7)) - media * media
liso = np.clip((0.0012 - var) / 0.0008, 0, 1)
liso *= np.clip((g - 0.42) / 0.08, 0, 1)   # só na areia clara, não na água funda
liso = cv2.erode(liso, np.ones((3, 3), np.uint8))
liso = cv2.GaussianBlur(liso, (0, 0), 1.5)

rng = np.random.default_rng(3)
# 3a) faixas de luz da água (cáusticas) com borda dura
viz = cv2.GaussianBlur(g, (0, 0), 4)
caust = (g - viz) > 0.035
# 3b) grão: pontinhos claros/escuros espalhados + pedrinhas (escuro com brilho em cima)
ruido = rng.random((h, w))
grao_esc = ruido < 0.02
grao_cla = ruido > 0.99
ped = rng.random((h, w)) < 0.0025
ped = ped | np.roll(ped, 1, axis=1)  # pedrinhas de 2 pixels
ped_brilho = np.roll(ped, -1, axis=0)
# 3c) leve ondulação de tom (dither ordenado) para quebrar o degradê liso
bayer = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]], np.float32) / 16 - 0.5
dither = np.tile(bayer, (h // 4 + 1, w // 4 + 1))[:h, :w]

tex = small.copy()
tex += (dither * 0.035)[..., None]
tex[grao_esc] *= 0.9
tex[grao_cla] = tex[grao_cla] * 0.88 + 0.12
tex[ped] *= 0.7
tex[ped_brilho & ~ped] = tex[ped_brilho & ~ped] * 0.75 + 0.25
tex[caust] = tex[caust] * 0.45 + np.array([0.86, 0.95, 0.80]) * 0.55  # BGR: luz esverdeada clara
l = liso[..., None]
small = small * (1 - l) + tex * l

# 4) um pouco mais de contraste/saturação (tira o aspecto "lavado")
hsv = cv2.cvtColor(np.clip(small * 255, 0, 255).astype(np.uint8), cv2.COLOR_BGR2HSV).astype(np.float32)
hsv[..., 1] = np.clip(hsv[..., 1] * 1.12, 0, 255)
hsv[..., 2] = np.clip((hsv[..., 2] - 128) * 1.08 + 128, 0, 255)
small = cv2.cvtColor(hsv.astype(np.uint8), cv2.COLOR_HSV2BGR)

# 5) paleta limitada (k-means), sem degradê
dados = small.reshape(-1, 3).astype(np.float32)
crit = (cv2.TERM_CRITERIA_EPS + cv2.TERM_CRITERIA_MAX_ITER, 30, 0.5)
_, rotulos, centros = cv2.kmeans(dados, CORES, None, crit, 3, cv2.KMEANS_PP_CENTERS)
small = centros[rotulos.flatten()].reshape(h, w, 3).astype(np.uint8)

# 6) volta ao tamanho original com pixels duros
big = cv2.resize(small, (w * PX, h * PX), interpolation=cv2.INTER_NEAREST)
final = np.zeros((H0, W0, 4), np.uint8)
final[..., 3] = 255
final[:h * PX, :w * PX, :3] = big
if h * PX < H0: final[h * PX:, :w * PX, :3] = big[-1:, :, :]
if w * PX < W0: final[:, w * PX:, :3] = final[:, w * PX - 1:w * PX, :3]
if rgba.shape[2] == 4: final[..., 3] = rgba[..., 3]
cv2.imwrite(out, final)
cv2.imwrite(prev, final[..., :3], [cv2.IMWRITE_JPEG_QUALITY, 90])
