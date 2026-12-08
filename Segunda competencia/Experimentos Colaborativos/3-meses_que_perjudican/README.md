# 3 · Placebos y leave-one-month-out

**Pregunta:** ¿Hay meses que dañan la predicción?

**Resultado:** Sacando un mes por vez, las 28 diferencias son menores o iguales a cero.

## Documentos

- [meses_que_perjudican_comp02.md](meses_que_perjudican_comp02.md)
- [resultados_meses_comp02.md](resultados_meses_comp02.md)

## Scripts y cómo correrlos

Requisitos generales en [COMO_REPLICAR](../COMO_REPLICAR.md). El encabezado de cada script se copia tal cual.

### [run_comp02_lomo_junio.R](run_comp02_lomo_junio.R)

<details><summary>Encabezado y uso</summary>

```text
# =====================================================================================
#  run_comp02_lomo_junio.R  --  Competencia 02. Angulo: MESES QUE PERJUDICAN LA PREDICCION.
#  Saca de a UN mes del train y mide en junio. Train hasta 202104, gap 202105, test 202106.
#  Modelos: expansiva (28 meses) + 28 modelos sacando un mes cada uno = 29 modelos.
#  Lo unico que cambia es que mes se saca: etiquetas, DQ, FE, undersampling y semillas = baseline.
#  Config liviana fija 256/1500 (screening). 10 semillas por defecto, como el baseline.
#
#  LECTURA (tabla final, ordenada de mas a menos ganancia al sacar el mes):
#    dif_vent_M  : ganancia sacando el mes - ganancia de expansiva (semillerio, media 9000-14000 envios)
#    dif_max_M   : lo mismo con la ganancia maxima
#    dif_par_M   : promedio de la diferencia semilla contra semilla (misma semilla con y sin el mes)
#    ee_par_M    : error estandar de esa diferencia
#    t_par       : dif_par_M / ee_par_M. Con |t| < 2 no se distingue del azar de las semillas.
#    dif > 0     : sacar el mes ayuda en junio (el mes perjudicaba)
#  Un solo mes de validacion: es una pista, no un veredicto. Confirmar en otros folds.
#
#  Uso:  NTHREAD=8 DMEYF_CRUDO=~/competencia_02_crudo.csv \
#        nohup Rscript run_comp02_lomo_junio.R > comp02_lomo_junio.log 2>&1 & disown
#  OJO MEMORIA: ~28GB. No correr en paralelo con otra corrida en la misma VM.
# =====================================================================================
```

</details>

### [run_comp02_meses_perjudican.R](run_comp02_meses_perjudican.R)

<details><summary>Encabezado y uso</summary>

```text
# =====================================================================================
#  run_comp02_meses_perjudican.R  --  Competencia 02. Angulo: MESES QUE PERJUDICAN LA PREDICCION.
#  SCREENING con config liviana fija (256/1500). Lo UNICO que cambia entre experimentos es que
#  meses se sacan del train: etiquetas (BAJA+1+BAJA+2), DQ, FE, undersampling y semillas = baseline.
#  Hipotesis y evidencia de cada experimento: meses_que_perjudican_comp02.md
#
#  GRUPOS:
#   ref       : expansiva (toda la historia)
#   placebo   : sacar meses sanos, sin motivo. Miden cuanto cambia la ganancia por sacar meses.
#   cuarentena: drop_cuarentena (202002-03), drop_cuarentena3 (+202004), sincovid (control)
#   saldo0    : drop_saldo0 (201905, 201910), drop_saldo0_lags (+ los 2 meses siguientes a cada uno)
#   rotos     : drop_202006, drop_202006_lags, drop_202012
#   inicio    : drop_sin_historia (201901-02), desde_201908 (ademas transferencias muertas y sin app)
#   cambio    : desde_202004 (solo meses donde el prestamo ya protege), drop_2019
#   cierres   : drop_202103, drop_salida_mayo (202103-04), drop_202105 (solo actua en gap0), drop_zombi
#   limpieza  : limpieza_total (todos los meses con defecto de datos o etiqueta)
#   lomo      : drop_<mes>, uno por mes. NO corre por defecto: GRUPOS=lomo (o sumarlo a la lista)
#
#  LECTURA: una estrategia es candidata si le gana a expansiva en al menos 2 de los 3 meses de
#  validacion y su ventaja supera a los placebos y al ruido de semillas (ambos los imprime el script).
#  El test 202106 mira agosto 2021, cuando los clientes con prestamo vuelven a irse: mirar ese fold
#  por separado (tabla DIFERENCIA POR MES DE VALIDACION).
#
#  Uso:  NTHREAD=8 DMEYF_CRUDO=~/competencia_02_crudo.csv NSEEDS=5 \
#        nohup Rscript run_comp02_meses_perjudican.R > comp02_perjudican.log 2>&1 & disown
#  OJO MEMORIA: ~28GB. No correr en paralelo con otra corrida en la misma VM.
# =====================================================================================
```

