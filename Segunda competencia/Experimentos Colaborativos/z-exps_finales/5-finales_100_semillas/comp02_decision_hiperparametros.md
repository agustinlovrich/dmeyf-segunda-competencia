# Comp02 — Decisión de hiperparámetros (BO vs ganancia)

> Documento de decisión para el informe. Registra el hallazgo de la anticorrelación entre el AUC de la Bayesian Optimization y la ganancia, y la decisión de qué hiperparámetros fijar.

---

## 1. Contexto

En la validación walk-forward del ganador (`rotos_todos`, sacar los 8 meses rotos) se necesita un set de hiperparámetros de LightGBM para los finales. El baseline lo obtiene con una **Bayesian Optimization (BO)** que maximiza el **AUC en el fold de validación**.

Configuración de la BO (fiel al baseline): `init = 12`, `iteraciones = 0`, `kmaldicion = 1`. Es decir, **12 configuraciones al azar** del espacio de búsqueda, y se registra el AUC de validación de cada una en `BO_log.txt`. Espacio: `num_iterations` ∈ [64, 4096], `num_leaves` ∈ [16, 2048], `min_sum_hessian_in_leaf` ∈ [1e-6, 0.1]. Resto de hiperparámetros fijos del baseline (lr=0.005, feature_fraction=0.50, feature_fraction_bynode=0.20, max_bin=31, etc.).

---

## 2. Hallazgo: el AUC de la BO está anticorrelacionado con la ganancia

En experimentos previos del proyecto (tarea 04) se midió la relación entre el **objetivo que optimiza la BO (AUC de validación)** y la **ganancia** (la métrica que realmente importa en la competencia). El resultado:

> **La correlación entre el AUC de la BO y la ganancia es ≈ −0,74** (anticorrelación fuerte).

**Implicancia directa:** elegir los hiperparámetros por **máximo AUC** no solo *no* garantiza la mejor ganancia, sino que tiende a ir **en contra**. Un modelo con AUC más alto es, en promedio en este dataset, **peor** en ganancia. Por lo tanto, quedarse ciegamente con el config de mayor AUC de la BO es una decisión cuestionable.

---

## 3. Resultados de la BO (12 evaluaciones, ordenadas por AUC)

| # | num_iterations | num_leaves | min_sum_hessian | AUC (validate) | gap vs máx | tamaño (iter×hojas) |
|---|---|---|---|---|---|---|
| 1 | 3991 | 1866 | 0.04840222 | 0.9550336 | — | enorme |
| 2 | 3805 | 1887 | 0.09843447 | 0.9548780 | 0.00016 | enorme |
| 3 | 2729 | 1495 | 0.09373856 | 0.9536246 | 0.00141 | grande |
| 4 | 2134 | 1917 | 0.04487629 | 0.9528564 | 0.00218 | grande |
| 5 | 3628 | 437 | 0.06668183 | 0.9523414 | 0.00269 | iter alto |
| **6** | **1557** | **632** | **0.02906785** | **0.9504144** | **0.00462** | **moderado** |
| 7 | 2549 | 200 | 0.01371763 | 0.9497092 | 0.00532 | iter alto |
| 8 | 793 | 1904 | 0.02184064 | 0.9473931 | 0.00764 | hojas alto |
| 9 | 1890 | 76 | 0.05328805 | 0.9464047 | 0.00863 | chico |
| 10 | 612 | 1155 | 0.03678721 | 0.9452804 | 0.00977 | chico |
| 11 | 474 | 624 | 0.02778472 | 0.9422366 | 0.01280 | chico |
| 12 | 284 | 1240 | 0.04020589 | 0.9410704 | 0.01407 | chico |

Todos los AUC están en el rango 0,941–0,955: **la diferencia entre el mejor y el peor es ~0,014** (segundo-tercer decimal). Entre el máximo (#1) y varios configs mucho más chicos, la diferencia es del **tercer-cuarto decimal**.

---

## 4. Decisión tomada

**Se eligió el config 6: `num_iterations = 1557`, `num_leaves = 632`, `min_sum_hessian_in_leaf = 0.02906785`** (AUC de validación 0,9504).

**Fundamentos:**

1. **Anticorrelación AUC↔ganancia (r≈−0,74):** como el máximo AUC tiende a dar *peor* ganancia, no tiene sentido pagar el costo del config #1 (3991 iteraciones, 1866 hojas) para quedarse con el AUC más alto. Lo más probable es que un modelo más modesto dé **igual o mejor ganancia**.

2. **Diferencia de AUC despreciable:** el config 6 está a **0,0046 del máximo** (0,9504 vs 0,9550), diferencia de tercer-cuarto decimal. En términos de poder predictivo es prácticamente lo mismo.

3. **Tamaño y tiempo de cómputo:** 1557 iteraciones y 632 hojas vs 3991 y 1866 del máximo → entrena en **~40% del tiempo**, con menos riesgo de sobreajuste. Con VMs limitadas y semilleríos de hasta 100 modelos, esto es decisivo.

4. **Régimen ya probado:** las 1557 iteraciones son casi idénticas a las **1500** que usó el screening ganador (que dio los +12,9 M de ventaja), un régimen conocido y estable.

**Criterio general (para documentar):** ante diferencias de AUC del tercer-cuarto decimal, se prioriza el set **más chico** (menos iteraciones y hojas) que siga siendo competitivo en AUC, por tiempos de cómputo y porque el AUC no es el objetivo real (la ganancia sí, y va anticorrelada).

---

## 5. Implementación

- Los HP del config 6 se **fijan en el bloque `lgbm.fijos`** de los 8 `.yaml` de la validación WF (10 y 100 semillas).
- Los 8 scripts usan esos fijos directo (`config$lgbm$fijos`), **sin correr BO ni leer `resumen.csv`** — patrón `BF_fijo`.
- Los dos experimentos (10 y 100 semillas) usan **exactamente los mismos HP** → los walk-forward son comparables entre sí.
- La BO se corrió **una sola vez** solo para obtener el `BO_log.txt` del cual se eligió el config; después no interviene en los finales.

---

## 6. Limitación declarada

En un contexto con más tiempo de cómputo y de reporte se explorarían otros bordes del espacio de la BO (más iteraciones bayesianas reales, no solo 12 al azar; y/o optimizar directamente sobre una proxy de ganancia en vez de AUC). Dadas las restricciones de las VMs y los plazos, se documenta esta limitación y se adopta la decisión pragmática del config 6, respaldada por la anticorrelación AUC↔ganancia medida en el proyecto.
