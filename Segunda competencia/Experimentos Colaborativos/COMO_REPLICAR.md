# Cómo replicar los experimentos

## 1. Dataset

`competencia_02_crudo.csv`, el de la competencia. No se incluye en el repo. Los scripts construyen `clase_ternaria`, hacen data quality y feature engineering.

## 2. Entorno

- R 4.x con estos paquetes:

```r
install.packages(c("data.table", "R.utils", "rlist", "rlang", "primes", "bbotk", "mlr3", "mlr3mbo", "mlr3learners", "DiceKriging", "lightgbm", "yaml", "paradox"))
```

- Para `10-iteraciones_poda_meses` y `9-conclusiones_resultados`: Python 3 con `duckdb`, `numpy`, `pandas`, `matplotlib`.
- Memoria: los scripts R de las carpetas 1 a 8 necesitan unos 28 GB de RAM (lo indica el encabezado de la carpeta 10); las corridas finales se hicieron en VMs de Google Cloud. La carpeta 10 corre con 7 GB.

## 3. Rutas

| Carpetas | Cómo se configura el dataset |
|---|---|
| 0 a 8 | Variable de entorno `DMEYF_CRUDO` |
| 10 | `DMEYF_CRUDO` y `DMEYF_FE` (carpeta del FE materializado) |
| z-exps_finales | `directorios` dentro de cada `config_*.yaml` (traen `/home/agustin_lovrich/...`, hay que cambiarlo) |

Los `encadenar_*.py` de la carpeta 10 tienen fija la ruta de `Rscript` de Windows: ajustarla.

## 4. Orden

| Paso | Qué correr | Depende de |
|---|---|---|
| 1 | [0-baselines](0-baselines) (referencia) | dataset |
| 2 | [1](1-preliminar) a [8](8-adversarial), independientes entre sí | dataset |
| 2b | Tests de la carpeta [4](4-meses_todo_segunda_vuelta_estadisticos): `signif_run` y después `signif_test` o `pool` | salidas de `signif_run` |
| 3 | [10](10-iteraciones_poda_meses): `run_comp02_materializar_fe.py`, luego `run_comp02_poda_meses.R` por iteración | dataset |
| 4 | [z-exps_finales](z-exps_finales), carpetas 1, 2, 3, 4 y 6 | dataset |

Ejemplo para las carpetas 1 a 8:

```bash
NTHREAD=8 DMEYF_CRUDO=~/competencia_02_crudo.csv NSEEDS=5 Rscript run_comp02_meses_todo.R
```

Las variables exactas de cada script están en su encabezado, copiado en el README de su carpeta.

## 5. Reproducibilidad

Las semillas salen de una primigenia fija (100193 salvo que se indique otra). Con otra versión de LightGBM o distinta cantidad de hilos puede haber diferencias numéricas.
