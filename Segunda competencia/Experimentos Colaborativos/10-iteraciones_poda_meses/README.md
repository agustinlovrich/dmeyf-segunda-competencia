# 10 · Poda secuencial

**Pregunta:** ¿Cuántos meses conviene sacar?

**Resultado:** Con una regla fijada antes de correr, solo se mantuvo sacar 202105.

## Scripts y cómo correrlos

Requisitos generales en [COMO_REPLICAR](../COMO_REPLICAR.md). El encabezado de cada script se copia tal cual.

### [decidir_iteracion.py](decidir_iteracion.py)

<details><summary>Encabezado y uso</summary>

```text
# =====================================================================================
#  decidir_iteracion.py  --  aplica MECANICAMENTE la regla de 9-conclusiones_resultados/regla.md
#  a resultados/iterNNN/poda_folds.csv y escribe resultados/iterNNN/veredicto.txt.
#    mantenido  <=>  (gap0: dif_meseta_M >= 5 y t_par >= 2)
#                 y (ningun fold gap1 AFECTADO con dif_meseta_M <= -5 y t_par <= -2)
#  "Afectado" = el fold donde el conjunto de meses de train de la candidata difiere del vigente.
#  Uso: python decidir_iteracion.py 002   -> imprime "mantenido|descartado" y el nuevo vigente (DROP)
# =====================================================================================
```

</details>

### [encadenar_10sem.py](encadenar_10sem.py)

<details><summary>Encabezado y uso</summary>

```text
# =====================================================================================
#  encadenar_10sem.py -- pedido del usuario (2026-11-16 11:55): comparar con 10 semillas, en el
#  fold gap0 (test 202106, train <= 202105), sacar TODO 2021 (iter 008) contra sacar 202103-202105
#  (iter 009), ambas contra el vigente (sin 202105) y entre si con Wilcoxon pareado por semilla.
#  ESPERA a que la iteracion 7 termine sola (no se corta nada) y lanza 008 y 009 con
#  run_comp02_poda_meses_v2.R; al final corre run_comp02_wilcoxon_pares.R.
# =====================================================================================
```

</details>

### [encadenar_confirmacion_bo.py](encadenar_confirmacion_bo.py)

<details><summary>Encabezado y uso</summary>

```text
# =====================================================================================
#  encadenar_confirmacion_bo.py  --  espera el fin de la poda secuencial (vigente_final.txt) y
#  corre la CONFIRMACION con la config pedida por el usuario (num_leaves 16, num_iterations 15,
#  min_sum_hessian 50, learning_rate 0.81; regla.md 2026-11-15 17:40), 10 primos desde 100193,
#  4 folds + prediccion de 202108, siempre contra el baseline expansiva:
#    iter 005  : vigente final (lo mejor de las iteraciones)        vs expansiva
#    iter 005b : sacar {202103, 202105} (pedido del usuario, 00:05)  vs expansiva
# =====================================================================================
```

</details>

### [encadenar_extension.py](encadenar_extension.py)

<details><summary>Encabezado y uso</summary>

```text
# =====================================================================================
#  encadenar_extension.py  --  extension pedida por el usuario (2026-11-15 22:40): una vez
#  terminada la confirmacion (iter 005), probar con la misma modalidad sacar TODO desde
#  202103 en adelante (iter 006: 202103-202106, 4 meses); la variante desde 202102 se descarto por pedido del usuario,
#  contra el vigente final. Config liviana 256/1500, 3 semillas, 4 folds + futuro.
# =====================================================================================
```

</details>

### [encadenar_iteraciones.py](encadenar_iteraciones.py)

<details><summary>Encabezado y uso</summary>

```text
# =====================================================================================
#  encadenar_iteraciones.py  --  corre la poda secuencial sin pausas: espera la iteracion 2,
#  aplica la regla (decidir_iteracion.py), fija el vigente y lanza la 3 y la 4 segun regla.md:
#    iter 3: sustitucion del slot 2 -> candidata {202105, 202103} contra el vigente
#    iter 4: top-3 por Shapley     -> candidata vigente + 202011
#  Cada iteracion = run_comp02_poda_meses.R con 3 semillas, 4 folds + futuro.
# =====================================================================================
```

</details>

### [bench_threads.R](resultados/bench_threads.R)

### [lanzar_iter002.sh](resultados/lanzar_iter002.sh)

### [par7.R](resultados/par7.R)

