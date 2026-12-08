# Meses de entrenamiento — todo lo hallado (Competencia 02, DMEyF 2026)

**Pregunta del ángulo:** ¿qué meses conviene meter en el train?
- Historia completa vs. ventanas recientes
- Meses que perjudican la predicción
- Selección de meses por estacionalidad

**Única perilla:** qué meses entran al train. Etiquetas (BAJA+1 + BAJA+2), features, undersampling, semillas y configuración del modelo quedan iguales al baseline. Los hallazgos sobre etiquetas o filas se reportan como conocimiento del dataset y se traducen a **qué meses** elegir; no se propone tocar etiquetas.

**Datos:** `competencia_02_crudo.csv`, 4.707.495 filas, 185.094 clientes, 152 variables, 32 meses (201901–202108). Los montos en pesos no se usan para concluir nada (inflación); se miran conteos, proporciones, relaciones con la baja y saltos que se revierten.

---

## Hipótesis, qué se prueba y para qué

**Hipótesis nula (H0):** entrenar con toda la historia (`expansiva`) da tanta ganancia como cualquier otra selección de meses.

**Hipótesis alternativa (H1):** alguna selección de meses le gana a toda la historia: una ventana reciente, sacar meses que perjudican, o elegir meses por estacionalidad.

**Qué se prueba:** 23 selecciones de meses contra `expansiva`, con el mismo pipeline; solo cambian los meses del train. Qué selecciones probar sale de la exploración (secciones de abajo).

**Finalidad:** elegir con qué meses entrenar el modelo final que predice 202108.

---

## Resumen

1. **En 202003 cambia la forma en que se van los clientes, y no vuelve.** 26 variables cambian su relación con la baja en 202003–202004 y se quedan así. Los meses de cuarentena se parecen más a 2021 que cualquier mes de 2019. Sacar la pandemia saca los primeros meses que ya se comportan como 2021.
2. **En 202003 se extingue un tipo entero de baja: el cierre por mora.** En 2019 un moroso persistente tenía 40–50× más chance de irse; desde 202003, casi lo mismo que cualquiera.
3. **La etiqueta de un mes mira dos meses adelante.** Las etiquetas contaminadas por la cuarentena son las de 202001–202002, no las de 202003–202006.
4. **En 2021 el banco cierra cuentas inactivas en campaña**, y la frena en mayo y julio. Las etiquetas que miran esos meses (**202103 y 202105**) tienen la mitad de bajas de inactivos.
5. **El éxodo de veteranos de 2021 tiene causa:** en 202103 el banco empieza a cobrar la comisión de mantenimiento a 7.771 clientes de cuenta corriente sin cuenta sueldo (mayoría veteranos); se van al 15× del resto. Otra tanda en 202106.
6. **No hay evidencia de estacionalidad de calendario.**
7. Los meses rotos se propagan por los lags, 2019-H1 tiene variables muertas y sin historia, 202010 redefine las variables digitales, y hay meses con valores "fantasma" a nivel cliente.

---

## 1. En 202003 cambia la forma en que se van los clientes

![Cambio en 202003](figuras_md/hallazgos_completo_comp02_01.png)

- AUC de cada variable contra BAJA+2, mes por mes (4.560 AUCs). Buscando el punto de quiebre de cada variable: **22 quiebran en 202003 y 4 en 202004** (saldos, pagos, consumos y mora de tarjetas, adelantos, préstamos, transferencias). Ejemplo: `Visa_mpagominimo` pasa de AUC 0,358 a 0,233 y se queda ahí.
- Correlación de la relación-con-la-baja de cada mes con la de 2021: 2019 0,71–0,88 · **ASPO (202003–05) 0,92–0,95** · fines de 2020 0,97 · 2021 0,98–0,99 · 202006 (roto) 0,52.
- **Verificado que es un quiebre y no un parecido que decae con la distancia:** a igual distancia entre meses, cruzar 202003 baja la similitud 0,03–0,07; cruzar 201907, 201912 o 202010, prácticamente nada.

**Para los meses:** `desde_202003` debería ganar; `sincovid` y `sin2020` deberían perder.

## 2. El cierre por mora se extingue en 202003

![Mora extinguida](figuras_md/hallazgos_completo_comp02_02.png)

