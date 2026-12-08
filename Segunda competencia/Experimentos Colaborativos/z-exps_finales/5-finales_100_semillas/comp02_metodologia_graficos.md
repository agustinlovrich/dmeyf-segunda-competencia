# Comp02 — Metodología de gráficos, tablas y medidas (reproducible)

> Documenta **cómo está hecho cada gráfico, tabla, medida y comparación** del informe `comp02_resultados_202106_gap1.html` (secciones 15–21, el screening de "meses de entrenamiento"), **con qué decisión se tomó cada cosa** y **cómo reproducirlo** desde los `.zip` de resultados. Las secciones 1–14 son el walk-forward original (otra métrica) y no se tocan acá.

---

## 0. Marco común

- **Objetivo:** elegir **qué meses entran al entrenamiento**. Baseline fijo (FE, undersampling, partición, ganancia, semillas) intacto; la única perilla son los meses.
- **Fold de screening:** 202106 gap1 → train ≤ 202104, gap 202105 (no entra), test 202106. (La validación final, sección 21, agrega el fold 202104.)
- **Función de ganancia:** **+1.072.500** por cada BAJA+2 acertada, **−27.500** por cada otro envío. En millones (M$).
- **Semillas (10):** determinísticas desde la primigenia 100193 → `846421, 179089, 894521, 170293, 273193, 333031, 467239, 322409, 497113, 207409`. **Idénticas en todas las corridas** → el pareo por semilla es válido.
- **Config fija (screening):** LightGBM 256 hojas / 1500 árboles / `min_sum_hessian=0,04692781`, lr 0,005, ff 0,50, ff_bynode 0,20, max_bin 31, us 0,10. (La validación 21 usa los HP de la BO: 1557/632/0,0291.)
- **Librería de gráficos:** Chart.js 4.4.1 (cdnjs), nativo en el HTML; lee las variables CSS del doc (`--accent`, `--ni`, `--hv`, `--bad`, `--muted`, `--line`, `--ink`) para respetar el tema claro/oscuro. Los forest plots y el diagrama de vagones son **SVG** generado a mano. No hay imágenes PNG estáticas.

---

## 1. Qué hay en los `.zip` (estructura de datos)

Cada experimento es una carpeta `Fijo_<nombre>/` (o `WF10_<...>` en la validación) con, entre otros:

| Archivo | Contenido | Se usa para |
|---|---|---|
| `curva_ganancia.csv` | curva **ensemble** (prob promedio de 10 semillas): `pos, prob, gan, ganancia_acumulada`. 1 fila por cliente (~164k), ordenada por prob desc. | pico, @10k, meseta ensemble, curvas |
| `<name>_barrido_semillas.csv` | ganancia **por semilla** a cada envío de 9.000 a 13.000 (paso 1): `estrategia, semilla, envios, gan_M`. | meseta por semilla, Wilcoxon, @corte por semilla |
| `<name>_optimo_semillas.csv` | por semilla: `semilla, envios_opt, gan_opt_M, auc_202106`. | AUC por semilla, escopetazo (pico), scatter |
| `<name>_pred_202106_por_cliente.csv` | por cliente: `numero_de_cliente, clase_ternaria, clase01, gan_cliente, prob_final, prob_s<semilla>×10`. | curva por semilla a paso 1 (rolling-max), ensembles, "dónde gana" |
| `resumen.csv` | `columnas, auc_202106, num_iterations, num_leaves, min_sum_hessian, ganancia_maxima, envios_en_el_maximo`. | AUC, config |
| `<name>_recursos.csv` | `estrategia, ram_pico_GB, minutos_total`. | columnas RAM y min |
| `tiempos_ejecucion.csv` / `tiempos_por_semilla.csv` | etapas y minutos por semilla. | tabla de cómputo |
| `feature_importance_promedio.csv` | `Feature, Gain_prom, …`. | corrimiento de features |

**Zips y qué experimentos trae cada uno:**
- `screening_fijo_full.zip` / `resultados_bf_fijo.zip`: la expansiva + combos iniciales (fantasma, hibrido, puente, 2021, 2021_menos202012, 2021yviejos) y los drops por hipótesis (rotos_todos, rotos_mayor6, sombra_202006, sincovid, drop_etiqueta_aspo, drop_meses_zombi, sin_meses_fantasma).
- `sel_meses.zip`: drop_2019q4, drop_202103, sin_etiquetas_atipicas.
- `batch_resultados.zip`: familias B (entrenar solo con subconjuntos), C (solo/ventana) y D (drops).
- `solo_meses.zip`: solo_202006, solo_202011 (ablación: sacar solo ese mes).
- `uniones_rotos.zip`: las 7 uniones (rotos_todos ∪ otros drops).
- `wf10_resultados.zip`: validación walk-forward, 10 semillas (WF10_{rotos,exp}_{f1,f3}).

