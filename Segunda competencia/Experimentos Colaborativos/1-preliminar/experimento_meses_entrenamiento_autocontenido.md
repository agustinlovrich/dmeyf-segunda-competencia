# Experimento: Meses de entrenamiento — Competencia 02 (DMEyF 2026)

## 1. La pregunta

El ángulo asignado es **"meses de entrenamiento"**: ¿qué meses conviene meter en el train para predecir mejor las bajas (BAJA+2)? El **único lever** que tocamos es **qué meses entran al entrenamiento** — todo lo demás (features, hiperparámetros, undersampling, semillas) se mantiene fijo para que la comparación sea limpia.

Se responden tres sub-preguntas (las de la consigna):
1. **Historia completa vs. ventanas recientes** — ¿uso todo o solo lo último?
2. **Meses que perjudican** — ¿hay meses que ensucian la predicción?
3. **Selección por estacionalidad** — ¿ayuda entrenar con la misma época del año?

---

## 2. El dataset

- `competencia_02_crudo.csv`: **4.707.495 filas**, 154 columnas, **32 meses (201901 → 202108)**.
- La clase (`clase_ternaria`: BAJA+1 / BAJA+2 / CONTINUA) se genera por clave calendario (mirando si el cliente sigue 1 y 2 meses después).
- **Ganancia:** +1.072.500 por cada BAJA+2 capturada, −27.500 por cada envío que no lo era.
- **No hay bot/leaderboard** → la validación es **walk-forward** (comparar estrategias entre sí).

### Meses "rotos" (data quality)
Chequeando el crudo, hay meses con variables "rotas" (todo en 0 o todo NULL). La DQ del baseline las pasa a NA automáticamente.

| Mes | Vars rotas | Contexto |
|---|---|---|
| **202006** | **47** | COVID (el peor) |
| 201910 | 14 | Elección general |
| 201905 | 9 | — |
| 202002 / 202009 / 202010 / 202102 | 6 c/u | 202009/202010 = crisis cambiaria |
| 201904 | 4 | — |
| **202105, 202106, 202104** | 0–1 | **Los 3 folds de test son meses limpios** |

Dato importante: **los shocks económicos no siempre son meses rotos.** La devaluación post-PASO (201908) fue el mayor shock cambiario del período (dólar +~30-38% en un día) pero tiene **0 variables rotas** — datos limpios, realidad distorsionada.

---

## 3. El baseline común (fijo para todas las estrategias)

- **Data quality:** por mes, variable con todo en 0 y sin NA → NA.
- **Feature engineering:** lags y delta-lags de orden 1 y 2 sobre todas las variables (shift por cliente). → **762 features**.
- **Undersampling 0.1:** se quedan todos los BAJA, 10% de los CONTINUA.
- **Hiperparámetros fijos:** min_data_in_leaf 0, feature_fraction 0.5, feature_fraction_bynode 0.2, learning_rate 0.005, metric AUC.
- **BO (optimización bayesiana):** rangos num_iterations 64-4096, num_leaves 16-2048, min_sum_hessian 1e-6..0.1. Se corre **una sola vez** y se reutiliza.
- **Semillerío final:** 10 semillas (primigenia 100193). Se reporta **AUC + ganancia máxima + cantidad de envíos**.

---

## 4. Validación walk-forward

Para cada mes de test **T**: el train termina en **T−2**, se deja un **gap** en T−1, y se testea en T. La ventana se corre un mes por fold.

| Fold | Test (T) | Gap (T−1) | Train hasta (T−2) |
|---|---|---|---|
| 1 | 202106 | 202105 | 202104 |
| 2 | 202105 | 202104 | 202103 |
| 3 | 202104 | 202103 | 202102 |

- **202108** es el *futuro real* (lo que se predice de verdad) → nunca se usa en los folds.
- Los últimos 2 meses (202107, 202108) no tienen clase (necesitan mirar 2 meses adelante).
- Cada estrategia se evalúa sobre los **3 folds**; se compara por **media y desvío** de la ganancia.

**Qué meses entra cada estrategia, en los 3 folds:**

![Meses que toma cada experimento en los 3 folds del walk-forward](figuras_md/experimento_meses_entrenamiento_autocontenido_01.png)

---

## 5. Los 26 experimentos (4 "perillas")

| # | Perilla | Qué hace | Estrategias |
|---|---|---|---|
| **1** | **Cuántos** | Varía el largo de la ventana (de 3 meses a toda la historia) | expansiva, v3, v6, v9, v12, v15, v18, v21, v24 |
| **2** | **Cuáles sacar** | Quita meses puntuales o bloques (quiebres económicos o datos rotos) | sincovid, sin2019, sinambos, drop_202006, drop_201910, drop_201908, drop_202009, drop_202010, sin_rotos, sin_shocks_arg |
| **3** | **Estacionalidad** | Elige meses por su posición en el calendario | estacional, mismo_trim, reciente_estacional |
| **4** | **Geometría** | Cambia cómo se distribuyen los meses (rango vs. volumen) | salteados, salteados24, termina_T3, termina_T4 |

