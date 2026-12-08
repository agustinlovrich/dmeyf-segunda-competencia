# regla.md — Regla anti-cherry-picking para la poda de meses (comp02, ángulo "meses de entrenamiento")

Escrita el 2026-11-15 antes de correr la iteración 1. Reloj de 24 h: arranca con la fila 0 de `resultados.csv` (2026-11-15 12:10) y vence el 2026-11-16 12:10.

## 1. Hallazgos numéricos de las 6 carpetas (lo que fija la regla)

### 1.1 Baseline y "el volumen manda" (carpetas 1, 2, 4)
| Fuente | Qué midió | Número clave |
|---|---|---|
| `1-preliminar` (BO 2048/4096, 10 semillas, gap1) | expansiva vs ventanas/recortes | expansiva 454,1 M media de 3 folds (gan_max); v24 447,7; v12 441,7; v6 429,8; estacional 392,3. AUC exp 0,9327 |
| `2-meses_todo` (liviana 256/1500, 5 semillas, Agus + Nico) | 24 estrategias, gap1 sin 202105 | nadie supera a expansiva fuera del ruido (±4 M); desde_202003 −15,4 / −18,1; v6 −35,8 / −28,6; estacional −53,3 / −50,6 |
| `4-signif` pool (16 pares Wilcoxon + bootstrap clientes) | tests fehacientes | gap1: ningún GANA (mejor: sin_meses_fantasma +0,38, p_adj 0,49). desde_202003 PIERDE −21,6 (p_adj 0,001). gap0: drop_202105 +35,6 GANA, drop_202103_202105 +35,4, sin_etiquetas_atipicas +33,3, drop_202006 +10,2 (p_adj 0,0012), drop_meses_zombi +6,7; drop_202103 solo −6,5 (empate) |
| `3-perjudican` placebos (5 semillas) | sacar 2 o 6 meses sanos | banda placebo: 202104 [−1,6; +6,2], 202105 [−0,5; +3,5], 202106 gap1 [−7,3; −0,2], 202106 gap0 [−19,0; −5,3]. Ruido de una diferencia entre semillas: 1,0–2,3 M |

**Conclusión firme:** no se rechaza H0 (toda la historia ≥ cualquier recorte) en walk-forward gap1. Ventanas cortas, estacionalidad y `desde_202003` están cerrados.

### 1.2 Ranking algorítmico de meses dañinos (carpetas 3, 5, 6)
| Mes | LOMO carpeta 3 (10 sem., test 202106, dif pareada / t) | Shapley carpeta 6 (phi, M; rank 1 = más tóxico de 28) | Curva de daño carpeta 5 (salto al sacarlo, gap0 fijo / gap1 fijo) | Screening gap0 (carp. 3 / 2-Agus / 2-Nico / 4-pool) | Veredicto a priori |
|---|---|---|---|---|---|
| **202105** | no es jugador (train ≤ 202104) | no es jugador | k=9: **+28,6** / 0,0 (único salto fuera del ruido) | +20,7 / +20,9 / +39,6 / **+35,6 GANA** (bootstrap +33,0 [16,5; 50,6]) | **Top-1** |
| **202006** | −1,61 / −1,7 (no se distingue; el 2° menos valioso de los 28 por t) | 15,91 (rank 11) | k=1: +7,7 / −1,9 | +1,8 / +5,5 / +12,1 / **+10,2 GANA** (bootstrap +13,2 [1,1; 23,1]) | **Top-2** (señal débil pero consistente en gap0, neutra en gap1) |
| 202103 | −3,56 / −3,7 (sacarlo cuesta) | 19,84 (rank 21: **por encima de la mediana**, no tóxico) | k=10: 0,0 / −2,4 (fold 202105 −5,5) | −15,6 / −18,7 / +3,3 / −6,5 empate; combinado con 202105 no suma (+35,4 vs +35,6); gap1 3 folds PIERDE −2,57; bootstrap fold 202105 −15,4 PIERDE | **No dañino por sí mismo**: entra solo como sustitución a testear del slot 2 (la hipótesis `{202103,202105}` del conocimiento firme) |
| 202011 | −3,58 / −5,6 (sacarlo cuesta) | **10,06 (rank 1, el phi más bajo)** | no está en el orden de daño | zombi (202011–202102): +6,7 GANA gap0 pero −11,6 PIERDE gap1 | Candidato **Top-3 por Shapley**, con evidencia contradictoria |
| 202002 / 202003 | −0,51 / −0,35 (los que menos aportan) | 15,52 / 14,10 (rank 7 / 4) | k=4: −14,3 / −3,3 (202002) | drop_cuarentena −10,4 gap0, −2 a −3 gap1; carpeta 7 drop_202002: −1,1 gap0, +0,7 gap1 | No candidatos: sacarlos pierde en todos los folds |
| 201910, 201905, 202009, 202010, 202102, 201904 | todos "ayudan" o no se distinguen | 15,8–22,4 | curva de daño plana (±3 M) hasta k=6; k=7 (202102) baja el AUC | — | No candidatos |

