# Conclusiones — Meses de entrenamiento que perjudican la predicción (comp02)

Documento de síntesis del ángulo "meses de entrenamiento": integra las seis etapas previas (`1-preliminar` a `6-shapley_meses`) y las iteraciones de poda secuencial corridas el 2026-11-15/16 (`10-iteraciones_poda_meses`). Todo con el pipeline fijo del baseline: `clase01 = BAJA+1 + BAJA+2`, DQ por mes, FE lags/deltas 1 y 2 (762 features), undersampling 0,1, fijos de LightGBM, ganancia +1.072.500 / −27.500 evaluada con **BAJA+2** como clase positiva. La única perilla en todo el documento es **qué `foto_mes` entran al train**.

---

## 1. Síntesis de las 6 etapas previas

| Carpeta | Pregunta | Diseño | Resultado clave |
|---|---|---|---|
| `1-preliminar` | ¿Cuánta historia conviene? | BO propia (cayó en el borde 2048 hojas / 4096 árboles), 10 semillas, walk-forward gap1 (test 202106/202105/202104), 8 estrategias | **expansiva** (toda la historia) primera: 454,1 M de ganancia máxima media (3 folds), AUC 0,9327. v24 447,7; v12 441,7; v6 429,8; sincovid 441,7; sin2019 452,3; estacional 392,3 |
| `2-meses_todo_primera_vuelta` | 24 estrategias "traducidas" de la forense (ventanas, desde_X, aspo, roturas, campaña, zombis, controles) | Config liviana 256/1500, 5 semillas, gap1 + gap0; **réplica con dos primigenias** (Agus 100193, Nico) | gap1 sin 202105: el cluster de arriba empata con expansiva (±4 M) y el orden interno se baraja entre semillas. `desde_202003` −15,4 / −18,1; v6 −35,8 / −28,6; estacional −53,3 / −50,6. **gap0 (train ≤ 202105):** drop_202103_202105 +22,0 / +50,6; sin_etiquetas_atipicas +28,6 / +40,7; drop_202105 +20,9 / +39,6; drop_202006 +5,5 / +12,1; drop_202103 solo −18,7 / +3,3 |
| `3-meses_que_perjudican` | ¿Hay meses que dañan? Controles placebo + Leave-One-Month-Out | Corrida 1: 23 estrategias + 6 placebos (5 semillas, 4 folds). Corrida 2 (LOMO): 28 modelos sacando un mes, 10 semillas pareadas, test 202106 | Placebos (sacar 2 o 6 meses sanos) mueven la ganancia entre −19 y +6 M: **ningún drop le gana a un placebo en gap1 → no se rechaza H0**. `drop_202105` +20,7 M en gap0 (placebo máximo −5,3; ruido 2,3). `drop_202103` −15,6 en gap0 y −9,2 en el fold 202105. LOMO: **las 28 diferencias son ≤ 0** (sacar cualquier mes cuesta entre 0,4 y 7,1 M); 16 meses "ayudan" con \|t\| ≥ 2; ninguno perjudica. Los meses con defectos de datos rinden igual que los sanos (−2,7 vs −2,8) |
| `4-meses_todo_segunda_vuelta_estadisticos` | ¿Las diferencias son reales? | Re-corrida guardando ganancia por semilla y probabilidad por cliente; **pool Agus + Nico = 16 pares**; Wilcoxon pareado + BH; bootstrap pareado sobre clientes (B = 2000) | gap1: ningún `GANA`; `desde_202003` PIERDE −21,6 (p_adj 0,001); sin_etiquetas_atipicas PIERDE −3,95; drop_202103 PIERDE −2,57 en los 3 folds. **gap0:** `drop_202105` +35,6 (p_adj 0,001; bootstrap +33,0 [16,5; 50,6]); `drop_202103_202105` +35,4 (bootstrap +38,5 [18,7; 57,2]); `drop_202006` +10,2 (p_adj 0,0012; bootstrap +13,2 [1,1; 23,1]); `drop_meses_zombi` +6,7 (bootstrap empate); `drop_202103` solo −6,5 (empate) |
| `5-curva_danio` | Forma del paisaje al sacar meses en un orden **pre-especificado** por daño de datos (no circular) | Orden fijo 202006, 201910, 201905, 202002, 202009, 202010, 202102, 201904, 202105, 202103; k = 0…10; 5 semillas; 4 folds | gap1 (sin 202105): plano dentro del ruido hasta k = 6 (525,2 → 526,3 a corte 10.000), baja en k = 7 (202102: 515,4) y el AUC cae de 0,9185 a 0,9169; k = 10 (202103) 519,8. **gap0:** plano/ruidoso hasta k = 8 (458,7), **salto en k = 9 al sacar 202105: 487,3 (+28,6)**, k = 10 (202103) no suma (487,3) |
| `6-shapley_meses` | Valor de cada mes promediando sobre coaliciones (ve interacciones que el LOMO no ve) | Monte-Carlo Shapley con primera posición estratificada, 28 permutaciones, 750 entrenamientos, 2 semillas, target 202106 (train ≤ 202104), ganancia a corte 10.000 | **Los 28 phi son positivos** (suma = 495,0 M = ganancia total). Más bajos: 202011 (10,1), 202008 (12,3), 201901 (12,4), 202003 (14,1), 202005 (14,4). Más altos: 202104 (24,1), 202012 (23,0), 201909 (22,7), 201904 (22,4). **202103 = 19,8 (por encima de la mediana: no es tóxico en gap1)**. 202105 no es jugador |

Dos carpetas auxiliares (`7-meses_auditoria`, `8-adversarial`) no cambian el cuadro: el health-score señala 202006, 202002, 201911, 202102, 202105 y 202003 como sospechosos a priori, pero `drop_202002` da −1,1 (gap0) / +0,7 (gap1); el adversarial P(X) satura (AUC ≈ 1 por inflación) y el label-aware P(Y\|X) confirma que los meses viejos transfieren bien.

---

## 2. Por qué fracasan los recortes masivos (el volumen de historia manda)

