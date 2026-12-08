# Comp02 — Curva "por daño": ¿sacar meses rotos mejora la ganancia?

**Respuesta corta: no.** Sacar los meses más dañados del train —de a uno o los diez juntos, en un orden fijado de antemano por un criterio estructural (cuántas variables se rompen ese mes), no por la ganancia— **no mueve la ganancia** más allá del ruido. El único cambio real es el drop de **202105** (pausa de campaña de jul-2021), y se ve **solo** en el escenario de 1 fold, que es inestable.

Metodología: mismo pipeline/baseline que `meses_todo` (FE 762, undersampling, hiperparámetros fijos), config liviana, **10 semillas** por punto. Para k = 0…10 se sacan los k meses más dañados (orden fijo abajo) y se mide ganancia en walk-forward. Es **acumulativo** y **no elige nada mirando el resultado**.

Orden de daño (peor → mejor): `202006, 201910, 201905, 202002, 202009, 202010, 202102, 201904, 202105, 202103`.

---

## 1. Las dos curvas

![curvas con banda de ruido](figuras_md/resultados_resumen_curva_dano_01.png)

- **Azul (lo que importa):** el walk-forward honesto, que replica el horizonte del submit (etiqueta 2 meses adelante). Va de **525.2 M** (sin sacar nada) a **519.8 M** (sacando los 10). Todo el recorrido queda entre **515 y 526 M**: ruido.
- **Naranja:** gap0, un solo mes de test (202106, h=1). Mucho más ruidosa. El salto a **487 M** aparece recién al sacar **202105**.

## 2. ¿Es significativo? El cambio vs la base, con banda de ruido

![delta vs base gap1](figuras_md/resultados_resumen_curva_dano_02.png)

Cada barra es `ganancia(k) − ganancia(base)` en el WF honesto. La banda gris es **±2 SE de la diferencia** (≈ intervalo de ~95 %). **Todas las barras caen dentro de la banda** y **saltan de signo** (algunas suben, otras bajan, sin tendencia). Esa es la firma del azar: si sacar meses ayudara, verías una pendiente clara que se despega de la banda. No la hay.

## 3. Por qué la curva naranja (gap0) no se puede usar para rankear meses

![gap0 swings](figuras_md/resultados_resumen_curva_dano_03.png)

gap0 tiene **un solo mes de test**, así que su incertidumbre real está dominada por eso, no por las semillas. Se ve clarísimo: la curva **salta ±20 M** entre puntos, mientras que la banda de semillas (gris) es de apenas ±2–4 M. O sea, los saltos **no** son ruido de semilla: son el fold único cambiando de humor cada vez que tocás el train. El **único** salto con explicación externa es **202105** (+21 M), que es la **campaña**, no el "daño". Por eso ese efecto lo confirmamos aparte (Wilcoxon + bootstrap sobre las 24 estrategias), no mirando esta curva.

## 4. Por qué todo esto da plano

![tamano de train](figuras_md/resultados_resumen_curva_dano_04.png)

Los meses más dañados son **viejos y chicos** (202006 = COVID, 201910, 201905 — lejos de los folds de test). Sacar uno baja el train ~15k filas sobre ~437k (**~3 %**). El modelo prácticamente ni se entera: por eso la ganancia no se mueve.

---

## 5. 🚨 SPOILER: ESTO NO ES PARTE DE NUESTRO ANÁLISIS, ES SOLO CONTEXTO

Para que se vea que la curva por daño **no es plana porque el método no detecte nada**, la ponemos al lado de la curva por **recencia** (sacar el mes más **viejo** primero, acumulado — la familia `ventanas` de `meses_todo`). Misma métrica, mismo escenario (gap1 sin 202105). **No es nuestro ángulo; es la referencia de "qué pasaría si sí importara".**

![dano vs recencia](figuras_md/resultados_resumen_curva_dano_05.png)

- **Azul (daño):** plano, pegado al cero, dentro del ruido. Sacar meses rotos no hace nada.
- **Naranja (recencia):** se **desploma** hasta −36 M cuando empezás a tirar meses viejos (v6 = solo 6 meses de train). Acá sí hay señal — pero es la señal trivial de **"tenés menos datos"**, no de que esos meses sean "malos".

La moraleja: el experimento **sí** distingue cambios reales (la curva naranja se mueve muchísimo). Que la curva por daño quede plana **es el resultado**, no una limitación del método.

---

## Conclusión

1. **No existe una secuencia mágica de meses para sacar.** En el escenario que importa (WF honesto) el paisaje es **plano dentro del ruido**. Quien reporte "saqué estos K meses y gané X M" está pescando ruido (winner's curse).
2. **El único drop que mueve la aguja es el de campaña (202103/202105)** y se ve solo en gap0 (h=1), que es de alta varianza. Coherente con el menú de estrategias y con los placebos (no se rechaza H0).
3. El valor de este experimento es **mostrar honestamente que el paisaje es plano**, no vender un ganador. Lo formal (p-valores) sale del pooling agus+nico en `signif` (Wilcoxon + bootstrap).

*Archivos fuente:* `curva_dano_folds.csv`, `curva_dano_resumen_gap1.csv`, `curva_dano_resumen_gap1_sin202105.csv`, `curva_dano_resumen_gap0.csv`, `comp02_curva_dano.log`.
