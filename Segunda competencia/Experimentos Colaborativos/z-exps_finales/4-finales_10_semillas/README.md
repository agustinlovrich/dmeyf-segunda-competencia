# 4-finales_10_semillas

Expansiva, `rotos_todos` y `rotos7` (igual, pero conservando 202102) en dos folds: f1 (test 202106) y f3 (test 202104). Hiperparámetros fijos: 1557 árboles, 632 hojas, `min_sum_hessian_in_leaf` 0.02906785. Primigenia 100193.

## Cómo correrlo

Editar las rutas de los yaml. Desde `scripts/`:

```bash
nohup bash run_10semillas.sh > run_10semillas.log 2>&1 &
```

`run_control202102_f1.sh` y `run_control202102.sh` corren las dos variantes `rotos7`.

## Resultados

*Meseta*: máximo de la curva de ganancia suavizada con media móvil de 2.001 envíos, en millones. Ganancia: +1.072.500 por BAJA+2 y −27.500 por cada otro envío.

| Experimento | Test | Meses de train | Meseta (M) | Ganancia a 10.000 | AUC | Meses sacados |
|---|---|---|---|---|---|---|
| WF10_exp_f3 | 202104 | 26 | 560.4 | 557.7 | 0.93288 | ninguno |
| WF10_rotos7_f3 | 202104 | 19 | 556.63 | 556.6 | 0.93251 | 201904 201905 201910 202002 202006 202009 202010 |
| WF10_rotos_f3 | 202104 | 18 | 551.5 | 554.4 | 0.93024 | 201904 201905 201910 202002 202006 202009 202010 202102 |
| WF10_rotos_f1 | 202106 | 20 | 500.94 | 490.6 | 0.92808 | 201904 201905 201910 202002 202006 202009 202010 202102 |
| WF10_rotos7_f1 | 202106 | 21 | 496.39 | 491.7 | 0.92762 | 201904 201905 201910 202002 202006 202009 202010 |
| WF10_exp_f1 | 202106 | 28 | 489.07 | 480.7 | 0.92821 | ninguno |

Salidas livianas de cada corrida en [resultados/](resultados). Salidas completas en Drive: [Drive (salidas_experimentos_comp02.zip)](https://drive.google.com/file/d/1hbcnlTtN8ucRMwG5f337c5VeC3zlpXoZ/view?usp=sharing)
