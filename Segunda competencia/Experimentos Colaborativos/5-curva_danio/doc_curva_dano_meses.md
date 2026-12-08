# Comp02 — Curva "por daño": qué se pensó, qué se hizo, qué sigue

Ángulo "meses de entrenamiento". Este documento traza el razonamiento que llevó a construir la **curva de ganancia vs meses sacados por daño**, las decisiones metodológicas, el diagnóstico que fija el orden de los meses, y qué corre el próximo script.

---

## 1. Qué se pensó (motivación y descarte de alternativas)

**La pregunta disparadora:** ya vimos que sacar `{202103, 202105}` mejora la ganancia en el escenario del submit. ¿Y si vamos **iterando**: probar todas las combinaciones de meses a sacar, ver cómo mejora progresivamente, y quedarnos con la mejor?

Se evaluaron tres caminos y se descartaron dos:

**a) Exhaustivo (todas las combinaciones) — DESCARTADO.**
- Inviable: el train usa ~28 meses etiquetados → 2²⁸ ≈ 268 millones de subconjuntos, a ~25 min cada uno.
- Inválido aunque fuera viable: con 2–3 folds y ruido ~2–4 M, elegir "el mejor de millones" encuentra ganadores que son **puro azar** (winner's curse). El experimento de placebos del equipo ya dio **no se rechaza H0**: sacar meses específicos no le gana a sacar meses al azar.

**b) Greedy backward (sacar el mejor mes en cada paso, iterar) — DESCARTADO.**
- Su primer paso ES *leave-one-month-out*; iterarlo capta interacciones (que existen: `drop_202103_202105` rinde más que la suma de sacarlos de a uno).
- Pero **sobre-ajusta por falta de folds**: elige en cada paso "el que mejor le pega a *estos* meses de test". Con gap0 = un solo fold (202106), optimizar la selección contra un único mes es memorizar, no aprender. El problema no es el método, es que **no hay suficientes folds independientes** para validar una búsqueda.

**c) Curva de orden fijo — ELEGIDO.**
- Sacar meses en un **orden decidido de antemano**, por un criterio **externo a la ganancia del fold** (no circular), y graficar ganancia vs nº de meses sacados.
- No es un optimizador, es una **visualización honesta**: muestra la forma del paisaje sin elegir nada mirando el resultado.

**Sobre combinaciones (aclaración importante):** probar combinaciones no está mal *per se*. Lo que sobre-ajusta es **probar muchas y quedarse con el pico**. Un **menú corto pre-registrado** (los combos forenses: `{202103,202105}`, `sin_etiquetas_atipicas`, etc.) + bootstrap + BH es válido — y ya está cubierto por las 24 estrategias de `signif_run`. La curva de orden fijo es complementaria: no busca el óptimo, muestra la tendencia.

---

## 2. Decisiones metodológicas

**El orden de daño sale de un criterio ESTRUCTURAL, no de la ganancia.** Esta es la clave que lo hace honesto:
- **Ranking que sobre-ajusta** (greedy/canaritos): ordenar por "cuánto mejora la ganancia del fold" → circular.
- **Ranking pre-especificado** (este): ordenar por una **propiedad conocida del dato crudo** — cuántas variables se rompen ese mes — fijada antes de mirar ningún resultado.

**Se definieron tres "sabores" de daño** (y se decidió qué entra al orden):

| Sabor | Qué es | ¿Entra al DANO_ORDER? |
|---|---|---|
| **Glitch de carga** | variable normalmente activa que cae a 0/NA ese mes (error de datos) | **Sí** |
| **Etiqueta atípica** | la tasa de baja del mes se desvía de sus vecinos (ej. pausa de campaña jul-2021) | **Sí** (202103, 202105) |
| **Feature no lanzado** | variable vacía porque el producto no existía aún (ej. app móvil en 2019) | **No** — sacar esos meses = sacar historia vieja, ya lo cubre la curva de recencia |

**Dos curvas, para comparar en un gráfico:**
- **Por daño**: sacar el mes más roto primero. Si los meses rotos molestan, esperás que **suba** al principio.
- **Por recencia**: sacar el mes más viejo primero (= las ventanas `v6…v24`, ya corridas). Esperás que **baje**.
- Con la **banda de ruido** encima, se ve de un vistazo si alguna secuencia se despega.

---

## 3. Qué se hizo (el diagnóstico liviano)

