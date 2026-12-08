# Meses que perjudican la predicción — presentación de resultados (comp02)

Documento visual para contar el resultado del ángulo "meses de entrenamiento". Cada figura lleva epígrafe y la referencia a la sección de `conclusiones_meses_que_perjudican.md` (en adelante *Conclusiones*) que la respalda, con la frase textual de esa sección. Las figuras se generan con `armar_figuras.py` a partir de las salidas ya calculadas (sin reentrenar nada).

---

## 1. El storytelling en cinco actos

**Acto 1 — La pregunta y la trampa.** El ángulo pide decidir qué meses entran al train. La intuición dice "lo reciente es mejor" y "los meses rotos molestan". Seis carpetas de experimentos previos (ventanas, exclusiones forenses, placebos, tests, curva de daño, Shapley) dijeron otra cosa: en walk-forward **nadie le gana a toda la historia**, y los meses con datos rotos aportan igual que los sanos. Toda poda masiva pierde volumen y pierde ganancia.

**Acto 2 — Una sola señal, en un solo lugar.** La única diferencia fuera del ruido apareció cuando los meses atípicos de 2021 **entran** al train (escenario del submit): sacar `{202103, 202105}` sumaba 20 a 50 M. Pero las fuentes no coincidían sobre quién era el culpable: Shapley y LOMO decían que 202103 era un mes valioso; los tests decían que 202105 solo rendía igual que la pareja.

**Acto 3 — Poda secuencial con regla escrita de antemano.** Se ordenaron los candidatos por evidencia convergente y se probó un cambio por vez contra el vigente, con una regla mecánica (+5 M y t ≥ 2 en el fold del submit, sin daño en walk-forward). Sacar 202105: **+25,9 M**, t 14,7. Sacar además 202006, 202103 o 202011: empate o pérdida. Sacar 202103–202105 o todo 2021: pérdida. El elbow está en **un mes**.

**Acto 4 — Por qué ese mes.** 202105 no tiene datos rotos (una sola variable apagada). Su etiqueta mira julio de 2021, cuando el banco frenó la campaña de cierre de cuentas inactivas: la tasa de baja de los inactivos cae a la mitad (51‰ contra ~100‰ en los meses vecinos). El modelo que lo ve aprende que "inactivo ya no importa", y eso cuesta ~26 M cuando predice junio. Es el peor mes individual para transferir (label-aware: 392 M contra 425–430 M de sus vecinos).

**Acto 5 — Confirmación y recomendación.** Con otra configuración (16 hojas, 15 árboles, lr 0,81) y 10 semillas, sacar 202105 vuelve a dar +28,6 M, con bootstrap [12,3; 44,4]. **Recomendación: entrenar con toda la historia menos 202105.** Todo lo demás, dentro del ruido o peor.

---

## 2. Figuras

Formato de informe: título descriptivo, nota metodológica y fuente al pie de cada figura; azul marino para la configuración recomendada, gris para el resto y rojo para las pérdidas. Versión autocontenida: las figuras están embebidas en base64 (también existen como PNG en `figuras/`); se regeneran con `armar_figuras.py` a partir de las salidas guardadas.

### Figura 1 — Efecto de cada poda sobre la ganancia meseta en el fold de validación del submit
![g1](figuras_md/presentacion_meses_que_perjudican_autocontenido_01.png)

*Epígrafe.* Forest plot de las seis podas probadas con la configuración liviana, cada una contra el modelo vigente al momento de probarla. Cuadrado: diferencia de meseta del ensemble de 3 semillas; intervalo: bootstrap pareado sobre clientes; franja gris: ±5 M, el rango que movieron los placebos de la carpeta 3. Solo la primera fila tiene el intervalo entero por encima de cero.
*Referencia: Conclusiones §4.4 — "sacar 202105 gana con IC lejos de 0 […]; ninguna de las podas adicionales se distingue de 0 en gap0".*

