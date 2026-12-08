# Experimento "Meses de entrenamiento" — Competencia 02 (DMEyF 2026)
### ¿Qué meses conviene usar para entrenar? — primera corrida, 8 estrategias

---

## El mensaje en una línea

> **Da casi igual qué meses se usen para entrenar: usar toda la historia rinde tanto como cualquier recorte o exclusión. Lo único que empeora es usar muy pocos meses.**

---

## 1. Qué se hizo

En el ángulo *meses de entrenamiento*, lo único que cambia entre experimentos es **qué meses entran al train**; todo lo demás (features, hiperparámetros, undersampling, semillas) queda **fijo**, para que cualquier diferencia de ganancia se deba solo a los meses.

- **Dataset:** 4.707.495 filas, **32 meses** (201901 → 202108).
- **Baseline común:** DQ + FE lags/deltas (762 features) · undersampling 0.1 · hiperparámetros de la BO (hojas 2048 / árboles 4096) · semillerío de 10.
- **Ganancia:** +1.072.500 por BAJA+2 capturada, −27.500 por envío errado.
- **Validación:** walk-forward (no hay leaderboard). **Cómputo: ~124 h (~5–6 días)**, 240 modelos.

### Cómo se validó

![Diseño walk-forward](figuras_md/informe_comp02_meses_entrenamiento_01.png)

Para cada mes de test **T**: se entrena hasta **T−2**, se deja un **gap** en T−1 y se testea en T. Se usan 3 folds (test en 202106, 202105, 202104) y se promedia. 202108 queda reservado como futuro real.

---

## 2. Los 8 experimentos realizados

| # | Estrategia | Qué meses entrena | Ganancia media (M) | AUC |
|---|---|---|---|---|
| 1 | `expansiva` | Toda la historia disponible | **454,1** | 0.933 |
| 2 | `sin2019` | Todo menos el quiebre 2019 (201908–202001) | 452,3 | 0.932 |
| 3 | `sinambos` | Todo menos COVID + 2019 | 449,7 | 0.932 |
| 4 | `v24` | Últimos 24 meses | 447,7 | 0.932 |
| 5 | `v12` | Últimos 12 meses | 441,7 | 0.931 |
| 6 | `sincovid` | Todo menos COVID (202003–202006) | 441,7 | 0.932 |
| 7 | `v6` | Últimos 6 meses | 429,8 | 0.928 |
| 8 | `estacional` | Solo el mismo mes calendario que el test (2 meses) | 392,3 | 0.908 |

Las 3 figuras siguientes responden, una por una, las tres preguntas del experimento.

---

## 3. Pregunta 1 — ¿Cuánta historia conviene usar?

![Cuánta historia](figuras_md/informe_comp02_meses_entrenamiento_02.png)

**Respuesta:** la ganancia sube al principio y **se aplana a partir de ~12 meses**. Pasar de 1–2 años a toda la historia **no agrega nada**. Lo único que pierde claramente es achicar demasiado (6 meses, y sobre todo `estacional` con solo 2 meses).

---

## 4. Pregunta 2 — ¿Sacar los meses "malos" ayuda?

![Exclusión](figuras_md/informe_comp02_meses_entrenamiento_03.png)

**Respuesta:** **no.** Sacar COVID, sacar el quiebre electoral 2019, o sacar ambos, deja la ganancia en la **misma zona** que usar todo. Los meses "problemáticos" no perjudican lo suficiente como para que convenga quitarlos.

---

## 5. Pregunta 3 — Entonces, ¿de qué depende la ganancia?

![Dónde está la variación](figuras_md/informe_comp02_meses_entrenamiento_04.png)

**Respuesta:** mucho más de **qué mes se predice** que de la estrategia. La ganancia varía ~270 M entre meses de test (porque cada mes tiene distinta cantidad de bajas), contra ~60 M entre estrategias y apenas ~6 M entre las 4 mejores. Esto explica por qué las diferencias entre estrategias son tan chicas: **están tapadas por el ruido del mes de test.**

---

## 6. Conclusión

- **No se rechaza la hipótesis nula (H0):** entrenar con **toda la historia** rinde tanto como cualquier selección de meses.
- Las 4 mejores estrategias están dentro de **~6 M** entre sí = por debajo del piso de ruido (~4,7 M) → **empate técnico**.
- **Decisión práctica:** para el modelo final, usar toda la historia. Es lo más simple y no se pierde ganancia.

---

## 7. Pros, contras y preguntas para debatir

**Fortalezas**
- Experimento **controlado**: la única variable es qué meses entran → atribución limpia.
- Walk-forward sin fuga temporal, replicable.
- Resultado **negativo claro y accionable**: "usá todo" simplifica el modelo final.

**Limitaciones**
- La ventaja de `expansiva` (~6 M) está **dentro del ruido** → no es "la mejor", solo que **nada la supera**.
- Solo **3 folds** → poca potencia estadística; la varianza del mes de test (~270 M) **tapa** las diferencias finas.
- La BO se optimizó sobre toda la historia → podría favorecer levemente a las ventanas grandes.
- La ganancia es el máximo "oráculo" (corte óptimo a posteriori); falta reportar **ganancia a corte fijo**.
- Config pesadísima (2048/4096) → 6 días para 8 estrategias.

**Para discutir**
1. ¿La ventaja de `expansiva` es real o ruido? ¿Más folds o un test estadístico?
2. ¿Un modelo más liviano discriminaría mejor y permitiría barrer más estrategias?
3. ¿Excluir meses *puntuales* (la devaluación 201908, el mes roto 202006) cambia algo que los bloques no capturan?

---

## 8. Próximos pasos

Ampliar a **26 estrategias** (ventanas finas, exclusión quirúrgica de meses/shocks, estacionalidad, geometría) en dos etapas: *screening* liviano para rankear, luego config oficial sobre las ganadoras. Después, entrenar la ganadora para el submit de **202108**.
