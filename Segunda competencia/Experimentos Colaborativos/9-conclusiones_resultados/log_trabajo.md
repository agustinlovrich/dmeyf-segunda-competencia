# log_trabajo.md — Cronología completa de la ronda "meses que perjudican" (2026-11-15 12:10 → 2026-11-16 ~04:30)

Reloj de 24 h: arranca con la fila 0 de `resultados.csv` (12:10 del 15/11) y vence el 16/11 a las 12:10. Horas en hora local de la máquina.

## 1. Entorno y preparación (12:10 – 13:17, 15/11)
| Hora | Qué se hizo | Resultado / archivo |
|---|---|---|
| 12:10 | Inicio. Lectura del prompt y de las 6 carpetas: scripts R, todos los CSV de resultados y documentos cortos (`baselines_comp02.md`, `comparativa_agus_nico.md`, `doc_signif_meses.md`, `informe_final_signif_pool.md`, `doc_curva_dano_meses.md`, `como_llegamos_a_shapley_meses.md`, carpetas 7 y 8). | Síntesis numérica en `regla.md` §1 y `conclusiones` §1–3 |
| 12:15 | Chequeo del entorno: no hay `gcloud` ni claves SSH (la VM de 28 GB no es alcanzable); PC con 7,4 GB de RAM, 16 hilos lógicos, R 4.5.2 + lightgbm 4.7 (sin arrow/duckdb), Python con duckdb 1.5. Los scripts R previos cargan ~28 GB → no corren acá. | Decisión: materializar el pipeline fijo con DuckDB fuera de memoria |
| 12:18 | Prueba de que LightGBM en R carga un dataset desde archivo y lo recorta por filas (`lgb.slice.Dataset`); la recarga del binario exige repetir `max_bin`. | OK |
| 12:22 | `run_comp02_materializar_fe.py`: crudo → DuckDB (4.707.495 filas, 32 meses), `clase_ternaria` por calendario (BAJA+1 19.621 / BAJA+2 19.955 / CONTINUA 4.338.924, iguales a la carpeta 7), DQ todo-0-sin-NA por mes (47 en 202006, 14 en 201910, …: igual a la tabla previa), FE lags/deltas 1 y 2 en 4 bloques de 38 variables (762 features). | `C:/Users/agust/Downloads/comp02_fe762/fe_block_*.parquet` |
| 12:31 | **Error**: el join de los 4 bloques se quedó sin memoria (2,6 GB). Reescrito: filtrar cada bloque por separado, ordenar y unir por posición con chequeo de claves. | Relanzado 12:42 |
| 12:45–12:52 | Pool undersampleado (todos los BAJA + 10 % de CONTINUA por hash desde 100193): 473.200 filas; tests 202104/202105/202106/202108 completos. | `pool_train.csv` (1,7 GB), `test_<mes>.csv` |
| 12:55 | **Error**: los archivos `_meta` se escribieron sin orden (DuckDB con `preserve_insertion_order=false`); regenerados desde las claves de cada CSV, 0 inconsistencias de etiqueta. | OK |
| 12:52–13:13 | `run_comp02_poda_meses.R` (misma estructura que `run_comp02_curva_dano.R`: PRM, semillerío de primos, fijos, folds gap1+gap0, cache de predicciones). Corrida de calibración: 1 semilla, fold gap1 202106 → AUC 0,9153, gan_max 505,4, @10k 490,6 (VM: 502,5 / 491,7). **14 min por fit** (VM: ~9). Benchmark de hilos: 8/12/16 ≈ igual; se usan 12. | Decisión: 3 semillas por iteración (anotado en `regla.md`) |
| 13:15 | `regla.md` (hallazgos numéricos + regla anti-cherry-picking) y `resultados.csv` fila 0 escritos antes de la iteración 1. | — |

