#!/usr/bin/env python
# Figuras de informe para presentacion_meses_que_perjudican.md (correr desde la raiz "expcolabs ft denicky").
# Estilo: titulos neutros, nota y fuente al pie, Arial, azul marino + grises, marcas finas, sin anotaciones sobre los datos.
import os, numpy as np, pandas as pd
import matplotlib; matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib import patches
from matplotlib.ticker import FuncFormatter
OUT = "9-conclusiones_resultados/figuras"; os.makedirs(OUT, exist_ok=True)
for f in os.listdir(OUT): os.remove(os.path.join(OUT, f))
CACHE = "10-iteraciones_poda_meses/resultados/cache"
G2, G0 = 1072500, -27500
NAVY, NAVY2, RED, GRAY, GRAY2, LINE, INK, INK2 = "#16365c", "#4f6d8f", "#9b2f2f", "#8b949e", "#c9d0d6", "#dfe3e7", "#1b1b1b", "#555c63"
plt.rcParams.update({"figure.dpi": 160, "font.family": "Arial", "font.size": 9.5, "axes.spines.top": False, "axes.spines.right": False, "axes.spines.left": False,
                     "axes.edgecolor": LINE, "axes.linewidth": .8, "xtick.color": INK2, "ytick.color": INK2, "axes.labelcolor": INK2, "grid.color": LINE, "grid.linewidth": .6,
                     "xtick.major.size": 0, "ytick.major.size": 0, "legend.frameon": False, "legend.fontsize": 9})
es = lambda v, d=1: f"{v:,.{d}f}".replace(",", "X").replace(".", ",").replace("X", ".")
miles = FuncFormatter(lambda v, p: es(v, 0))

def curva(prob, clase):
    o = np.argsort(-prob, kind="stable"); return np.where(clase[o] == "BAJA+2", G2, G0).cumsum() / 1e6
def meseta(g, n=2001):
    s = pd.Series(g).rolling(n, center=True, min_periods=1).mean().values; k = int(np.nanargmax(s)); return s[k], k + 1, s
def leer(f):
    d = pd.read_csv(os.path.join(CACHE, f)); pc = [c for c in d.columns if c.startswith("p_")]
    return d["clase_ternaria"].values, d[pc].values
def ci(s): lo, hi = s.strip("[]").split(","); return float(lo), float(hi)
def cabecera(fig, titulo, numero):
    fig.text(0.04, 0.955, f"Figura {numero}", color=INK2, fontsize=8.5, va="top")
    fig.text(0.04, 0.915, titulo, color=INK, fontsize=12.5, weight="bold", va="top")
    fig.add_artist(plt.Line2D([0.04, 0.96], [0.875, 0.875], color=INK, lw=.8))
def pie(fig, nota, fuente):
    fig.text(0.04, 0.095, "Nota: " + nota, color=INK2, fontsize=7.5, va="top", wrap=True)
    fig.text(0.04, 0.018, "Fuente: " + fuente, color=INK2, fontsize=7.5, va="top")
def guardar(fig, nombre): fig.savefig(f"{OUT}/{nombre}.png", facecolor="white"); plt.close(fig)

# ========== G1: forest plot con columnas ==========
bt = pd.read_csv("10-iteraciones_poda_meses/resultados/signif/test_bootstrap.csv", dtype={"iter": str}); bt = bt[bt.fold == "202106_gap0"].set_index("iter")
cl, Pv = leer("202106_h256_i1500_hasta202105_sin_ninguno_n3.csv"); _, Pc = leer("202106_h256_i1500_hasta202104_sin_ninguno_n3.csv"); _, P7 = leer("202106_h256_i1500_hasta202012_sin_ninguno_n3.csv")
rng = np.random.default_rng(100193); n = len(cl); p7, pv1 = P7.mean(1), Pc.mean(1); d7 = []
for b in range(400):
    idx = rng.integers(0, n, n); d7.append(meseta(curva(p7[idx], cl[idx]))[0] - meseta(curva(pv1[idx], cl[idx]))[0])
