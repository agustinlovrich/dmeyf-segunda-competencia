# Comp02 — Cómo (y por qué) llegamos a "Shapley por mes"

Este documento cuenta la **secuencia lógica** que nos llevó, dentro del ángulo "meses de entrenamiento", desde probar ventanas a mano hasta valuar cada mes con Shapley. La idea es que quien lo lea entienda **por qué cada paso**, no solo el método final.

---

## 0. La restricción del ángulo
El ángulo es **"meses de entrenamiento"**: la *única* perilla que podemos mover es **qué meses entran al train**. No se toca nada más:
- la etiqueta es fija: `clase01 = BAJA = {BAJA+1, BAJA+2}`;
- la ganancia se mide sobre BAJA+2 (+1.072.500 / −27.500);
- DQ, feature engineering (762 features), undersampling 0.1 y la config del modelo son las del baseline.

Y la **lente** es una sola: ¿este mes **ayuda o perjudica la ganancia**? Nada de distribuciones ni drift (eso es otro ángulo).

---

## 1. Primer intento: ¿cuánta historia? (ventanas)
La pregunta natural: ¿conviene toda la historia o una ventana reciente? Probamos `expansiva` (todo) vs `v6, v12, v18, v24` (últimos N meses), con walk-forward.

**Resultado:** toda la historia queda arriba; las ventanas cortas pierden. Primera señal de que **recortar no ayuda**.

---

## 2. Segundo intento: sacar meses "sospechosos" (drops con hipótesis)
En vez de recortar por antigüedad, atacamos meses puntuales que la exploración forense marcó como raros: COVID (`sincovid`), meses de campaña de bajas (`drop_202103`, `drop_202105`), meses rotos de carga (`drop_202006`), zombis, etc.

Esto es, en esencia, **Leave-One-Month-Out (LOMO)**: saco un mes (o pocos), reentreno, y comparo la ganancia contra "toda la historia".

**Resultado:** casi todo **empate técnico** con toda la historia (dentro del ruido). La única señal real apareció en el escenario del submit (fold gap0): sacar los meses de campaña `202103`/`202105` cuando están en la ventana reciente. El resto: nada.

---

## 3. El control que faltaba: placebos
Antes de creernos cualquier "ganador", una pregunta incómoda: cuando `drop_202103_202105` parece ayudar, ¿es **porque esos meses son especiales**, o porque **sacar DOS meses cualesquiera** ya perturba el modelo y a veces sube? Para responder, el control **placebo**: sacar meses al azar, muchas veces, y ver cuánto "ayuda" por puro azar.

**Resultado:** **no se rechaza H0.** Ningún mes que sacamos le gana a toda la historia más de lo que le gana un placebo. Y lo confirmamos **replicando con dos semillas** (agus y nico): la misma conclusión aparece en las dos.

---

## 4. El problema que quedó (y que motiva Shapley)
Hasta acá, la conclusión es sólida pero el **método tiene un techo**: el LOMO y los drops miden el aporte de cada mes **solo contra el conjunto completo**. Eso ignora algo clave:

> Un mes puede ser **inocuo cuando lo sacás del total** (LOMO ≈ 0) pero **tóxico en combinación** con otros meses. El LOMO no puede ver esa interacción.

Y esto no es una intuición nuestra: la literatura de **data valuation** lo dice explícito. El paper fundacional (Data Shapley, Ghorbani & Zou 2019) muestra que **Leave-One-Out es apenas mejor que valuar al azar**, justamente porque solo mira el margen contra el total. El estándar para valuar datos "bien" es el **valor de Shapley**.

---

## 5. Qué es "Shapley por mes" y por qué lo resuelve
El valor de Shapley de un mes `M` es su **aporte marginal a la ganancia, promediado sobre muchos subconjuntos** de los demás meses:

```
phi(M) = promedio sobre subconjuntos S de [ ganancia(S ∪ M) − ganancia(S) ]
```