1. **Ventanas móviles cortas.** Pierden en las tres fuentes independientes: carpeta 1 (v6 −24 M vs expansiva), carpeta 2 (v6 −35,8 / −28,6 en dos semillas; v12 −14,8 / −18,7), carpeta 4 (v6 −36,4, p_adj < 0,001; v12 −22,1; v18 −7,3 con 16 pares). El bootstrap sobre clientes del fold 202106 da v6 −60,5 [−86,9; −39,6]. LightGBM con 762 features necesita masa crítica: cada mes que se saca cuesta entre 0,4 y 7 M (LOMO), y 20 meses menos cuestan 30–60 M.
2. **Estacionalidad.** `estacional` (solo meses de igual calendario) y `mismo_trim` son los peores en todas las corridas (−50 a −55 M; carpeta 4: −54,7, p_adj < 0,001). No hay estacionalidad de calendario que compense la pérdida de volumen.
3. **Apuesta forense post-pandemia (`desde_202003`).** Era la hipótesis a priori más fuerte de la exploración (26 variables cambian su relación con la baja en 202003) y pierde con contundencia: −15,4 / −18,1 (dos semillas, carpeta 2), −21,6 con p_adj 0,001 (Wilcoxon 16 pares) y −15,4 [−35,2; −2,2] en bootstrap del fold gap0. Las variantes "limpias" pierden más (−27,2 / −44,0). 2019 es útil para predecir 2021: `drop_2019` cae −17,4 en 202106 y −28,2 en gap0 (carpeta 3).
4. **No rechazo de H0, replicado.** En el walk-forward gap1 ningún recorte le gana a toda la historia: ni a ojo (carpeta 2, dos semillas), ni con placebos (carpeta 3), ni con tests (carpeta 4: mejor candidata sin_meses_fantasma +0,38 M, p_adj 0,49). Los "ganadores" del screening cambian de lugar al cambiar la semilla: elegir el primero del ranking es perseguir ruido.

---

## 3. Por qué la poda es de 1 a 2 meses (convergencia LOMO × Shapley × curva de daño) y por qué no más

**Convergencia de los tres métodos:**

| Evidencia | Qué dice de los meses recientes de 2021 | Qué dice del resto |
|---|---|---|
| LOMO (carpeta 3, test 202106, train ≤ 202104) | 202103 y 202104 **aportan** (sacarlos cuesta −3,6 y −5,2 M, t −3,7 y −6,4) | Ningún mes perjudica; los que menos aportan (202003, 202005, 202002: −0,4/−0,5) están dentro del ruido |
| Shapley (carpeta 6, mismo escenario) | 202104 es el mes **más valioso** (24,1); 202103 está por encima de la mediana (19,8) | Todos positivos; el mínimo (202011: 10,1) sigue siendo +10 M |
| Curva de daño (carpeta 5, orden pre-especificado) | gap0: el único salto fuera del ruido es **sacar 202105 (+28,6 M)**; sacar luego 202103 no suma (0,0) | Sacar glitches de carga viejos (202006, 201910, 201905, 202002, 202009, 202010) es plano (±3 M); desde k = 7 (202102) empieza a caer el AUC |
| Tests (carpeta 4) | `drop_202105` +35,6 GANA; `drop_202103` solo −6,5 (empate) y PIERDE en los folds gap1 (−2,6; bootstrap 202105: −15,4) | `drop_202006` +10,2 GANA en gap0 (bootstrap al filo: [1,1; 23,1]), empate en gap1 |

**Lectura:** la señal "{202103, 202105}" del conocimiento firme es, en realidad, **202105**. 202103 aparece asociado porque `drop_202103_202105` (+35,4) rinde igual que `drop_202105` (+35,6): el segundo mes no agrega nada y, cuando el test es 202105, sacar 202103 cuesta 9 a 15 M. Un mes cuya ausencia duele en el LOMO, cuyo Shapley es positivo y alto, y que no suma en gap0 **no es un mes dañino**.

**Detalle que agregan los informes largos de las carpetas 2 y 3 (`hallazgos_completo_comp02.md`, `meses_que_perjudican_comp02.md`):** la campaña de cierre de cuentas inactivas de 2021 sube las bajas de inactivos de ~50 a ~150 por mes desde marzo, se frena en mayo (117) y sobre todo en julio (76). La tasa de BAJA+2 de los inactivos según el mes de la etiqueta es 202102 99‰ · 202103 76‰ · 202104 108‰ · **202105 51‰** · 202106 92‰: estar inactivo es el mejor predictor del dataset y 202105 le enseña al modelo que importa la mitad. 202104 queda tocado solo vía BAJA+1 (sus BAJA+1 son las bajas de mayo) y el LOMO lo muestra como uno de los meses que más aportan (−5,2 M al sacarlo). El informe de la carpeta 3 ya anticipaba que la hipótesis "campaña" era la más débil a priori (202103 y 202105 se parecen a 2021 tanto como sus vecinos, 0,996–0,997) y que se probaba por la pista de Denicolay; el dato duro del walk-forward la volvió la única señal real, pero restringida a 202105.

**Por qué 202105 daña (sin mirar features):** su etiqueta mira julio de 2021, mes en que la campaña de cierres de inactivos se frenó (tasa BAJA+2 5,3‰ con ratio BAJA+1/BAJA+2 1,31, el más alto de 2021, carpeta 7). El modelo entrenado con 202105 aprende que los perfiles que "deberían" irse se quedan, y eso le cuesta 20–36 M en 202106. Cuando 202105 no está en el train (gap1) no hay nada que sacar: por eso el walk-forward no lo ve y por eso el daño es específico del escenario del submit (train ≤ 202106 → 202108 incluye 202105).

**Por qué sacar más meses destruye valor:** la curva de daño gap1 baja desde k = 7, el LOMO dice que cada mes vale entre 0,4 y 7 M, y los placebos de 6 meses pierden hasta 19 M en gap0. Cada mes extra que se saca sin una señal fuera de la banda placebo (±5 M) es, en esperanza, una pérdida.

**El elbow esperado:** k = 1 (202105) seguro; k = 2 (202006) a confirmar con la regla; k = 3 ya sin respaldo convergente (202103: no tóxico; 202011: phi mínimo pero LOMO negativo y grupo zombi PIERDE en gap1).

---

## 4. Resultados de las iteraciones (poda secuencial) y confirmación

