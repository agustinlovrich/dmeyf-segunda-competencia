# 5 · Curva de daño

**Pregunta:** ¿Qué pasa al sacar meses en un orden fijado de antemano?

**Resultado:** Plano hasta 6 meses sacados; sin gap, el salto aparece al sacar 202105.

## Documentos

- [doc_curva_dano_meses.md](doc_curva_dano_meses.md)
- [resultados_resumen_curva_dano.md](resultados_resumen_curva_dano.md)

## Scripts y cómo correrlos

Requisitos generales en [COMO_REPLICAR](../COMO_REPLICAR.md). El encabezado de cada script se copia tal cual.

### [run_comp02_curva_dano.R](run_comp02_curva_dano.R)

<details><summary>Encabezado y uso</summary>

```text
# =====================================================================================
#  run_comp02_curva_dano.R  —  Comp02, angulo "MESES DE ENTRENAMIENTO".
#  CURVA DE ORDEN FIJO "por dano": saca meses del train de a uno, en un orden
#  PRE-ESPECIFICADO por la forense (NO por la ganancia del fold -> no es circular).
#  Mide ganancia vs nro de meses sacados. Es una VISUALIZACION, no un optimizador.
#
#  Orden de dano (peor -> mejor), de la tabla de meses rotos verificada:
#    202006(47 vars rotas) 201910(14) 201905(9) 202002(6) 202009(6) 202010(6)
#    202102(6) 201904(4) 202105(1) 202103(etiqueta atipica)
#  Override con DANO_ORDER="202006,201910,..."  y K con DANO_K=<n>.
#
#  Mismo pipeline/baseline que meses_todo (DQ, FE 762, undersampling 0.1, fijos, config liviana).
#  La UNICA perilla sigue siendo que meses entran al train.
#
#  Uso (config liviana):
#     NTHREAD=8 DMEYF_CRUDO=~/competencia_02_crudo.csv NSEEDS=5 \
#     nohup Rscript run_comp02_curva_dano.R > comp02_curva_dano.log 2>&1 & disown
#  Salida: curva_dano_folds.csv + curva_dano_resumen.csv (para graficar).
#  Tiempo: ~(K+1) puntos x 4 folds con config liviana ~ 10-14h. OJO MEMORIA ~28GB.
# =====================================================================================
```

</details>

### [run_comp02_diag_meses_rotos.R](run_comp02_diag_meses_rotos.R)

<details><summary>Encabezado y uso</summary>

```text
# =====================================================================================
#  run_comp02_diag_meses_rotos.R  —  Comp02. DIAGNOSTICO LIVIANO (sin modelos).
#  Regenera, de forma REPRODUCIBLE, el ranking de "meses danados" que usa curva_dano.
#  Criterio ESTRUCTURAL (externo a la ganancia / a los folds):
#    (1) VARIABLES ROTAS: una variable esta "rota" en un mes si ese mes esta toda en 0/NA
#        mientras que normalmente (en el resto de los meses) tiene actividad. Se cuentan
#        por mes. Ese conteo es el score de dano primario.
#    (2) ETIQUETA ATIPICA: tasa de BAJA+2 del mes vs sus vecinos (criterio secundario,
#        para marcar meses como 202103/202105 que estan sanos en variables pero su etiqueta
#        se desvia por la pausa de campana de jul-2021).
#  Solo agregaciones (contar ceros/NA y bajas por mes). No entrena nada, no hace FE.
#
#  Uso:  DMEYF_CRUDO=~/competencia_02_crudo.csv Rscript run_comp02_diag_meses_rotos.R
#  Salida: diag_meses_rotos.csv  + imprime el DANO_ORDER listo para pegar en curva_dano.
#  Liviano pero lee el crudo (2.3 GB) -> correr en la VM (o maquina con RAM suficiente).
# =====================================================================================
```

</details>

## Salidas livianas incluidas

- [resultados/comp02_curva_dano.log](resultados/comp02_curva_dano.log)
- [resultados/curva_dano_folds.csv](resultados/curva_dano_folds.csv)
- [resultados/curva_dano_resumen_gap0.csv](resultados/curva_dano_resumen_gap0.csv)
- [resultados/curva_dano_resumen_gap1.csv](resultados/curva_dano_resumen_gap1.csv)
- [resultados/curva_dano_resumen_gap1_sin202105.csv](resultados/curva_dano_resumen_gap1_sin202105.csv)

Las salidas completas (predicciones, probabilidades, cachés) están en Drive: [Drive (salidas_experimentos_comp02.zip)](https://drive.google.com/file/d/1hbcnlTtN8ucRMwG5f337c5VeC3zlpXoZ/view?usp=sharing)
