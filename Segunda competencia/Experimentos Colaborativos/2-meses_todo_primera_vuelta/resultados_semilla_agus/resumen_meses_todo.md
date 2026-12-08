# Comp02 — "Meses de entrenamiento": resultado del screening

**Qué se corrió:** 24 estrategias que cambian **solo qué meses entran al entrenamiento** (etiquetas, FE, undersampling y modelo fijos = baseline de la cátedra). Validación **walk-forward** (train termina en T−2, gap en T−1, test en T) sobre 3 folds: 202104, 202105, 202106. Config liviana de screening (256/1500). Métrica: ganancia a corte fijo, promedio entre semillas.

**Piso de ruido:** el desvío entre semillas sobre la *diferencia* entre estrategias es **~2.3–2.9 M por fold**. Todo lo que caiga dentro de **±4–5 M** de "toda la historia" es **empate técnico**.

---

## 1. Ranking honesto (walk-forward, sin el fold atípico 202105)

| # | Estrategia | Meses | Gan. media (M) | vs toda la historia |
|---|---|---|---|---|
| 1 | sin_meses_fantasma | 24 | 526.9 | +2.8 (empate) |
| 2 | drop_202103 | 26 | 524.7 | +0.6 (empate) |
| 3 | **expansiva (toda la historia)** | 27 | **524.1** | **0** |
| 4 | v24 | 24 | 524.1 | 0 |
| 5 | drop_202006_lags | 24 | 524.1 | 0 |
| 6 | drop_202105 | 27 | 524.1 | 0 |
| … | | | | |
| 17 | **desde_202003** | 13 | 508.8 | **−15.4** ⬇ |
| 20 | v6 (6 meses) | 6 | 488.4 | −35.8 ⬇ |
| 24 | **estacional** (2 meses) | 2 | 470.8 | −53.3 ⬇⬇ |

---

## 2. Qué nos dice

**a) No se rechaza H0: usar TODA la historia rinde tanto como el mejor recorte.**
Expansiva está en el cluster de arriba, empatada con las mejores. Ninguna exclusión le gana más allá del ruido. (Coincide con la corrida pesada previa, donde expansiva también ganó.)

**b) La hipótesis forense falló.** Se esperaba que `desde_202003` (tirar lo pre-pandemia) ganara: **perdió por −15 M**. Guardar 2019 es mejor que tirarlo. **Más datos > "pureza de régimen".** Todo lo que recorta historia pierde (`sin2020` −13, `desde_202003_limpio` −25).

**c) Las ventanas cortas y la estacionalidad pierden claro.** `v6`, `desde_202010`, `desde_202101` (poca data) y los controles `estacional` / `mismo_trim` quedan último. No hay estacionalidad de calendario que ayude.

**d) La única señal real aparece para el escenario del submit.**
En el fold que entrena **hasta 202105** (incluye los meses atípicos de campaña), sacar esos meses **suma fuerte**:

| Estrategia | Ganancia extra |
|---|---|
| sin_etiquetas_atipicas | **+28.6 M** |
| drop_202103_202105 | **+22.0 M** |
| drop_202105 | **+20.9 M** |

Cuando **202103 y 202105** (la pausa de bajas de jul-2021) están **dentro del train**, quitarlos ayuda. En el walk-forward normal no se ve porque esos meses caen en el gap — pero **para el submit de 202108 el train llega hasta 202106 y sí los incluye.**

---

## 3. Recomendación para el submit (202108)

- **Base:** toda la historia. NO ventanas cortas, NO `desde_202003`.
- **Quitar del train:** `202103` y `202105` (versión segura), u opcionalmente también `202005`/`202006` (versión que ganó más).
- **Candidata:** **toda la historia menos {202103, 202105}**.

⚠️ **Pendiente antes de mandar:** esto se midió con la **config liviana de screening**. Hay que **confirmar la candidata con la config de la BO del baseline** para tener los números oficiales.

---

*Archivos fuente en el bucket `.../dmeyf_comp02/meses_todo/`: `todo_resumen_gap1_sin202105.csv`, `todo_resumen_gap1.csv`, `todo_resumen_gap0.csv`, `todo_folds.csv`, `todo_ruido_semillas.csv`, `comp02_meses_todo.log`.*
