# Comp02 — Eje etiqueta: ¿sacar meses con baja anómala sube la ganancia?

**Resultado en una línea:** no. Sacar 202002 (la anomalía de etiqueta más fuerte del dataset) deja la ganancia **igual** dentro del ruido (±~0.7 M sobre un piso de ruido de ~4 M). Sacar *más* meses solo **resta**. Se mantiene **toda la historia** (`expansiva`).

---

## 1. Qué se probó

**Hipótesis:** si un mes tiene una composición de baja distinta al resto, podría estar ensuciando el entrenamiento; quitarlo del `X_train` subiría la ganancia.

**Candidatos** (de la auditoría intrínseca, `health_meses.csv`, sin modelo ni drift):

| mes | anomalía | señal |
|---|---|---|
| **202002** | tasa BAJA+2 = 1.46‰ (mitad de su vecindad, z = −7.98) + 6 vars apagadas | candidato fuerte |
| 202003 | ratio BAJA+1/BAJA+2 = 0.54 (z = −3.54) | secundario |

**4 estrategias** — lo único que cambia es qué meses entran al train (baseline, DQ, 762 features, undersampling 0.1, semillerío: todo fijo):

| estrategia | meses sacados |
|---|---|
| `expansiva` | — (referencia, toda la historia) |
| `drop_202002` | 202002 |
| `sin_etiqueta_rara` | 202002 + 202003 |
| `drop_202002_lags` | 202002 + 202003 + 202004 (202002 apaga vars → contamina los lags de los 2 meses siguientes) |

**Validación:** walk-forward — gap1 (train ≤ T−2 → test T) para T = 202104/202105/202106, + gap0 (train ≤ T−1) test 202106. Métrica: ganancia a **10.000 envíos**, promedio de **10 semillas**. Config liviana de screening (256 hojas / 1500 árboles).

---

## 2. Resultados por fold

Ganancia @10k (M$) y diferencia contra `expansiva`. `sd` = desvío entre las 10 semillas de `expansiva` (el ruido de referencia del fold).

| fold | expansiva | drop_202002 | sin_etiqueta_rara | drop_202002_lags | sd |
|---|---|---|---|---|---|
| 202104 gap1 | 558.8 | 556.6 (−2.2) | 554.4 (−4.4) | 554.4 (−4.4) | 3.7 |
| 202105 gap1 | 280.5 | 282.7 (+2.2) | 280.5 (0.0) | 282.7 (+2.2) | 2.9 |
| 202106 gap1 | 491.7 | 493.9 (+2.2) | 485.1 (−6.6) | 491.7 (0.0) | 5.0 |
| 202106 gap0 | 466.4 | 465.3 (−1.1) | 457.6 (−8.8) | 443.3 (−23.1) | 4.7 |

![Diferencia por fold](figuras_md/meses_etiqueta_analisis_01.png)

**Lo que muestra:** las barras de `drop_202002` (azul) caen **dentro de la banda gris de ruido** y cambian de signo (2 folds arriba, 2 abajo). Las otras dos estrategias se van cada vez más hacia abajo, con el desplome de `drop_202002_lags` en gap0 (−23.1).

---

## 3. Resumen agregado

| estrategia | gap1 (3 folds) | gap1 sin 202105 (2) | gap0 (1) |
|---|---|---|---|
| `drop_202002` | **+0.7** (gana 2/3) | **0.0** | −1.1 |
| `expansiva` | 0.0 | 0.0 | 0.0 |
| `drop_202002_lags` | −0.7 | −2.2 | −23.1 |
| `sin_etiqueta_rara` | −3.7 | −5.5 | −8.8 |

![Costo de sacar meses](figuras_md/meses_etiqueta_analisis_02.png)

**Lo que muestra:** cuantos más meses sacás, más perdés. En gap0 la caída es monótona y nítida (0 → −1.1 → −8.8 → −23.1). En gap1 es más plana y ruidosa, pero nunca a favor de sacar meses. El primer escalón (sacar solo 202002) es el único que queda pegado a cero.

---

## 4. Lectura

- **`drop_202002` = empate estadístico.** Máxima diferencia observada: ±2.2 M, con media ~0 y signo inconsistente, todo por debajo del ruido entre semillas (~3–5 M por fold). No hay efecto.
- **Sacar meses tiene costo, no beneficio.** El patrón es monótono: cada mes extra que quitás le saca señal al modelo. 202002 apenas se nota (es un mes chico, pocos positivos); 202003 ya cuesta ~4–9 M; sumar los lags hunde gap0 23 M. El término "limpieza" no aplica: no había basura que limpiar.
- **AUC casi plano y desacoplado de la ganancia.** El AUC se mueve en el 4º decimal (0.913–0.918) y, donde cambia, no acompaña a la ganancia: `drop_202002` tiene AUC *más bajo* que `expansiva` en 202106 pero ganancia *igual o mayor*. Consistente con la anticorrelación AUC↔ganancia ya documentada.
- **202105 es un fold flojo** (ganancia ~280 M, menos BAJA+2); por eso se reporta aparte el resumen "gap1 sin 202105", donde `drop_202002` queda exactamente empatado (0.0).

---

## 5. Conclusión

El eje **etiqueta no es explotable**. La anomalía de 202002 es **real y medible en los datos** (lo probó la auditoría), pero el modelo la absorbe sin problema: quitar el mes no cambia la ganancia, y quitar más meses la empeora de forma monótona.

- **Decisión:** usar **toda la historia** (`expansiva`) en el submit. La perilla "meses" por el lado de la etiqueta no aporta.
- **Concordancia externa:** coincide con lo que ya había dado **LOMO** (sacar 202002 = −0.51 M, "no se distingue"), ahora confirmado con config distinta (liviana), walk-forward y combinaciones.
- **Valor:** es un **resultado nulo limpio**. El aporte no es un número de ganancia, es haber demostrado con rigor —y de forma anti cherry-picking (candidato elegido *antes* de entrenar, por una anomalía objetiva)— que el mes más sospechoso del dataset no se puede explotar.

---

## Ficha técnica

- **Dataset:** 4.707.495 filas × 762 features. 16 entrenamientos distintos (4 estrategias × 4 folds), ~56 min c/u, ~15 h totales, 8 threads.
- **10 semillas:** 467473, 754373, 564671, 248189, 373721, 437243, 905161, 391619, 289841, 961159.
- **Fijos:** lr 0.005, max_bin 31, min_data_in_leaf 0, ff 0.5, ff_bynode 0.2 · screening 256 hojas / 1500 árboles / hess 0.0469.
- **Fuente:** `run_comp02_meses_etiqueta.R` → `etiqueta_folds.csv`, `etiqueta_resumen_gap1.csv`, `..._sin202105.csv`, `..._gap0.csv`.
