# Comp02 — Selección de meses por distancia de población y por transferencia

Experimento del ángulo "meses de entrenamiento": elegir qué meses sacar del train con un **criterio objetivo y data-driven**, en lugar de hallazgos forenses. Script: `run_comp02_adversarial.R`.

## 1. Por qué se pensó

En las corridas previas (screening de 24 estrategias + placebos) el resultado fue **H0: toda la historia rinde tanto como cualquier recorte**. Los `drop` por **variables rotas (X)** no ayudan, y lo único que mueve la aguja es sacar los meses con **etiqueta envenenada (202103, 202105)** y solo para el submit. Eso dejó una pregunta abierta de la literatura:

> ¿Hay algún mes cuya **población de clientes** ya no se parezca a la que vamos a predecir — un "cambio estructural irreversible" — que convenga sacar?

Hasta ahora los recortes se eligieron por **corazonada forense** (régimen 202003, rotura 202006, campaña 2021). Este experimento lo reemplaza por una **medición**: dejar que los datos digan qué mes está "lejos" del objetivo, sin inventar umbrales. Es la traducción operativa de la **Condición B** (cambio de población / *survivorship bias*) que aparece en la teoría de churn.

## 2. Cómo se pensó (diseño)

Se puntúa cada mes candidato por **dos criterios complementarios**, y de cada uno se derivan estrategias de **selección de meses** (no toca features ni etiquetas; es el ángulo "solo meses").

### 2.1 Dos distancias: P(X) y P(Y|X)

- **(A) Adversarial — distancia de población P(X).** Se entrena un clasificador que intente distinguir "filas del mes M" vs "filas del mes de test T". Si las separa fácil (AUC alta), M es poblacionalmente lejano. Esto es un **classifier two-sample test**: la capacidad de un clasificador para separar dos muestras es una medida de distancia entre sus distribuciones (Lopez-Paz & Oquab, 2017). En la práctica de Kaggle se conoce como *adversarial validation* y se usa para detectar *covariate shift* entre train y test. Solo usa X → no hay leakage de la etiqueta.

- **(B) Label-aware — transferencia P(Y|X).** Se entrena el baseline **solo con el mes M** y se mide su **ganancia sobre el test T**. Un mes que transfiere mal tiene la **relación X→Y corrida** — que es lo que *realmente* perjudica a un modelo de gradient boosting (Frénay & Verleysen, 2014, sobre el daño del *class/label noise*). Este criterio apunta a la **Condición A** (inversión del target / *concept drift* condicional), que es el mecanismo detrás de {202103, 202105}.

La distinción es deliberada: **P(X)** mide si cambia la población; **P(Y|X)** mide si cambia la relación que el modelo tiene que aprender. Son cosas distintas y el daño real vive en la segunda.

### 2.2 Validación y guardrails

- **Walk-forward** idéntico al resto: train ≤ T−2, gap en T−1, test en T; folds 202106/202105/202104 (gap1) + gap0 (202106, train ≤ T−1). Se compara cada estrategia contra `expansiva` **en el mismo fold**, con el **piso de ruido** entre semillas como vara. Este gap es, de hecho, la **purga/embargo** de la validación de series temporales financieras (López de Prado, 2018): evita que el horizonte de 2 meses de la etiqueta se filtre entre train y test.
- **Sin umbral absoluto inventado:** los criterios solo **ordenan** los meses; **cuántos sacar lo decide la ganancia** del walk-forward (`drop1/2/3`). El corte "desde X" (`desde_salto`) solo se arma si hay un **acantilado real** (un salto outlier en la curva), no una pendiente suave.
- **Control negativo** (`drop_bottomK`): sacar los meses *más parecidos* / *de mejor transferencia*. Si sacar los peores ayuda pero sacar los mejores no (o empeora), la señal es real y no ruido de cantidad de filas.
- Se reporta el **piso** (AUC del test vs el mes T−2) para leer la distancia adversarial relativa.

## 3. Resultados esperados