---

## 2. Las medidas (con fórmula y código reproducible)

Todas en Python (numpy + scipy). `gan` = vector de ganancia por cliente: `+1072500` si BAJA+2, `−27500` si no.

### 2.1 Curva de ganancia acumulada (una corrida, una prob)
```python
o   = np.argsort(-prob, kind='stable')     # clientes ordenados por prob desc
cur = np.cumsum(gan[o]) / 1e6              # ganancia (M$) si mando a los top-k
```
- `prob` = `prob_final` (ensemble) o `prob_s<semilla>` (una semilla).
- `cur[k-1]` = ganancia mandando a los **k** clientes de mayor prob.

### 2.2 Pico (ganancia máxima) — ORÁCULO
```python
pico = cur.max(); env_max = int(np.argmax(cur)) + 1
```
- Es la ganancia máxima y el nº de envíos donde se logra. **Es oráculo** (elige el corte mirando el test), por eso en el informe se etiqueta "(oráculo)" y **nunca** se usa para rankear ni comparar; se muestra como contexto y como el número que pide reportar la competencia.

### 2.3 @10k (y cualquier corte fijo) — HONESTO
```python
g10 = cur[9999]     # ganancia a 10.000 envíos (corte cátedra)
```
- Corte fijo, no mira el test → número honesto para el submit. En el informe van @10k/@10,5k/@11k/@11,5k/@12k.

### 2.4 Meseta = máximo de la curva suavizada (MÉTRICA DE COMPARACIÓN)
```python
from scipy.ndimage import uniform_filter1d
meseta = uniform_filter1d(cur, 2001, mode='nearest').max()
```
- Suaviza la curva con media móvil centrada de 2001 y toma el máximo del suavizado.
- **Decisión:** es la métrica estándar del proyecto. **No usar la media de la banda 9k–13k** (diluye la ventaja) ni el pico crudo (oráculo/ruidoso). La meseta suavizada es robusta y es sobre la que se calculan todos los Δ y Wilcoxon.
- **Por semilla:** se aplica a `cur` de cada `prob_s<semilla>` (desde el `pred_por_cliente`). **Ensemble:** sobre `prob_final` / `curva_ganancia.csv`.

### 2.5 Δ y Wilcoxon pareado vs expansiva (LA COMPARACIÓN)
```python
from scipy.stats import wilcoxon
mes_exp   = np.array([meseta(prob_s_exp[j])   for j in range(10)])   # por semilla
mes_rotos = np.array([meseta(prob_s_rotos[j]) for j in range(10)])
dif = mes_rotos - mes_exp          # pareado: misma semilla
delta = dif.mean(); p = wilcoxon(dif)[1]
```
- **La referencia SIEMPRE es la expansiva** (28 meses, toda la historia). Nunca otra corrida.
- Pareado por semilla (las 10 semillas son las mismas) → Wilcoxon de rangos con signo. Con n=10 el p mínimo a dos colas es ≈0,002.
- Significancia en las tablas: `**` p<0,01, `*` p<0,05.

### 2.6 Δ del ensemble por corte (para la tabla "ganancia (Δ)")
```python
dif_cut = cur_rotos[k-1] - cur_exp[k-1]     # diferencia de las ganancias ensemble a ese corte
```
- **Decisión:** en las tablas por corte la ganancia mostrada es el ensemble (lo que se manda), y la Δ entre paréntesis es **esta** diferencia de ensemble (así los números cuadran: gan − gan). La **significancia (p)** de esa celda viene del **Wilcoxon por semilla** a ese corte (2.5 aplicado a `at_seed@k`). Por eso el Δ del ensemble (ej. +22 a 11k) puede diferir del Δ promedio por semilla: el ensemble suele ser mayor que el promedio de las semillas.

### 2.7 Ensembles de corridas
```python
prob_ens = np.mean([prob_final_A, prob_final_B, ...], axis=0)   # promedio por cliente
meseta_ens = meseta(prob_ens)
```
- Se promedian las `prob_final` por cliente (alineando por `numero_de_cliente`) y se mide la meseta rolling-max. **Decisión:** el ensemble se compara por meseta (no por pico).

