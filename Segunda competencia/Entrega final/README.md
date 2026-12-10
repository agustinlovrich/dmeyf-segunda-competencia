# Segunda competencia: entrega final

Equipo: Patricio Jarmoluk y Agustín Lovrich.

Archivo entregado: [`entrega/jarmoluk-lovrich.csv`](entrega/jarmoluk-lovrich.csv), con 11678 `numero_de_cliente` de 202108.

## Receta

Ensamble de dos recetas de LightGBM, cada una corrida con 6 semillas primigenias (3 de cada integrante):

| Receta | Qué es | Primigenias |
|---|---|---|
| H64 | 64 árboles x 64 hojas, bayesiana por AUC, sin `internet`, 128 semillas | 238591, 472103, 619477 (Agustín) / 123457, 400009, 849991 (Patricio) |
| rare64 | 64 árboles x 64 hojas, bayesiana por ganancia, con `internet`, 10 semillas | las mismas 6 (se corrieron 10, ver abajo) |

1. Dentro de cada receta se promedian las probabilidades de sus 6 primigenias.
2. Se promedian los rankings de las dos recetas.
3. Se mandan los 11678 clientes con mejor ranking.

**rare64: se corrieron 10 primigenias y entraron 6.** Las 10 son las 6 de H64 más 100193 y 230047 (Agustín) y 345643 y 750019 (Patricio). Todas tienen bayesiana en 202106 y producción en 202108. Al ensamble entraron las mismas 6 de H64, así cada primigenia aporta las dos recetas.

| rare64 dentro del ensamble (202106) | Meseta | Promedio 9k–13k |
|---|---|---|
| 6 (las de H64, entregado) | 514,0 | 504,8 |
| 8 (sin 100193 ni 230047) | 512,5 | 503,4 |
| 10 (todas) | 510,3 | 501,6 |

La diferencia entre 6 y 10 está dentro del ruido: cambiar solo la semilla mueve la ganancia 4 a 5 M. Usar 10 también hubiera sido razonable. La razón de fondo para quedarse con 6 es la simetría con H64. La tabla sale de [`validacion/validacion_202106.R`](validacion/validacion_202106.R).

Las especificaciones de cada receta están en los yaml y en los comentarios de los scripts. La validación y la elección del corte están en [`validacion/validacion_202106.R`](validacion/validacion_202106.R).

## Estructura

```
entrega/            jarmoluk-lovrich.csv
ensamble/           ensamble_final.R: arma la entrega a partir de las 12 predicciones de 202108
validacion/         validacion_202106.R: compara recetas y cantidad de primigenias en 202106 y elige el corte
scripts-agustin/    scripts y yaml de las primigenias de Agustín (comentados)
  rare64_extra/     producción 202108 de rare64 para 100193 y 230047 (no entraron al ensamble)
  bo_logs/          BO_log.txt de la bayesiana de cada primigenia
scripts-patricio/   scripts y yaml de las primigenias de Patricio, tal como se corrieron
  h64/              H64 en 202108
  rare64/           rare64 en 202108
  bo_logs/          BO_log.txt de rare64 de cada primigenia (incluye 345643 y 750019)
```

**Por qué están los `BO_log`.** La producción de 202108 no corre la bayesiana: usa `hp_fijos`, que son la fila ganadora (mayor `metrica`) del `BO_log.txt` de la corrida de 202106 de esa misma primigenia.
- Con los `BO_log` se puede comprobar de dónde sale cada hiperparámetro sin volver a correr la bayesiana, que tarda ~4 h 30 por primigenia.
- Si se reproduce el paso 1, se regeneran.

## Cómo reproducir

### Requisitos

- VM Linux con R y los paquetes `data.table`, `lightgbm`, `mlr3`, `mlr3mbo`, `mlr3learners`, `DiceKriging`, `primes`, `rlist` y `yaml`. `wf-epic.R` instala los que faltan.
- `competencia_02_crudo.csv` en `~/datasets/`. No está en el repo; los scripts calculan la clase ternaria.
- Un bucket de Cloud Storage (`BUCKET`): cada corrida sube ahí su resultado comprimido.
- Se usaron 2 VMs de 8 vCPU y 128 GB.

### Paso 1. Validación en 202106, con bayesiana (opcional)

Es el paso que genera los `BO_log` y la medición en 202106. Para reproducir solo la entrega alcanza con los pasos 2 y 3, porque los `hp_fijos` ya están en los yaml.

Para cada primigenia `<p>` de Agustín, desde `scripts-agustin/`:

```bash
BUCKET=gs://TU_BUCKET bash correr.sh C2-H64-p<p>    # H64: bayesiana en 202104, predice 202106 (~4 h 30)
Rscript rare64.R <p>                                # rare64: bayesiana en 202104, predice 202106
```

### Paso 2. Producción 202108, sin bayesiana

Entrena con 201901 a 202106 y predice 202108.

**Agustín**, desde `scripts-agustin/`:

```bash
BUCKET=gs://TU_BUCKET bash lanzar.sh vm1    # H64 238591 y 472103
BUCKET=gs://TU_BUCKET bash lanzar.sh vm2    # H64 619477 y rare64 238591, 472103, 619477
```

**Patricio:**

```bash
cd scripts-patricio/h64    && BUCKET=gs://TU_BUCKET bash correr.sh C2-G-H64-p123457 C2-G-H64-p400009 C2-G-H64-p849991
cd scripts-patricio/rare64 && BUCKET=gs://TU_BUCKET bash correr.sh rare64prod-123457 rare64prod-400009 rare64prod-849991
```

Cada corrida deja su carpeta de resultados, y su zip en el bucket:

| Corrida | Carpeta | Archivo de predicción |
|---|---|---|
| H64 de Agustín | `C2P-H64-p<p>` | `prob_202108_por_iter_semilla.txt` |
| H64 de Patricio | `C2-G-H64-p<p>` | `prob_202108_por_iter_semilla.txt` |
| rare64 | `rare64prod_<p>` | `prob_202108_por_semilla.txt` |

Las primigenias extra de rare64 (opcional, no entran en la entrega):

```bash
cd scripts-agustin/rare64_extra && BUCKET=gs://TU_BUCKET bash lanzar.sh todo                      # 100193 y 230047
cd scripts-patricio/rare64     && BUCKET=gs://TU_BUCKET bash correr.sh rare64prod-345643 rare64prod-750019
```

### Validación en 202106 (elección del ensamble y del corte)

Con las salidas del paso 1 de las 6 primigenias de H64 y las 10 de rare64 (carpetas `C2-H64-p<p>` y `rare64_<p>`) en una misma carpeta:

```bash
Rscript validacion/validacion_202106.R <carpeta_202106> ~/datasets/competencia_02_crudo.csv
```

Calcula la meseta y el promedio de cortes de H64, rare64 y el ensamble con 6, 8 y 10 primigenias de rare64. También muestra la curva entre 11000 y 12400 envíos: la ganancia deja de subir cerca de 11700, y de ahí sale el corte de 11678.

### Paso 3. Ensamble

Con las 12 carpetas de resultados en una misma carpeta:

```bash
Rscript ensamble/ensamble_final.R <carpeta_resultados> ~/datasets/competencia_02_crudo.csv jarmoluk-lovrich.csv
```

Antes de grabar controla:
- que los clientes sean un subconjunto de los de `foto_mes = 202108`;
- que no haya repetidos;
- que el tamaño esté entre 8500 y 14000.

Con las predicciones originales reproduce `entrega/jarmoluk-lovrich.csv` byte a byte.