### 4.0 Cómo se corrió cada iteración (común a todas)
* **Modalidad:** `10-iteraciones_poda_meses/run_comp02_poda_meses.R`, un cambio de meses por iteración sobre el modelo vigente, con el pipeline fijo materializado (`run_comp02_materializar_fe.py`: clase_ternaria, DQ, FE 762, undersampling 0,1 fijo), config liviana de screening 256 hojas / 1.500 árboles / lr 0,005, **3 semillas** de primos desde 100193 (467473, 754373, 564671), walk-forward gap1 (test 202106 / 202105 / 202104, train ≤ T−2) + gap0 (test 202106, train ≤ 202105) y predicción de 202108 con train ≤ 202106 menos los meses sacados. En cada iteración se entrena **vigente y candidata en el mismo entorno** y se compara pareado por fold y por semilla.
* **Métrica de decisión:** `ganancia_meseta` (máximo de la curva de ganancia suavizada con media móvil centrada de 2.001 envíos); se reportan también `gan_max`, `gan@10000` y AUC (BAJA+2 positiva).
* **Regla (regla.md, fijada antes de correr, aplicada mecánicamente por `decidir_iteracion.py`):** `mantenido` si en gap0 la diferencia de meseta ≥ +5 M con t pareado ≥ 2 **y** ningún fold gap1 afectado pierde ≥ 5 M con t ≤ −2; si no, `descartado` (ante el empate se conserva el mes).
* **Referencia local del baseline (expansiva, 3 semillas):** gap0 469,4 M (AUC 0,91391, 15.531 envíos); gap1 202106 495,3 M; 202105 286,0 M; 202104 556,5 M. El nivel es ~15 M más bajo que en la VM (undersample distinto y menos semillas); las decisiones usan solo diferencias pareadas locales.

### 4.1 Tabla de iteraciones

| It. | Qué se hizo (cambio sobre el vigente) | Hipótesis a priori (fuente) | gap0 202106: cand. vs vig. | gap1 afectados | t pareado | Decisión |
|---|---|---|---|---|---|---|
| 0 | Baseline: toda la historia (VM, `5-curva_danio` k=0) | H0: el volumen manda | 486,7 (gan_max) / 466,4 (@10k), AUC 0,9144 | — | — | punto de partida |
| 1 | Sacar **202105** | Top-1 en carpetas 2, 3, 4 y 5; esperado +20 a +35 M en gap0, sin cambio en gap1 | **495,3 vs 469,4 (+25,9 M)**; AUC 0,9155 vs 0,9139; @10k +36,3 | ninguno (202105 nunca entra en gap1) | +28,3 M / **14,7** | **mantenido** |
| 2 | Sacar además **202006** | Top-2: GANA +10,2 en carpeta 4 (bootstrap al filo), neutro en gap1; esperado +5 a +10 M | 493,5 vs 495,3 (−1,8 M); AUC 0,9153 vs 0,9155 | 202106 −1,8; 202105 −2,3; 202104 +0,2 (ruido) | −2,5 M / −2,3 | descartado |
| 3 | Sacar **202103** en vez de 202006 (prueba directa de `{202103, 202105}`) | 202103 no es tóxico (Shapley 19,8; LOMO −3,6; carpeta 4: no suma sobre 202105 y pierde en el fold 202105); esperado empate en gap0 y pérdida en 202105 | 494,9 vs 495,3 (−0,4 M) | **202105: 275,5 vs 286,0 (−10,5 M, t −14,3)**; 202106 −0,4 | −1,8 M / −1,2 | descartado |
| 4 | Sacar además **202011** (phi de Shapley más bajo, 10,1) | evidencia contradictoria: LOMO −3,6 (aporta); zombis PIERDEN en gap1; esperado empate o pérdida | 492,7 vs 495,3 (−2,6 M); AUC 0,9156 vs 0,9155 | 202106 −2,6; 202105 −4,1; 202104 −0,1 | −3,4 M / −2,7 | descartado |
| 7 | Sacar **todo 2021** (202101–202106; en gap0 el train queda en 201901–202012). Hipótesis nueva del usuario: "poda de cola reciente" | a priori pierde (carpeta 2: `desde_202101` −37 M; 202104 el mes más valioso) | **488,4 vs 495,3 (−6,9 M)**; AUC **0,9107 vs 0,9155**; @10k −9,9 | 202106 −6,9 (mismo train); **202105 −19,4 (t −7,0)**; **202104 −5,8 (t −2,5)** (corridos después del reloj, 13:53) | −8,7 M / **−7,0** (las 3 semillas pierden) | descartado: se rechaza la hipótesis |
| 8 | Sacar **todo 2021** con **10 semillas**, solo gap0, contra el vigente con 10 semillas (pedido del usuario) | confirmar la it. 7 con potencia para el Wilcoxon | **485,7 vs 492,8 (−7,1 M)**; AUC 0,9106 vs 0,9155; @10k −13,2 | — | −7,5 M / **−9,1**; Wilcoxon p 0,002 | descartado |
| 9 | Sacar **202103, 202104 y 202105** con **10 semillas**, solo gap0 (pedido del usuario) | ver si la it. 6 (+4,9 con 3 semillas) supera el umbral con más semillas | 500,9 vs 492,8 (**+8,1 M** de meseta) **pero** AUC 0,9139 vs 0,9155 y @10k **−7,7** | fold 202105 −10,5 (t −14, de la it. 6) | +5,1 M / 4,2; Wilcoxon p 0,006 (meseta), 0,61 (corte fijo); bootstrap clientes [−5,6; 19,8] | descartado por walk-forward, AUC y corte fijo; **la alternativa más cercana** |
| 6 | Sacar **202103 a 202106** (desde 202103 en adelante; en gap0 saca 202103–202105 y predice 202106) | pedido del usuario; a priori pierde (202104 es el mes más valioso: Shapley 24,1, LOMO −5,2) | 500,2 vs 495,3 (+4,9 M de meseta) pero @10k −9,9 y AUC 0,9142 vs 0,9155 | 202106 +4,9; **202105 −10,5 (t −14,3)**; 202104 idéntico | +1,6 M / 0,81 | descartado |

