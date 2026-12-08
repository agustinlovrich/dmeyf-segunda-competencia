# Comp02 — ¿Las diferencias entre estrategias de meses son reales?

Test de significancia **a ojo** (z pareado, aproximación normal) sobre el screening de "meses de entrenamiento". No reentrena nada: lee los CSV de `run_comp02_meses_todo.R`. Script: `run_comp02_meses_signif.R`.

## Qué hace cada script

| Script | Qué hace | Entrena | Entrada → Salida |
|---|---|---|---|
| `run_comp02_meses_todo.R` | **Screening** original: prueba las 24 estrategias de meses en walk-forward y reporta ganancia por estrategia. Es el que generó los datos. | **Sí** (pesado) | crudo → `todo_folds.csv`, `todo_resumen_*.csv`, `todo_ruido_semillas.csv` |
| `run_comp02_meses_signif.R` | Test **"a ojo"** (z pareado). Calcula z, p y veredicto de cada estrategia vs expansiva usando el ruido ya reportado. Rápido pero aproximado. | No | `todo_folds.csv` + `todo_ruido_semillas.csv` → `signif_*.csv` |
| `run_comp02_meses_signif_run.R` | **Re-corrida** para los tests fehacientes. Mismo pipeline/baseline, pero **guarda la ganancia por semilla y la probabilidad por cliente** (lo que el screening descartaba). | **Sí** (pesado) | crudo → `signif_semillas.csv`, `probs_<T>_<tipo>.csv`, `signif_meta.csv` |
| `run_comp02_meses_signif_test.R` | **Tests fehacientes**: Wilcoxon signed-rank pareado por semilla (+ p ajustado BH) y bootstrap pareado sobre clientes (IC 95%). | No | salidas de `..._signif_run.R` → `test_wilcoxon.csv`, `test_bootstrap.csv` |

> Flujo: `meses_todo` (screening) → `signif` (test a ojo, rápido) → `signif_run` + `signif_test` (tests estadísticos de verdad, re-corrida).

## Método
Cada estrategia se compara **contra expansiva** (toda la historia), **pareada** sobre los mismos folds. Como error usamos el **ruido entre semillas** ya reportado (`todo_ruido_semillas.csv`, columna `ruido_dif_fijo_M` = ruido de *una diferencia*).

```
z = diferencia_vs_expansiva / ruido_de_la_diferencia
|z| >= 2  ~  p < 0.05 (dos colas)  ->  diferencia REAL
```
Para un conjunto de folds F: `dif_media = mean(dif_f)`, `se = sqrt(Σ ruido_f²)/|F|`, `z = dif_media/se`.

> ⚠️ Es una **servilleta honesta**: usa el desvío entre semillas como SE y asume normalidad. Un **Wilcoxon signed-rank** o un **bootstrap pareado sobre clientes** lo ratificarían con p-valores exactos, pero requieren re-correr guardando ganancia por semilla / probabilidades (hoy solo se guardó media + sd).

---

## 1. Walk-forward honesto (gap1, sin el fold atípico 202105) — ruido ≈ 1.84 M

| Estrategia | dif vs exp (M) | z | p | Veredicto |
|---|---|---|---|---|
| sin_meses_fantasma | +2.75 | 1.50 | 0.13 | **empate** |
| drop_202103 / drop_202105 / v24 | ~0 | ~0 | ~1 | **empate** |
| **expansiva (toda la historia)** | **0** | **0** | — | **referencia** |
| v18 | −3.3 | −1.80 | 0.07 | empate |
| sincovid | −4.95 | −2.70 | 0.007 | pierde |
| sin2020 | −13.2 | −7.2 | <0.001 | pierde |
| **desde_202003** | **−15.4** | **−8.4** | **<0.001** | **pierde** |
| v6 | −35.8 | −19.5 | <0.001 | pierde |
| estacional | −53.4 | −29.0 | <0.001 | pierde |

**Nadie le gana a expansiva** (el mejor, sin_meses_fantasma, z=1.5 → empate). Todos los recortes de historia y controles **pierden con |z| enorme**.

## 2. Walk-forward completo (gap1, 3 folds) — ruido ≈ 1.25 M
Mismo veredicto: el tope es expansiva/v24/sin_meses_fantasma en empate (mejor z=1.76, p=0.08). **Novedad honesta:** con el fold 202105 adentro, los recortes de campaña (`drop_202103`, `drop_202103_202105`, `sin_etiquetas_atipicas`) **pierden levemente** (z=−2.63, p=0.008) — sacar 202103 cuando el test es 202105 saca un mes útil.

## 3. Escenario del SUBMIT (gap0, train llega hasta 202105) — ruido ≈ 3.74 M

| Estrategia | dif vs exp (M) | z | p | Veredicto |
|---|---|---|---|---|
| **sin_etiquetas_atipicas** | **+28.6** | **7.65** | **<0.001** | **GANA** |
| **drop_202103_202105** | **+22.0** | **5.88** | **<0.001** | **GANA** |
| **drop_202105** | **+20.9** | **5.59** | **<0.001** | **GANA** |
| drop_202006 / drop_meses_zombi | +5.5 | 1.47 | 0.14 | empate |
| expansiva | 0 | 0 | — | referencia |
| (resto) | <0 | | <0.05 | pierde |

Cuando los meses atípicos de campaña (**202103, 202105**) están en el train, sacarlos **gana con z = 5.6 a 7.6** → sólido.

---

