# 6 · Shapley por mes

**Pregunta:** ¿Cuánto aporta cada mes, promediando coaliciones?

**Resultado:** Los 28 valores son positivos.

## Documentos

- [como_llegamos_a_shapley_meses.md](como_llegamos_a_shapley_meses.md)

## Scripts y cómo correrlos

Requisitos generales en [COMO_REPLICAR](../COMO_REPLICAR.md). El encabezado de cada script se copia tal cual.

### [run_comp02_shapley_meses.R](run_comp02_shapley_meses.R)

<details><summary>Encabezado y uso</summary>

```text
# =====================================================================================
#  run_comp02_shapley_meses.R  —  Comp02, angulo "MESES DE ENTRENAMIENTO".
#  Valor de SHAPLEY por mes, medido en GANANCIA. Autocontenido: parte del baseline
#  estipulado y NO cambia nada de el (clase01 = BAJA+1+BAJA+2, DQ, FE 762, undersampling
#  0.1, fijos, config liviana 256/1500, ganancia sobre BAJA+2). La UNICA perilla sigue
#  siendo que meses entran al train.
#
#  Idea: el LOMO (drop 1 mes vs total) solo mide el aporte de un mes CONTRA EL TOTAL y
#  no ve interacciones. Shapley promedia el aporte marginal de cada mes sobre muchos
#  subconjuntos aleatorios de meses:
#        phi(M) = promedio_sobre_S [ ganancia(S U M) - ganancia(S) ]
#  Un mes "perjudica" si su phi es bajo/negativo (agregarlo baja la ganancia en promedio).
#  Propiedad: suma(phi) = ganancia(todos) - ganancia(vacio).  (lo chequea al final)
#
#  Estimador: Monte-Carlo Shapley con PRIMERA POSICION ESTRATIFICADA (cada mes arranca una
#  cantidad pareja de veces) para matar la varianza del "primer-movil" (el salto base ~400 M).
#  Por defecto SIN truncado: truncar esconde la toxicidad, porque los marginales NEGATIVOS
#  de un mes malo viven en las coaliciones GRANDES (agregarlo cuando ya esta casi todo baja
#  la ganancia), y el truncado justo corta ahi. Cachea por subconjunto de meses.
#  Para que la estratificacion balancee, NPERM conviene MULTIPLO del nro de jugadores (~28).
#
#  Jugadores (meses candidatos) = los <= TARGET - H (horizonte). Opcional MES_MIN: los
#  meses anteriores a MES_MIN quedan SIEMPRE en el train (background) y no se valuan;
#  achica el problema y enfoca el computo en los meses recientes (donde el LOMO mostro
#  que esta la senal). Default MES_MIN = todos son jugadores (Shapley sobre toda la historia).
#
#  Uso (liviano):
#     NTHREAD=8 DMEYF_CRUDO=~/competencia_02_crudo.csv NSEEDS=2 NPERM=15 \
#     nohup Rscript run_comp02_shapley_meses.R > comp02_shapley.log 2>&1 & disown
#  Enfocado en meses recientes (mas barato):  MES_MIN=202001 ...
#  TARGET=202106 H=2  (baseline: train <= 202104, test 202106).
#  COSTO: cada subconjunto distinto = 1 entrenamiento (NSEEDS fits, config liviana).
#  Con truncado + cache son del orden de NPERM * (meses hasta truncar) entrenamientos.
#  Subir NPERM baja la varianza del Shapley; subir NSEEDS baja el ruido de cada ganancia.
# =====================================================================================
```

</details>

## Salidas livianas incluidas

- [resultados/comp02_shapley.log](resultados/comp02_shapley.log)
- [resultados/shapley_meses.csv](resultados/shapley_meses.csv)
- [resultados/shapley_meta.csv](resultados/shapley_meta.csv)
- [resultados/shapley_parcial.csv](resultados/shapley_parcial.csv)

Las salidas completas (predicciones, probabilidades, cachés) están en Drive: [Drive (salidas_experimentos_comp02.zip)](https://drive.google.com/file/d/1hbcnlTtN8ucRMwG5f337c5VeC3zlpXoZ/view?usp=sharing)