lo7, hi7 = np.percentile(d7, [2.5, 97.5])
filas = [("1", "Sin 202105", "toda la historia", 25.98, *ci(bt.loc["001", "ci95_meseta"]), 14.71),
         ("2", "Sin 202105 y 202006", "sin 202105", -1.83, *ci(bt.loc["002", "ci95_meseta"]), -2.30),
         ("3", "Sin 202105 y 202103", "sin 202105", -0.41, *ci(bt.loc["003", "ci95_meseta"]), -1.19),
         ("4", "Sin 202105 y 202011", "sin 202105", -2.63, *ci(bt.loc["004", "ci95_meseta"]), -2.65),
         ("6", "Sin 202103 a 202105", "sin 202105", 4.83, *ci(bt.loc["006", "ci95_meseta"]), 0.81),
         ("7", "Sin 2021 completo", "sin 202105", -6.9, lo7, hi7, -6.99)]
fig = plt.figure(figsize=(9.2, 5.4)); cabecera(fig, "Efecto de cada poda sobre la ganancia meseta en el fold de validación del submit", 1)
ax = fig.add_axes([0.36, 0.26, 0.36, 0.56]); ax.axvspan(-5, 5, color="#f3f4f6", zorder=0); ax.axvline(0, color=INK2, lw=.8)
for i, (it, nm, vs, d, lo, hi, t) in enumerate(filas):
    y = len(filas) - 1 - i; col = NAVY if lo > 0 else (RED if hi < 0 else GRAY)
    ax.plot([lo, hi], [y, y], color=col, lw=1.4); ax.plot([lo, lo], [y - .18, y + .18], color=col, lw=1.2); ax.plot([hi, hi], [y - .18, y + .18], color=col, lw=1.2)
    ax.scatter([d], [y], s=52, marker="s", color=col, zorder=5)
    yy = 0.26 + 0.56 * (y + .5) / len(filas)
    fig.text(0.05, yy, f"{it}.  {nm}", fontsize=9.5, color=INK, va="center")
    fig.text(0.245, yy, f"vs. {vs}", fontsize=8.3, color=INK2, va="center")
    fig.text(0.785, yy, es(d), fontsize=9.5, color=INK, va="center", ha="right", weight="bold" if lo > 0 else "normal")
    fig.text(0.95, yy, f"[{es(lo)}; {es(hi)}]", fontsize=9, color=INK2, va="center", ha="right")
for x, t, ha in [(0.05, "Iteración y poda", "left"), (0.245, "Comparado contra", "left"), (0.785, "Dif. (M$)", "right"), (0.95, "IC 95 %", "right")]:
    fig.text(x, 0.845, t, fontsize=8.5, color=INK2, weight="bold", ha=ha)
ax.set_yticks([]); ax.set_xlim(-28, 42); ax.set_ylim(-.6, len(filas) - .4); ax.grid(axis="x"); ax.set_axisbelow(True); ax.spines["bottom"].set_visible(True)
ax.set_xlabel("Diferencia de ganancia meseta respecto del modelo comparado (M$)", fontsize=8.8)
pie(fig, "Fold gap0: entrenamiento hasta 202105, prueba en 202106. Configuración liviana (256 hojas, 1.500 árboles), 3 semillas. Cuadrado: diferencia del ensemble; intervalo: bootstrap pareado sobre clientes (1.000 remuestreos; 400 en la iteración 7). Área sombreada: ±5 M, el rango de los placebos de la carpeta 3.",
    "10-iteraciones_poda_meses/resultados/signif/test_bootstrap.csv; resultados_detalle.csv.")
guardar(fig, "g1_efecto_podas")

