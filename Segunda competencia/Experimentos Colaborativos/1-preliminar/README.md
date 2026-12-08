# 1 · Preliminar: walk-forward

**Pregunta:** ¿Cuánta historia conviene?

**Resultado:** Con 8 estrategias, la expansiva (toda la historia) quedó primera.

## Documentos

- [experimento_meses_entrenamiento_autocontenido.md](experimento_meses_entrenamiento_autocontenido.md)
- [informe_comp02_meses_entrenamiento.md](informe_comp02_meses_entrenamiento.md)

## Scripts y cómo correrlos

Requisitos generales en [COMO_REPLICAR](../COMO_REPLICAR.md). El encabezado de cada script se copia tal cual.

### [run_comp02_walkforward.R](run_comp02_walkforward.R)

<details><summary>Encabezado y uso</summary>

```text
# =====================================================================================
#  run_comp02_walkforward.R  —  Competencia 02. Angulo "MESES DE ENTRENAMIENTO".
#  Baseline comun (PDF) + validacion WALK-FORWARD (sin bot: se compara contra si mismo).
#
#  BASELINE (fijo para todos):
#    - DQ generalizada: por foto_mes, variable con TODO en 0 y SIN NA -> NA.
#    - FE: lags y delta-lags de orden 1 y 2 sobre el CRUDO (sin ranking), via shift por cliente.
#    - Features = todas menos clase_ternaria/clase01 (incluye numero_de_cliente y foto_mes) -> ~762.
#    - undersampling 0.1 (se quedan TODOS los BAJA; 10% de los CONTINUA).
#    - Fijos LGBM: min_data_in_leaf 0, feature_fraction 0.5, feature_fraction_bynode 0.2, lr 0.005, metric auc.
#    - BO (rangos: iter 64-4096, hojas 16-2048, hess 1e-6..0.1), 1 semilla, split 70/30. CORRE UNA VEZ (BO fija).
#    - Semillerio final: 10 semillas. Ganancia BAJA+2 +1.072.500 / otro -27.500.
#
#  WALK-FORWARD (segun la lamina):
#    - Para cada mes de test T: train termina en T-2, gap en T-1, test en T. 202108 = futuro real (no se usa).
#    - Folds por defecto: 202106, 202105, 202104.
#    - La ESTRATEGIA define que meses (<= T-2) entran al train (expansiva / ventana N / sin shocks).
#    - Por estrategia x fold se reporta: AUC, ganancia maxima, cantidad de envios (k del maximo).
#      Se agregan media y desvio entre folds -> comparacion robusta sin leaderboard.
#
#  Uso:  NTHREAD=8 DMEYF_CRUDO=~/competencia_02_crudo.csv ESTRATEGIA=expansiva \
#        Rscript run_comp02_walkforward.R > comp02_expansiva.log 2>&1
#  Requiere: data.table, lightgbm y (para la BO) DiceKriging + mlrMBO + smoof + lhs + ParamHelpers.
# =====================================================================================
```

</details>

## Salidas livianas incluidas

- [resultados/dmeyf_comp02_wf_bo_mejor_config.csv](resultados/dmeyf_comp02_wf_bo_mejor_config.csv)
- [resultados/dmeyf_comp02_wf_comp02_wf.log](resultados/dmeyf_comp02_wf_comp02_wf.log)
- [resultados/dmeyf_comp02_wf_wf_folds.csv](resultados/dmeyf_comp02_wf_wf_folds.csv)
- [resultados/dmeyf_comp02_wf_wf_resumen.csv](resultados/dmeyf_comp02_wf_wf_resumen.csv)

Las salidas completas (predicciones, probabilidades, cachés) están en Drive: [Drive (salidas_experimentos_comp02.zip)](https://drive.google.com/file/d/1hbcnlTtN8ucRMwG5f337c5VeC3zlpXoZ/view?usp=sharing)
