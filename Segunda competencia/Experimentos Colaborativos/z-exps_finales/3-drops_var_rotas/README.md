# 3-drops_var_rotas

Drops motivados por hipótesis sobre los datos.

## Cómo correrlo

Cada experimento es un par `scripts/BF_fijo_<nombre>.R` + `scripts/config_fijo_<nombre>.yaml` (sin optimización bayesiana, hiperparámetros fijos: 256 hojas, 1500 árboles, 10 semillas). Antes de correr, editar en el yaml las rutas de `directorios`.

```bash
cd scripts
mkdir -p ~/exp
Rscript BF_fijo_<nombre>.R
```

La salida queda en `~/exp/Fijo_<nombre>/`.

## Resultados

*Meseta*: máximo de la curva de ganancia suavizada con media móvil de 2.001 envíos, en millones. Ganancia: +1.072.500 por BAJA+2 y −27.500 por cada otro envío.

| Experimento | Test | Meses de train | Meseta (M) | Ganancia a 10.000 | AUC | Meses sacados |
|---|---|---|---|---|---|---|
| Fijo_rotos_todos | 202106 | 20 | 502.71 | 491.7 | 0.92783 | 201904 201905 201910 202002 202006 202009 202010 202102 |
| Fijo_sombra_202006 | 202106 | 25 | 496.81 | 491.7 | 0.92718 | 202006 202007 202008 |
| Fijo_sin_meses_fantasma | 202106 | 25 | 495.91 | 497.2 | 0.92752 | 202006 202011 202012 |
| Fijo_sincovid | 202106 | 24 | 495.58 | 490.6 | 0.92766 | 202003 202004 202005 202006 |
| Fijo_drop_etiqueta_aspo | 202106 | 26 | 494.02 | 493.9 | 0.92776 | 202003 202004 |
| Fijo_drop_meses_zombi | 202106 | 24 | 492.61 | 491.7 | 0.92646 | 202011 202012 202101 202102 |
| Fijo_rotos_mayor6 | 202106 | 25 | 492.41 | 485.1 | 0.92772 | 201905 201910 202006 |

Salidas livianas de cada corrida en [resultados/](resultados). Salidas completas en Drive: [Drive (salidas_experimentos_comp02.zip)](https://drive.google.com/file/d/1hbcnlTtN8ucRMwG5f337c5VeC3zlpXoZ/view?usp=sharing)