En vez de preguntar solo "¿qué pasa si saco M del total?", pregunta "¿cuánto aporta M **en promedio, con cualquier combinación de meses**?". Con eso:
- **Ve interacciones y redundancias** que el LOMO no ve.
- Da a cada mes **un número en M$ de ganancia**: `phi(M)` bajo o negativo = **mes que perjudica**.
- Cumple una propiedad linda de control: `suma de los phi = ganancia(todos) − ganancia(vacío)` (la ganancia total se reparte entre los meses).

Es, literalmente, el método de data valuation del paper, aplicado con **el mes como "jugador"** (el paper lo llama *group Shapley* cuando el jugador es un grupo de datos, acá el grupo = un mes) y **medido en nuestra métrica real, la ganancia**.

> **La frase que resume el salto:** el LOMO ya nos dijo *"individualmente, ningún mes mueve la aguja"*. Shapley puede mostrar algo que el LOMO no puede: que **algunos meses solo perjudican en combinación**. Esa es la pregunta que queda abierta y que Shapley responde.

---

## 6. Decisiones de implementación (para que sea corrible)
Shapley exacto es carísimo (promediar sobre todos los subconjuntos). Las decisiones que tomamos:

- **Truncated Monte-Carlo Shapley (TMC, Ghorbani & Zou):** se recorren permutaciones aleatorias de meses, se agregan de a uno y se mide el salto de ganancia; se **trunca** una permutación cuando la ganancia ya llegó cerca de la del total (los marginales que quedan ~ 0). Baja muchísimo el número de entrenamientos.
- **Caché por subconjunto de meses:** subconjuntos repetidos entre permutaciones no se reentrenan.
- **Config liviana (256/1500) y pocas semillas:** el promedio sobre permutaciones ya reduce la varianza; no hace falta el modelo pesado para *valuar*.
- **Foco opcional en meses recientes (`MES_MIN`):** los meses viejos sueltos dieron ~0 en el LOMO; se pueden dejar como "background" fijo y valuar solo los recientes, donde está la señal. Más barato y enfocado.
- **Target 202106 (producción), etiqueta fija:** todo medido en ganancia sobre el mes que se predice, sin tocar el baseline.

Validamos el algoritmo con un juego de valor conocido: cumple la eficiencia (suma de phi = total) y detecta correctamente tanto un mes tóxico como un mes que **solo es malo en combinación** con otro.

---

## 7. Cómo se lee el resultado (y la salvedad honesta)
La salida es `shapley_meses.csv`: cada mes con su `phi` en M$ de ganancia, ordenado de **más tóxico a más valioso**.

- `phi` **negativo o bajo** → mes que perjudica (agregarlo baja la ganancia en promedio).
- `phi` **alto** → mes que aporta.

**La salvedad:** sigue siendo ganancia, y la ganancia tiene ruido entre semillas. Un `phi` chico puede ser ruido. Por eso Shapley **no reemplaza** al test estadístico: los meses que salgan tóxicos se confirman con el walk-forward y el `signif` (Wilcoxon/bootstrap). Shapley **genera** el candidato con rigor; el walk-forward lo **juzga**.

---

## Resumen de la secuencia
1. Ventanas → toda la historia gana. 
2. Drops con hipótesis (LOMO) → empate, salvo campaña en el submit. 
3. Placebos → **no se rechaza H0**, replicado en dos semillas. 
4. Pero el LOMO tiene un techo: no ve interacciones (la literatura: *LOO ≈ random*). 
5. **Shapley por mes** = valuar cada mes en ganancia promediando sobre subconjuntos → ve interacciones y da un valor por mes. 
6. Implementado con TMC + caché + config liviana para que corra. 
7. Se lee como "qué mes perjudica", y se confirma con el test estadístico.

*Script: `run_comp02_shapley_meses.R`. Referencia: Ghorbani & Zou, "Data Shapley: Equitable Valuation of Data for Machine Learning", ICML 2019.*
