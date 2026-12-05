"""Blocos de síntese usados para gerar os sons do OceanCleaners (numpy + scipy).
Tudo é sintetizado do zero: nada de amostras de terceiros."""
import numpy as np
from scipy import signal

SR = 44100


def tempo(d, sr=SR):
    return np.arange(int(d * sr)) / sr


def ruido(n, rng):
    return rng.uniform(-1.0, 1.0, n)


def env_exp(n, ataque, queda, sr=SR):
    """Ataque linear curto e queda exponencial (queda = tempo para cair ~63%)."""
    t = np.arange(n) / sr
    a = np.clip(t / max(ataque, 1e-4), 0, 1)
    return a * np.exp(-np.maximum(t - ataque, 0) / max(queda, 1e-4))


def env_ad(n, ataque, sustenta, solta, sr=SR):
    t = np.arange(n) / sr
    e = np.clip(t / max(ataque, 1e-4), 0, 1)
    fim = ataque + sustenta
    e = np.where(t > fim, np.clip(1 - (t - fim) / max(solta, 1e-4), 0, 1), e)
    return e


def fase(freq, sr=SR):
    """Frequência variável (array) -> fase acumulada."""
    return 2 * np.pi * np.cumsum(freq) / sr


def varredura(f0, f1, n, curva="exp"):
    if curva == "exp":
        return f0 * (f1 / f0) ** np.linspace(0, 1, n)
    return np.linspace(f0, f1, n)


def lp(x, fc, ordem=2, sr=SR):
    sos = signal.butter(ordem, min(fc, sr * 0.45), "low", fs=sr, output="sos")
    return signal.sosfilt(sos, x)


def hp(x, fc, ordem=2, sr=SR):
    sos = signal.butter(ordem, fc, "high", fs=sr, output="sos")
    return signal.sosfilt(sos, x)


def bp(x, f1, f2, ordem=2, sr=SR):
    sos = signal.butter(ordem, [f1, min(f2, sr * 0.45)], "band", fs=sr, output="sos")
    return signal.sosfilt(sos, x)


def svf(x, fc, q=0.7, modo="lp", sr=SR):
    """Filtro de estado variável com corte que muda no tempo (fc pode ser array)."""
    fc = np.broadcast_to(np.asarray(fc, dtype=float), x.shape)
    f = 2 * np.sin(np.pi * np.clip(fc, 20, sr * 0.22) / sr)
    damp = 1.0 / q
    low = band = 0.0
    out = np.empty_like(x)
    fl = f.tolist()
    xl = x.tolist()
    if modo == "lp":
        for i in range(len(xl)):
            low += fl[i] * band
            high = xl[i] - low - damp * band
            band += fl[i] * high
            out[i] = low
    elif modo == "bp":
        for i in range(len(xl)):
            low += fl[i] * band
            high = xl[i] - low - damp * band
            band += fl[i] * high
            out[i] = band
    else:
        for i in range(len(xl)):
            low += fl[i] * band
            high = xl[i] - low - damp * band
            band += fl[i] * high
            out[i] = high
    return out


def reverb(x, dur=1.2, mix=0.25, corte=4000, rng=None, sr=SR):
    """Reverb por convolução com ruído decaindo (filtrado: soa 'debaixo d'água')."""
    rng = rng or np.random.default_rng(7)
    n = int(dur * sr)
    ir = ruido(n, rng) * np.exp(-np.arange(n) / sr / (dur / 5.0))
    ir = lp(ir, corte)
    ir[: int(0.012 * sr)] *= np.linspace(0, 1, int(0.012 * sr))
    ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
    molhado = np.zeros(len(x) + n)
    conv = signal.fftconvolve(x, ir)
    molhado[: len(conv)] = conv[: len(x) + n]
    seco = np.concatenate([x, np.zeros(n)])
    return seco * (1 - mix) + molhado * mix * 1.6


