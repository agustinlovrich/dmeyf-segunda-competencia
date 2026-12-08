# Comp02 — Tests fehacientes pooleando dos corridas (Agus + Nico)

Informe final de significancia del ángulo **"meses de entrenamiento"**. Junta las re-corridas de `run_comp02_meses_signif_run.R` de **dos primigenias distintas** (Agus 100193, Nico 765461) y corre los dos tests estándar sobre los datos unificados. Script: `run_comp02_meses_signif_pool.R`. No reentrena nada.

## Cómo se poolea (y por qué suma)
Las dos corridas son **idénticas en todo salvo la semilla** (primigenia). Eso las vuelve réplicas independientes: lo que aparece en las dos es señal; lo que cambia es ruido. El pooling las une sin mezclar mal:

- **Wilcoxon:** se paran los pares por `(fuente, seed_idx)` → **8 de Agus + 8 de Nico = 16 pares** por estrategia. Nunca se cruzan semillas de personas distintas (eso sería un producto cartesiano inflado). Más pares = más potencia.
- **Bootstrap:** por fold se **promedia la probabilidad por cliente** entre las dos fuentes → un **ensemble de 16 semillas**, y se remuestrean los clientes (B=2000, los mismos índices para la estrategia y para expansiva).

Métrica: **ganancia a corte fijo 10.000** (honesta, no el argmax oráculo). Referencia: **expansiva** (toda la historia). Corrección por comparaciones múltiples: **Benjamini-Hochberg** (`p_ajust`).

---

## (A) Wilcoxon signed-rank pareado — 16 pares

### Walk-forward honesto (gap1, sin el fold atípico 202105)
**Nadie le gana a toda la historia.** No hay un solo `GANA`.

| Estrategia | dif media (M) | p_ajust | Veredicto |
|---|---|---|---|
| sin_meses_fantasma | +0.38 | 0.49 | empate |
| v24 | −0.07 | 0.88 | empate |
| drop_202103 / drop_202103_202105 | −0.10 | 0.88 | empate |
| drop_202006 | −0.96 | 0.49 | empate |
| **expansiva (ref.)** | **0** | — | **referencia** |
| drop_202006_lags | −2.54 | 0.004 | PIERDE |
| sin_etiquetas_atipicas | −3.95 | 0.002 | PIERDE |
| desde_201906 | −4.98 | 0.002 | PIERDE |
| sincovid | −7.87 | 0.001 | PIERDE |
| **desde_202003** | **−21.6** | **0.001** | **PIERDE** |
| v6 / mismo_trim / desde_202010 | −32 a −36 | <0.001 | PIERDE |
| estacional (control −) | −54.7 | <0.001 | PIERDE |

El tope sigue siendo expansiva: el mejor recorte (`sin_meses_fantasma`) empata (p_ajust 0.49). Con 16 pares, el test ya separa del ruido a cosas que "a ojo" parecían empate (`sin_etiquetas_atipicas`, `desde_201906` ahora **pierden**).

### Walk-forward completo (gap1, 3 folds)
Mismo veredicto: nadie supera a expansiva (mejor = `drop_202006` +0.32, empate). **Novedad honesta:** con 202105 adentro, `drop_202103` / `drop_202103_202105` **pierden** (−2.57, p_ajust 0.016) — sacar 202103 cuando el test es 202105 saca un mes útil.

### Escenario del SUBMIT (gap0, train llega hasta 202105) — acá sí hay ganadores
| Estrategia | dif media (M) | p_ajust | Veredicto |
|---|---|---|---|
| **drop_202105** | **+35.6** | **0.001** | **GANA** |
| **drop_202103_202105** | **+35.4** | **0.001** | **GANA** |
| **sin_etiquetas_atipicas** | **+33.3** | **0.001** | **GANA** |
| **drop_202006** | **+10.2** | **0.001** | **GANA** |
| **drop_meses_zombi** | **+6.7** | **0.003** | **GANA** |
| sin2020 / sincovid | +3 / +0.5 | 0.31 / 0.84 | empate |
| **drop_202103 (solo)** | **−6.5** | **0.095** | **empate** |
| desde_202003 | −22.8 | 0.001 | PIERDE |

---

## (B) Bootstrap pareado sobre clientes (ensemble de 16 semillas), por fold
IC 95% de la diferencia de ganancia vs expansiva. Si el IC **excluye 0**, la diferencia es real.

### Fold del submit (202106_gap0)
| Estrategia | dif obs (M) | IC95 | Veredicto |
|---|---|---|---|
| **drop_202103_202105** | **+38.5** | **[18.7, 57.2]** | **GANA** |
| **sin_etiquetas_atipicas** | **+36.3** | **[17.6, 53.9]** | **GANA** |
| **drop_202105** | **+33.0** | **[16.5, 50.6]** | **GANA** |
| drop_202006 | +13.2 | [1.1, 23.1] | GANA (al filo) |
| drop_meses_zombi | +4.4 | [−9.9, 16.5] | empate |
| desde_202003 | −15.4 | [−35.2, −2.2] | PIERDE |
| desde_202010 | −35.2 | [−57.2, −16.5] | PIERDE |

### Folds de walk-forward (202104 / 202105 / 202106 gap1)
Ningún recorte le gana a expansiva en ningún fold: todo el cluster de arriba da **empate** (IC cruzan 0). Los recortes grandes y los controles pierden con IC muy por debajo de 0 (p.ej. 202106_gap1: `v6` −60.5 [−86.9, −39.6], `estacional` −52.8 [−81.4, −25.3]). En 202105 (fold atípico), `drop_202103_202105` da **PIERDE** (−15.4 [−23.1, −1.1]) — vuelve a confirmar que sacar 202103 molesta cuando el test es 202105.

---

## Conclusión (los dos tests coinciden)

1. **No se rechaza H0.** En el walk-forward, **toda la historia es estadísticamente insuperable**: ningún recorte le gana ni con Wilcoxon (16 pares) ni con bootstrap (IC 95%). Todos los "ganadores" del screening estaban dentro del ruido.

2. **La apuesta forense falló con contundencia.** `desde_202003` pierde en los dos tests (Wilcoxon −21.6 M p_ajust 0.001; bootstrap IC por debajo de 0). **Más datos > pureza de régimen.** Lo mismo las ventanas cortas y la estacionalidad.

3. **Única señal real y accionable — solo en el fold del submit (gap0):** sacar los meses atípicos de campaña **gana** con p_ajust ≈ 0.001 y con IC 95% que excluye 0. Hallazgo afilado por el pooling: **el mes tóxico es 202105, no 202103** — `drop_202105` solo (+35.6 / +33.0) rinde igual que `drop_202103_202105`, mientras que `drop_202103` solo **no ayuda** (empate). Sacar 202103 incluso molesta cuando el test es 202105.

### Recomendación para el submit 202108
Entrenar con **toda la historia menos {202103, 202105}** (equivalente: `sin_etiquetas_atipicas`), que es la ganadora robusta del fold gap0 en ambos tests. Si se quisiera el recorte mínimo, **sacar solo 202105** da la misma ganancia. Confirmar el número final con la config de la BO del baseline (acá se usó la liviana 256/1500, que sirve para las diferencias relativas pero no para el nivel absoluto del submit).

---

*Fuentes: `resultados_signif_agus/` y `resultados_signif_nico/` (cada una: `signif_semillas.csv`, `probs_<T>_<tipo>.csv`, `signif_meta.csv`). Salidas: `test_wilcoxon_pool.csv`, `test_bootstrap_pool.csv`. Script: `run_comp02_meses_signif_pool.R`.*