- Tasa de BAJA+2 de morosos persistentes (Visa y Master): **170–260‰ todos los meses de 2019**, 115‰ en 202002, **0–50‰ desde 202003, sin volver** (2021: 7–18‰). En 2019 ~15% de las bajas eran cierres por mora; desde marzo 2020 ese mecanismo no existe.
- **Mora fantasma:** en los meses de fase de facturación de tarjeta aparecen 3.400–5.500 clientes morosos un solo mes. Predicen poco (201903: 5,6‰ vs 5,0‰ sin mora; 202105: 9,8‰ vs 5,2‰). **202108 es mes de fase**: ~3.500 morosos fantasma. Un modelo que aprendió la mora de 2019 los pone arriba del ranking.

**Para los meses:** otro argumento para `desde_202003`: los meses de 2019 enseñan una regla de mora que en 2021 ya no existe.

## 3. La etiqueta mira dos meses adelante

![Etiqueta a 2 meses](figuras_md/hallazgos_completo_comp02_03.png)

- **202002** (bajas en abril 2020): 1,46‰, cae igual en todos los tramos de antigüedad (no es otra población: darse de baja era casi imposible). Además invierte relaciones: sus bajas tienen más mora, comisiones y préstamos que los que se quedan.
- 202001 (bajas en marzo 2020): 3,65‰, parcialmente afectada.
- 202003–202006 (lo que saca `sincovid`) tienen etiquetas de mayo–agosto 2020, ya normales.

**Para los meses:** `drop_etiqueta_aspo` (202001–02) en vez de `sincovid`.

## 4. La campaña de cierre de cuentas inactivas (2021)

![Campaña de cierres](figuras_md/hallazgos_completo_comp02_04.png)

- Bajas de clientes inactivos (0 transacciones en el trimestre) por mes calendario: ~50 a fines de 2020 → **~150 desde marzo 2021** → 117 en mayo → **76 en julio** → 144 en agosto. Lo de julio no se compensa en agosto.
- La probabilidad de irse de una cuenta dormida hace 6–8 meses: 44–52‰ (2019), **89–132‰ (2021 mar–jun)**, 40–50‰ (julio 2021).
- Tasa de BAJA+2 de los inactivos según el mes de la etiqueta: 202102 99‰ · **202103 76‰** · 202104 108‰ · **202105 51‰** · 202106 92‰. Estar inactivo es el mejor predictor del dataset: 202103 y 202105 le enseñan que importa la mitad.
- Lo mismo en 2020: en julio–agosto 2020 se cierran el doble de inactivos (atraso del ASPO) → etiquetas de 202005–06 infladas.
- Verificado: `ctrx_quarter` es una ventana móvil de 3 meses (no trimestre calendario), así que "inactivo" no es un artefacto.
- **El fold de test 202105 también es atípico** (le faltan las bajas "fáciles"): por eso la corrida pesada da ~294M ahí contra ~500–565M en los otros folds.

**Para los meses:** `drop_202103`, `drop_202105`, `sin_etiquetas_atipicas` (202001–02, 202005–06, 202103, 202105). Además, el resumen se reporta también **sin el test 202105**.

## 5. El éxodo de veteranos: les sacan la bonificación de la comisión

![Comisión y veteranos](figuras_md/hallazgos_completo_comp02_05.png)

- En 2021 la tasa de baja de clientes de 4–10 años sube de ~4,5‰ a ~7,5‰.
- Qué pasó en los 3 meses previos en las BAJA+2 **activas**: "empieza a pagar comisión de mantenimiento" (pasa de 0 a >0, o sea pierde la bonificación) **9,7% en 2019 → 25,4% en 2021**; "cierra la Visa" 16,1% → 5,5% (su lift cae de 29,5 a 9,7). En 2019 el que se iba se desarmaba de a poco; en 2021 se va de golpe al empezar a pagar.
- **La tanda de 202103:** 7.771 clientes pasan a pagar (6,85% de los bonificados, el doble de lo normal), antigüedad mediana 135 meses. **Solo 6,6% tiene cuenta sueldo** (los que siguen bonificados: 78,6%): la bonificación quedó atada al payroll. Se van al **15×** del control el mes siguiente (2,84% vs 0,19%); 8,3% en cinco meses. **En mayo el banco recula**: el % de la tanda que paga cae de 99,5% a 56%.
- **Otra tanda en 202106** (5.374, antigüedad mediana 131) → llegan con riesgo alto a 202108.

