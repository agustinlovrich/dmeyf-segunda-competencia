# Experimentos finales

La única variable que cambia es **qué meses entran al entrenamiento**.

| Carpeta | Qué contiene | Corridas |
|---|---|---|
| [1-combos](1-combos) | Expansiva y combinaciones iniciales de meses a sacar | 7 |
| [2-seleccion_y_uniones](2-seleccion_y_uniones) | Subconjuntos, ventanas, drops sueltos y uniones con los meses rotos | 44 |
| [3-drops_var_rotas](3-drops_var_rotas) | Drops por hipótesis (variables rotas, zombis, ASPO) | 7 |
| [4-finales_10_semillas](4-finales_10_semillas) | Walk-forward del candidato, 10 semillas | 6 |
| [5-finales_100_semillas](5-finales_100_semillas) | Decisión de hiperparámetros, metodología y scripts (sin salidas) | — |
| [6-finales_100_semillas_enserio](6-finales_100_semillas_enserio) | 10 primigenias × 10 semillas | 54 |

Todas las métricas, una fila por corrida: [resumen_experimentos.csv](resumen_experimentos.csv).

*Meseta*: máximo de la curva de ganancia suavizada con media móvil de 2.001 envíos, en millones. Ganancia: +1.072.500 por BAJA+2 y −27.500 por cada otro envío.

## Resultado final (10 primigenias × 10 semillas)

| Mes de test | Variante vs. expansiva | Diferencia media (M) | Primigenias en que gana | p (Wilcoxon) |
|---|---|---|---|---|
| 202106 | rotos_todos | -1.82 | 4 de 10 | 0.334 |
| 202106 | rotos_todos conservando 202102 | -1.22 | 4 de 10 | 0.432 |
| 202104 | rotos_todos | -9.53 | 0 de 10 | 0.002 |
| 202104 | rotos_todos conservando 202102 | -3.80 | 1 de 10 | 0.014 |

Sacar los meses rotos (`rotos_todos`) **no le gana a usar toda la historia**: en 202106 la diferencia no se distingue de cero y en 202104 pierde.

## Screening (test 202106, una primigenia)

Las 10 mejores de 58 corridas, más la referencia. El orden es exploratorio: con 58 candidatas, parte de la ventaja de las primeras es ruido, y la de `rotos_todos` no se sostuvo con 10 primigenias.

| Experimento | Meses de train | Meseta (M) | Dif. vs expansiva | Ganancia a 10.000 | AUC |
|---|---|---|---|---|---|
| D_drop_202103 | 27 | 502.78 | +14.95 | 489.5 | 0.92707 |
| drop_202103 | 27 | 502.78 | +14.95 | 489.5 | 0.92707 |
| rotos_todos | 20 | 502.71 | +14.88 | 491.7 | 0.92783 |
| rotos_D_sombra | 16 | 502.37 | +14.54 | 491.7 | 0.92693 |
| rotos_sombra_202103 | 17 | 501.27 | +13.44 | 489.5 | 0.92621 |
| rotos_D | 18 | 500.94 | +13.11 | 495.0 | 0.9269 |
| fantasma_corregido | 26 | 499.37 | +11.54 | 493.9 | 0.92744 |
| D_drop_202104 | 27 | 499.09 | +11.26 | 489.5 | 0.92654 |
| rotos_sombra | 18 | 498.33 | +10.50 | 485.1 | 0.92736 |
| sin_etiquetas_atipicas | 23 | 497.86 | +10.03 | 489.5 | 0.92686 |
| expansiva | 28 | 487.83 | +0.00 | 486.2 | 0.92761 |