### [run_comp02_materializar_fe.py](run_comp02_materializar_fe.py)

<details><summary>Encabezado y uso</summary>

```text
# =====================================================================================
#  run_comp02_materializar_fe.py  --  Comp02, angulo "MESES DE ENTRENAMIENTO".
#  Materializa UNA SOLA VEZ el pipeline fijo del baseline (clase_ternaria por calendario,
#  DQ por mes, FE lags/deltas 1 y 2 -> 762 features, undersampling 0.1 fijo) con DuckDB,
#  fuera de memoria. Es el MISMO bloque "1) LECTURA + clase_ternaria + DQ + FE" de los
#  scripts R previos (run_comp02_*.R), reescrito en SQL porque esta maquina tiene 7 GB de
#  RAM (los scripts R necesitan ~28 GB: la VM ya no esta disponible).
#
#  NO cambia nada del baseline:
#    - clase_ternaria: BAJA+1 (no esta M+1), BAJA+2 (esta M+1, no M+2), CONTINUA; NA en los 2 ultimos meses.
#    - clase01 = BAJA+1 + BAJA+2.
#    - DQ: por foto_mes, variable con TODO 0 y SIN NA -> NA (antes de los lags).
#    - FE: lag1/lag2 por cliente (shift de fila, ordenado por foto_mes) y delta = v - lag,
#          calculados sobre la historia COMPLETA (antes de sacar meses).
#    - Undersampling 0.1: todos los BAJA + 10% de CONTINUA, fijo (hash desde la primigenia 100193).
#
#  Salidas (DATA_DIR):
#    fe_block_k.parquet        bloques de features (todos los meses, todas las filas)
#    pool_train.csv            filas undersampleadas de los meses etiquetados (762 campos + clase01)
#    pool_meta.csv             numero_de_cliente, foto_mes, clase_ternaria (mismo orden que pool_train)
#    test_<mes>.csv/_meta.csv  todas las filas del mes (features en el mismo orden) para predecir
#  Uso:  python -I run_comp02_materializar_fe.py
# =====================================================================================
```

</details>

### [run_comp02_poda_meses.R](run_comp02_poda_meses.R)

<details><summary>Encabezado y uso</summary>

```text
# =====================================================================================
#  run_comp02_poda_meses.R  --  Comp02, angulo "MESES DE ENTRENAMIENTO" (iteraciones de poda).
#  UNA iteracion = UNA estrategia (toda la historia menos los meses de DROP) comparada contra
#  el modelo VIGENTE (DROP_VIGENTE) en walk-forward, con el MISMO pipeline/baseline que
#  run_comp02_meses_todo.R / run_comp02_curva_dano.R:
#    clase01 = BAJA+1 + BAJA+2 | DQ | FE 762 | undersampling 0.1 fijo | fijos LightGBM |
#    config liviana 256/1500 (screening) o config BO (NUM_LEAVES/NUM_ITER/HESS) | semillerio
#    de primos desde la primigenia 100193 | folds gap1 202106/202105/202104 + gap0 202106.
#  La UNICA perilla es que meses entran al train.
#
#  Diferencia operativa con los scripts previos (la VM de 28 GB ya no esta; aca hay 7 GB):
#    el bloque "lectura + clase_ternaria + DQ + FE" esta MATERIALIZADO por
#    run_comp02_materializar_fe.py (DuckDB, fuera de memoria). Este script lee el pool
#    undersampleado como lgb.Dataset desde archivo (binned, ~0.4 GB) y lo recorta por meses con
#    lgb.slice.Dataset; el test se predice por bloques de filas. Nada del baseline cambia.
#
#  Metricas (test = mes T completo, clase positiva BAJA+2):
#    auc | gan_max + envios (argmax) | gan_fijo (corte 10.000) | gan_vent (media 9.000-14.000)
#    gan_meseta + envios_meseta: maximo de la curva de ganancia suavizada (media movil centrada
#    de 2.001 envios, criterio de la catedra) -> es la "ganancia_meseta" de resultados.csv.
#  Cache: las predicciones de cada (fold, conjunto de meses) se guardan en CACHE_DIR y se reusan
#  entre iteraciones (expansiva se entrena una sola vez; drop_202105 en gap1 = expansiva).
#
#  Uso:  ITER=001 ESTRATEGIA=drop_202105 DROP=202105 DROP_VIGENTE="" NSEEDS=5 \
#        Rscript run_comp02_poda_meses.R > resultados/iter001.log 2>&1
#        FUTURE=1 ademas entrena en toda la historia etiquetada (<=202106) menos DROP y predice 202108.
# =====================================================================================
```