## 2. Iteraciones (13:17 del 15/11 – 03:51 del 16/11)
| It. | Reloj | Qué se hizo | Resultado | Decisión |
|---|---|---|---|---|
| 1 | 13:17 → 15:22 | Sacar 202105; gap0 + futuro (los folds gap1 no cambian). 9 fits (≈124 min). | gap0 495,3 vs 469,4 (+25,9 M), t 14,7, AUC 0,9155 vs 0,9139 | **mantenido** |
| — | 15:22–16:10 | Fila 1 registrada; `resultados_detalle.csv` creado; **límite de uso de la sesión**: la iteración 2 quedó corriendo sola. | — |
| 2 | 17:11 → 21:37 | Sacar además 202006; 4 folds + futuro. A las 17:10 se comprobó que el proceso R había muerto con el cierre de la sesión anterior (perdió ~12 min); relanzado desatachado. Se cambió la clave del cache para que conjuntos de meses iguales compartan el fit (verificado: gap1 202106 = gap0 sin 202105, resultados idénticos). Se escribieron `decidir_iteracion.py` (regla mecánica) y `encadenar_iteraciones.py`. **A las 19:39 la corrida murió de nuevo**: edité el script R mientras Rscript lo leía (lee de a expresiones) y se corrompió; relanzado 20:57 con los 4 folds desde cache (solo recalculó el futuro). 15 fits (≈191 min, 78 min perdidos). | gap0 −1,8; 202106 −1,8; 202105 −2,3; 202104 +0,2 | descartado |
| — | 17:40 | Pedido del usuario: no correr la confirmación con la BO 2048/4096; usar 16 hojas / 15 árboles / hess 50 / lr 0,81. Anotado en `regla.md`; `LR` agregado como variable de entorno. | — |
| 3 | 21:37 → 23:34 | Sacar 202103 en vez de 202006 (prueba de `{202103, 202105}`); 9 fits (≈116 min). | gap0 −0,4; **202105 −10,5 (t −14,3)** | descartado |
| — | 22:40–22:50 | Pedido del usuario: probar "desde 202103" y "desde 202102" (iteraciones 6 y 7); luego descartó la 7. Encadenado tras la confirmación. | `regla.md` |
| 4 | 23:34 → 02:21 | Sacar además 202011 (phi mínimo de Shapley); 12 fits (≈167 min). | gap0 −2,6 (t −2,7); 202105 −4,1; 202104 −0,1 | descartado; **vigente final = sin 202105** |
| — | 00:05–00:10 | Pedido del usuario: confirmación también con {202103, 202105} (5b) y {202102–202105} (5c). | encadenado |
| 5 | 02:21 → 02:29 | Confirmación config pedida, 10 semillas, 4 folds + futuro: sin 202105 vs expansiva. 50 fits (7,5 min). | gap0 457,5 vs 428,9 (+28,6); gap1 idénticos; sd entre semillas 28–33 M | confirma la dirección |
| 5b | 02:29 → 02:34 | Ídem sin {202103, 202105}. 30 fits. | gap0 +31,1 vs expansiva (+2,5 vs it. 5, dentro del ruido); 202105 −2,2 | no se distingue de la 5 |
| 5c | 02:34 → 02:40 | Ídem sin {202102–202105}. 40 fits. | gap0 +23,9; gap1 −4,7 / −9,9 / −11,8 | peor en los 4 folds |
| 6 | 02:41 → 03:51 | Sacar 202103–202106 (pedido del usuario); 6 fits (≈70 min). | gap0 +4,9 de meseta pero AUC 0,9142 vs 0,9155 y @10k −9,9; 202105 −10,5 | descartado |
| — | 03:20–03:25 | Propuse 3 corridas extra (submit con 10 semillas, control "sacar T−1", contingencia sin 202106); el usuario las descartó. | `regla.md` |

