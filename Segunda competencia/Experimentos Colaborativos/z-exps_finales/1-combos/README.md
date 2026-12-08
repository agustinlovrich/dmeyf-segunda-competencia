# 1-combos

Combinaciones iniciales de meses a sacar, contra la expansiva.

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
| Fijo_fantasma_corregido | 202106 | 26 | 499.37 | 493.9 | 0.92744 | 202006 202011 |
| Fijo_hibrido_quirurgico | 202106 | 25 | 496.21 | 488.4 | 0.92735 | 202006 202011 202102 |
| Fijo_puente_202104 | 202106 | 24 | 494.94 | 491.7 | 0.92618 | 202006 202011 202102 202103 |
| Fijo_2021 | 202106 | 25 | 494.29 | 486.2 | 0.92588 | 202101 202102 202103 |
| Fijo_2021_menos202012 | 202106 | 23 | 493.04 | 485.1 | 0.92547 | 202006 202011 202101 202102 202103 |
| Fijo_2021yviejos | 202106 | 22 | 489.37 | 489.5 | 0.92495 | 202006 202011 202012 202101 202102 202103 |
| Fijo_expansiva | 202106 | 28 | 487.83 | 486.2 | 0.92761 | ninguno |

Salidas livianas de cada corrida en [resultados/](resultados). Salidas completas en Drive: [Drive (salidas_experimentos_comp02.zip)](https://drive.google.com/file/d/1hbcnlTtN8ucRMwG5f337c5VeC3zlpXoZ/view?usp=sharing)