</details>

## Salidas livianas incluidas

- [resultados_lomo_junio/comp02_lomo_junio.log](resultados_lomo_junio/comp02_lomo_junio.log)
- [resultados_lomo_junio/lomo_curvas_vs_expansiva.csv](resultados_lomo_junio/lomo_curvas_vs_expansiva.csv)
- [resultados_lomo_junio/lomo_expansiva.csv](resultados_lomo_junio/lomo_expansiva.csv)
- [resultados_lomo_junio/lomo_expansiva_semillas.csv](resultados_lomo_junio/lomo_expansiva_semillas.csv)
- [resultados_lomo_junio/lomo_parametros.csv](resultados_lomo_junio/lomo_parametros.csv)
- [resultados_lomo_junio/lomo_parcial.csv](resultados_lomo_junio/lomo_parcial.csv)
- [resultados_lomo_junio/lomo_resultado.csv](resultados_lomo_junio/lomo_resultado.csv)
- [resultados_lomo_junio/lomo_veredicto.csv](resultados_lomo_junio/lomo_veredicto.csv)
- [resultados_meses_perjudican/comp02_perjudican.log](resultados_meses_perjudican/comp02_perjudican.log)
- [resultados_meses_perjudican/comp02_perjudican_resumen.log](resultados_meses_perjudican/comp02_perjudican_resumen.log)
- [resultados_meses_perjudican/perjudican_curvas_vs_expansiva.csv](resultados_meses_perjudican/perjudican_curvas_vs_expansiva.csv)
- [resultados_meses_perjudican/perjudican_dif_por_fold.csv](resultados_meses_perjudican/perjudican_dif_por_fold.csv)
- [resultados_meses_perjudican/perjudican_folds.csv](resultados_meses_perjudican/perjudican_folds.csv)
- [resultados_meses_perjudican/perjudican_parametros.csv](resultados_meses_perjudican/perjudican_parametros.csv)
- [resultados_meses_perjudican/perjudican_parcial.csv](resultados_meses_perjudican/perjudican_parcial.csv)
- [resultados_meses_perjudican/perjudican_placebos.csv](resultados_meses_perjudican/perjudican_placebos.csv)
- [resultados_meses_perjudican/perjudican_resumen_gap0.csv](resultados_meses_perjudican/perjudican_resumen_gap0.csv)
- [resultados_meses_perjudican/perjudican_resumen_gap1.csv](resultados_meses_perjudican/perjudican_resumen_gap1.csv)
- [resultados_meses_perjudican/perjudican_resumen_gap1_sin202105.csv](resultados_meses_perjudican/perjudican_resumen_gap1_sin202105.csv)
- [resultados_meses_perjudican/perjudican_ruido_semillas.csv](resultados_meses_perjudican/perjudican_ruido_semillas.csv)
- [resultados_meses_perjudican/perjudican_veredicto.csv](resultados_meses_perjudican/perjudican_veredicto.csv)

Las salidas completas (predicciones, probabilidades, cachés) están en Drive: [Drive (salidas_experimentos_comp02.zip)](https://drive.google.com/file/d/1hbcnlTtN8ucRMwG5f337c5VeC3zlpXoZ/view?usp=sharing)