**Para los meses:** este mecanismo vive en 2021, así que también argumenta por ventanas que arranquen tarde (`desde_202101` como extremo). Choca con la sección 4: 202103 tiene a la vez una etiqueta atípica y la tanda más grande del mecanismo. Cuál pesa más lo decide `drop_202103`.

## 6. Meses con etiquetas raras: julio 2021 y los meses zombi

![Meses con etiquetas raras](figuras_md/hallazgos_completo_comp02_06.png)

Se reportan como propiedades de los meses (no se tocan etiquetas):
- **Julio 2021 cae en dos meses de entrenamiento.** Con los positivos del baseline (BAJA+1 + BAJA+2), las bajas de julio están en la BAJA+2 de 202105 y en la BAJA+1 de 202106. Cuántas veces más se va un inactivo que un activo, por mes: 202102 17,7× · 202104 14,8× · **202105 12,7× · 202106 12,4×**. Además, en 202105–06 las dos etiquetas describen poblaciones opuestas (julio siempre son activos con tarjeta). 202106 no se puede validar en el walk-forward (nunca entra al train de un fold), pero el modelo final lo usa.
- **Meses zombi (202011–202102):** entre sus inactivos con etiqueta CONTINUA, 126–169‰ los cierra el banco 3–4 meses después (2019–2020: 40–98‰). La campaña empezó después de su ventana de etiqueta: esos meses enseñan que el inactivo se queda.

**Para los meses:** `drop_meses_zombi` (202011–202102); `drop_202105` (medible solo en el fold gap0).

## 7. Esquemas que cambian y roturas que se propagan

![Esquemas y lags](figuras_md/hallazgos_completo_comp02_07.png)

- **202010** redefine `internet` (ceros 6,5% → 97%), `tmobile_app` (~60% → ~3% con app) y `cmobile_app_trx` (650 valores distintos → 2). `internet` **invierte su relación con la baja**: antes tenerlo era menos baja (AUC 0,34), en 2021 más baja (0,54–0,60). También el consumo en dólares con Visa cae de 39% a 16% y no vuelve (recargo del 35% al dólar tarjeta).
- **201901–201905:** `transferencias_recibidas` muerta (AUC exactamente 0,500). 201901–02 sin historia (todos sus lags son NA: todos los clientes "parecen nuevos").
- **Los meses rotos se propagan por los lags:** 202006 (52 variables muertas) deja 52 lag1 muertos en 202007 y 52 lag2 muertos en 202008. Lo mismo 201905 → 201906–07 y 201910 → 201911–12.

**Para los meses:** `desde_201906`, `desde_202010`, `drop_202006_lags` (vs `drop_202006`).

## 8. Interacciones que cambian con marginales estables

Contraste de interacción de pares de variables con la BAJA+2 (en rangos dentro de cada mes; positivo = tener las dos cosas protege menos que la suma):

| Par | 2019 | 2020 | 2021 | z |
|---|---|---|---|---|
| saldo Visa × préstamo personal | +1,41 | +1,18 | −0,11 | −3,3 |
| transacciones Visa × Master | +1,58 | +1,28 | +0,35 | −3,0 |
| caja de ahorro × saldo Visa | −0,99 | −0,09 | +0,15 | +2,8 |

En 2021 retiene la deuda (tarjeta + préstamo, dos tarjetas), no el ahorro. Efecto moderado. Argumenta por ventanas recientes: un árbol que arma sus splits con 2019 aprende combinaciones que ya no valen.

## 9. Valores fantasma a nivel cliente

Clientes cuyo valor en M es distinto mientras M−1 y M+1 son idénticos. El método exige igualdad exacta, así que sirve para conteos y estados, no para montos.