# ========== G2: curva acumulada + panel de diferencia ==========
gv, gc = curva(Pv.mean(1), cl), curva(Pc.mean(1), cl); mv, kv, sv = meseta(gv); mc, kc, sc = meseta(gc); N = 24000; x = np.arange(1, N + 1)
fig = plt.figure(figsize=(9.2, 6.2)); cabecera(fig, "Curva de ganancia acumulada en el fold de validación del submit, con y sin 202105 en el entrenamiento", 2)
ax1 = fig.add_axes([0.09, 0.44, 0.87, 0.4]); ax2 = fig.add_axes([0.09, 0.2, 0.87, 0.2], sharex=ax1)
ax1.plot(x, gv[:N], color=GRAY, lw=1.1, label=f"Toda la historia (meseta {es(mv)} M en {es(kv,0)} envíos)")
ax1.plot(x, gc[:N], color=NAVY, lw=1.3, label=f"Toda la historia menos 202105 (meseta {es(mc)} M en {es(kc,0)} envíos)")
ax1.scatter([kv, kc], [mv, mc], s=[40, 40], color=[GRAY, NAVY], zorder=5, marker="o", edgecolor="white", linewidth=1)
ax1.set_ylim(0, 540); ax1.grid(axis="y"); ax1.set_axisbelow(True); ax1.legend(loc="lower center", ncol=1); ax1.set_ylabel("Ganancia acumulada (M$)"); plt.setp(ax1.get_xticklabels(), visible=False)
dif = sc[:N] - sv[:N]; ax2.fill_between(x, 0, dif, where=dif >= 0, color=NAVY, alpha=.25, lw=0); ax2.fill_between(x, 0, dif, where=dif < 0, color=RED, alpha=.25, lw=0); ax2.plot(x, dif, color=NAVY, lw=1)
ax2.axhline(0, color=INK2, lw=.8); ax2.set_ylabel("Diferencia (M$)"); ax2.set_xlabel("Clientes estimulados, ordenados por probabilidad de baja"); ax2.xaxis.set_major_formatter(miles); ax2.grid(axis="y"); ax2.set_axisbelow(True); ax2.set_ylim(-15, 45)
pie(fig, "Panel superior: ganancia acumulada al estimular a los clientes en orden decreciente de probabilidad (ensemble de 3 semillas, configuración liviana); los círculos marcan la meseta (máximo de la media móvil centrada de 2.001 envíos). Panel inferior: diferencia entre las curvas suavizadas.",
    "resultados/cache (predicciones por semilla de los dos entrenamientos).")
guardar(fig, "g2_curva_ganancia")

# ========== G3: tabla sombreada iteraciones x folds ==========
det = pd.read_csv("9-conclusiones_resultados/resultados_detalle.csv", dtype={"iter": str}); det = det[det.estrategia != "vigente"].copy(); det["fold"] = det.test.astype(str) + "_" + det.tipo
its = [("001", "1. Sin 202105"), ("002", "2. Sin 202105 y 202006"), ("003", "3. Sin 202105 y 202103"), ("004", "4. Sin 202105 y 202011"), ("006", "6. Sin 202103 a 202105"), ("007", "7. Sin 2021 completo")]
folds = [("202106_gap0", "gap0\nprueba 202106"), ("202106_gap1", "gap1\nprueba 202106"), ("202105_gap1", "gap1\nprueba 202105"), ("202104_gap1", "gap1\nprueba 202104")]
fig = plt.figure(figsize=(9.2, 5)); cabecera(fig, "Diferencia de ganancia meseta respecto del modelo comparado, por iteración y fold de validación (M$)", 3)
ax = fig.add_axes([0.3, 0.2, 0.66, 0.6]); ax.set_xlim(0, 4); ax.set_ylim(0, len(its)); ax.axis("off")
for j, (f, lab) in enumerate(folds): ax.text(j + .5, len(its) + .12, lab, ha="center", va="bottom", fontsize=9, color=INK2, weight="bold")
for i, (it, nm) in enumerate(its):
    y = len(its) - 1 - i; ax.text(-.08, y + .5, nm, ha="right", va="center", fontsize=9.5, color=INK)
    for j, (f, lab) in enumerate(folds):
        r = det[(det.iter == it) & (det.fold == f)]
        if not len(r): ax.add_patch(patches.Rectangle((j + .02, y + .05), .96, .9, color="#f6f7f8")); ax.text(j + .5, y + .5, "sin cambio", ha="center", va="center", fontsize=8.5, color=GRAY); continue
        d = r.dif_meseta_M.values[0]; a = min(abs(d) / 20, 1)
        col = (NAVY if d > 0 else RED); ax.add_patch(patches.Rectangle((j + .02, y + .05), .96, .9, color=col, alpha=.08 + .5 * a))
        ax.text(j + .5, y + .5, es(d).replace("-", "−") if d < 0 else "+" + es(d), ha="center", va="center", fontsize=10, color="white" if a > .55 else INK, weight="bold" if abs(d) >= 5 else "normal")
    ax.add_patch(patches.Rectangle((0, y), 4, 0, lw=.5, color=LINE))
