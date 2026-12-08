# 7 · Auditoría de meses

**Pregunta:** ¿Qué meses son sospechosos mirando solo los datos?

**Resultado:** Health-score por mes y screening de meses con etiqueta anómala.

## Documentos

- [meses_etiqueta_analisis.md](meses_etiqueta_analisis.md)
- [resultados_auditoria_meses_comp02.md](resultados_auditoria_meses_comp02.md)

## Scripts y cómo correrlos

Requisitos generales en [COMO_REPLICAR](../COMO_REPLICAR.md). El encabezado de cada script se copia tal cual.

### [run_comp02_auditoria_meses.R](run_comp02_auditoria_meses.R)

<details><summary>Encabezado y uso</summary>

```text
# =====================================================================================
#  run_comp02_auditoria_meses.R  —  Auditoria INTRINSECA de los meses (sin drift, sin modelo).
#  Explora el crudo por mes y arma un health-score a priori para priorizar que meses mirar
#  en el screening (anti cherry-picking). NO entrena nada. Es sobre el CRUDO (sin lags).
#
#  Mide dos ejes separados + continuidad del panel:
#   - EJE DATOS   : variables todo-0-sin-NA por mes (apagones de carga) y si apagan/encienden
#                   entre meses consecutivos (transitorio vs cambio de esquema).
#   - EJE ETIQUETA: tasa de BAJA+2 y ratio BAJA+1/BAJA+2 por mes, vs su ventana local.
#   - PANEL       : cobertura de lag1/lag2 (meses sin historia) y altas del panel.
#
#  Uso:  DMEYF_CRUDO=~/competencia_02_crudo.csv Rscript run_comp02_auditoria_meses.R
#  Salidas: perfil_meses.csv, cambios_esquema.csv, health_meses.csv
# =====================================================================================
```

</details>

### [run_comp02_meses_etiqueta.R](run_comp02_meses_etiqueta.R)

<details><summary>Encabezado y uso</summary>

```text
# =====================================================================================
#  run_comp02_meses_etiqueta.R  —  Comp02, EJE ETIQUETA (idea nueva de la auditoria).
#  Screening de drops dirigidos a meses con composicion de baja ANOMALA, que las corridas
#  previas (todas basadas en ganancia / ablacion) no aislaron. Mismo pipeline/baseline que
#  meses_todo: lo UNICO que cambia entre estrategias es que meses entran al train.
#
#  Meses candidatos (de run_comp02_auditoria_meses.py -> health_meses.csv):
#    202002 : tasa BAJA+2 = 1.46 permil (mitad de su vecindad, z=-7.98) + 6 vars apagadas  <- el mas fuerte
#    202003 : ratio BAJA+1/BAJA+2 = 0.54 (z=-3.54)
#
#  Estrategias:
#    expansiva          (referencia, toda la historia)
#    drop_202002        (saca solo 202002)
#    sin_etiqueta_rara  (saca 202002 + 202003)
#    drop_202002_lags   (saca 202002 y su onda de lags: 202003, 202004)  <- 202002 apaga 6 vars
#
#  Uso (config liviana de screening):
#    NTHREAD=8 DMEYF_CRUDO=~/competencia_02_crudo.csv NSEEDS=5 \
#    nohup Rscript run_comp02_meses_etiqueta.R > comp02_meses_etiqueta.log 2>&1 & disown
# =====================================================================================
```

</details>

## Salidas livianas incluidas

- [cambios_esquema.csv](cambios_esquema.csv)
- [health_meses.csv](health_meses.csv)
- [perfil_meses.csv](perfil_meses.csv)
- [resultados/meses_etiqueta_comp02_meses_etiqueta.log](resultados/meses_etiqueta_comp02_meses_etiqueta.log)
- [resultados/meses_etiqueta_etiqueta_folds.csv](resultados/meses_etiqueta_etiqueta_folds.csv)
- [resultados/meses_etiqueta_etiqueta_resumen_gap0.csv](resultados/meses_etiqueta_etiqueta_resumen_gap0.csv)
- [resultados/meses_etiqueta_etiqueta_resumen_gap1.csv](resultados/meses_etiqueta_etiqueta_resumen_gap1.csv)
- [resultados/meses_etiqueta_etiqueta_resumen_gap1_sin202105.csv](resultados/meses_etiqueta_etiqueta_resumen_gap1_sin202105.csv)

Las salidas completas (predicciones, probabilidades, cachés) están en Drive: [Drive (salidas_experimentos_comp02.zip)](https://drive.google.com/file/d/1hbcnlTtN8ucRMwG5f337c5VeC3zlpXoZ/view?usp=sharing)