### 4.2 Confirmación con la config pedida (iteraciones 5, 5b y 5c)
Las tres corren con la **misma** modalidad que las iteraciones (pipeline fijo, 4 folds + futuro) pero con la config que pidió el usuario en lugar de la liviana: **16 hojas, 15 árboles, `min_sum_hessian_in_leaf` 50, learning rate 0,81** (el lr era un fijo del baseline en 0,005; se pisa solo acá, anotado en `regla.md`), y con el **semillerío completo de 10 primos** desde 100193 (467473, 754373, 564671, 248189, 373721, 437243, 905161, 391619, 289841, 961159). En las tres la referencia es el **baseline expansiva** (toda la historia) con esa misma config, así que la diferencia mide cuánto rinde cada poda en los números reportables.

| It. | Qué se hizo | Para qué | gap0 202106: poda vs expansiva | gap1 202106 / 202105 / 202104 | t pareado | Decisión |
|---|---|---|---|---|---|---|
| 5 | Sacar el **vigente final de la poda** (202105) | número reportable de la recomendación | **457,5 vs 428,9 (+28,6 M)**; @10k +25,3; AUC 0,9075 vs 0,9064 | 0,0 / 0,0 / 0,0 (mismos meses) | +9,4 M / 0,92 (sd entre semillas 28–33 M) | confirma la dirección y la magnitud; no significativa por semilla con esta config |
| 5b | Sacar **{202103, 202105}** | pedido del usuario: la combinación del conocimiento firme con la config de confirmación | 460,0 vs 428,9 (+31,1 M; +2,5 sobre la it. 5, dentro del ruido de 28 M); AUC 0,9068 | +2,5 / −2,2 / 0,0 | +17,8 M / 1,21 | no se distingue de sacar solo 202105 |
| 5c | Sacar **{202102, 202103, 202104, 202105}** | pedido del usuario: poda de 4 meses recientes | 452,8 vs 428,9 (+23,9 M; 4,7 menos que la it. 5); AUC 0,9034 (la más baja) | **−4,7 / −9,9 / −11,8** (pierde en los 3 folds de walk-forward) | +9,2 M / ~1 | peor que sacar solo 202105 en los 4 folds |

**Lectura de la confirmación.** Con la config pedida el nivel absoluto baja ~40–70 M respecto de la liviana (15 árboles con lr 0,81 y 16 hojas) y el ruido entre semillas sube de ~2 M a ~30 M, por lo que el t pareado por semilla no alcanza 2 en ninguna variante. Aun así, el **ensemble de 10 semillas** reproduce el hallazgo: sacar 202105 suma +28,6 M en gap0 y no cambia nada en gap1; agregar 202103 no se distingue (+2,5 M con sd 28); sacar cuatro meses recientes (5c) pierde en los tres folds de walk-forward (−4,7 / −9,9 / −11,8) y gana menos en gap0. El orden entre variantes es el mismo que con la config liviana, que es lo que la confirmación tenía que mostrar.

### 4.2b Comparación con 10 semillas: sin todo 2021 vs sin 202103–202105 (iteraciones 8 y 9)
Pedido del usuario, fuera del reloj. Fold gap0, config liviana, 10 semillas en los tres trains (`run_comp02_wilcoxon_pares.R`, `wilcoxon_8_vs_9.csv`):

| Comparación | Dif. meseta por semilla (M) | Wilcoxon meseta | Dif. a 10.000 envíos por semilla | Wilcoxon corte fijo | Dif. meseta ensemble | Bootstrap clientes (meseta) |
|---|---|---|---|---|---|---|
| sin 2021 (8) − vigente | **−7,5** | **p 0,002** | −6,1 | p 0,041 | −7,1 | [−24,2; 8,8] |
| sin 202103–202105 (9) − vigente | **+5,1** | **p 0,006** | −1,7 | p 0,61 | +8,1 | [−5,6; 19,8] |
| sin 2021 (8) − sin 202103–202105 (9) | **−12,6** | **p 0,002** | −4,4 | p 0,011 | −15,2 | **[−26,3; −1,4]** |

**Lectura.** Con 10 semillas el Wilcoxon sí discrimina: sacar todo 2021 pierde contra el vigente en las 10 semillas (p 0,002) y pierde 12,6 M contra sacar solo 202103–202105 (p 0,002; bootstrap sobre clientes también negativo). La poda de tres meses (9) gana 5 M de meseta por semilla contra el vigente, pero la ganancia es específica de la meseta: a 10.000 envíos pierde 1,7 M por semilla (p 0,61), su AUC es menor (0,9139 vs 0,9155), el bootstrap sobre clientes cruza 0 y en walk-forward cuesta 10,5 M en el fold 202105 (iteración 6). Por la regla (daño en walk-forward) sigue descartada; queda como la alternativa más cercana a la recomendación, no como sustituta. El orden es el mismo que con 3 semillas: **vigente ≳ sin 202103–202105 > sin 2021**.

### 4.3 Lectura de la poda secuencial
1. **Sacar 202105 es la única poda que paga, y paga mucho:** +25,9 M de meseta en el escenario del submit con t = 14,7, en línea con los +20,7 (carpeta 3), +20,9 / +39,6 (carpeta 2) y +35,6 (carpeta 4) de la VM. Es el **vigente** y la recomendación.
2. **El elbow está en k = 1.** El segundo mes con mejor respaldo (202006) da −1,8 M; la sustitución por 202103 da −0,4 M en gap0 y **cuesta 10,5 M** cuando el test es 202105. Es exactamente lo que predecían LOMO (sacar 202103 cuesta −3,6) y Shapley (202103 por encima de la mediana): la combinación `{202103, 202105}` del conocimiento firme funcionaba solo por 202105.
3. **La iteración 4 (202011, el phi mínimo de Shapley) tampoco paga:** −2,6 M en gap0 y −4,1 en el fold 202105. El valor de Shapley bajo de 202011 es "aporta poco", no "daña": consistente con el LOMO (−3,6 al sacarlo).
4. **La iteración 6 (sacar 202103–202105, pedido del usuario) tampoco:** +4,9 M de meseta en gap0 pero con AUC más bajo, −9,9 M a 10.000 envíos y −10,5 M en el fold 202105; el bootstrap de gap0 queda en empate. Sacar los tres últimos meses tira 42 mil filas útiles, incluido 202104, y lo único que recupera es lo que ya daba sacar 202105 solo.
5. **La iteración 7 (sacar todo 2021, hipótesis de poda de cola reciente) rechaza la hipótesis con claridad:** −6,9 M de meseta y −0,005 de AUC en el fold decisivo, con las tres semillas perdiendo (t −7,0). Quitar 2021 saca el mes dañino (202105) junto con los cuatro meses más cercanos al test, y el saldo es negativo: la historia antigua aporta estabilidad (el volumen manda), pero no sustituye a los meses recientes sanos.
6. **No hay cherry-picking posible:** las iteraciones siguieron el ranking escrito antes de correr, la regla se aplicó por script, y las candidatas descartadas lo fueron por quedar dentro de la banda placebo (±5 M), no por un corte a medida.