pie(fig, "Cada celda compara la candidata con el modelo vigente al momento de probarla (toda la historia en la iteración 1; toda la historia menos 202105 en las demás). Folds gap1: entrenamiento hasta T−2 y prueba en T; gap0: entrenamiento hasta 202105 y prueba en 202106. Configuración liviana, 3 semillas. Intensidad proporcional al valor absoluto.",
    "resultados_detalle.csv.")
guardar(fig, "g3_folds")

# ========== G4: tabla de evidencia por mes de 2021 ==========
sh = pd.read_csv("6-shapley_meses/resultados/shapley_meses.csv").set_index("mes"); lo = pd.read_csv("3-meses_que_perjudican/resultados_lomo_junio/lomo_resultado.csv").set_index("mes_sacado")
ad = pd.read_csv("8-adversarial/resultados/adversarial_adv_distancias.csv"); ad = ad[(ad.test == 202106) & (ad.tipo == "gap0")].set_index("mes")
rot = {202101: 0, 202102: 6, 202103: 0, 202104: 0, 202105: 1}
cols = ["Variables\nrotas", "Shapley\n(M$)", "LOMO: sacarlo\n(M$)", "Entrenar solo\ncon el mes (M$)", "AUC\nadversarial", "Esta ronda:\nsacarlo, gap0 (M$)"]
res_it = {202101: "−6,9 (dentro de 2021)", 202102: "−7,1 vs −6,9 ¹", 202103: "−0,4 (con 202105)", 202104: "+4,9 / −9,9 @10k ²", 202105: "+25,9 (t 14,7)"}
fig = plt.figure(figsize=(9.6, 5.2)); cabecera(fig, "Evidencia disponible sobre cada mes de 2021 como mes de entrenamiento", 4)
ax = fig.add_axes([0.04, 0.27, 0.92, 0.53]); ax.set_xlim(0, 7); ax.set_ylim(0, 5); ax.axis("off")
for j, c in enumerate(cols): ax.text(1.5 + j, 5.08, c, ha="center", va="bottom", fontsize=8.5, color=INK2, weight="bold")
ax.text(0.05, 5.08, "Mes", ha="left", va="bottom", fontsize=8.5, color=INK2, weight="bold")
meses = [202101, 202102, 202103, 202104, 202105]
shv = [sh.phi_fijo_M.get(m, np.nan) for m in meses]; lov = [lo.dif_par_M.get(m, np.nan) for m in meses]; lab_ = [ad.lab_gan_M.get(m, np.nan) for m in meses]
def sombra(ax, j, y, frac, col):
    ax.add_patch(patches.Rectangle((1 + j + .03, y + .08), .94, .84, color=col, alpha=.06 + .4 * max(0, min(frac, 1))))
