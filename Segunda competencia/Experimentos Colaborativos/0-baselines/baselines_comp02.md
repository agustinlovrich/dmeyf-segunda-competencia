# Comp02 — Qué baseline usa cada script

Todos los scripts del ángulo "meses de entrenamiento" comparten el **mismo baseline común de la cátedra** en lo que define el modelo (DQ, FE, target, undersampling, fijos, bordes de BO, ganancia). Lo que cambia entre ellos es **cómo eligen los hiperparámetros** y **cómo validan**. Este doc deja eso en claro.

## Pipeline compartido (idéntico en todos, = diapositiva Baseline)
- **clase_ternaria** por calendario; **target `clase01` = BAJA+1 + BAJA+2**.
- **Data quality:** por `foto_mes`, variable con todo en 0 y sin NA → NA.
- **FE histórico:** lag1, lag2, delta1, delta2 de todas las numéricas (menos nro_cliente/foto_mes/clase) → **762 features**.
- **Undersampling 0.1** (todos los BAJA + 10% de los CONTINUA).
- **Fijos LightGBM:** min_data_in_leaf 0, feature_fraction 0.5, feature_fraction_bynode 0.2, learning_rate 0.005, max_bin 31, objetivo binary, métrica auc.
- **Bordes de la BO:** num_iterations 64-4096, num_leaves 16-2048, min_sum_hessian_in_leaf 1e-6-0.1.
- **Ganancia:** +1.072.500 por BAJA+2 / −27.500 por envío equivocado. **Primigenia 100193.**

---

## Baseline de `run_comp02_walkforward.R` (la corrida pesada, 8 estrategias)

**Config del modelo: BO propia.** Corre una Bayesian Optimization (mlrMBO) **una sola vez** y reusa el resultado para todas las estrategias y folds (`bo_mejor_config.csv`).

| Item | Valor |
|---|---|
| Elección de hiperparámetros | **BO** (bordes de la cátedra), 10 diseño + 20 iter, 1 semilla |
| Validación de la BO | **70/30 sobre los datos YA undersampleados** (train ≤ 202104) → el 30% de validación también está balanceado |
| Config que eligió | **hojas 2048 / árboles 4096 / hess 0.047** (borde extremo) |
| Validación del experimento | **walk-forward**: train ≤ T−2, gap T−1, test en el mes T completo (limpio). Folds 202106/202105/202104 |
| Semillerío | 10 semillas; undersampling **fijo** (primigenia), solo varía la semilla del modelo |
| Reporta | **solo ganancia máxima** (argmax, oráculo) + AUC |

⚠️ **Diferencia real con la cátedra:** la cátedra valida la BO en el **30% LIMPIO** (todos los CONTINUA); acá la validación está **undersampleada**. Validar sobre datos balanceados le miente al AUC y empuja a modelos gigantes → por eso cayó en el borde **2048/4096**, mientras la cátedra (validando limpio) da un config **moderado (449/2637)**.

---

## Baseline de `run_comp02_meses_todo.R` y `run_comp02_meses_signif_run.R` (screening y re-corrida)

**Config del modelo: fija, NO corre BO.** Usa una config liviana pasada por variables de entorno, para rankear rápido muchas estrategias.

| Item | Valor |
|---|---|
| Elección de hiperparámetros | **Config fija** (sin BO): **hojas 256 / árboles 1500 / hess 0.0469** |
| Validación del experimento | **walk-forward** igual que walkforward (gap1 en 202106/202105/202104) **+ gap0** (train ≤ T−1, único fold donde drop_202105 actúa) |
| Semillerío | `meses_todo`: 5 (agus) · `signif_run`: 8-10; undersampling **fijo** (primigenia), solo varía la semilla del modelo |
| Reporta | ganancia **máxima** (argmax) **y** ganancia a **corte fijo** (10.000) + desvío entre semillas |
| `signif_run` agrega | guarda ganancia **por semilla** y **probabilidad por cliente** → habilita Wilcoxon + bootstrap |