### 4.4 Tests fehacientes (Wilcoxon por semilla + bootstrap sobre clientes), como en la carpeta 4
`10-iteraciones_poda_meses/run_comp02_poda_signif_test.R` (calcado de `run_comp02_meses_signif_test.R`): bootstrap pareado sobre los clientes del fold (mismos índices para candidata y vigente; 2.000 remuestreos en las iteraciones 1–3, 1.000 en el resto; semilla 100193) → IC 95 % de la diferencia de ganancia a corte 10.000 y de la ganancia meseta; Wilcoxon signed-rank pareado por semilla con BH. Salidas en `resultados/signif/`.

| It. | Fold | Dif. a 10.000 envíos [IC 95 %] | Dif. meseta [IC 95 %] | Veredicto bootstrap | Wilcoxon por semilla |
|---|---|---|---|---|---|
| 1 sin 202105 | gap0 | **+36,3 [16,5; 51,7]** | **+26,0 [12,1; 39,2]** | **GANA** | p 0,25 (3 semillas: sin potencia) |
| 2 + 202006 | gap0 / 202106 / 202105 / 202104 | −2,2 [−8,8; 7,7] / ídem / −1,1 [−7,7; 5,5] / +1,1 [−6,6; 8,8] | −1,8 [−7,2; 3,1] / ídem / −2,3 [−6,3; 0,5] / +0,2 [−3,2; 4,5] | empate ×4 | empate |
| 3 + 202103 | gap0 / 202106 | −2,2 [−12,1; 9,9] | −0,4 [−6,8; 6,9] | empate | empate |
| 3 + 202103 | 202105 | −11,0 [−19,8; 0,0] | **−10,5 [−17,9; −4,6]** | **PIERDE** (meseta) | empate |
| 4 + 202011 | gap0 / 202106 / 202105 / 202104 | −2,2 [−7,7; 9,9] / ídem / −3,3 [−12,1; 4,4] / +3,3 [−5,5; 14,3] | −2,6 [−6,0; 4,3] / ídem / −4,1 [−8,3; 0,0] / −0,1 [−5,6; 4,2] | empate ×4 | empate |
| 5 sin 202105 (config pedida, 10 sem.) | gap0 | **+25,3 [2,2; 42,9]** | **+28,6 [12,3; 44,4]** | **GANA** | +5,3 M, p 0,80 (empate) |
| 5b sin {202103, 202105} | gap0 / 202106 / 202105 | +39,6 [12,1; 62,7] / +14,3 [−6,6; 36,3] / +2,2 [−15,4; 19,8] | +31,1 [11,6; 50,5] / +2,5 [−14,9; 21,0] / −2,1 [−15,8; 10,3] | GANA / empate / empate | empate (p 0,23–0,63) |
| 6 sin 202103–202106 | gap0 / 202106 | −9,9 [−24,2; 9,9] | +4,8 [−8,1; 16,9] | empate | empate |
| 6 sin 202103–202106 | 202105 | −11,0 [−19,8; 0,0] | **−10,5 [−17,8; −4,4]** | **PIERDE** (meseta) | empate |
| 5c sin {202102–202105} | gap0 / 202106 / 202105 / 202104 | +25,3 [−1,1; 47,3] / 0,0 / −8,8 [−27,5; 7,7] / −13,2 [−28,6; 2,2] | +23,9 [2,6; 46,4] / −4,7 / −9,8 [−24,2; 2,2] / −11,8 [−25,3; 1,6] | empate / empate / empate / empate (meseta gap0 GANA) | empate |

**Lectura.** El bootstrap sobre clientes, que es el test que captura la incertidumbre dominante (qué clientes cayeron en el mes de test), confirma lo que decidió la regla: sacar 202105 **gana** con IC lejos de 0 tanto con la config liviana (+26,0 [12,1; 39,2]) como con la config pedida y 10 semillas (+28,6 [12,3; 44,4]); ninguna de las podas adicionales se distingue de 0 en gap0, y sacar 202103 **pierde** en el fold 202105 (−10,5 [−17,9; −4,6]). Con 5b los IC de gap0 se solapan casi por completo con los de 5 (el +2,5 M extra tiene IC [−14,9; 21,0]) y con 5c el walk-forward queda en negativo en los tres folds. El Wilcoxon por semilla no discrimina en ningún caso: con 3 semillas no tiene potencia y, con 10 semillas, el ruido entre semillas de la config pedida (sd ≈ 28–33 M por semilla) tapa diferencias de 5 a 17 M; queda reportado como tal.

### 4.5 Resumen por iteración: AUC, ganancia y tiempo de cómputo
AUC y ganancia meseta (M) de la **candidata** en cada fold (vigente entre paréntesis cuando difiere). Tiempo = minutos de entrenamiento + predicción efectivamente corridos en esta máquina (12 hilos; 1 fit liviano de 256/1500 ≈ 11–14 min; 1 fit de la config pedida 16/15 ≈ 0,1 min); los conjuntos de meses repetidos salen del cache y no se recomputan.