for i, m in enumerate(meses):
    y = 4 - i; ax.text(0.05, y + .5, str(m), va="center", fontsize=10, color=INK, weight="bold" if m == 202105 else "normal")
    ax.add_patch(patches.Rectangle((0, y), 7, 0, lw=.5, color=LINE))
    vals = [str(rot[m]), "—" if np.isnan(shv[i]) else es(shv[i]), "—" if np.isnan(lov[i]) else es(lov[i]).replace("-", "−"), es(lab_[i], 0), f"{ad.adv_auc.get(m):.4f}".replace(".", ","), res_it[m]]
    sombra(ax, 1, y, (shv[i] - 15) / 10 if not np.isnan(shv[i]) else 0, NAVY); sombra(ax, 2, y, (-lov[i]) / 6 if not np.isnan(lov[i]) else 0, NAVY); sombra(ax, 3, y, (lab_[i] - 390) / 45, NAVY)
    if m == 202105: sombra(ax, 3, y, 1, RED); sombra(ax, 5, y, 1, NAVY)
    for j, v in enumerate(vals): ax.text(1.5 + j, y + .5, v, ha="center", va="center", fontsize=9.5 if j < 5 else 8.8, color=INK)
ax.add_patch(patches.Rectangle((0, 5), 7, 0, lw=.8, color=INK))
pie(fig, "Shapley: valor del mes en ganancia a corte fijo, train hasta 202104 (carpeta 6; 202105 no participa). LOMO: diferencia pareada al sacar el mes, 10 semillas (carpeta 3). Entrenar solo con el mes y AUC adversarial: carpeta 8. Azul: mayor valor del mes; rojo: peor transferencia. ¹ Iteración 5c frente a la 5 (config de confirmación, 10 semillas). ² Iteración 6: +4,9 M de meseta, −9,9 M a 10.000 envíos, AUC 0,9142 frente a 0,9155.",
    "carpetas 3, 6 y 8; resultados.csv de esta ronda.")
guardar(fig, "g4_meses_2021")

# ========== G5: curva de dano, escalera ==========
g0 = pd.read_csv("5-curva_danio/resultados/curva_dano_resumen_gap0.csv"); g1 = pd.read_csv("5-curva_danio/resultados/curva_dano_resumen_gap1_sin202105.csv")
rotas = {"202006": 47, "201910": 14, "201905": 9, "202002": 6, "202009": 6, "202010": 6, "202102": 6, "201904": 4, "202105": 1, "202103": 0}
fig = plt.figure(figsize=(9.2, 5.2)); cabecera(fig, "Curva de daño: ganancia al retirar meses del entrenamiento en orden fijo de variables rotas", 5)
ax = fig.add_axes([0.09, 0.28, 0.87, 0.54]); ax.axhspan(-5, 5, color="#f3f4f6", zorder=0); ax.axhline(0, color=INK2, lw=.8)
ax.step(g1.k, g1.gan_fijo_media_M - g1.gan_fijo_media_M[0], where="mid", color=GRAY, lw=1.4, label="Walk-forward gap1 (3 folds, sin el fold 202105)")
ax.step(g0.k, g0.gan_fijo_media_M - g0.gan_fijo_media_M[0], where="mid", color=NAVY, lw=1.6, label="Fold gap0 (prueba en 202106)")
ax.set_xticks(g0.k); ax.set_xticklabels(["ninguno"] + [f"{m}\n({rotas[str(m)]})" for m in g0.mes_sacado[1:]], fontsize=8.5); ax.set_xlim(-.6, 10.6)
ax.set_ylabel("Ganancia a 10.000 envíos respecto de la base (M$)"); ax.set_xlabel("Mes que se agrega a los retirados en cada paso (entre paréntesis, variables rotas ese mes)"); ax.grid(axis="y"); ax.set_axisbelow(True); ax.legend(loc="upper left")
pie(fig, "Carpeta 5. El orden de retiro se fijó antes de mirar resultados (cantidad de variables todo-cero ese mes, de mayor a menor, más 202105 y 202103 por etiqueta atípica). Retiro acumulado: en el paso k están fuera los k primeros meses. Configuración liviana. Área sombreada: ±5 M.",
    "5-curva_danio/resultados/curva_dano_resumen_gap0.csv y _gap1_sin202105.csv.")
