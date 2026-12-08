# 4 · Tests estadísticos

**Pregunta:** ¿Las diferencias son reales?

**Resultado:** Wilcoxon pareado y bootstrap: sin ganadores con gap; sin gap, sacar 202105 gana.

## Documentos

- [doc_signif_meses.md](doc_signif_meses.md)
- [informe_final_signif_pool.md](resultados_pool/informe_final_signif_pool.md)

## Scripts y cómo correrlos

Requisitos generales en [COMO_REPLICAR](../COMO_REPLICAR.md). El encabezado de cada script se copia tal cual.

### [run_comp02_meses_signif_pool.R](resultados_pool/run_comp02_meses_signif_pool.R)

<details><summary>Encabezado y uso</summary>

```text
# =====================================================================================
#  run_comp02_meses_signif_pool.R  —  Tests fehacientes POOLEANDO varias corridas.
#  Junta las salidas de run_comp02_meses_signif_run.R de 2+ personas (semillas distintas)
#  y corre:
#    (A) WILCOXON signed-rank pareado, cada estrategia vs expansiva, sobre los pares de
#        TODAS las fuentes juntas (8 de agus + 8 de nico = 16 pares). Pareo por
#        (fuente, seed_idx) -> nunca cruza semillas de personas distintas. BH multiple.
#    (B) BOOTSTRAP pareado sobre clientes. Para cada fold promedia la probabilidad por
#        cliente entre fuentes (ensemble de 16 semillas) y remuestrea clientes.
#  Metrica: ganancia a corte fijo (honesta). No entrena nada.
#
#  Uso:
#    Rscript run_comp02_meses_signif_pool.R agus=/ruta/agus nico=/ruta/nico
#  (cada carpeta tiene signif_semillas.csv + probs_<T>_<tipo>.csv + signif_meta.csv)
#  Salida (en SIGNIF_OUT, default = cwd): test_wilcoxon_pool.csv, test_bootstrap_pool.csv
# =====================================================================================
```

</details>

### [run_comp02_meses_signif_run.R](run_comp02_meses_signif_run.R)

<details><summary>Encabezado y uso</summary>

```text
# =====================================================================================
#  run_comp02_meses_signif_run.R  —  Comp02, angulo "MESES DE ENTRENAMIENTO".
#  RE-CORRIDA para tests estadisticos fehacientes (Wilcoxon / bootstrap).
#
#  Es run_comp02_meses_todo.R con el MISMO pipeline y baseline (clase_ternaria, DQ, FE 762,
#  undersampling 0.1, fijos, config), pero cambia SOLO lo que se guarda:
#    - ganancia POR SEMILLA  -> signif_semillas.csv   (para Wilcoxon signed-rank pareado)
#    - probabilidad POR CLIENTE del fold de test -> probs_<T>_<tipo>.csv (para bootstrap pareado)
#  No cambia ninguna decision de modelado; solo persiste lo que antes se descartaba.
#
#  Por defecto corre TODAS las estrategias (24), config liviana (256/1500). Override con
#  ESTRATEGIAS=... o GRUPOS=...  (expansiva se agrega siempre, es la referencia).
#
#  Uso (todas, config liviana):
#     NTHREAD=8 DMEYF_CRUDO=~/competencia_02_crudo.csv NSEEDS=8 \
#     nohup Rscript run_comp02_meses_signif_run.R > comp02_meses_signif.log 2>&1 & disown
#  Despues: run_comp02_meses_signif_test.R  (corre Wilcoxon + bootstrap sobre estos CSV).
#  Tiempo (las 24, liviana): ~86 entrenamientos distintos x NSEEDS. NSEEDS=8 ~ 37-42h.
#  OJO MEMORIA ~28GB. NSEEDS>=8 para que el Wilcoxon tenga sentido (con 5 el min p es 0.0625).
# =====================================================================================
```

</details>

### [run_comp02_meses_signif_test.R](run_comp02_meses_signif_test.R)

<details><summary>Encabezado y uso</summary>

```text
# =====================================================================================
#  run_comp02_meses_signif_test.R  —  Tests estadisticos fehacientes.
#  Lee las salidas de run_comp02_meses_signif_run.R y corre:
#    (A) WILCOXON signed-rank pareado por semilla, cada estrategia vs expansiva,
#        + correccion por comparaciones multiples (Holm y Benjamini-Hochberg).
#    (B) BOOTSTRAP pareado sobre clientes del fold de test (remuestreo con reemplazo,
#        mismos clientes para ambas estrategias) -> IC 95% de la diferencia de ganancia.
#  No entrena nada. Metrica: ganancia a corte fijo (honesta, no oraculo).
#
#  Uso:  SIGNIF_DIR=~/exp_comp02_meses_signif Rscript run_comp02_meses_signif_test.R
#        (local)  SIGNIF_DIR="C:/Users/agust/Downloads" ...
#  Salida: test_wilcoxon.csv, test_bootstrap.csv en SIGNIF_OUT (default = SIGNIF_DIR).
# =====================================================================================
```

</details>

## Salidas livianas incluidas

- [resultados_pool/test_bootstrap_pool.csv](resultados_pool/test_bootstrap_pool.csv)
- [resultados_pool/test_wilcoxon_pool.csv](resultados_pool/test_wilcoxon_pool.csv)
- [resultados_signif_agus/comp02_meses_signif.log](resultados_signif_agus/comp02_meses_signif.log)
- [resultados_signif_agus/signif_meta.csv](resultados_signif_agus/signif_meta.csv)
- [resultados_signif_agus/signif_semillas.csv](resultados_signif_agus/signif_semillas.csv)
- [resultados_signif_nico/comp02_meses_signif.log](resultados_signif_nico/comp02_meses_signif.log)
- [resultados_signif_nico/signif_meta.csv](resultados_signif_nico/signif_meta.csv)
- [resultados_signif_nico/signif_semillas.csv](resultados_signif_nico/signif_semillas.csv)

Las salidas completas (predicciones, probabilidades, cachés) están en Drive: [Drive (salidas_experimentos_comp02.zip)](https://drive.google.com/file/d/1hbcnlTtN8ucRMwG5f337c5VeC3zlpXoZ/view?usp=sharing)