## 3. Tests estadísticos (00:30 – 04:30, 16/11)
`run_comp02_poda_signif_test.R` (calcado de la carpeta 4): bootstrap pareado sobre clientes (IC 95 %) y Wilcoxon por semilla. Primera corrida (it. 1–3, B = 2.000) ≈ 65 min en paralelo con la iteración 4; segunda (it. 4, 5, 5b, 5c, B = 1.000); tercera (todas, B = 1.000) para dejar los CSV definitivos en `10-iteraciones_poda_meses/resultados/signif/`. Resultado: sacar 202105 GANA (+26,0 [12,6; 40,0] liviana; +28,6 [12,3; 44,4] config pedida); el resto empata, y sacar 202103 PIERDE en el fold 202105 (−10,5 [−17,9; −4,6]). El Wilcoxon por semilla no tiene potencia con 3 semillas y, con 10, el ruido de la config pedida (sd ≈ 30 M) lo deja en empate.

## 4. Documentación
* `9-conclusiones_resultados/regla.md`: hallazgos numéricos de las 6 carpetas, regla de decisión, y 7 anotaciones de cambios (3 semillas; iteración 1 solo gap0; regla mecánica y clave de cache; config de confirmación pedida; extensión iteración 6 y descarte de la 7; propuestas extra descartadas).
* `9-conclusiones_resultados/resultados.csv`: filas 0, 1, 2, 3, 4, 5, 5b, 5c y 6 (prompt, hipótesis, auc, ganancia_meseta, envios, script, resultado); `resultados_detalle.csv`: métricas por fold de cada iteración.
* `9-conclusiones_resultados/conclusiones_meses_que_perjudican.md`: §1 síntesis de las 6 carpetas, §2 por qué fracasan los recortes masivos, §3 convergencia LOMO × Shapley × curva de daño, §4 iteraciones (modalidad, tabla por iteración, confirmaciones, tests, resumen con AUC/ganancia/tiempo, recomendación), §5 meses sospechosos del dataset (documentado, sin correr).
* `10-iteraciones_poda_meses/`: `run_comp02_materializar_fe.py`, `run_comp02_poda_meses.R` (+ `_v2` tolerante a correr sin folds, no usado), `decidir_iteracion.py`, `encadenar_*.py`, `run_comp02_poda_signif_test.R`, `resultados/iterNNN/` (poda_folds, poda_resumen, poda_parametros, veredicto, pred_*), `resultados/cache/` (predicciones por semilla de cada conjunto de meses), `resultados/signif/`, logs de cada corrida.
* Datos materializados: `C:/Users/agust/Downloads/comp02_fe762/` (parquet por bloque, pool binned, tests).

## 5. Tiempos de cómputo
| Bloque | Fits | CPU (min) |
|---|---|---|
| Materialización (DuckDB) | — | ≈30 (dos lanzamientos) |
| Calibración | 1 | 15 |
| Iteraciones 1–4 y 6 (liviana, 3 semillas) | 51 (+12 perdidos en la corrida caída) | ≈670 (+150 perdidos) |
| Confirmaciones 5, 5b, 5c (config pedida, 10 semillas) | 120 | ≈18 |
| Tests de bootstrap | — | ≈120 |
| **Total** | **184** | **≈ 14 h de CPU en 16,3 h de reloj** |