**Lectura conjunta:** no existe ningún mes con Shapley negativo ni con aporte marginal negativo en walk-forward gap1 (los 28 phi son positivos y las 28 diferencias LOMO son ≤ 0). El daño aparece **solo cuando los meses recientes entran al train** (fold gap0 = escenario del submit): ahí el único salto fuera de la banda placebo es 202105, y el único secundario que repite signo en las cuatro fuentes es 202006. El elbow de la curva de daño está en k=9 (202105); agregar 202103 (k=10) no suma en gap0 y resta en gap1.

### 1.3 Elbow esperado
Con esa evidencia, la hipótesis central a demostrar es: **el óptimo frena en 1 o 2 meses** (202105 seguro; 202006 a confirmar) y un tercero (202103 o 202011) ya no suma o destruye valor.

## 2. Qué cambia en esta ronda (entorno) y cómo se mide
* La VM de 28 GB no está disponible; esta máquina tiene 7 GB. El bloque fijo "clase_ternaria + DQ + FE 762 + undersampling 0,1" se materializó UNA vez con DuckDB (`10-iteraciones_poda_meses/run_comp02_materializar_fe.py`), idéntico al bloque R de las carpetas previas. El script de iteración `run_comp02_poda_meses.R` mantiene PRM, semillerío de primos desde 100193, fijos de LightGBM, folds gap1 (202106/202105/202104) + gap0 (202106) y config liviana 256/1500, como `run_comp02_curva_dano.R`.
* **Undersampling fijo** (derivado de la primigenia), mismo subconjunto para todas las estrategias: la comparación es pareada.
* Cada iteración entrena **vigente y candidata en el mismo entorno** (la referencia local no se toma de la VM): las decisiones se basan en la diferencia pareada local. Los números de la VM (fila 0) son el punto de partida histórico.
* **`ganancia_meseta`**: máximo de la curva de ganancia suavizada con media móvil centrada de 2.001 envíos (criterio de la cátedra); `envios` = envíos de ese máximo. Se reportan además `gan_max`, `gan@10000` y `gan_vent` (9.000–14.000) para comparar con las carpetas previas. AUC con BAJA+2 como clase positiva.
* En `resultados.csv` el `auc`/`ganancia_meseta`/`envios` de cada fila son los del **fold gap0 (test 202106, train ≤ 202105)**, el único donde actúan los meses candidatos y el espejo del submit (train ≤ 202106 → 202108). El detalle de los 4 folds está en `resultados_detalle.csv` y en `10-iteraciones_poda_meses/resultados/iterNNN/poda_folds.csv`.

## 3. Regla de decisión (fijada antes de la iteración 1)
Una iteración saca o repone **un solo mes** respecto del vigente. Se calcula, en cada fold donde el cambio altera el train ("fold afectado"), la diferencia de `ganancia_meseta` candidata − vigente con el semillerío promediado y la diferencia pareada semilla contra semilla (`dif_par`, `t_par`).