### 2.8 AUC
- `auc_202106` del `resumen.csv` (ensemble) y el promedio de `optimo_semillas.csv` (por semilla).

---

## 3. Los gráficos (cómo se arman y qué deciden)

### 3.1 Curvas de ganancia (líneas) — secs 15, 17, 19, 20, 21
- **Qué:** ganancia (eje y) vs envíos (eje x), una línea por corrida; expansiva punteada gris como referencia.
- **Datos:** `curva_ganancia.csv` (ensemble), submuestreada a paso 250 en 6k–17k para dibujar.
- **Decisión:** la línea gruesa resaltada es la corrida protagonista (rotos_todos/fantasma); la expansiva siempre presente como vara.

### 3.2 Banda ±σ por corte y curva de diferencia — sec 15
- **Qué:** media entre semillas ±1 desvío a cada corte (lo que la línea única esconde), y abajo la diferencia fantasma − expansiva con IC.
- **Datos:** `barrido_semillas.csv` (media y sd por corte entre las 10 semillas).

### 3.3 Forest plots (dos tests) — sec 15
- **Qué:** Δ ganancia vs expansiva ± IC95%, dos marcadores por corrida: **Wilcoxon por semilla** (relleno) y **bootstrap por cliente** (más ancho).
- **Cómo:** SVG a mano. Wilcoxon de 2.5; bootstrap por cliente = remuestreo de los ~164k clientes (B=1000) de la diferencia pareada.
- **Decisión:** el bootstrap por cliente es mucho más exigente (la variabilidad entre clientes domina) → solo lo que sobrevive los **dos** tests es robusto.

### 3.4 AUC vs ganancia por semilla (scatter) — secs 15, 18, 19
- **Qué:** cada punto = una semilla (AUC en x, meseta por semilla en y). 
- **Decisión clave:** muestra que **el AUC no ordena la ganancia** (corridas con AUC casi idéntico rinden muy distinto). El eje y es **meseta por semilla** (no el pico). Correlación formal medida: r ≈ +0,33 (no significativa) → el AUC no predice la ganancia (la anticorrelación fuerte r=−0,74 de tarea 04 es sobre el *objetivo de la BO*, no el AUC de test).

### 3.5 Escopetazo (distribución por semilla) — secs 15, 18, 19
- **Qué:** una fila por corrida; 10 puntos (la **meseta por semilla**) + un rombo ◆ en la media. Ordenado por media.
- **Datos:** meseta por semilla (2.4 sobre cada `prob_s`).
- **Decisión:** se grafica la **meseta por semilla**, no el pico por semilla (coherente con la métrica de comparación).

### 3.6 Ranking (barras horizontales) — secs 17, 18
- **Qué:** Δ meseta vs expansiva de todas las corridas, ordenado. Verde = gana al ruido (Δ>0 y p<0,05), rojo = pierde, gris = n.s.
- **Decisión:** se ordena **por Δ meseta vs expansiva**, nunca por pico.

### 3.7 Corrimiento de features (barras divergentes) — sec 15
- **Datos:** `feature_importance_promedio.csv` de fantasma − expansiva; top por |Δ|.

### 3.8 Perfil de la ventaja por corte (líneas) — secs 20, 21
- **Qué:** ganancia absoluta (o Δ) a cada corte 9k–13k; el tooltip muestra la Δ vs expansiva.
- **Decisión:** así se ve que la ventaja **crece con el corte** (a 10k chica, a 11,5–12k grande).

### 3.9 Diagrama de vagones (SVG) — sec 2 + familias nuevas, y propio en sec 19
- **Qué:** filas = corridas, columnas = los 32 meses (201901–202108). Cada celda: **verde=entrena, gris=no entra (sacado), naranja=gap 202105, rojo=test 202106, gris claro=futuro**. Tooltip con `corrida · mes · estado`.
- **Cómo:** SVG; el color se decide por posición (gap/test/futuro) y por si el mes está en la lista de meses sacados de esa corrida.
- **Decisiones/bugs corregidos:** los meses se comparan como **string** (`"202006"`), no int, si no se pintaba todo verde. `B_ge425_9m` pinta en verde solo sus **9 meses seleccionados** (del yaml), no todos. Los 50 experimentos están en el diagrama (familias: combos, barrido de drops, entrenar con pocos meses).

---

## 4. Las tablas (qué columnas y de dónde salen)

