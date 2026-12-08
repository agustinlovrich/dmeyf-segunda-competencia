# 2 · Screening de 24 estrategias

**Pregunta:** ¿Qué ventana o recorte de meses rinde más?

**Resultado:** En walk-forward con gap, ningún recorte supera a toda la historia fuera del ruido. Replicado con dos semillas primigenias.

## Documentos

- [comparativa_agus_nico.md](comparativa_agus_nico.md)
- [hallazgos_completo_comp02.md](hallazgos_completo_comp02.md)
- [resumen_meses_todo.md](resultados_semilla_agus/resumen_meses_todo.md)

## Scripts y cómo correrlos

Requisitos generales en [COMO_REPLICAR](../COMO_REPLICAR.md). El encabezado de cada script se copia tal cual.

### [run_comp02_meses_todo.R](run_comp02_meses_todo.R)

<details><summary>Encabezado y uso</summary>

```text
# =====================================================================================
#  run_comp02_meses_todo.R  —  Competencia 02. Angulo "MESES DE ENTRENAMIENTO".
#  UN SOLO SCRIPT que prueba TODO lo encontrado en la exploracion. La UNICA perilla es que meses
#  entran al train: etiquetas (BAJA+1+BAJA+2), features, undersampling, semillas y config son
#  IDENTICOS al baseline en todas las estrategias. Detalle de cada hallazgo: hallazgos_completo_comp02.md
#
#  GRUPOS DE ESTRATEGIAS (cada hallazgo traducido a "que meses"):
#   ventanas  : expansiva, v6, v12, v18, v24                      historia completa vs ventanas recientes
#   desde     : desde_202003 (26 variables cambian su relacion con la baja en 202003; muere el cierre por mora),
#               desde_201906 (sin 2019-H1: sin historia de lags + transferencias_recibidas muerta),
#               desde_202010 (esquema digital nuevo: internet se invierte), desde_202101 (periodo de
#               campana de cierres + shocks de comision)
#   aspo      : sincovid, sin2020 (CONTROLES NEGATIVOS: sacan los primeros meses que se comportan como 2021),
#               drop_etiqueta_aspo (202001-02: su etiqueta cae en la cuarentena)
#   roturas   : drop_202006, drop_202006_lags (202006-08: la rotura se propaga por lag1/lag2)
#   campana   : drop_202103, drop_202105, drop_202103_202105 (etiquetas que miran may/jul 2021, campana
#               de cierres frenada), sin_etiquetas_atipicas (+ 202001-02 y 202005-06)
#   zombis    : drop_meses_zombi (202011-202102: sus inactivos CONTINUA los cierra el banco 3-4 meses
#               despues), sin_meses_fantasma (202006 prestamos fantasma, 202011 estado de tarjeta
#               fantasma, 202012 pagos fantasma)
#   combinadas: desde_202003_limpio (desde 202003 sin etiquetas atipicas),
#               desde_202003_estricto (ademas sin meses zombi ni lags de 202006)
#   controles : estacional, mismo_trim (CONTROLES NEGATIVOS: sin evidencia de estacionalidad)
#
#  FOLDS: gap1 = test 202106/202105/202104 (train hasta T-2). gap0 = test 202106 con train hasta 202105,
#  unico fold donde 202105 entra al train (donde drop_202105 hace algo). Se reporta aparte.
#  Se compara cada estrategia contra expansiva EN EL MISMO FOLD, y tambien sin el test 202105
#  (fold atipico: su etiqueta mira julio 2021, sin cierres de inactivos).
#
#  Uso (screening, config liviana 256/1500):
#     NTHREAD=8 DMEYF_CRUDO=~/competencia_02_crudo.csv NSEEDS=5 \
#     nohup Rscript run_comp02_meses_todo.R > comp02_meses_todo.log 2>&1 & disown
#  Solo algunos grupos:  GRUPOS=desde,campana,combinadas
#  Confirmar ganadoras con la config del baseline (mismo script):
#     NUM_LEAVES=2048 NUM_ITER=4096 HESS=0.04692781 DMEYF_EXP=exp_comp02_todo_baseline ESTRATEGIAS=expansiva,desde_202003 ...
#  Tiempo: ~24 estrategias x 4 folds (las repetidas se reusan). Con NSEEDS=5 ~ la mitad que con 10.
#  OJO MEMORIA: ~28GB. No correr en paralelo con otra corrida en la misma VM.
# =====================================================================================
```

</details>

## Salidas livianas incluidas

- [resultados_semilla_agus/dmeyf_comp02_meses_todo_comp02_meses_todo.log](resultados_semilla_agus/dmeyf_comp02_meses_todo_comp02_meses_todo.log)
- [resultados_semilla_agus/dmeyf_comp02_meses_todo_todo_folds.csv](resultados_semilla_agus/dmeyf_comp02_meses_todo_todo_folds.csv)
- [resultados_semilla_agus/dmeyf_comp02_meses_todo_todo_resumen_gap0.csv](resultados_semilla_agus/dmeyf_comp02_meses_todo_todo_resumen_gap0.csv)
- [resultados_semilla_agus/dmeyf_comp02_meses_todo_todo_resumen_gap1.csv](resultados_semilla_agus/dmeyf_comp02_meses_todo_todo_resumen_gap1.csv)
- [resultados_semilla_agus/dmeyf_comp02_meses_todo_todo_resumen_gap1_sin202105.csv](resultados_semilla_agus/dmeyf_comp02_meses_todo_todo_resumen_gap1_sin202105.csv)
- [resultados_semilla_agus/dmeyf_comp02_meses_todo_todo_ruido_semillas.csv](resultados_semilla_agus/dmeyf_comp02_meses_todo_todo_ruido_semillas.csv)
- [resultados_semilla_nico/comp02_meses_todo.log](resultados_semilla_nico/comp02_meses_todo.log)
- [resultados_semilla_nico/comp02_meses_todo_resume.log](resultados_semilla_nico/comp02_meses_todo_resume.log)
- [resultados_semilla_nico/todo_folds.csv](resultados_semilla_nico/todo_folds.csv)
- [resultados_semilla_nico/todo_folds_parcial.csv](resultados_semilla_nico/todo_folds_parcial.csv)
- [resultados_semilla_nico/todo_resumen_gap0.csv](resultados_semilla_nico/todo_resumen_gap0.csv)
- [resultados_semilla_nico/todo_resumen_gap1.csv](resultados_semilla_nico/todo_resumen_gap1.csv)
- [resultados_semilla_nico/todo_resumen_gap1_sin202105.csv](resultados_semilla_nico/todo_resumen_gap1_sin202105.csv)
- [resultados_semilla_nico/todo_ruido_semillas.csv](resultados_semilla_nico/todo_ruido_semillas.csv)

Las salidas completas (predicciones, probabilidades, cachés) están en Drive: [Drive (salidas_experimentos_comp02.zip)](https://drive.google.com/file/d/1hbcnlTtN8ucRMwG5f337c5VeC3zlpXoZ/view?usp=sharing)