</details>

### [run_comp02_poda_meses_v2.R](run_comp02_poda_meses_v2.R)

<details><summary>Encabezado y uso</summary>

```text
# =====================================================================================
#  run_comp02_poda_meses_v2.R (= poda_meses + tolera correr sin folds, solo futuro)  --  Comp02, angulo "MESES DE ENTRENAMIENTO" (iteraciones de poda).
#  UNA iteracion = UNA estrategia (toda la historia menos los meses de DROP) comparada contra
#  el modelo VIGENTE (DROP_VIGENTE) en walk-forward, con el MISMO pipeline/baseline que
#  run_comp02_meses_todo.R / run_comp02_curva_dano.R:
#    clase01 = BAJA+1 + BAJA+2 | DQ | FE 762 | undersampling 0.1 fijo | fijos LightGBM |
#    config liviana 256/1500 (screening) o config BO (NUM_LEAVES/NUM_ITER/HESS) | semillerio
#    de primos desde la primigenia 100193 | folds gap1 202106/202105/202104 + gap0 202106.
#  La UNICA perilla es que meses entran al train.
#
#  Diferencia operativa con los scripts previos (la VM de 28 GB ya no esta; aca hay 7 GB):
#    el bloque "lectura + clase_ternaria + DQ + FE" esta MATERIALIZADO por
#    run_comp02_materializar_fe.py (DuckDB, fuera de memoria). Este script lee el pool
#    undersampleado como lgb.Dataset desde archivo (binned, ~0.4 GB) y lo recorta por meses con
#    lgb.slice.Dataset; el test se predice por bloques de filas. Nada del baseline cambia.
#
#  Metricas (test = mes T completo, clase positiva BAJA+2):
#    auc | gan_max + envios (argmax) | gan_fijo (corte 10.000) | gan_vent (media 9.000-14.000)
#    gan_meseta + envios_meseta: maximo de la curva de ganancia suavizada (media movil centrada
#    de 2.001 envios, criterio de la catedra) -> es la "ganancia_meseta" de resultados.csv.
#  Cache: las predicciones de cada (fold, conjunto de meses) se guardan en CACHE_DIR y se reusan
#  entre iteraciones (expansiva se entrena una sola vez; drop_202105 en gap1 = expansiva).
#
#  Uso:  ITER=001 ESTRATEGIA=drop_202105 DROP=202105 DROP_VIGENTE="" NSEEDS=5 \
#        Rscript run_comp02_poda_meses.R > resultados/iter001.log 2>&1
#        FUTURE=1 ademas entrena en toda la historia etiquetada (<=202106) menos DROP y predice 202108.
# =====================================================================================
```

</details>

### [run_comp02_poda_signif_test.R](run_comp02_poda_signif_test.R)

<details><summary>Encabezado y uso</summary>

```text
# =====================================================================================
#  run_comp02_poda_signif_test.R  --  Tests fehacientes para las iteraciones de poda, calcados
#  de 4-meses_todo_segunda_vuelta_estadisticos/run_comp02_meses_signif_test.R:
#    (A) WILCOXON signed-rank pareado por semilla (candidata vs vigente), por escenario.
#        OJO: con 3 semillas el p minimo es 0,25 (sin potencia); con 10 (iter 5/5b/5c) si discrimina.
#    (B) BOOTSTRAP pareado sobre clientes del fold (B remuestreos, mismos clientes para ambas)
#        -> IC 95% de la diferencia de ganancia a corte fijo 10.000 y de la ganancia meseta.
#  No entrena: lee resultados/iterNNN/poda_folds.csv + poda_parametros.csv y las predicciones por
#  semilla del cache (resultados/cache/<T>_<config>_hasta<mes>_sin_<meses>_n<k>.csv).
#  Uso:  ITERS=001,002,003 BOOT_B=2000 Rscript run_comp02_poda_signif_test.R
#  Salida: resultados/signif/test_wilcoxon.csv, test_bootstrap.csv
# =====================================================================================
```

</details>

### [run_comp02_wilcoxon_pares.R](run_comp02_wilcoxon_pares.R)

<details><summary>Encabezado y uso</summary>

