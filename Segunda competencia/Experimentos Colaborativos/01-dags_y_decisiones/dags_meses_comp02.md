# DAGs del ángulo "meses de entrenamiento" (comp02)

Tres vistas del mismo problema: por qué ciertos meses se consideran para sacar del entrenamiento. De la más detallada (causal) a la más resumida (derivación).

## 1. DAG causal

El grafo causal del ángulo, de izquierda a derecha: **causa (evento) → mes contaminado → estrategia que lo saca**. Es un DAG de verdad (no un árbol) por tres cosas: **`202006` es un nodo compartido** por dos causas a la vez (COVID/ASPO y rotura de datos); la contaminación **se propaga por lags** (`202006 → 202007 → 202008`, flechas amarillas); y hay estrategias **cross-cluster** que toman meses de causas distintas (`sin_etiquetas_atipicas`, `sin_meses_fantasma`, flechas violetas). Sacar un mes es intervenir sobre ese nodo.

![1. DAG causal](figuras_md/dags_meses_comp02_01.png)

## 2. Meses agrupados por causa

Vista exploratoria: cada **causa** (contenedor punteado) agrupa los **meses** concretos que ensucia, y de cada grupo salen las **estrategias** que quitan esos meses. Más fácil de leer, pero pierde los cruces entre causas (no muestra que un mes pueda venir de dos).

![2. Meses agrupados por causa](figuras_md/dags_meses_comp02_02.png)

## 3. Derivación de estrategias

Nivel más alto, sin meses: **causa → estrategia → combinación**. Muestra cómo las estrategias compuestas se arman juntando otras — `combinada limpia` = `desde_202003` sin la campaña; `combinada estricta` = la limpia + rotura + zombis.

![3. Derivación de estrategias](figuras_md/dags_meses_comp02_03.png)