### Figura 2 — Curva de ganancia acumulada con y sin 202105 en el entrenamiento
![g2](figuras_md/presentacion_meses_que_perjudican_autocontenido_02.png)

*Epígrafe.* Arriba, la ganancia acumulada al estimular clientes en orden de probabilidad (sin suavizar), con la meseta de cada curva marcada; abajo, la diferencia entre las curvas suavizadas. La ventaja se concentra entre 5.000 y 15.000 envíos, que es la zona donde se decide el corte.
*Referencia: Conclusiones §4.1 — "495,3 vs 469,4 (+25,9 M); AUC 0,9155 vs 0,9139; @10k +36,3".*

### Figura 3 — Diferencia de ganancia meseta por iteración y fold de validación
![g3](figuras_md/presentacion_meses_que_perjudican_autocontenido_03.png)

*Epígrafe.* Tabla sombreada: cada celda es la diferencia de meseta de la candidata contra su vigente en un fold; intensidad proporcional al valor absoluto, azul positivo y rojo negativo. "Sin cambio" indica que el conjunto de meses no varía en ese fold.
*Referencia: Conclusiones §4.3 — "El elbow está en k = 1 […] la sustitución por 202103 da −0,4 M en gap0 y cuesta 10,5 M cuando el test es 202105".*

### Figura 4 — Evidencia disponible sobre cada mes de 2021
![g4](figuras_md/presentacion_meses_que_perjudican_autocontenido_04.png)

*Epígrafe.* Tabla de síntesis por mes: variables rotas (DQ), valor de Shapley (carpeta 6), costo de sacarlo según LOMO (carpeta 3), ganancia entrenando solo con ese mes y AUC adversarial contra el mes de prueba (carpeta 8), y el resultado de sacarlo en esta ronda. El sombreado marca el valor relativo dentro de cada columna.
*Referencia: Conclusiones §4.8 — "202105 es el único mes de 2021 que daña en todas las fuentes que lo pueden medir".*

### Figura 5 — Curva de daño: ganancia al retirar meses en orden fijo de variables rotas
![g5](figuras_md/presentacion_meses_que_perjudican_autocontenido_05.png)

*Epígrafe.* Escalera de la carpeta 5: en cada paso se retira un mes más, en el orden fijado de antemano por cantidad de variables rotas. La serie gris (walk-forward) se mantiene dentro de la franja de ±5 M en todo el recorrido; la azul (fold gap0) solo sale de ella en el paso en que se retira 202105.
*Referencia: Conclusiones §1 (fila 5-curva_danio) — "salto en k = 9 al sacar 202105: 487,3 (+28,6), k = 10 (202103) no suma".*

### Figura 6 — Ganancia meseta por semilla y del ensemble con la configuración de confirmación
![g6](figuras_md/presentacion_meses_que_perjudican_autocontenido_06.png)

*Epígrafe.* Diagramas de caja de la meseta de cada una de las 10 semillas (16 hojas, 15 árboles, hess 50, lr 0,81) y rombo con la meseta del ensemble. Las cajas muestran por qué el Wilcoxon por semilla no discrimina con esta configuración: la dispersión entre semillas es del orden de 30 M; los ensembles, en cambio, ordenan igual que con la configuración liviana.
*Referencia: Conclusiones §4.2 — "el ensemble de 10 semillas reproduce el hallazgo: sacar 202105 suma +28,6 M en gap0 y no cambia nada en gap1".*

### Figura 7 — Comparación pareada con 10 semillas entre tres conjuntos de entrenamiento
![g7](figuras_md/presentacion_meses_que_perjudican_autocontenido_07.png)

*Epígrafe.* Izquierda: meseta de cada semilla en los tres entrenamientos (las líneas unen la misma semilla; el trazo horizontal es la media). Derecha: diferencias pareadas por semilla con el p del Wilcoxon signed-rank. Sacar 2021 pierde en las 10 semillas; sacar 202103–202105 gana 5 M de meseta por semilla, pero pierde a 10.000 envíos, en AUC y en walk-forward.
*Referencia: Conclusiones §4.2b — "El orden es el mismo que con 3 semillas: vigente ≳ sin 202103–202105 > sin 2021".*

