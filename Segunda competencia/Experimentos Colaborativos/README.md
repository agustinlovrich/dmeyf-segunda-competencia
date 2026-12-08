# Experimentos colaborativos · DMEyF 2026 · Segunda competencia

**Tema:** ¿qué meses conviene usar para entrenar el modelo de predicción de baja de clientes?

## Anexo

1. **Todos los scripts utilizados:** en las carpetas de abajo (GitHub).
2. **Cómo correrlos desde el dataset de la competencia:** [COMO_REPLICAR.md](COMO_REPLICAR.md) y el README de cada carpeta.
3. **Archivos originales de las salidas:** [Drive (salidas_experimentos_comp02.zip)](https://drive.google.com/file/d/1hbcnlTtN8ucRMwG5f337c5VeC3zlpXoZ/view?usp=sharing)

## Resultado principal

| Mes de test | Variante vs. expansiva | Diferencia media (M) | Primigenias en que gana | p (Wilcoxon) |
|---|---|---|---|---|
| 202106 | rotos_todos | -1.82 | 4 de 10 | 0.334 |
| 202106 | rotos_todos conservando 202102 | -1.22 | 4 de 10 | 0.432 |
| 202104 | rotos_todos | -9.53 | 0 de 10 | 0.002 |
| 202104 | rotos_todos conservando 202102 | -3.80 | 1 de 10 | 0.014 |

Sacar los 8 meses con variables rotas **no le gana a usar toda la historia** (10 primigenias × 10 semillas; detalle en [z-exps_finales](z-exps_finales)).

La etapa exploratoria encontró un caso particular: cuando el entrenamiento llega hasta el mes anterior al de test (sin gap), sacar **202105** mejora la ganancia ([conclusiones](9-conclusiones_resultados/conclusiones_meses_que_perjudican.md)). Ese hallazgo sale de configuraciones livianas y de un solo mes de test, y no se probó en las corridas finales de 10 primigenias.

![Efecto de cada poda](9-conclusiones_resultados/figuras/g1_efecto_podas.png)

![Curva de ganancia](9-conclusiones_resultados/figuras/g2_curva_ganancia.png)

![Folds](9-conclusiones_resultados/figuras/g3_folds.png)

![Curva de daño](9-conclusiones_resultados/figuras/g5_curva_danio.png)

## Familias de experimentos

| Carpeta | Pregunta | Resultado |
|---|---|---|
| [0-baselines](0-baselines) | ¿Cuál es el pipeline de referencia? | Define el pipeline que comparten todos los experimentos y genera el baseline para el submit (202108). |
| [01-dags_y_decisiones](01-dags_y_decisiones) | ¿Qué hipótesis se plantearon y por qué? | Diagramas causales y registro de decisiones. No hay scripts. |
| [1-preliminar](1-preliminar) | ¿Cuánta historia conviene? | Con 8 estrategias, la expansiva (toda la historia) quedó primera. |
| [2-meses_todo_primera_vuelta](2-meses_todo_primera_vuelta) | ¿Qué ventana o recorte de meses rinde más? | En walk-forward con gap, ningún recorte supera a toda la historia fuera del ruido. Replicado con dos semillas primigenias. |
| [3-meses_que_perjudican](3-meses_que_perjudican) | ¿Hay meses que dañan la predicción? | Sacando un mes por vez, las 28 diferencias son menores o iguales a cero. |
| [4-meses_todo_segunda_vuelta_estadisticos](4-meses_todo_segunda_vuelta_estadisticos) | ¿Las diferencias son reales? | Wilcoxon pareado y bootstrap: sin ganadores con gap; sin gap, sacar 202105 gana. |
| [5-curva_danio](5-curva_danio) | ¿Qué pasa al sacar meses en un orden fijado de antemano? | Plano hasta 6 meses sacados; sin gap, el salto aparece al sacar 202105. |
| [6-shapley_meses](6-shapley_meses) | ¿Cuánto aporta cada mes, promediando coaliciones? | Los 28 valores son positivos. |
| [7-meses_auditoria](7-meses_auditoria) | ¿Qué meses son sospechosos mirando solo los datos? | Health-score por mes y screening de meses con etiqueta anómala. |
| [8-adversarial](8-adversarial) | ¿Qué meses son distintos al mes a predecir? | No cambia la conclusión: los meses viejos transfieren bien. |
| [9-conclusiones_resultados](9-conclusiones_resultados) | Síntesis de las carpetas 1 a 6 y 10. | Documento principal: `conclusiones_meses_que_perjudican.md`. |
| [10-iteraciones_poda_meses](10-iteraciones_poda_meses) | ¿Cuántos meses conviene sacar? | Con una regla fijada antes de correr, solo se mantuvo sacar 202105. |
| [z-exps_finales](z-exps_finales) | ¿Se sostiene el mejor candidato? | No supera a la expansiva. |
| [informes](informes) | Reportes en HTML y PDF (descargar para verlos). | |

## Diseño común

- Target de entrenamiento: BAJA+1 y BAJA+2. Evaluación: BAJA+2.
- Data quality por mes, lags y delta-lags de orden 1 y 2 (762 variables), undersampling 0,1.
- Modelo: LightGBM. Ganancia: +1.072.500 por BAJA+2, −27.500 por cada otro envío.