## 6. Iteración 7 (hipótesis nueva del usuario: sacar todo 2021) — 16/11
| Hora | Qué pasó |
|---|---|
| 04:45 | Cierre del pipeline original (6 iteraciones + 3 confirmaciones + tests). |
| ~04:50 | El usuario pide probar la "poda de cola reciente": sacar todo 2021 contra el vigente (sin 202105). Se preparó el lanzamiento, pero **la máquina entró en suspensión** hasta las 11:06. |
| 11:06 | La iteración 7 arranca realmente (PID 21792, `run_comp02_poda_meses_v2.R`, DROP 202101–202106, 3 semillas). El vigente sale del cache; el primer fit nuevo es train 201901–202012 (sirve para gap1 202106 y gap0). |
| 12:10 | Vence el reloj de 24 h: se registra lo que haya terminado y el resto queda marcado como no corrido. |
| 11:43 | Primer conjunto de la iteración 7 listo (train 201901–202012 → test 202106, 3 semillas, 37 min): meseta 488,4 vs 495,3 (−6,9 M), AUC 0,9107 vs 0,9155, t pareado −7,0. **Descartada; la hipótesis de poda de cola reciente se rechaza.** Fila 7 registrada; conclusiones §4.1, §4.3, §4.5, §4.6 y §4.8 actualizadas. |
| 11:45–11:55 | El usuario pidió repetir la comparación (todo 2021 vs 202103–202105) con 10 semillas y Wilcoxon; se preparó la cadena y la canceló antes de que arrancara ("Ok no"). |
| 12:10 | Vence el reloj. Los folds 202105 y 202104 y el futuro de la iteración 7 siguen corriendo en segundo plano (se completan solos en ~2 h en `resultados/iter007/`), pero no forman parte de la decisión ni de los documentos. |
| 13:53 | Iteración 7 completa (no se cortó, por pedido del usuario): fold 202105 −19,4 M (AUC 0,8959 vs 0,9033), fold 202104 −5,8 M, futuro sin 2021 generado (`iter007/pred_202108_future.csv`). Pierde en los 4 folds. |
| 13:53 | Arranca la comparación con 10 semillas pedida por el usuario (fuera del reloj): iteración 8 (sin todo 2021) e iteración 9 (sin 202103–202105), fold gap0, contra el vigente con 10 semillas, y Wilcoxon + bootstrap entre las tres (`run_comp02_wilcoxon_pares.R`). ~18 min por fit con 10 semillas (30 fits ≈ 8 h). |
| 18:19 | **La sesión se cortó de nuevo** y con ella los procesos: la iteración 8 estaba en la semilla 9/10 de la candidata (sin 2021); el vigente con 10 semillas había quedado en cache. Se relanza la cadena (8 → 9 → Wilcoxon) a las 18:20: la 8 recomputa las 10 semillas de la candidata (~2 h), la 9 otras 10 (~2 h). Fin estimado ~22:30. |
| 20:22 | Iteración 8 (sin todo 2021, 10 semillas, gap0) terminada: 485,7 vs 492,8 (−7,1 M), AUC 0,9106 vs 0,9155, Wilcoxon p 0,002. |
| 22:34 | Iteración 9 (sin 202103–202105, 10 semillas, gap0) terminada: 500,9 vs 492,8 (+8,1 M de meseta; +5,1 por semilla, p 0,006) pero AUC 0,9139 vs 0,9155, −7,7 M a 10.000 envíos (p 0,61) y bootstrap [−5,6; 19,8]. Comparación 8 vs 9: −12,6 M por semilla (p 0,002), bootstrap [−26,3; −1,4]. Filas 8 y 9 registradas; `wilcoxon_8_vs_9.csv` copiado a `9-conclusiones_resultados/`. |
| 22:40 | Figuras (`figuras/f1`–`f7`, generadas por `armar_figuras.py`) y `presentacion_meses_que_perjudican.md` (storytelling, epígrafes con referencia a las conclusiones, tablas comparativas) terminados. Nada queda corriendo. |
| 23:30 | Figuras rehechas a pedido del usuario ("más funcionales"): una idea por figura, una serie acentuada y el resto en gris, banda placebo ±5 M visible, etiquetas solo donde cambian la lectura; se agregó la Figura 0 (el número) y se reemplazaron el mapa de calor por un gráfico por fold y el scatter de la confirmación por rombo + puntos. Epígrafes y referencias actualizados en `presentacion_meses_que_perjudican.md`. |
| 00:20 (17/11) | Tercer juego de figuras, formato de informe (títulos descriptivos, nota y fuente al pie, Arial, azul marino/gris/rojo): forest plot con columnas numéricas, curva acumulada con panel de diferencia, tabla sombreada por fold, tabla de evidencia por mes de 2021, escalera de daño, cajas por semilla, pares con 10 semillas y cronología de corridas (`figuras/g1`–`g8`). Presentación actualizada. |