### Figura 8 — Cronología de las corridas
![g8](figuras_md/presentacion_meses_que_perjudican_autocontenido_08.png)

*Epígrafe.* Diagrama de Gantt de todas las corridas: cada barra va del lanzamiento al cierre; el color indica el resultado. Se ven las dos corridas perdidas, la suspensión de la máquina y el vencimiento del plazo de 24 h, tras el cual corrieron las iteraciones pedidas por el usuario.
*Referencia: `log_trabajo.md` y Conclusiones §4.5 (resumen de cómputo).*

---

## 3. Tablas comparativas

### 3.1 Las podas, lado a lado (config liviana 256/1500, 3 semillas; diferencia de meseta contra el vigente)

| Poda | Meses que saca (en gap0) | gap0 202106 | gap1 202106 | gap1 202105 | gap1 202104 | AUC gap0 | Bootstrap gap0 (meseta) | Decisión |
|---|---|---|---|---|---|---|---|---|
| **1** | 202105 | **+25,9** | = | = | = | 0,9155 (vs 0,9139) | **[12,1; 39,2] GANA** | **mantenido** |
| 2 | 202105, 202006 | −1,8 | −1,8 | −2,3 | +0,2 | 0,9153 | [−7,2; 3,1] | descartado |
| 3 | 202105, 202103 | −0,4 | −0,4 | **−10,5** | = | 0,9153 | [−6,8; 6,9]; fold 202105 [−17,9; −4,6] PIERDE | descartado |
| 4 | 202105, 202011 | −2,6 | −2,6 | −4,1 | −0,1 | 0,9156 | [−6,0; 4,3] | descartado |
| 6 | 202103, 202104, 202105 | +4,9 (@10k −9,9) | +4,9 | **−10,5** | = | 0,9142 | [−8,1; 16,9] | descartado |
| 7 | todo 2021 | **−6,9** | −6,9 | **−19,4** | −5,8 | 0,9107 | [−22,8; 8,6] | descartado |

### 3.2 Sacar 202105 bajo distintas lupas (el mismo hallazgo, cinco veces)

| Fuente | Config / semillas | Medida | Resultado |
|---|---|---|---|
| Carpeta 3 (screening) | liviana / 5 | ganancia media 9.000–14.000 envíos, gap0 | +20,7 M (placebo máximo −5,3) |
| Carpeta 2 (dos primigenias) | liviana / 5 | corte fijo 10.000, gap0 | +20,9 M (Agus) / +39,6 M (Nico) |
| Carpeta 4 (pool 16 pares) | liviana / 8+8 | Wilcoxon + bootstrap, gap0 | +35,6 (p_adj 0,001); +33,0 [16,5; 50,6] |
| Carpeta 5 (curva de daño) | liviana / 5 | corte fijo, k = 9 | +28,6 M |
| Esta ronda, iteración 1 | liviana / 3 | meseta, gap0 | +25,9 M, t 14,7; bootstrap +26,0 [12,1; 39,2] |
| Esta ronda, iteración 5 | pedida 16/15 / 10 | meseta, gap0 | +28,6 M; bootstrap +28,6 [12,3; 44,4] |

### 3.3 Las podas de cola reciente, comparadas