**`mantenido` si y solo si se cumplen las tres:**
1. **Señal fuera del ruido y de los placebos en el fold decisivo (gap0 202106):** `dif_meseta ≥ +5 M` (supera la banda placebo de la carpeta 3, cuyo máximo en gap0 fue −5,3 M, y más de 2× el ruido de semillas de 2,3 M) **y** `t_par ≥ 2` (mismo umbral que el LOMO de la carpeta 3).
2. **Sin daño en walk-forward:** en ningún fold gap1 afectado la candidata pierde más que la banda placebo de ese fold (202104: −1,6; 202105: −0,5; 202106: −7,3 → se usa el umbral uniforme −5 M) con `t_par ≤ −2`. Si el cambio no altera ningún fold gap1 (caso 202105), este punto se da por cumplido y se apoya en que la carpeta 4 ya mostró que no hay costo.
3. **Respaldo previo:** el mes tiene evidencia de daño en al menos dos de las carpetas 3, 4, 5 y 6 (tabla 1.2). No se prueban meses sin ese respaldo (prohibido cherry-picking).

Todo lo demás es `descartado`, incluidos los empates (parsimonia: ante la duda se conserva el mes, porque "el volumen manda"). Un candidato probado como sustitución (p. ej. 202103 en lugar de 202006) se mantiene solo si supera al vigente con la misma regla; no basta con empatar.

**Orden de las iteraciones (poda secuencial guiada por el ranking, un cambio por vez):**
1. Top-1: sacar 202105.
2. Top-2: sobre el vigente, sacar 202006.
3. Sustitución del slot 2: sacar 202103 en vez de 202006 (prueba directa de `{202103, 202105}`).
4. Top-3: sobre el vigente, sacar 202011 (phi mínimo de Shapley). Si 2 fue descartada, se prueba como slot 2.
5. Confirmación con config de la BO.

**Cuándo disparar la confirmación con la config de la BO:** cuando termine la poda secuencial o queden ≤ 6 h de reloj. Se confirma el vigente final contra el baseline (expansiva) con la config que dio la BO de este pipeline en `1-preliminar` (`num_leaves 2048, num_iterations 4096, hess 0,0469`, bordes [64, 4096] / [16, 2048] / [1e-6, 0,1]) en el fold gap0 y con semillerío de primos desde 100193 (tantas semillas como permita el tiempo, mínimo 3), y se genera la predicción de 202108 con la configuración ganadora. Si el tiempo no alcanza para 2048/4096, se usa la config moderada de la cátedra (449/2637/0,0661) y se deja anotado.