- **Lo más probable: H0 otra vez.** La apuesta forense de régimen (`desde_202003`) ya perdió, y la conclusión general es que toda la historia gana. Si el adversarial y el label-aware también dan empate, se pasa de "un null" a un **null robusto por triangulación**: tres criterios independientes (hallazgos forenses, placebos/azar, y ahora población/transferencia) coincidiendo.
- **Dónde podría haber info nueva:** las **tablas de distancia/transferencia** por mes, independientes de la ganancia. Si existiera un **acantilado** (un mes donde la población salta y no vuelve, o donde la transferencia se derrumba), se detecta y se cuantifica — algo que no teníamos.

## 4. Resultados preliminares (lo que ya se ve)

- **(A) Adversarial: saturado.** AUC ≈ **1.0000** para casi todos los meses (incluso 202104 vs 202106 = 0.9994). Interpretación: el *covariate shift* de P(X) es **casi total** — con la inflación argentina, los montos nominales en pesos tienen rangos que no se superponen entre años, y un solo split separa los meses. **Como ranking quedó inútil (sin resolución)**, pero es un hallazgo en sí mismo: **el shift de población es enorme y, sin embargo, el modelo lo tolera** (ya que todos los `drop` por X dieron H0). Es la **Condición B presente pero inofensiva**.
- **(B) Label-aware: sano y con resolución.** Un modelo de un solo mes de 2019 predice 202106 con **AUC ~0.88 y ganancia ~390–427 M** (vs ~490 M de toda la historia). Hay gradiente real y los meses viejos **transfieren bien** → su relación X→Y sigue sirviendo, consistente con H0. Es una pendiente suave, sin acantilado por ahora.

## 5. Honestidad metodológica (limitaciones)

- **El adversarial sobre X mide lo que no daña.** El modelo de churn usa las features **crudas**; el shift crudo (AUC=1) es el que el modelo ve y, empíricamente, tolera. "Arreglar" el adversarial rank-normalizando por mes mediría una distancia que el modelo **no usa**, elegida para dar resolución — un grado de libertad sospechoso. Por eso el criterio que decide es el **label-aware**, no el adversarial.
- **El label-aware con 1 semilla es ruidoso** (~±7 M por el desvío entre semillas). El ranking es **orientativo**; la decisión fina de cuántos meses sacar la toma la **ganancia del walk-forward con el piso de ruido**, no el scan.
- **Sigue siendo selección de meses**, no feature engineering: los clasificadores auxiliares solo puntúan meses; el modelo final entrena con las 762 features del baseline, sin tocar, sobre los meses elegidos.

## Bibliografía

- López de Prado, M. (2018). *Advances in Financial Machine Learning*. Wiley. — Purged/embargoed walk-forward cross-validation para targets con horizonte temporal.
- Chapelle, O. (2014). *Modeling Delayed Feedback in Display Advertising*. KDD'14. — Etiquetas retrasadas; "negativos" recientes como positivos censurados; PU-learning y modelos de supervivencia.
- Lopez-Paz, D. & Oquab, M. (2017). *Revisiting Classifier Two-Sample Tests*. ICLR. — Fundamento formal de usar la AUC de un clasificador como distancia entre distribuciones (base del adversarial validation).
- Frénay, B. & Verleysen, M. (2014). *Classification in the Presence of Label Noise: A Survey*. IEEE TNNLS. — El *class/label noise* como el ruido más dañino para la clasificación.
- Quiñonero-Candela, J. et al. (2009). *Dataset Shift in Machine Learning*. MIT Press. — Covariate shift y P(Y|X) shift.
- Sugiyama, M. & Kawanabe, M. (2012). *Machine Learning in Non-Stationary Environments*. MIT Press. — Importance weighting bajo covariate shift.

*Salidas del script: `adv_distancias.csv` (adv_auc, adv_vs_piso, lab_gan_M por mes), `adv_folds.csv`, `adv_resumen_gap1*.csv`, `adv_resumen_gap0.csv`.*