**Por qué fija y no BO:** para comparar *diferencias relativas* entre selecciones de meses, la config no necesita ser la óptima — ya se verificó que la liviana da casi la misma ganancia que la pesada (expansiva 202106: 501,3 vs 501,1 M). La BO sirve para el **número reportable final**, no para el ranking.

---

## Comparación en una tabla

| | **Cátedra (ref.)** | **walkforward.R** | **meses_todo / signif_run** |
|---|---|---|---|
| Pipeline (DQ, FE 762, target, fijos, ganancia) | ✅ | ✅ igual | ✅ igual |
| Dataset | comp01 (4 meses) | comp02 (32 meses) | comp02 (32 meses) |
| Config del modelo | **BO** → 449/2637 | **BO** → 2048/4096 | **fija** 256/1500 |
| Validación de la BO | 30% **limpio** | 30% **undersampleado** ⚠️ | — (no hay BO) |
| Validación del experimento | train→test único | walk-forward (gap1) | walk-forward (gap1 + gap0) |
| Undersampling por semilla | **se re-sortea** | fijo | fijo |
| Semillas | 10 | 10 | 5 / 8-10 |

---

## Baseline del SUBMIT: `baseline_comp02_submit.R` (BO estilo cátedra)

Script nuevo, **únicamente el baseline** (toda la historia, sin estrategias ni walk-forward de 24), con la **BO corregida** para el submit de 202108.

**Lo que arregla:** la BO valida en el **30% LIMPIO** (como la cátedra), no sobre datos undersampleados → config **moderado y confiable**, no el borde 2048/4096 de walkforward. Por eso corre en ~8-12 h en vez de 5 días.

**Pasos:**
1. Pipeline baseline (clase_ternaria, DQ, FE 762, undersampling 0.1).
2. **BO estilo cátedra:** partición 70/30 estratificada, undersampling **solo en el 70%**, valida AUC en el **30% limpio**. 12 init + 10 iter = 22 evaluaciones.
3. **Corte sin leak:** entrena el config en ≤202104 y mide en 202106 (etiquetado) → envíos óptimos + ganancia esperada → de ahí el corte del submit.
4. **Producción:** semillerío de 10 **re-sorteando el undersampling por semilla** (como la cátedra), entrena en toda la historia ≤202106, predice 202108.

**Salidas:** `bo_config_submit.csv`, `pred_202108.csv`, `submit_202108.csv`, `resumen_submit.csv` (en `exp_comp02_baseline_submit/` y al bucket `.../dmeyf_comp02/baseline_submit/`).

**Correrlo:**
```bash
NTHREAD=8 DMEYF_CRUDO=~/competencia_02_crudo.csv \
  nohup Rscript ~/baseline_comp02_submit.R > ~/baseline_submit.log 2>&1 & disown
```

> Es el baseline **puro** (toda la historia). El drop de campaña {202103, 202105} — la única señal real para el submit — es una **variante aparte** que no está incluida acá.

| | walkforward.R | **baseline_comp02_submit.R** |
|---|---|---|
| Validación de la BO | 30% **undersampleado** ⚠️ | 30% **limpio** ✅ |
| Config esperado | borde 2048/4096 | moderado (~tipo 449/2637) |
| Undersampling por semilla | fijo | **se re-sortea** (como producción) |
| Qué produce | ranking de 8 estrategias | el **submit de 202108** |
| Tiempo | ~5 días | ~8-12 h |

## Qué es seguro y qué conviene rehacer
- **Las conclusiones del ángulo (H0 no rechazada, campaña para el submit, `desde_202003` pierde) son sólidas** y robustas al config: el walk-forward testea sobre el mes limpio, el config es el mismo para todas las estrategias, y el screening liviano da el mismo ranking que la corrida pesada.
- **Para el número reportable del submit**: no reusar el config extremo de walkforward (2048/4096). Conviene correr la BO **estilo cátedra (validación en el 30% limpio)** para tener un hiperparámetro confiable.
- **Detalle fino (opcional):** ni walkforward ni meses_todo re-sortean el undersampling por semilla, así que el ruido entre semillas sale un poco más chico que el de producción (la cátedra mide ~6,9 M). No cambia conclusiones; si acaso, endurece el empate.
