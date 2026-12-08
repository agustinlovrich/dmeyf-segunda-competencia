# 8 · Adversarial validation

**Pregunta:** ¿Qué meses son distintos al mes a predecir?

**Resultado:** No cambia la conclusión: los meses viejos transfieren bien.

## Documentos

- [doc_experimento_adversarial.md](doc_experimento_adversarial.md)

## Scripts y cómo correrlos

Requisitos generales en [COMO_REPLICAR](../COMO_REPLICAR.md). El encabezado de cada script se copia tal cual.

### [run_comp02_adversarial.R](run_comp02_adversarial.R)

<details><summary>Encabezado y uso</summary>

```text
# =====================================================================================
#  run_comp02_adversarial.R  —  Comp02, angulo "MESES DE ENTRENAMIENTO".
#  Seleccion de meses por DISTANCIA DE POBLACION (adversarial validation), dentro del angulo.
#
#  Idea: en vez de elegir que meses sacar por hallazgos forenses, se mide objetivamente
#  cuan distinta es la poblacion (features X) de cada mes respecto del MES DE TEST del fold.
#  Un clasificador intenta distinguir "filas del mes M" vs "filas del mes de test T";
#  AUC alta = M poblacionalmente lejano al objetivo. (Solo usa X, nunca la clase -> no hay
#  leakage de la etiqueta de churn; en prediccion tenes la X del mes de test.)
#
#  Se puntua cada mes por DOS criterios y de cada uno salen estrategias de SELECCION DE MESES
#  (no toca features ni etiquetas):
#   (A) ADVERSARIAL - distancia de poblacion P(X): AUC de "mes M vs test T". Mide covariate shift.
#   (B) LABEL-AWARE  - transferencia P(Y|X): entrena SOLO con el mes M y mide su GANANCIA sobre T.
#       Un mes que transfiere poco tiene la relacion X->Y corrida -> es lo que REALMENTE perjudica.
#  Estrategias (por cada criterio, prefijo adv_ / lab_):
#    - *_dropK         : saca los K meses PEORES, por RANKING (adv: mas foraneos / lab: peor transferencia)
#    - *_desde_salto   : entrena desde el quiebre (corte "desde X", si hay acantilado)
#    - *_drop_bottomK  : CONTROL NEGATIVO, saca los K MEJORES
#    - expansiva       : referencia (toda la historia <= T-h)
#  No hay umbral absoluto inventado: los criterios solo ORDENAN; cuantos sacar lo decide la GANANCIA
#  del walk-forward. El piso (AUC test vs T-2) se reporta para leer la distancia adversarial relativa.
#  (NO hay estrategias de ventana/"ultimos N" -> eso no pertenece a este angulo.)
#
#  Validacion: walk-forward gap1 (test 202106/202105/202104, train <= T-2) + gap0 (202106, <= T-1).
#  Se compara cada estrategia vs expansiva EN EL MISMO FOLD. Baseline comun fijo (DQ, FE 762,
#  undersampling 0.1, config, ganancia). Config liviana de screening por defecto.
#
#  Uso:
#    NTHREAD=8 DMEYF_CRUDO=~/competencia_02_crudo.csv NSEEDS=5 \
#    nohup Rscript run_comp02_adversarial.R > comp02_adversarial.log 2>&1 & disown
# =====================================================================================
```

</details>

## Salidas livianas incluidas

- [resultados/adversarial_adv_distancias.csv](resultados/adversarial_adv_distancias.csv)
- [resultados/adversarial_adv_folds.csv](resultados/adversarial_adv_folds.csv)
- [resultados/adversarial_adv_resumen_gap0.csv](resultados/adversarial_adv_resumen_gap0.csv)
- [resultados/adversarial_adv_resumen_gap1.csv](resultados/adversarial_adv_resumen_gap1.csv)
- [resultados/adversarial_adv_resumen_gap1_sin202105.csv](resultados/adversarial_adv_resumen_gap1_sin202105.csv)
- [resultados/adversarial_comp02_adversarial.log](resultados/adversarial_comp02_adversarial.log)

Las salidas completas (predicciones, probabilidades, cachés) están en Drive: [Drive (salidas_experimentos_comp02.zip)](https://drive.google.com/file/d/1hbcnlTtN8ucRMwG5f337c5VeC3zlpXoZ/view?usp=sharing)