| Mes | Variable | Clientes |
|---|---|---|
| fases de tarjeta (incl. 202105) | `Visa_delinquency` | 3.400–5.500 |
| 202011 | `Visa_status` / `Master_status` (tarjeta "en cierre" un mes) | 1.570 + 819 |
| 202006 | préstamos prendarios e hipotecarios que existen solo ese mes | ~1.960 |
| 202012 | `Visa_mpagado` / `Master_mpagado` | 87.343 / 37.148 |
| 202105 | `ccomisiones_mantenimiento` | 2.761 |
| 202106 | `cliente_vip` · `mpayroll` (medio aguinaldo) | 478 · 3.737 |

**Para los meses:** `sin_meses_fantasma` (202006, 202011, 202012).

## 10. Estacionalidad: sin evidencia

Tasa de BAJA+2 de cada mes relativa a la media de su año: 2019 vs 2021 correlacionan −0,62 (los mismos meses se comportan al revés); 2019 vs 2020, −0,04. Son solo 6 puntos y 2020 está distorsionado, así que esto no prueba que no haya estacionalidad: dice que no hay evidencia. El ciclo de facturación de la tarjeta sí cambia algunas variables Visa en ciertos meses (202108 incluido), pero no la relación general con la baja.

**Para los meses:** `estacional` y `mismo_trim` como controles que deberían perder.

## 11. Otros

- **Errores de carga ×80:** `Master_mfinanciacion_limite` en ~4.150 clientes en 202104 (contamina los deltas de 202105–06) y **`Visa_mfinanciacion_limite` en ~1.030 clientes en 202108**, el mes a predecir.
- **Descartado:** etiquetas falsas por clientes que vuelven (~1%), saltos de comisiones en pesos (inflación), una cohorte de altas 2020 con promo de 12 meses (no hay pico), deriva de las fechas relativas `F*`, cierres por estado de tarjeta (nada distinto en 2021).

---

## Mapa de meses

![Mapa de meses](figuras_md/hallazgos_completo_comp02_08.png)

## Cómo se prueba: `run_comp02_meses_todo.R`

Un único script, walk-forward, que solo cambia los meses del train. 24 estrategias en 8 grupos; las que eligen los mismos meses se reutilizan (86 entrenamientos distintos).

![Predicciones](figuras_md/hallazgos_completo_comp02_09.png)

**Qué meses entrena cada estrategia en cada fold** (entre paréntesis, cantidad de meses en el train; el color del nombre indica el grupo):

![Grilla 24 estrategias, test 202106](figuras_md/hallazgos_completo_comp02_10.png)

![Grilla 24 estrategias, tests 202105 y 202104](figuras_md/hallazgos_completo_comp02_11.png)

- **Folds:** test 202106, 202105 y 202104 con train hasta T−2, más un fold "gap0" (test 202106 con train hasta 202105), el único donde 202105 entra al train.
- **Regla de decisión:** se compara la ganancia de cada estrategia contra la de `expansiva` en el mismo mes de validación (el mes pesa mucho más que la estrategia). Es candidata si le gana en **al menos 2 de los 3 meses de validación**. Las candidatas se ordenan por su ganancia promedio sobre `expansiva`. También se mira el resumen sin el test 202105, que es un mes atípico.
- **Ruido:** se mide en este dataset, con la dispersión entre semillas de `expansiva` en cada mes de validación (`todo_ruido_semillas.csv`). Una ventaja menor que `ruido_dif_fijo_M` no se distingue del azar de las semillas.
- **Config:** liviana fija 256/1500 para el screening; las ganadoras se confirman con la del baseline pasando `NUM_LEAVES=2048 NUM_ITER=4096 HESS=0.04692781`.

```bash
NTHREAD=8 DMEYF_CRUDO="$HOME/competencia_02_crudo.csv" NSEEDS=5 nohup Rscript run_comp02_meses_todo.R > comp02_meses_todo.log 2>&1 & disown
```

Para correr solo algunos grupos: `GRUPOS=desde,campana,combinadas`.

## Limitaciones

- Todo lo anterior es evidencia descriptiva (agregados, AUCs univariados, seguimiento de cohortes). Nada de esto se validó todavía con modelos en el walk-forward: si los controles negativos ganan, la teoría está mal.
- 202106 y las bajas de julio 2021 no se pueden validar en el walk-forward.
- El walk-forward tiene solo tres meses de test (cuatro con gap0), y uno de ellos (202105) es atípico.