### Diccionario de estrategias

| Estrategia | Qué meses entrena | Qué testea |
|---|---|---|
| `expansiva` | Toda la historia disponible | Baseline: usar todo |
| `v3` … `v24` | Últimos N meses (de 3 en 3) | Curva "cuánto pasado sirve" |
| `sincovid` | Todo menos COVID (202003–202006) | ¿COVID perjudica? |
| `sin2019` | Todo menos quiebre electoral (201908–202001) | ¿El shock 2019 perjudica? |
| `sinambos` | Todo menos COVID + 2019 | ¿Los dos juntos? |
| `drop_202006` | Todo menos el peor mes roto (COVID) | ¿Es solo ese mes? |
| `drop_201910` | Todo menos la elección (14 rotas) | Mes de elección puntual |
| `drop_201908` | Todo menos la devaluación post-PASO | Shock económico ≠ dato roto |
| `drop_202009` / `drop_202010` | Todo menos refuerzo cepo / pico brecha | Crisis cambiaria 2020 |
| `sin_rotos` | Todo menos meses con ≥6 vars rotas | Efecto "calidad de datos" |
| `sin_shocks_arg` | Todo menos todos los shocks macro | Efecto "quiebre estructural" total |
| `estacional` | Solo el mismo mes calendario que el test | ¿Alcanza la estacionalidad pura? |
| `mismo_trim` | Solo el mismo trimestre que el test | Estacionalidad con más volumen |
| `reciente_estacional` | Últimos 12 meses + mismos-mes de años previos | Recencia + ancla estacional |
| `salteados` | Meses alternos sobre toda la historia | ¿Rango o volumen? |
| `salteados24` | Meses alternos dentro de los últimos 24 | ¿Rango o volumen (tramo corto)? |
| `termina_T3` / `termina_T4` | Como expansiva pero cortando en T−3 / T−4 | ¿Cuánto pesa el mes más reciente? |

**Resumen visual de las 4 perillas:**

![Los 26 experimentos agrupados en 4 perillas](figuras_md/experimento_meses_entrenamiento_autocontenido_02.png)

---

## 6. Metodología en dos etapas

La BO del baseline dio una config muy pesada (2048 hojas / 4096 árboles → ~7 h por fold). Correr las 26 estrategias con eso sería inviable. Por eso se hace en dos etapas:

1. **Screening** (config fija liviana 256/1500, igual para todas): rankea las 26 estrategias rápido. **No es el número oficial**, sirve para elegir candidatas.
2. **Baseline** (reusa la config de la BO común, 2048/4096): se corre solo sobre las **ganadoras** del screening → números reportables según la consigna.

> Importante: ninguno de los dos corre una BO nueva. La BO se hace una sola vez; el screening usa un número fijo chico, el baseline reusa la BO común. Usar config fija (no una BO por estrategia) es a propósito: así lo único que cambia entre estrategias es *qué meses entran*, y cualquier diferencia de ganancia se atribuye limpiamente al lever.

### Métricas reportadas
Por estrategia × fold: **AUC**, **ganancia máxima** (en el corte óptimo, oráculo) y **ganancia a corte fijo** (lo que se mandaría de verdad en 202108), más **cantidad de envíos**. Se agregan media y desvío entre folds.

---

## 7. Scripts

| Script | Config | Para qué |
|---|---|---|
| `run_comp02_walkforward.R` | BO común (la corre y la guarda) + 8 estrategias base | Baseline oficial + genera `bo_mejor_config.csv` |
| `run_comp02_barrido_screening.R` | Fija liviana 256/1500 | Rankear las 26 (no oficial) |
| `run_comp02_barrido_baseline.R` | BO común reutilizada | Confirmar ganadoras (oficial) |

Todos comparten DQ, FE, undersampling, semillas y walk-forward idénticos.

---

## 8. Hallazgos preliminares (corrida pesada, parcial)

- **AUC ~0.93** en walk-forward (el modelo generaliza bien, no overfit catastrófico).
- La **varianza entre folds** (por cuántos BAJA+2 tiene cada mes de test) es **mucho mayor** que la varianza entre estrategias → hay que comparar **fold por fold**, no promedios crudos.
- **expansiva ≈ v24** (diferencia dentro del ruido): pasar de 24 meses a toda la historia casi no mueve la aguja.
- **v12 ya empieza a doler** (−25 a −40M en un fold): 12 meses es demasiado corto.
- Falta ver las estrategias de exclusión (sincovid, sin_shocks_arg, drop_202006) y estacionalidad.