## Conclusión
1. **No se rechaza H0:** usar toda la historia es estadísticamente tan bueno como el mejor recorte (todos los "ganadores" del walk-forward están en empate, |z|<2).
2. **La apuesta forense falló con contundencia:** `desde_202003` pierde con **z=−8.4**. Más datos > pureza de régimen.
3. **Única diferencia real y accionable:** sacar `202103`+`202105` del train **solo** en el escenario del submit (gap0, **z≈6**). En el walk-forward normal no ayuda (esos meses caen en el gap) e incluso molesta si el test es 202105.
4. **Para 202108:** toda la historia **menos {202103, 202105}** (o la versión agresiva `sin_etiquetas_atipicas`), a confirmar con la config de la BO.

*Salidas: `signif_gap1_sin202105.csv`, `signif_gap1.csv`, `signif_gap0.csv`, `signif_folds.csv`.*

---

# Anexo — Re-corrida para tests fehacientes (Wilcoxon + bootstrap)

## ¿Por qué no alcanza el test "a ojo"?
El z de arriba es una **aproximación normal pareada**: usa el desvío entre semillas como error estándar y asume normalidad de la ganancia. Es útil para ordenar, pero tiene tres debilidades para un informe formal:

1. **La ganancia no es normal** (es una suma truncada sobre un ranking) → el z y su p-valor son aproximados.
2. **Solo usa el ruido entre semillas.** La fuente de incertidumbre más grande es en realidad **qué clientes cayeron en el mes de test**, que el z no ve.
3. **El screening guardó solo media + sd por fold**, no los valores por semilla ni las probabilidades → no se puede correr nada más fino con esos CSV.

Por eso se justifica una **re-corrida que persista los datos crudos** (ganancia por semilla y probabilidad por cliente) y habilite dos tests estándar y defendibles.

## Qué agrega la re-corrida
Mismo pipeline y baseline, **sin cambiar ninguna decisión de modelado** — solo guarda lo que antes se descartaba:

- **`signif_semillas.csv`** — ganancia de **cada semilla** por estrategia y fold → habilita el **Wilcoxon signed-rank pareado**.
- **`probs_<T>_<tipo>.csv`** — **probabilidad por cliente** del fold de test → habilita el **bootstrap pareado sobre clientes**.

## Los dos tests
**(A) Wilcoxon signed-rank pareado por semilla** (no paramétrico, no asume normalidad). Cada estrategia vs expansiva, pareando por semilla. Corrección por comparaciones múltiples: **Holm** y **Benjamini-Hochberg (FDR)** — sin esto, con muchas estrategias algún "ganador" sale por azar.

**(B) Bootstrap pareado sobre clientes** (2.000 remuestreos con reemplazo de los clientes del fold, **los mismos** para ambas estrategias). Da un **IC 95% de la diferencia de ganancia**: si el IC **excluye 0**, la diferencia es real. Captura la incertidumbre del mes de test, que es la que domina.

> Recomendación: correr la re-corrida con **más semillas** (NSEEDS ≥ 15) para darle potencia al Wilcoxon, y sobre un **subconjunto de candidatas** (las ganadoras de gap0 + controles negativos) para acotar costo. La confirmación final de la candidata se corre además con la **config de la BO del baseline**.

## Cómo se corre

Dos scripts: **`run_comp02_meses_signif_run.R`** (re-corrida pesada, en la VM) y **`run_comp02_meses_signif_test.R`** (tests, liviano, en cualquier lado).

### Paso 1 — re-corrida en la VM (las 24 estrategias, config liviana 256/1500)
Subir `run_comp02_meses_signif_run.R` a la VM y lanzar con `NSEEDS=8` (≥8 para que el Wilcoxon pueda dar p<0.05):
```bash
cd ~
NTHREAD=8 DMEYF_CRUDO=~/competencia_02_crudo.csv NSEEDS=8 \
  nohup Rscript ~/run_comp02_meses_signif_run.R > ~/comp02_meses_signif.log 2>&1 &
RPID=$!; disown; echo "lanzado PID=$RPID"
```
Watcher (marca el fin y re-sube los CSV al bucket):
```bash
( while kill -0 $RPID 2>/dev/null; do sleep 60; done
  echo "DONE $(date)" > ~/DONE_COMP02_MESES_SIGNIF
  for f in ~/exp_comp02_meses_signif/*.csv; do gcloud storage cp "$f" gs://agustin_lovrich_buckito2026/dmeyf_comp02/meses_signif/; done
) >/dev/null 2>&1 & disown
```
Chequear que arrancó (a los ~2 min; tiene que decir `features para entrenar: 762`):
```bash
tail -15 ~/comp02_meses_signif.log
```
Tiempo: las 24 con `NSEEDS=8` ≈ **37–42 h**. Sale `~/DONE_COMP02_MESES_SIGNIF` y los CSV en `.../dmeyf_comp02/meses_signif/`.
Salidas de la re-corrida: `signif_semillas.csv` (ganancia por semilla), `probs_<T>_<tipo>.csv` (prob por cliente), `signif_meta.csv`.

### Paso 2 — tests (liviano)
Con los CSV de la re-corrida (en la VM o bajados localmente):
```bash
SIGNIF_DIR=~/exp_comp02_meses_signif Rscript run_comp02_meses_signif_test.R
```
Salidas: `test_wilcoxon.csv` (Wilcoxon pareado por semilla + p ajustado BH) y `test_bootstrap.csv` (IC 95% por bootstrap sobre clientes).

## Hipótesis que confirma o refuta
- **H0 (toda la historia):** el Wilcoxon debería dar `empate` (p_holm > 0.05) para las candidatas del walk-forward → ratificaría que ningún recorte le gana.
- **Señal de campaña:** `drop_202103_202105` / `sin_etiquetas_atipicas` deberían dar **GANA** en el bootstrap del fold **gap0** (IC 95% > 0) → justificaría sacarlos para el submit 202108.
- **Apuesta forense:** `desde_202003` debería dar **PIERDE** (p_holm < 0.05, IC < 0) → cierra que más datos > pureza de régimen.
