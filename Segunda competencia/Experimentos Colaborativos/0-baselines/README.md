# 0 · Baseline común

**Pregunta:** ¿Cuál es el pipeline de referencia?

**Resultado:** Define el pipeline que comparten todos los experimentos y genera el baseline para el submit (202108).

## Documentos

- [baselines_comp02.md](baselines_comp02.md)

## Scripts y cómo correrlos

Requisitos generales en [COMO_REPLICAR](../COMO_REPLICAR.md). El encabezado de cada script se copia tal cual.

### [baseline_comp02_submit.R](baseline_comp02_submit.R)

<details><summary>Encabezado y uso</summary>

```text
# =====================================================================================
#  baseline_comp02_submit.R  —  BASELINE de comp02 para el SUBMIT (202108).
#  SOLO el baseline: toda la historia (expansiva). Sin estrategias ni walk-forward de 24.
#
#  Diferencia clave con walkforward.R: la BO valida en el 30% LIMPIO (como la catedra),
#  no sobre datos undersampleados -> config moderado y confiable (no el borde 2048/4096).
#
#  Pasos:
#    1) pipeline baseline (clase_ternaria, DQ, FE 762, undersampling 0.1)
#    2) BO estilo catedra: particion 70/30 estratificada; undersampling SOLO en el 70%;
#       valida AUC en el 30% LIMPIO (todos los CONTINUA). 12 init + 10 iter = 22 evals.
#    3) estimacion del corte (sin leak): entrena el config en <=202104, predice 202106
#       (limpio, etiquetado) -> envios optimos y ganancia esperada.
#    4) produccion: semillerio de 10 (re-sorteando el undersampling por semilla, como la
#       catedra), entrena en toda la historia <=202106, predice 202108 -> submit.
#
#  Uso:
#    NTHREAD=8 DMEYF_CRUDO=~/competencia_02_crudo.csv \
#    nohup Rscript baseline_comp02_submit.R > baseline_submit.log 2>&1 & disown
#  Requiere: data.table, lightgbm y (BO) DiceKriging + mlrMBO + smoof + lhs + ParamHelpers.
# =====================================================================================
```

</details>

### [baselines_comp02.R](baselines_comp02.R)

<details><summary>Encabezado y uso</summary>

```text
# =====================================================================================
#  baselines_comp02.R  —  Referencia del BASELINE COMUN de comp02 y de las configs que
#  usa cada script del angulo "meses de entrenamiento".
#
#  NO entrena nada: es una referencia sourceable. Define (1) el pipeline del baseline
#  (clase_ternaria, DQ, FE 762, undersampling, ganancia) tal cual lo usan todos los
#  scripts, y (2) las tres CONFIGS de hiperparametros (catedra / walkforward / screening).
#  Doc narrativo: baselines_comp02.md
# =====================================================================================
```

</details>