guardar(fig, "g5_curva_danio")

# ========== G6: distribucion por semilla, config de confirmacion ==========
clx, Pe = leer("202106_h16_i15_lr0.81_hasta202105_sin_ninguno_n10.csv"); _, Ps = leer("202106_h16_i15_lr0.81_hasta202104_sin_ninguno_n10.csv"); _, Pb = leer("202106_h16_i15_lr0.81_hasta202104_sin_202103_n10.csv"); _, Pc5 = leer("202106_h16_i15_lr0.81_hasta202101_sin_ninguno_n10.csv")
def mes_sem(P, c): return np.array([meseta(curva(P[:, j], c))[0] for j in range(P.shape[1])])
sets = [("Toda la historia", Pe), ("Sin 202105", Ps), ("Sin 202103\ny 202105", Pb), ("Sin 202102\na 202105", Pc5)]
fig = plt.figure(figsize=(9.2, 5.6)); cabecera(fig, "Ganancia meseta por semilla y del ensemble con la configuración de confirmación, fold gap0", 6)
ax = fig.add_axes([0.09, 0.27, 0.87, 0.55])
datos = [mes_sem(P, clx) for _, P in sets]; ens = [meseta(curva(P.mean(1), clx))[0] for _, P in sets]
bp = ax.boxplot(datos, positions=range(4), widths=.45, patch_artist=True, showfliers=True, medianprops=dict(color=INK, lw=1.2), whiskerprops=dict(color=GRAY), capprops=dict(color=GRAY), flierprops=dict(marker="o", ms=3, mfc=GRAY, mec=GRAY))
for i, b in enumerate(bp["boxes"]): b.set(facecolor="#e9edf2" if i != 1 else "#d6dfeb", edgecolor=GRAY, lw=.8)
ax.scatter(range(4), ens, marker="D", s=46, color=[GRAY2, NAVY, GRAY2, GRAY2], edgecolor=INK, linewidth=.6, zorder=6, label="Ensemble de 10 semillas (meseta)")
for i, e in enumerate(ens): ax.text(i + .12, e, es(e, 0), va="center", fontsize=9, color=INK)
ax.set_xticks(range(4)); ax.set_xticklabels([s[0] for s in sets]); ax.set_ylabel("Ganancia meseta (M$)"); ax.grid(axis="y"); ax.set_axisbelow(True); ax.legend(loc="upper left")
pie(fig, "Configuración pedida para la confirmación: 16 hojas, 15 árboles, min_sum_hessian 50, learning rate 0,81; 10 semillas de primos desde 100193. Las cajas muestran la meseta de cada semilla por separado; el rombo, la del ensemble (promedio de las 10 probabilidades). Con 15 árboles cada semilla individual rinde muy por debajo del ensemble y el ruido entre semillas (desvío ≈ 30 M) impide que el Wilcoxon por semilla discrimine.",
    "resultados/cache (config h16_i15_lr0.81, n10); resultados.csv iteraciones 5, 5b y 5c.")
guardar(fig, "g6_confirmacion")