```text
# =====================================================================================
#  run_comp02_wilcoxon_pares.R -- Wilcoxon signed-rank pareado por semilla (10 semillas) y
#  bootstrap pareado sobre clientes en el fold gap0 (test 202106) entre tres conjuntos de train:
#    A = vigente: toda la historia menos 202105 (train <= 202104)
#    B = sin todo 2021 (train <= 202012)
#    C = sin 202103-202105 (train <= 202102)
#  Comparaciones: B vs A, C vs A y B vs C. Metricas: ganancia a corte 10.000 y ganancia meseta.
# =====================================================================================
```

</details>

## Salidas livianas incluidas

- [resultados/encadenar.log](resultados/encadenar.log)
- [resultados/iter001/poda_folds.csv](resultados/iter001/poda_folds.csv)
- [resultados/iter001/poda_parametros.csv](resultados/iter001/poda_parametros.csv)
- [resultados/iter001/poda_resumen.csv](resultados/iter001/poda_resumen.csv)
- [resultados/iter001/veredicto.txt](resultados/iter001/veredicto.txt)
- [resultados/iter001.log](resultados/iter001.log)
- [resultados/iter002/poda_folds.csv](resultados/iter002/poda_folds.csv)
- [resultados/iter002/poda_parametros.csv](resultados/iter002/poda_parametros.csv)
- [resultados/iter002/poda_resumen.csv](resultados/iter002/poda_resumen.csv)
- [resultados/iter002/veredicto.txt](resultados/iter002/veredicto.txt)
- [resultados/iter002.log](resultados/iter002.log)
- [resultados/iter003/poda_folds.csv](resultados/iter003/poda_folds.csv)
- [resultados/iter003/poda_parametros.csv](resultados/iter003/poda_parametros.csv)
- [resultados/iter003/poda_resumen.csv](resultados/iter003/poda_resumen.csv)
- [resultados/iter003/veredicto.txt](resultados/iter003/veredicto.txt)
- [resultados/iter003.log](resultados/iter003.log)
- [resultados/iter004/poda_folds.csv](resultados/iter004/poda_folds.csv)
- [resultados/iter004/poda_parametros.csv](resultados/iter004/poda_parametros.csv)
- [resultados/iter004/poda_resumen.csv](resultados/iter004/poda_resumen.csv)
- [resultados/iter004/veredicto.txt](resultados/iter004/veredicto.txt)
- [resultados/iter004.log](resultados/iter004.log)
- [resultados/iter005/poda_folds.csv](resultados/iter005/poda_folds.csv)
- [resultados/iter005/poda_parametros.csv](resultados/iter005/poda_parametros.csv)
- [resultados/iter005/poda_resumen.csv](resultados/iter005/poda_resumen.csv)
- [resultados/iter005/veredicto.txt](resultados/iter005/veredicto.txt)
- [resultados/iter005.log](resultados/iter005.log)
- [resultados/iter005b/poda_folds.csv](resultados/iter005b/poda_folds.csv)
- [resultados/iter005b/poda_parametros.csv](resultados/iter005b/poda_parametros.csv)
- [resultados/iter005b/poda_resumen.csv](resultados/iter005b/poda_resumen.csv)
- [resultados/iter005b/veredicto.txt](resultados/iter005b/veredicto.txt)
- [resultados/iter005b.log](resultados/iter005b.log)
- [resultados/iter005c/poda_folds.csv](resultados/iter005c/poda_folds.csv)
- [resultados/iter005c/poda_parametros.csv](resultados/iter005c/poda_parametros.csv)
- [resultados/iter005c/poda_resumen.csv](resultados/iter005c/poda_resumen.csv)
- [resultados/iter005c/veredicto.txt](resultados/iter005c/veredicto.txt)
- [resultados/iter005c.log](resultados/iter005c.log)
- [resultados/iter006/poda_folds.csv](resultados/iter006/poda_folds.csv)
- [resultados/iter006/poda_parametros.csv](resultados/iter006/poda_parametros.csv)
- [resultados/iter006/poda_resumen.csv](resultados/iter006/poda_resumen.csv)
- [resultados/iter006/veredicto.txt](resultados/iter006/veredicto.txt)
- … y 28 archivos más en las subcarpetas.

Las salidas completas (predicciones, probabilidades, cachés) están en Drive: [Drive (salidas_experimentos_comp02.zip)](https://drive.google.com/file/d/1hbcnlTtN8ucRMwG5f337c5VeC3zlpXoZ/view?usp=sharing)