## 4. Cambios a la regla
(ninguno todavía; si se cambia, anotar aquí fecha, motivo y qué iteraciones afecta)
* **2026-11-15 13:15 — semillerío de screening = 3 semillas (467473, 754373, 564671).** Motivo: un fit de la config liviana tarda 14–15 min en esta máquina (12–16 hilos; la VM tardaba ~9), y el presupuesto de ~21 h de cómputo permite ~85 fits. Con 5 semillas no entraban las 4 iteraciones + confirmación. Afecta a todas las iteraciones ≥ 1. Consecuencia para la regla: `t_par` con 3 semillas tiene 2 grados de libertad, así que el umbral `t_par ≥ 2` exige que las 3 diferencias pareadas tengan el mismo signo y sean grandes respecto de su dispersión; el umbral de magnitud (+5 M sobre la banda placebo) es el que manda.
* **2026-11-15 13:17 — iteración 1 solo en gap0.** Sacar 202105 no altera ningún fold gap1 (train ≤ T−2 ≤ 202104), así que esos folds son idénticos al vigente; se calculan en la iteración 2, donde sí cambian.
* **2026-11-15 17:25 — aplicación mecánica de la regla.** `10-iteraciones_poda_meses/decidir_iteracion.py` lee `poda_folds.csv` de cada iteración y escribe `veredicto.txt` con la regla del punto 3 tal cual (gap0: dif ≥ +5 M y t_par ≥ 2; gap1 afectados: ninguno con dif ≤ −5 M y t_par ≤ −2). `encadenar_iteraciones.py` corre las iteraciones 3 y 4 con el vigente que resulte, sin intervención manual. La clave del cache de predicciones pasó a depender del conjunto de meses de train (y no del nombre del fold), porque gap1 202106 (train ≤ 202104) y gap0 202106 sin 202105 son el mismo entrenamiento: se verificó que dan resultados idénticos (AUC 0,91547, meseta 495,3 M).
* **2026-11-15 17:40 — confirmación final con config pedida por el usuario, no con la BO de `1-preliminar`.** Instrucción recibida: no correr la config 2048/4096 ("va a overfitear"); confirmar con `num_iterations = 15`, `learning_rate = 0,81`, `num_leaves = 16`, `min_sum_hessian_in_leaf = 50`. Nota: el learning rate era un fijo del baseline (0,005); se pisa solo en esta corrida (`LR=0.81`), el resto del pipeline no cambia. Como es una config barata, la confirmación corre en los 4 folds + futuro con el **semillerío completo de 10 primos** desde 100193, vigente final contra expansiva. Se registra como iteración 5.
* **2026-11-15 22:40 — extensión pedida por el usuario (iteración 6).** Después de la confirmación, probar con la misma modalidad sacar **todo desde 202103 en adelante** (202103–202106: 4 meses en el train del futuro) contra el vigente final. La variante "desde 202102" (5 meses) se descartó a las 22:50 por pedido del usuario. No sale del ranking de daño (202104 es el mes más valioso según Shapley 24,1 y LOMO −5,2; 202102 y 202103 tienen phi 19,3 y 19,8): se corre como prueba explícita del límite de la poda, y se juzga con la misma regla. Además, se documenta (sin correr) qué otros meses del dataset resultan sospechosos cruzando `7-meses_auditoria` (perfil, cambios de esquema, health-score), la DQ por mes y las tasas de etiqueta.
* **2026-11-16 03:25 — propuestas extra descartadas por el usuario.** Se propusieron (8) submit final con 10 semillas, (7) control negativo "sacar T−1" en el fold gap0 de test 202105 y (7b) predicción de contingencia sin {202105, 202106}; el usuario las descartó ("ninguna me sirve"), así que no se corren. La cola termina con la iteración 6.
* **2026-11-16 04:50 — iteración 7, hipótesis nueva del usuario ("poda de cola reciente"):** eliminar meses recientes específicos mejora la ganancia y los meses lejanos aportan estabilidad; prueba pedida: **sacar todo 2021** (202101–202106). Se corre contra el vigente (sin 202105) con la misma modalidad y la misma regla. A priori, por la evidencia previa (carpeta 2: `desde_202101` −37 M y `v6` −36 M; LOMO: 202101–202104 aportan entre 0,7 y 5,2 M cada uno; Shapley: 202104 es el mes más valioso), se espera pérdida grande en walk-forward y, en gap0, pérdida neta aunque desaparezca 202105 (el +26 M de sacar 202105 no debería compensar los ~5 meses de 2021 que se pierden).
* **2026-11-16 11:08 — suspensión de la máquina.** La PC quedó suspendida entre ~04:50 y 11:06; la iteración 7 arrancó efectivamente a las 11:06. Con el reloj de 24 h venciendo a las 12:10, la iteración 7 se evalúa con el conjunto de train 201901–202012 (que cubre a la vez el fold gap1 202106 y el fold gap0 decisivo); los folds 202105 y 202104 y la predicción de 202108 sin 2021 quedan sin correr y así se anota.
* **2026-11-16 11:58 — iteraciones 8 y 9 (pedido del usuario, fuera del reloj de 24 h):** comparar con **10 semillas** en el fold gap0 (test 202106) "sin todo 2021" (train ≤ 202012) contra "sin 202103–202105" (train ≤ 202102), ambas contra el vigente (sin 202105, también con 10 semillas), con Wilcoxon pareado por semilla y bootstrap sobre clientes (`run_comp02_wilcoxon_pares.R`). No se corta la iteración 7: la cadena arranca cuando esa corrida termina sola.