def bolha(f0, f1, dur, amp=1.0, queda=None, sr=SR):
    """Bolha d'água: senoide com o tom subindo e morrendo rápido (como bolha de verdade)."""
    n = int(dur * sr)
    fr = varredura(f0, f1, n)
    e = env_exp(n, 0.002, queda or dur / 3.5) * np.linspace(1, 0, n) ** 0.3
    return np.sin(fase(fr)) * e * amp


def gloop(f0, dur, amp=1.0, rng=None, sr=SR):
    """Bolha VISCOSA (petróleo): grave, sobe e desce, com harmônicos (bem 'gosmenta')."""
    rng = rng or np.random.default_rng(1)
    n = int(dur * sr)
    s = np.linspace(0, 1, n)
    fr = f0 * (1 + 1.6 * np.sin(np.pi * s) ** 1.5) * (1 + 0.04 * np.sin(2 * np.pi * rng.uniform(18, 30) * s * dur))
    x = np.sin(fase(fr))
    x = np.tanh(2.2 * x)  # satura: mais "gordo"
    return lp(x, f0 * 7) * env_ad(n, 0.01, dur * 0.4, dur * 0.55) * amp


def metal(f, dur, rng, amp=1.0, razoes=(1.0, 2.32, 4.25, 6.63, 8.9), quedas=None, sr=SR):
    """Batida metálica (síntese modal): parciais inarmônicas com quedas diferentes."""
    n = int(dur * sr)
    t = np.arange(n) / sr
    quedas = quedas or [dur * 0.45, dur * 0.3, dur * 0.2, dur * 0.12, dur * 0.08]
    x = np.zeros(n)
    for k, r in enumerate(razoes):
        fk = f * r * rng.uniform(0.985, 1.015)
        if fk > sr * 0.45:
            continue
        x += np.sin(2 * np.pi * fk * t + rng.uniform(0, 6.28)) * np.exp(-t / quedas[k % len(quedas)]) / (1 + k * 0.6)
    clique = hp(ruido(n, rng), 3000) * np.exp(-t / 0.004)
    return (x + clique * 0.5) * amp * np.linspace(1, 0, n) ** 0.5


def bumbo(f0=110, f1=42, dur=0.45, amp=1.0, sr=SR):
    n = int(dur * sr)
    t = np.arange(n) / sr
    fr = f1 + (f0 - f1) * np.exp(-t / 0.035)
    x = np.sin(fase(fr)) * np.exp(-t / (dur / 3.2))
    clique = np.exp(-t / 0.002) * 0.6
    return np.tanh(1.5 * (x + clique)) * amp


def colocar(buf, som, inicio, sr=SR):
    i = int(inicio * sr)
    if i >= len(buf):
        return buf
    som = np.array(som, dtype=float)
    # Fim suave: pedaço que termina "no meio" da onda vira um estalo
    k = min(len(som) // 4, int(0.006 * sr))
    if k > 1:
        som[-k:] *= np.linspace(1, 0, k)
    fim = min(len(buf), i + len(som))
    buf[i:fim] += som[: fim - i]
    return buf


def normalizar(x, pico_db=-1.0):
    m = np.max(np.abs(x)) + 1e-9
    return x / m * (10 ** (pico_db / 20))


def suavizar_bordas(x, ini=0.002, fim=0.02, sr=SR):
    a, b = int(ini * sr), int(fim * sr)
    if a:
        x[:a] *= np.linspace(0, 1, a)
    if b:
        x[-b:] *= np.linspace(1, 0, b)
    return x


def cortar_silencio(x, limiar_db=-60, sr=SR):
    lim = 10 ** (limiar_db / 20) * np.max(np.abs(x))
    idx = np.nonzero(np.abs(x) > lim)[0]
    if len(idx) == 0:
        return x
    return x[: min(len(x), idx[-1] + int(0.02 * sr))]


def salvar_wav(caminho, x, sr=SR):
    from scipy.io import wavfile
    x = np.asarray(x)
    if x.ndim == 2:
        x = x.T if x.shape[0] == 2 else x
    dados = np.clip(x, -1, 1)
    wavfile.write(caminho, sr, (dados * 32767).astype(np.int16))