| It. | Config / semillas | gap0 202106 AUC · meseta · envíos | gap1 202106 | gap1 202105 | gap1 202104 | Fits nuevos | Cómputo (min) | Reloj (inicio → fin) |
|---|---|---|---|---|---|---|---|---|
| 0 (VM) | liviana / 5 | 0,9144 · 486,7 (gan_max) · 13.263 | 0,9159 · 502,5 | 0,9032 · 292,0 | 0,9211 · 563,2 | — | — | carpeta 5 |
| ref. local (expansiva) | liviana / 3 | 0,9139 · 469,4 · 15.531 | 0,9155 · 495,3 | 0,9033 · 286,0 | 0,9211 · 556,5 | 12 | 165 | repartido en it. 1 y 2 |
| 1 sin 202105 | liviana / 3 | **0,9155 · 495,3 · 12.839** (+25,9) | = vigente | = vigente | = vigente | 9 (ref. gap0 + cand. + futuro) | 124 | 13:17 → 15:22 |
| 2 + 202006 | liviana / 3 | 0,9153 · 493,5 · 12.277 (−1,8) | 0,9153 · 493,5 (−1,8) | 0,9030 · 283,7 (−2,3) | 0,9210 · 556,7 (+0,2) | 15 (ref. gap1 ×3 + cand. ×3 + futuro; 12 de la 1.ª corrida que murió, 3 del relanzamiento) | ≈191 | 17:11 → 21:37 (incluye 78 min caídos) |
| 3 + 202103 | liviana / 3 | 0,9153 · 494,9 · 12.963 (−0,4) | 0,9153 · 494,9 (−0,4) | **0,9009 · 275,5 (−10,5)** | = vigente | 9 | 116 | 21:37 → 23:34 |
| 4 + 202011 | liviana / 3 | 0,9156 · 492,7 · 13.202 (−2,6) | 0,9156 · 492,7 (−2,6) | 0,9028 · 281,9 (−4,1) | 0,9208 · 556,4 (−0,1) | 12 | 167 | 23:34 → 02:21 |
| 5 sin 202105 | pedida / 10 | **0,9075 · 457,5 · 12.905** (vig. expansiva 0,9064 · 428,9; +28,6) | 0,9075 · 457,5 | 0,8945 · 259,4 | 0,9157 · 535,1 | 50 | 7,5 | 02:21 → 02:29 |
| 5b sin {202103, 202105} | pedida / 10 | 0,9068 · 460,0 · 11.558 (+31,1 vs expansiva) | 0,9068 · 460,0 (+2,5) | 0,8919 · 257,2 (−2,2) | = expansiva | 30 | 4,6 | 02:29 → 02:34 |
| 5c sin {202102–202105} | pedida / 10 | 0,9034 · 452,8 · 12.863 (+23,9 vs expansiva) | 0,9034 · 452,8 (−4,7) | 0,8910 · 249,5 (−9,9) | 0,9120 · 523,3 (−11,8) | 40 | 5,6 | 02:34 → 02:40 |
| 8 sin todo 2021 | liviana / 10 | 0,9106 · 485,7 · 11.269 (vig. 10 sem.: 0,9155 · 492,8; −7,1) | — | — | — | 20 (10 vig. + 10 cand.; +9 perdidos por un corte de sesión) | ≈250 (+110) | 13:53 → 20:22 (relanzada 18:19) |
| 9 sin 202103–202105 | liviana / 10 | 0,9139 · 500,9 · 12.811 (+8,1; @10k −7,7) | — | — | — | 10 | ≈130 | 20:22 → 22:34 |
| 7 sin todo 2021 | liviana / 3 | 0,9107 · 488,4 · 11.400 (−6,9; @10k −9,9) | 0,9107 · 488,4 (−6,9) | 0,8959 · 266,6 (−19,4) | 0,9165 · 550,7 (−5,8) | 12 | ≈160 | 11:06 → 13:53 (gap0 a las 11:43, dentro del reloj) |
| 6 sin 202103–202106 | liviana / 3 | 0,9142 · 500,2 · 12.833 (+4,9; @10k −9,9) | 0,9142 · 500,2 (+4,9) | 0,9009 · 275,5 (−10,5) | = vigente | 6 | 70 | 02:41 → 03:51 |

Cómputo total de modelos: 63 fits livianos de 3 semillas (≈ 13 h de CPU incluidos los 12 de la corrida caída) + 12 de la iteración 7 (≈ 2,7 h) + 39 fits livianos de 10 semillas (iteraciones 8 y 9, ≈ 8 h incluidos 9 perdidos) + 120 fits de la config pedida (≈ 18 min); materialización del pipeline 30 min; tests de bootstrap ≈ 2,5 h. Reloj de 24 h: 2026-11-15 12:10 → 2026-11-16 12:10 (la poda secuencial y las confirmaciones cerraron a las 04:30; las iteraciones 7, 8 y 9 se corrieron después por pedido del usuario, con una suspensión de la máquina de 04:50 a 11:06 y un corte de sesión a las 18:19).

### 4.6 Recomendación final para el submit de 202108
**Entrenar con toda la historia etiquetada (201901–202106) menos 202105.** Es la única poda que gana fuera de la banda placebo (+25,9 M de meseta en el escenario del submit con la config liviana, t 14,7, bootstrap +26,0 [12,1; 39,2]; +28,6 M con la config pedida y 10 semillas, bootstrap +28,6 [12,3; 44,4]) y no cuesta nada en walk-forward porque 202105 nunca entra en esos folds. Todas las podas adicionales probadas (202006, 202103, 202011, 202103–202106, 202102–202105 y todo 2021, esta última también con 10 semillas) empatan o pierden; la más cercana, sacar 202103–202105 con 10 semillas, gana 5 M de meseta por semilla pero pierde AUC, pierde a corte fijo y pierde 10,5 M en walk-forward (§4.2b). Archivos de predicción: `resultados/iter001/pred_202108_future.csv` (config liviana, 3 semillas) y `resultados/iter005/pred_202108_future.csv` (config pedida, 10 semillas); el corte de envíos de referencia es el de la meseta en gap0 (≈ 12.800–12.900 envíos).

### 4.7 Predicciones guardadas
`10-iteraciones_poda_meses/resultados/iterNNN/pred_<T>_<tipo>.csv` (validación) y `pred_202108_future.csv` (test final) por iteración, con `numero_de_cliente` y `probabilidad` (promedio del semillerío). La recomendación de submit hoy es `resultados/iter001/pred_202108_future.csv` (toda la historia menos 202105, config liviana); se reemplaza por la de la iteración 5 cuando termine la confirmación.