- **Cómputo (15.1):** Experimento · Saca · Meses · **RAM pico (GB)** (`recursos.csv`, VmHWM) · AUC 202106 · gan_max (pico canónico de `curva_ganancia`) · 1ª sem / resto/sem / total (min) (`tiempos_por_semilla`, `recursos`).
- **Drops / Keep (17.4/17.5):** Experimento · Saca/Entrena {meses} · Meses · **Δ meseta vs exp** · p · **@10k** · pico (oráculo) · AUC · RAM · min. Orden: Δ meseta desc.
- **Ensambles (16.2, 18.4):** nombre del ensamble · **meseta (M$)** (promedio de probs, rolling-max). Veredicto: ninguno supera a la corrida sola por más que el ruido.
- **A reportar (20.1, 21.1):** Corrida · AUC · **Ganancia máxima** · **Envíos del máximo** (+ meseta y Δ vs exp en 21.1).
- **Ganancia por corte (20.2, 21.2):** cada celda = **ganancia (M$) (Δ vs expansiva + significancia)** a 9k–12k. Δ = diferencia de ensemble; p = Wilcoxon por semilla.

---

## 5. Decisiones clave y errores corregidos (para no repetir)

1. **Meseta = máximo de la curva suavizada** (rolling-mean 2001), **no** la media de banda 9k–13k (dilataba y subestimaba ~2–4 M). Las comparaciones y Wilcoxon van sobre esta meseta.
2. **La expansiva es SIEMPRE la referencia.** Se quitó la columna "vs rotos_todos" que confundía.
3. **Pico = oráculo:** se muestra, se etiqueta, **no** se usa para rankear ni comparar.
4. **@10k** agregado como número honesto de submit, al lado de la meseta.
5. **gan_max canónico** de `curva_ganancia.csv` (paso 1); `resumen.csv` lo subestimaba ~3–4 M (grilla gruesa).
6. **Δ por corte en las tablas** = diferencia de ensemble (cuadra con las ganancias mostradas); la p es Wilcoxon por semilla. El +22 a 11k es un corte puntual; la meseta lo resume en +12,9.
7. **AUC no está anticorrelado** con la ganancia acá: r=+0,33 (n.s.).
8. **Vagones:** comparar meses como string; `B_ge425_9m` pinta sus 9 meses.
9. **Pareo por semilla válido** porque las 10 semillas son determinísticas desde 100193 e idénticas entre corridas.

---

## 6. Cómo reproducir todo (paso a paso)

1. Descomprimir los `.zip` (cada uno en su carpeta).
2. Para cada experimento, cargar `pred_<mes>_por_cliente.csv` → `gan` (de `clase_ternaria`), `prob_final`, `prob_s<semilla>`.
3. **Expansiva primero** (referencia): calcular su meseta por semilla (2.4 sobre cada `prob_s`).
4. Para cada corrida: meseta por semilla, Δ vs expansiva pareado, Wilcoxon (2.5). Pico y @corte de `curva_ganancia.csv` (2.2–2.3). AUC de `resumen`/`optimo`. RAM/min de `recursos`/`tiempos`.
5. Ensembles: promediar `prob_final` entre corridas y medir meseta (2.7).
6. Validación WF (sec 21): lo mismo por fold (f1=202106, f3=202104), rotos vs expansiva.

**Scripts de referencia usados** (en el scratchpad de la sesión): `master_audit.py` (meseta rolling-max por semilla + Wilcoxon vs expansiva de los 58 experimentos), `ensemble_audit.py` (ensembles por meseta), `compute_report.py` (ganancia + Δ por corte), `compute_wf.py` (validación walk-forward). Todos leen directo de los CSV de los zips, sin reentrenar.

---

## 7. Veredictos (sobre la métrica correcta)

- **Screening (fold 202106):** `rotos_todos` (sacar los 8 meses rotos: 201904, 201905, 201910, 202002, 202006, 202009, 202010, 202102) = **+12,9 M vs expansiva** (p=0,002). Ninguna unión ni ensamble lo supera; entrenar con pocos meses colapsa.
- **Validación walk-forward (sec 21, 10 semillas):** `rotos_todos` **gana en 202106 (+10,9)** pero **pierde en 202104 (−8,3)**, ambos significativos → **NO generaliza**. Probable causa: en el fold 202104 la poda saca 202102, el mes más reciente del train. Para el submit, lo seguro es la expansiva (o una poda que respete los meses recientes). Falta la corrida de 100 semillas para apretar intervalos.