| Variante | Meses que quedan afuera en gap0 | Config / semillas | gap0 (meseta vs referencia) | Walk-forward | Veredicto |
|---|---|---|---|---|---|
| sin 202105 (it. 1 / 5) | 1 | liviana 3 / pedida 10 | +25,9 / +28,6 | sin cambio | **la recomendación** |
| sin {202103, 202105} (it. 3 / 5b) | 2 | liviana 3 / pedida 10 | −0,4 vs it. 1 / +2,5 vs it. 5 | −10,5 en 202105 (liviana) | no suma |
| sin 202102–202105 (5c) | 4 | pedida 10 | +23,9 vs expansiva (4,7 menos que 5) | −4,7 / −9,9 / −11,8 | pierde |
| sin 202103–202105 (it. 6) | 3 | liviana 3 | +4,9 (AUC ↓, @10k −9,9) | −10,5 en 202105 | pierde |
| sin todo 2021 (it. 7) | 5 | liviana 3 | −6,9 | −6,9 / −19,4 / −5,8 | pierde en los 4 folds |
| sin 202103–202105 (it. 9) | 3 | liviana 10 | +8,1 ensemble; +5,1 por semilla (p 0,006); @10k −7,7; AUC 0,9139 vs 0,9155 | −10,5 en 202105 (it. 6) | la más cercana; descartada por la regla |
| sin todo 2021 (it. 8) | 5 | liviana 10 | −7,1 ensemble; −7,5 por semilla (p 0,002) | −19,4 / −5,8 (it. 7) | pierde |
| it. 8 vs it. 9 | 5 vs 3 | liviana 10 | −12,6 por semilla (p 0,002); bootstrap [−26,3; −1,4] | — | 2021 entero es peor que sus tres últimos meses |

### 3.4 Costo de cómputo

| Bloque | Fits | CPU |
|---|---|---|
| Materialización del pipeline (DuckDB) | — | 30 min |
| Iteraciones 1–4, 6, 7 (liviana, 3 semillas) | 63 (+12 perdidos en una corrida caída) | ≈ 13 h |
| Confirmaciones 5, 5b, 5c (config pedida, 10 semillas) | 120 | 18 min |
| Iteraciones 7, 8 y 9 (liviana; 3 y 10 semillas) | 12 + 30 (+9 perdidos en un corte de sesión) | ≈ 10,5 h |
| Tests de bootstrap | — | ≈ 2 h |

---

## 4. Comparación con 10 semillas: sin 2021 vs sin 202103–202105

| Comparación (gap0, 10 semillas) | Dif. meseta por semilla | Wilcoxon meseta | Dif. a 10.000 envíos | Wilcoxon corte fijo | Bootstrap clientes (meseta) |
|---|---|---|---|---|---|
| sin 2021 − vigente | **−7,5 M** | **p 0,002** | −6,1 | p 0,041 | [−24,2; 8,8] |
| sin 202103–202105 − vigente | **+5,1 M** | **p 0,006** | −1,7 | p 0,61 | [−5,6; 19,8] |
| sin 2021 − sin 202103–202105 | **−12,6 M** | **p 0,002** | −4,4 | p 0,011 | **[−26,3; −1,4]** |

**Cómo contarlo.** El Wilcoxon por semilla, que con 3 semillas no podía decir nada, con 10 ordena los tres trains sin ambigüedad: sacar todo 2021 es lo peor (pierde en las 10 semillas contra cualquiera de los otros dos). Sacar solo los tres últimos meses (202103–202105) le gana al vigente en meseta por 5 M, pero es una ganancia frágil: desaparece a corte fijo (p 0,61), el bootstrap sobre clientes cruza cero, el AUC baja y en walk-forward el fold 202105 cuesta 10,5 M. La historia completa menos 202105 sigue siendo la opción robusta; la poda de tres meses es la alternativa razonable si alguien prefiere apostar a la meseta de un solo fold.
*Referencia: Conclusiones §4.2b y §4.6.*

*Nota sobre los intervalos:* todos los IC citados salen de `10-iteraciones_poda_meses/resultados/signif/test_bootstrap.csv` (corrida definitiva con 1.000 remuestreos). Una primera corrida con 2.000 remuestreos para las iteraciones 1–3 dio los mismos veredictos con bordes casi idénticos (p. ej. iteración 1: [12,6; 40,0]).