---

## 4.8 Ficha de los meses de 2021: qué dice cada fuente sobre cada uno
Pedido del usuario: contribución (o costo) de cada mes de 2021 según Shapley (carpeta 6), LOMO (carpeta 3), curva de daño (carpeta 5, con su número de variables rotas) y adversarial / label-aware (carpeta 8), más lo que dieron los tests de la carpeta 4 y las iteraciones de esta ronda. Todo medido con test 202106 salvo que se indique.

| Mes | Vars rotas (DQ) | Shapley phi (M, train ≤ 202104) | LOMO: dif. pareada al sacarlo (M) / t | Curva de daño (carp. 5): paso en que se saca y salto a corte 10.000 (gap0 · gap1 sin 202105 · 3 folds gap1) | Adversarial AUC mes-vs-202106 (carp. 8) | Label-aware: ganancia en 202106 entrenando solo con ese mes (M) | Carpeta 4 (gap0, 16 pares) | Iteraciones de esta ronda |
|---|---|---|---|---|---|---|---|---|
| 202101 | 0 | 18,97 (rank 19/28) | −1,57 / −1,9 (no se distingue) | no está en el orden de daño (0 rotas, etiqueta normal) | 0,9998 | 425,2 | dentro de `drop_meses_zombi`: +6,7 GANA en gap0, −11,6 PIERDE en gap1 | it. 7 (sacar todo 2021): −6,9 M y AUC 0,9107 vs 0,9155 en gap0, t −7,0 |
| 202102 | **6** | 19,33 (rank 20) | −0,70 / −0,8 (no se distingue) | k = 7: **−7,7 · −10,9 · −7,7**; el AUC gap1 cae de 0,9186 a 0,9169 (primer paso de la curva que sale del ruido) | 1,0000 | 428,2 (y 554,2 para test 202104: el mejor mes individual para ese fold) | zombi (ídem) | 5c (sin 202102–202105): +23,9 vs expansiva, 4,7 menos que sacar solo 202105; −11,8 en el fold 202104 |
| 202103 | 0 | 19,84 (rank 21, por encima de la mediana) | **−3,56 / −3,7 (sacarlo cuesta)** | k = 10: **0,0 · 0,0 · −1,9**; fold 202105: −5,5 (AUC 0,9023 → 0,8988) | **0,9957** (el mes menos separable del test: el más parecido a 202106) | 429,9 (el mejor mes individual para 202106; 288,4 para 202105, también el mejor) | `drop_202103` solo: −6,5 empate; con 202105: +35,4 (= 202105 solo); gap1 3 folds PIERDE −2,57; bootstrap fold 202105 −15,4 [−23,1; −1,1] | it. 3: −0,4 en gap0 y **−10,5 (t −14,3)** en 202105; 5b: +2,5 sobre 202105 solo (IC [−14,9; 21,0]) |
| 202104 | 0 | **24,12 (rank 28: el mes más valioso)** | **−5,19 / −6,4 (el 4.º que más aporta)** | no está en el orden de daño (0 rotas) | 0,9994 | 408,5 | no probado solo (es el mes que mira mayo vía BAJA+1) | it. 6 (sacar 202103–202105): +4,9 de meseta pero AUC ↓ y −9,9 a 10.000 envíos; 5c ídem |
| 202105 | 1 (`ccajas_depositos`) | no es jugador (train ≤ 202104) | no medible | k = 9: **+28,6 · 0,0 · 0,0** (único salto positivo de toda la curva) | 1,0000 | **392,5 (el peor mes individual de los 12 recientes)** | `drop_202105`: **+35,6 GANA** (p_adj 0,001); bootstrap +33,0 [16,5; 50,6] | it. 1: **+25,9 (t 14,7)**, bootstrap +26,0 [12,1; 39,2]; it. 5 (config pedida, 10 sem.): +28,6, bootstrap +28,6 [12,3; 44,4] |
| 202106 | 0 | no es jugador | no medible | no está | — | — | no verificable en ningún fold | solo entra al train del submit; riesgo documentado en §5 |

**Lectura por mes.** 202104 es el mes más valioso del dataset por Shapley y uno de los que más cuesta sacar por LOMO; 202103 es el mes individual que mejor predice 202106 y 202105 (label-aware), el más parecido al test (adversarial) y el único con costo claro al sacarlo en el fold 202105; 202102 es el único mes de 2021 con variables rotas y el primer paso de la curva de daño que baja el AUC, pero su aporte individual es neutro; 202101 es neutro en todo. **202105 es el único mes de 2021 que daña en todas las fuentes que lo pueden medir:** peor transferencia individual (392,5 M), único salto positivo de la curva de daño al sacarlo, GANA en Wilcoxon y bootstrap, y +26 a +29 M en las iteraciones con dos configs. Sacar 2021 entero o sus últimos tres meses mezcla ese único mes dañino con los dos o tres más valiosos, y por eso nunca supera a sacar 202105 solo.

---

## 5. Otros meses sospechosos del dataset (solo documentación, pedido del usuario)

Cruce de tres fuentes que **no miran features ni distribuciones**: la auditoría intrínseca de `7-meses_auditoria` (tamaño del panel, altas, apagones de carga, health-score), las cuentas del dataset materializado (tabla de abajo, idénticas a `perfil_meses.csv`) y la evidencia de ganancia de las carpetas 3, 5, 6 y de estas iteraciones. El criterio para "sospechoso" es objetivo: tasa de BAJA+2 o ratio BAJA+1/BAJA+2 lejos de su vecindad, apagones de variables, falta de historia para los lags, o saltos de altas.