# ========== G7: 10 semillas pareadas ==========
f8, f9, fv = "202106_h256_i1500_hasta202012_sin_ninguno_n10.csv", "202106_h256_i1500_hasta202102_sin_ninguno_n10.csv", "202106_h256_i1500_hasta202104_sin_ninguno_n10.csv"
if all(os.path.exists(os.path.join(CACHE, f)) for f in (f8, f9, fv)):
    cl10, Pv10 = leer(fv); _, P8 = leer(f8); _, P9 = leer(f9); a, c9, b8 = mes_sem(Pv10, cl10), mes_sem(P9, cl10), mes_sem(P8, cl10)
    fig = plt.figure(figsize=(9.2, 5.8)); cabecera(fig, "Comparación pareada con 10 semillas entre tres conjuntos de entrenamiento, fold gap0", 7)
    ax = fig.add_axes([0.09, 0.28, 0.5, 0.54]); ax2 = fig.add_axes([0.66, 0.28, 0.3, 0.54])
    for j in range(10): ax.plot([0, 1, 2], [a[j], c9[j], b8[j]], color=GRAY2, lw=.9, zorder=1)
    for i, v in enumerate([a, c9, b8]): ax.scatter(np.full(10, i), v, s=22, color=NAVY if i == 0 else GRAY, zorder=4); ax.plot([i - .18, i + .18], [v.mean()] * 2, color=INK, lw=1.4, zorder=5)
    ax.set_xticks([0, 1, 2]); ax.set_xticklabels(["Sin 202105\n(vigente)", "Sin 202103\na 202105", "Sin 2021\ncompleto"]); ax.set_ylabel("Ganancia meseta por semilla (M$)"); ax.grid(axis="y"); ax.set_axisbelow(True); ax.set_xlim(-.5, 2.5)
    ax.text(0, 1.02, "Mismas 10 semillas en los tres entrenamientos; trazo horizontal = media", transform=ax.transAxes, fontsize=8.5, color=INK2)
    comps = [("Sin 202103–202105\nvs. vigente", c9 - a, "0,006"), ("Sin 2021\nvs. vigente", b8 - a, "0,002"), ("Sin 2021 vs.\nsin 202103–202105", b8 - c9, "0,002")]
    ax2.axhline(0, color=INK2, lw=.8)
    for i, (nm, d, p) in enumerate(comps):
        ax2.scatter(np.full(10, i), d, s=18, color=GRAY, zorder=3); ax2.plot([i - .2, i + .2], [d.mean()] * 2, color=NAVY if d.mean() > 0 else RED, lw=2, zorder=5)
        ax2.text(i + .24, d.mean(), f"media {es(d.mean())}\np = {p}", ha="left", va="center", fontsize=8.3, color=INK)
    ax2.set_xticks(range(3)); ax2.set_xticklabels([c[0] for c in comps], fontsize=8); ax2.set_ylabel("Diferencia pareada (M$)"); ax2.grid(axis="y"); ax2.set_axisbelow(True); ax2.set_ylim(-24, 14); ax2.set_xlim(-.5, 2.5)
    ax2.text(0, 1.02, "Diferencias por semilla y p del Wilcoxon pareado", transform=ax2.transAxes, fontsize=8.5, color=INK2)
    pie(fig, "Configuración liviana (256 hojas, 1.500 árboles), fold gap0. Vigente: toda la historia menos 202105. Las diferencias son por semilla (misma semilla en ambos entrenamientos); p: Wilcoxon signed-rank pareado sobre la ganancia meseta. Sin 202103–202105 gana en meseta pero pierde a 10.000 envíos (p 0,61), en AUC (0,9139 frente a 0,9155) y en walk-forward (−10,5 M en el fold 202105).",
        "resultados/signif/wilcoxon_8_vs_9.csv; resultados.csv iteraciones 8 y 9.")
    guardar(fig, "g7_diez_semillas")

