# Meses de entrenamiento: resultados — Competencia 02

**Pregunta:** ¿hay meses que conviene sacar del train?

**Respuesta:** no. Lo mejor es entrenar con toda la historia. El único mes que queda en duda es 202105.

**Alcance:** solo se tocó qué meses entran al train. Etiquetas (BAJA+1 + BAJA+2), DQ, FE, undersampling y semillas quedan iguales al baseline. Configuración fija de screening: 256 hojas, 1.500 árboles, lr 0,005. La ganancia es el promedio entre 9.000 y 14.000 envíos.

## Los dos experimentos

| | Corrida 1: meses que perjudican | Corrida 2: sacar de a un mes |
|---|---|---|
| Qué prueba | 23 estrategias que sacan los meses marcados en la exploración, más 6 placebos | Sacar cada uno de los 28 meses, de a uno |
| Meses de validación | test 202104, 202105, 202106 (gap1) y 202106 (gap0, train hasta 202105) | test 202106 (train hasta 202104) |
| Semillas | 5 | 10, comparadas semilla contra semilla |
| Referencia | `expansiva` (toda la historia disponible) | `expansiva` (201901–202104) |
| Duración | ~37 h (89 entrenamientos) | ~27 h (29 entrenamientos) |

## Corrida 1: meses que perjudican

### Hipótesis

- **H0:** sacar meses del train no da más ganancia que sacar meses elegidos sin motivo.
- **H1:** existen meses que perjudican: sacarlos da más ganancia que toda la historia y que los placebos.

### Qué tan grande tiene que ser una diferencia para creerle

Los placebos sacan meses sin ningún defecto. Su efecto mide cuánto se mueve la ganancia solo por sacar meses.

![Ruido de semillas contra placebos](figuras_md/resultados_meses_comp02_01.png)

| | test 202104 | test 202105 | test 202106 | test 202106 (gap0) |
|---|---|---|---|---|
| Ruido de semillas (diferencia entre 2 estrategias) | ±1,5 | ±1,0 | ±1,3 | ±2,3 |
| Placebos (mín. a máx.) | −1,6 a +6,2 | −0,5 a +3,5 | −7,3 a −0,2 | −19,0 a −5,3 |

Sacar meses sanos mueve la ganancia unas 4 veces más que cambiar de semillas. Por eso el límite que importa es el de los placebos.

### Todos los resultados

![Mapa de la corrida 1](figuras_md/resultados_meses_comp02_02.png)

Ninguna estrategia le gana a toda la historia por más de lo que le gana un placebo. **No se rechaza H0.**

### Hipótesis por experimento

| Experimento | Hipótesis | test 202104 | test 202105 | test 202106 | gap0 | Resultado |
|---|---|---|---|---|---|---|
| `drop_cuarentena` | 202002–03 tienen pocas bajas y enseñan que esos perfiles se quedan | −2,0 | −3,0 | −2,4 | −10,4 | **Rechazada**: pierde siempre |
| `drop_cuarentena3` | ídem, más 202004 | −4,2 | −1,4 | −3,3 | −10,8 | Rechazada |
| `sincovid` (control) | sacar 202003–06 debería perder | −6,5 | −3,0 | −7,7 | −6,8 | Pierde, como se esperaba |
| `drop_saldo0` | 201905 y 201910 enseñan una regla falsa de saldo cero | +3,7 | +2,0 | −4,6 | +1,9 | Neutro: no supera a los placebos |
| `drop_saldo0_lags` | ídem, más los meses que lo heredan por lags | +2,5 | +3,6 | −4,7 | −5,7 | Neutro |
| `drop_202006` | sacar solo el mes roto no debería mover nada | +0,1 | +1,2 | −1,0 | +1,8 | ≈0, como se esperaba |
| `drop_202006_lags` | el daño está en los lags muertos de 202007–08 | −2,4 | +0,1 | +1,1 | −18,4 | Rechazada |
| `drop_202012` | `Visa_mpagado` ese mes significa otra cosa | +4,4 | −2,7 | −3,8 | −18,3 | Rechazada |
| `drop_sin_historia` | 201901–02 no tienen lags | +1,5 | +1,8 | −7,4 | −7,5 | Rechazada |
| `desde_201908` | los primeros meses tienen variables que no funcionan | +2,5 | +3,3 | −11,9 | −14,8 | Rechazada |
| `desde_202004` | A: lo anterior a 202004 enseña otra forma de irse | +7,5 | +10,7 | **−43,3** | **−45,3** | **Gana B** (ver abajo) |
| `drop_2019` | B: 2019 ayuda porque agosto 2021 se le parece | +2,5 | +10,9 | **−17,4** | **−28,2** | **Gana B** |
| `drop_202103` | la campaña de cierres perjudica (pista de Denicolay) | 0 | −9,2 | −4,2 | −15,6 | **Rechazada** |
| `drop_salida_mayo` | ídem, 202103–04 | 0 | −9,2 | −5,1 | −1,2 | Rechazada |
| `drop_zombi` | los meses de cierre de inactivos perjudican | −21,0 | −8,1 | −4,2 | +6,3 | Rechazada, la peor en gap1 |
| `drop_202105` | mayo 2021 perjudica (solo actúa en gap0) | 0 | 0 | 0 | **+20,7** | **Única señal a favor** (ver abajo) |
| `limpieza_total` | los defectos se suman | +0,9 | −3,5 | −3,6 | −8,1 | Rechazada |