| mes | n | altas | BAJA+2 ‰ | ratio B1/B2 | vars apagadas | por qué es sospechoso | qué dice la evidencia de ganancia | veredicto |
|---|---|---|---|---|---|---|---|---|
| 201901–201902 | 124–125 k | 123.916 / 1.751 | 5,6 | 0,9–1,0 | 0 | sin historia: todos los lags son NA (todos "parecen nuevos") | LOMO −2,45 / −0,69 (sacarlos cuesta); `drop_sin_historia` −7,4 en 202106 y −7,5 en gap0 | **conservar** |
| 201904 / 201905 / 201910 | 126–136 k | 1,2–2,8 k | 4,6–5,2 | 0,9–1,35 | 2 / 7 / 14 | apagones transitorios (descuentos, comisiones, app) + regla falsa saldo = 0 | LOMO: 201910 −4,5 (uno de los que más aportan), 201905 −1,5, 201904 −2,45; curva de daño plana; `drop_saldo0` neutro | **conservar** |
| **201911** | 137,5 k | 2,5 k | **5,75** (z +5,25) | 0,80 | 0 | tasa de baja alta frente a sus vecinos (4,3–4,7‰): única anomalía de etiqueta de 2019 | LOMO −0,62 (no se distingue); Shapley 21,7 (3.º más valioso); nunca se probó aislado porque ninguna carpeta lo marcó como dañino | **conservar**; candidato de reserva si hiciera falta un placebo "alto" |
| 202001 / 202002 | 143–146 k | **4.172 / 3.863** (altas ×2) | 3,65 / **1,46** (z −8) | 1,2 / **2,46** | 0 / 6 | etiquetas que caen en el ASPO: casi no hay bajas en abril 2020; 202002 es el mes más anómalo del dataset en etiqueta **y** datos | LOMO −6,3 (202001 aporta mucho) / −0,51 (202002 ≈ 0); carpeta 7: `drop_202002` −1,1 gap0 / +0,7 gap1 (empate); `drop_etiqueta_aspo` −7,7 gap1 (PIERDE, carpeta 4) | **conservar**: la anomalía es real pero el modelo la absorbe; sacarlos nunca sumó |
| 202003 / 202004 | 148–149 k | 2,6 k / **731** | 2,7 / 3,5 | **0,54** / 0,76 | 0 | pocas altas y ratio invertido (cuarentena); 202003 es el mes de menor aporte individual | LOMO −0,35 / −1,97; Shapley 14,1 / 15,8 (bajos pero positivos); `drop_cuarentena` −2 a −10 en todos los folds | **conservar** |
| 202006 | 152,7 k | 3,0 k | 4,0 | 0,96 | **47** | el peor apagón de carga (COVID); contamina lags de 202007–08 | iteración 2: −1,8 gap0, 0 ± 2 gap1 → descartado; `drop_202006_lags` PIERDE | **conservar** (probado) |
| 202008 | 156 k | 2,1 k | 2,78 (z −2,6) | 1,26 | 0 | baja de etiqueta (bajas de octubre 2020) | Shapley 12,3 (2.º más bajo); LOMO −2,38 (sacarlo cuesta) | **conservar** |
| 202009 / 202010 | 158–159 k | 1,8 k | 3,3–3,4 | 0,8–1,0 | 6 / 6 | apagón de 2 meses en descuentos; 202010 redefine variables digitales | LOMO −1,27 / −1,74; curva de daño plana | **conservar** |
| 202011 | 160 k | 1,7 k | 4,2 | 0,77 | 0 | mes "zombi" (sus inactivos CONTINUA los cierra el banco meses después); estado de tarjeta fantasma | **phi de Shapley más bajo (10,1)** pero LOMO −3,58 (t −5,6); `drop_meses_zombi` PIERDE −11,6 en gap1 | **iteración 4 en curso** |
| 202012 | 161 k | 1,3 k | 4,1 | 1,03 | 0 | `Visa_mpagado` significa otra cosa ese mes (87 k clientes) | LOMO −4,29; Shapley 23,0 (2.º más valioso); `drop_202012` −18,3 en gap0 | **conservar** |
| 202102 | 162 k | 1,2 k | 6,29 (z +3,6) | 0,84 | 6 | datos + etiqueta alta (campaña de cierres arrancando) | LOMO −0,70; Shapley 19,3; curva de daño: en k = 7 (202102) cae el AUC | **conservar** |
| 202103 | 163 k | 1,8 k | 5,9 | 1,06 | 0 | etiqueta mira mayo 2021 (freno parcial de campaña); tanda de 7.771 clientes que empiezan a pagar comisión | iteración 3: −0,4 gap0 y **−10,5 en el fold 202105** → descartado | **conservar** (probado) |
| 202104 | 163 k | 1,4 k | **6,98** (z +3,2, la más alta) | 0,85 | 0 | error de carga ×80 en `Master_mfinanciacion_limite` (~4.150 clientes) que contamina deltas de 202105–06; sus BAJA+1 miran mayo | **mes más valioso**: Shapley 24,1, LOMO −5,2 (t −6,4) | **conservar** |
| **202105** | 164 k | 1,4 k | **5,31** (z −3,6) | **1,31** | 1 | etiqueta mira julio 2021 (pausa de la campaña: inactivos 51‰ vs ~100‰) | única señal fuera de la banda placebo en todas las fuentes; iteración 1 +25,9 M | **sacar** (vigente) |
| 202106 | 164 k | 1,5 k | 6,69 | 0,80 | 0 | sus BAJA+1 son las bajas de julio (la misma pausa de campaña que 202105), más `cliente_vip` y `mpayroll` fantasma (aguinaldo) | **no verificable**: nunca entra al train de ningún fold (carpeta 2 ya lo advertía); solo entra al train del submit | riesgo documentado; la iteración 6 (sacar 202103–202106) lo mide indirectamente en el futuro |
| 202108 (a predecir) | 165 k | 1,4 k | — | — | 0 | mes de fase de facturación (≈3.500 morosos "fantasma" de un mes) y error ×80 en `Visa_mfinanciacion_limite` (~1.030 clientes) | no afecta al train; afecta a qué clientes quedan arriba del ranking | anotar para el submit; fuera del alcance "meses de train" |

**Lectura.** Ningún otro mes reúne las dos condiciones que tuvo 202105: una anomalía objetiva de etiqueta **y** una pérdida de ganancia medida fuera de la banda placebo cuando entra al train. Los meses con anomalías de datos (apagones, cargas ×80, variables redefinidas) están entre los que más aportan o son neutros: la DQ del baseline los neutraliza. Las anomalías de etiqueta de 2019–2020 (201911, 202002, 202003, 202008) tampoco se traducen en daño. El único riesgo abierto es 202106, por compartir con 202105 las bajas de julio 2021, y no hay fold que lo pueda validar.