# ========== G8: cronologia de las corridas ==========
import datetime as dt
T = lambda s: dt.datetime.strptime(s, "%Y-%m-%d %H:%M")
corridas = [("Materialización del pipeline (DuckDB)", "2026-11-15 12:22", "2026-11-15 12:52", "prep"), ("Calibración (1 semilla)", "2026-11-15 12:58", "2026-11-15 13:13", "prep"),
            ("It. 1 · sin 202105", "2026-11-15 13:17", "2026-11-15 15:22", "mant"), ("It. 2 · + 202006 (1.ª corrida, cayó)", "2026-11-15 17:11", "2026-11-15 19:39", "fallo"), ("It. 2 · + 202006", "2026-11-15 20:57", "2026-11-15 21:37", "desc"),
            ("It. 3 · + 202103", "2026-11-15 21:37", "2026-11-15 23:34", "desc"), ("It. 4 · + 202011", "2026-11-15 23:34", "2026-11-16 02:21", "desc"), ("It. 5, 5b, 5c · confirmación", "2026-11-16 02:21", "2026-11-16 02:40", "conf"),
            ("It. 6 · sin 202103–202105", "2026-11-16 02:41", "2026-11-16 03:51", "desc"), ("Máquina suspendida", "2026-11-16 04:50", "2026-11-16 11:06", "pausa"), ("It. 7 · sin 2021", "2026-11-16 11:06", "2026-11-16 13:53", "desc"),
            ("It. 8 · sin 2021, 10 semillas (cortada)", "2026-11-16 13:53", "2026-11-16 18:19", "fallo"), ("It. 8 · sin 2021, 10 semillas", "2026-11-16 18:19", "2026-11-16 20:22", "desc"), ("It. 9 · sin 202103–202105, 10 semillas", "2026-11-16 20:22", "2026-11-16 22:34", "desc")]
colr = {"prep": GRAY2, "mant": NAVY, "desc": GRAY, "fallo": "#e3b7b7", "conf": NAVY2, "pausa": "#f0e6c8"}
fig = plt.figure(figsize=(9.6, 6)); cabecera(fig, "Cronología de las corridas (15 y 16 de noviembre de 2026)", 8)
ax = fig.add_axes([0.36, 0.22, 0.6, 0.56]); t0 = T("2026-11-15 12:00")
for i, (nm, a_, b_, k) in enumerate(corridas):
    y = len(corridas) - 1 - i; x0 = (T(a_) - t0).total_seconds() / 3600; x1 = (T(b_) - t0).total_seconds() / 3600
    ax.barh(y, x1 - x0, left=x0, height=.62, color=colr[k], edgecolor="white", lw=.5); fig.text(0.05, 0.22 + 0.56 * (y + .5) / len(corridas), nm, fontsize=8.6, color=INK, va="center")
ax.axvline(24, color=INK2, lw=.8, ls=(0, (3, 2))); ax.text(24.2, len(corridas) - .3, "fin del plazo de 24 h", fontsize=8, color=INK2, va="top")
ax.set_yticks([]); ax.set_xlim(0, 35); ax.set_xticks(range(0, 36, 4)); ax.set_xticklabels([(t0 + dt.timedelta(hours=h)).strftime("%d/%m %H:%M") for h in range(0, 36, 4)], fontsize=8); ax.grid(axis="x"); ax.set_axisbelow(True); ax.spines["bottom"].set_visible(True)
for k, lab in [("mant", "mantenida"), ("desc", "descartada"), ("conf", "confirmación"), ("fallo", "corrida perdida"), ("pausa", "suspensión")]: ax.bar([0], [0], color=colr[k], label=lab)
ax.legend(loc="lower right", ncol=5, fontsize=8, bbox_to_anchor=(1, 1.0))
pie(fig, "Cada barra abarca desde el lanzamiento hasta el cierre de la corrida (incluye la predicción de 202108 cuando corresponde). Las corridas perdidas se debieron a un script editado mientras se ejecutaba (19:39) y a un corte de la sesión (18:19); en ambos casos los folds ya terminados quedaron en cache.",
    "log_trabajo.md; archivos .inicio y logs de cada iteración.")
guardar(fig, "g8_cronologia")
print("figuras ok:", sorted(os.listdir(OUT)))