Millones contra `expansiva` en el mismo mes de validación. Positivo = sacar esos meses gana.

### 2019 sirve para predecir 202106

![Sacar 2019](figuras_md/resultados_meses_comp02_03.png)

Sacar 2019, o todo lo anterior a 202004, gana algo en 202104 y 202105, pero se hunde en 202106: −17 y −43 millones. Es el fold que mira agosto 2021 y el más cercano a lo que se quiere predecir. Es la diferencia más grande de todo el experimento, y va en contra de recortar la historia.

**Ojo con el veredicto automático:** marcó `desde_202004` como candidata, y es un falso positivo. Gana en 2 de 3 meses (+7 y +11), pierde el tercero por −43 y en promedio queda en −8,4. La regla "≥2 de 3 meses" no mira cuánto se pierde: hay que sumarle la condición de que la diferencia promedio también supere a los placebos.

### 202105: el único mes cuya presencia perjudica

![Fold gap0](figuras_md/resultados_meses_comp02_04.png)

En el fold gap0 (test 202106, train hasta 202105), `drop_202105` da **+20,7 millones**. Dicho al revés: agregar 202105 al train baja 20,7M la ganancia en 202106. Supera por lejos al mejor placebo (−5,3) y al ruido de semillas (±2,3). Coincide con la pista de Denicolay de sacar mayo 2021.

**Limitación:** es un solo fold. Ningún otro mes de validación puede confirmarlo.

## Corrida 2: sacar de a un mes

### Hipótesis

- **H0:** sacar cualquier mes no cambia la ganancia más que el ruido de semillas.
- **H1:** hay meses cuya salida sube la ganancia.

### Resultado

![Sacar de a un mes](figuras_md/resultados_meses_comp02_05.png)

- `expansiva`: **495,0 millones**, AUC 0,9159. Sus 10 semillas van de 488 a 499 millones.
- **Las 28 diferencias son negativas**: sacar cualquier mes empeora.
- 16 meses **ayudan** (sacarlos empeora con |t| ≥ 2), 12 no se distinguen y **ninguno perjudica**.
- Por azar se esperaban ~1,3 meses marcados; salieron 16, todos en la misma dirección.

| Los que más aportan | Sacarlo cuesta | Los que menos aportan | Sacarlo cuesta |
|---|---|---|---|
| 201912 | −7,1 | 202003 | −0,4 |
| 202001 | −6,3 | 202005 | −0,4 |
| 201906 | −5,6 | 202002 | −0,5 |
| 202007 | −5,5 | 201911 | −0,6 |
| 202104 | −5,2 | 201902 | −0,7 |
| 201910 | −4,5 | 202102 | −0,7 |

Millones, semilla contra semilla.

Se rechaza la H1, y va más allá de H0: cada mes aporta algo.

### Los defectos encontrados no se traducen en daño

![Defecto contra sano](figuras_md/resultados_meses_comp02_06.png)

Los 22 meses con algún defecto encontrado en la exploración rinden igual que los 6 sanos: −2,7 contra −2,8 en promedio. Varios meses "rotos" están entre los que más ayudan:

- **201910** (regla falsa de saldo cero): −4,5;
- **202007** (hereda los lags muertos de 202006): −5,5;
- **202012** (`Visa_mpagado` distinto): −4,3.

### Las dos corridas coinciden

![Coincidencia entre corridas](figuras_md/resultados_meses_comp02_07.png)

En los meses que comparten, en el mismo mes de validación, las dos corridas dan lo mismo con semillas distintas. Los resultados se reproducen.

## Conclusiones

1. **Toda la historia es lo mejor.** Ningún recorte ni exclusión le gana más que un placebo, y sacar cualquier mes suelto empeora.
2. **Los meses viejos sirven.** 2019 es clave para el test 202106, el más cercano a lo que se predice.
3. **Los defectos de datos no perjudican al modelo.** Los meses con variables rotas, reglas falsas o pocas bajas aportan igual que los sanos.
4. **Las pistas de Denicolay:** sacar marzo 2021 no se sostiene (pierde en las dos corridas). Sacar mayo 2021 sí tiene una señal, en un solo fold.
5. **El ruido que importa es el de sacar meses, no el de semillas.** Un placebo mueve ±6M; las semillas, 1–2M.

## Para el submit

- **Entrenar con todos los meses.**
- **Queda abierto si 202105 entra o no.** Es lo único que vale la pena probar todavía.

## Limitaciones

- Pocos meses de validación: 3, o 4 contando gap0. La corrida 2 usa uno solo.
- Sacar un mes también es tener menos datos, y eso no se puede separar del efecto del mes en sí. Aun así, que no todos los meses aporten lo mismo (de −0,4 a −7,1) indica que no es solo cantidad.
- Lo de 202105 se apoya en un solo fold.
- Los números son de la configuración de screening (256 hojas / 1.500 árboles), no de la del baseline.