Para que el orden sea **reproducible y trazable**, se escribió `run_comp02_diag_meses_rotos.R`: solo agregaciones (`data.table`), sin modelos ni FE. Cuenta, por mes y variable, la fracción de valores no-cero/no-NA; una variable está "rota" ese mes si cae a 0 pese a ser normalmente activa (actividad mediana > 1%).

**Cómo se corrió (2026-11-06):** la VM estaba ocupada con `signif_run` y la máquina local tenía solo ~0.9 GB libres (crudo 2.2 GB), así que **no se pudo correr el script R completo** (haría `fread` de todo → OOM). Se resolvió con un **conteo en streaming con Python/pandas** (chunks de 60k filas, memoria baja), que da exactamente el mismo conteo de variables rotas sin cargar todo en RAM. Resultado:

### Trazabilidad del DANO_ORDER

| Mes | Variables rotas | Ejemplos de variables rotas |
|---|---|---|
| **202006** | 43 | active_quarter, internet, mrentabilidad, mcomisiones, mcuentas_saldo, ctarjeta_visa_transacciones… (COVID) |
| **201910** | 14 | mrentabilidad, mcomisiones, *descuentos (cajeros/visa/master), ccomisiones_otras |
| **201905** | 9 | mrentabilidad, mcomisiones, ccomisiones_otras, tmobile_app, cmobile_app_trx |
| **202002 / 202009 / 202010 / 202102** | 6 c/u | cluster de *descuentos (ccajeros_propios, tarjeta visa/master) |
| **201904** | 4 | ctarjeta_visa_debitos_automaticos, tmobile_app, cmobile_app_trx |
| **202105** | 1 | ccajas_depositos |
| 201901 / 201902 / 201903 / 201906 | 2 c/u | tmobile_app, cmobile_app_trx → **feature no lanzado, NO entra** |
| 202103 | 0 | (entra por etiqueta atípica, no por variables rotas) |
| resto | 0 | — |

**Comparación con el orden hardcodeado en `curva_dano`:** coincide en todo lo relevante. Diferencias:
- 202006 dio **43** (antes se había contado 47) — solo cambia el umbral de "normalmente activa", no el orden.
- Aparecieron **201901–201906 con 2 rotas** (tmobile_app / cmobile_app_trx) → se **excluyen** a propósito: es la app móvil que no existía aún, no un glitch.
- **202103 tiene 0 variables rotas** → confirma que está en el orden por el criterio de **etiqueta**, no de variables.

**Conclusión del diagnóstico:** el `DANO_ORDER` hardcodeado es la versión **curada correcta**. `curva_dano` **no necesita cambios**.

```
DANO_ORDER = 202006, 201910, 201905, 202002, 202009, 202010, 202102, 201904, 202105, 202103
             (glitches de carga, peor→mejor)                              (+ etiqueta atípica)
```

---

## 4. Qué se va a hacer (el próximo script: `curva_dano`)

`run_comp02_curva_dano.R` — mismo pipeline/baseline que `meses_todo`, config liviana. Para k = 0, 1, …, 10 saca los **k meses más dañados** (en el orden de arriba, fijo) del train y mide la ganancia en walk-forward (folds 202104/105/106 + gap0). Es **acumulativo** y no elige nada mirando el resultado.

**Salida:** `curva_dano_folds.csv` + resúmenes por k → se grafica **ganancia (y) vs nº de meses sacados (x)**, al lado de la curva de recencia, con banda de ruido.

**Qué esperamos ver:** como los meses más dañados son **viejos** (201905, 201910, 202006 — lejos de los folds de test), lo más probable es que la curva arranque **plana** (sacar glitches viejos no cambia nada) y solo se mueva si se tocaran meses recientes/útiles. Sería la confirmación visual de que **no hay una secuencia mágica de meses** que mejore la ganancia — coherente con los placebos (H0) y con agus/nico.

**Cuándo:** cuando se libere la VM (hoy ocupada con `signif_run`). ~10–14 h, config liviana.

**En paralelo / antes:** `signif_run` (agus + nico) → pooling en `signif_test` → Wilcoxon + bootstrap. Eso confirma con p-valores los combos del menu (campaña gana en gap0, `desde_202003` pierde, expansiva intocable en WF). La curva por daño es complementaria: ilustra, no decide.

---

### Archivos relacionados
- `run_comp02_diag_meses_rotos.R` — diagnóstico reproducible del DANO_ORDER (VM).
- `run_comp02_curva_dano.R` — la curva de orden fijo.
- `run_comp02_meses_signif_run.R` / `_test.R` — tests estadísticos (Wilcoxon + bootstrap).
- `comparativa_agus_nico.md`, `doc_signif_meses.md` — resultados previos.
