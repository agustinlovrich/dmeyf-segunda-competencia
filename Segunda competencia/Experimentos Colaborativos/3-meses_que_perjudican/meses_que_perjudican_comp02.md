# Meses que perjudican la predicción — Competencia 02

**Alcance:** solo se decide qué meses salen del train. Etiquetas (BAJA+1 + BAJA+2), DQ, FE, undersampling y semillas quedan iguales al baseline.

## Hipótesis principal

**H0:** sacar meses del train no da más ganancia que sacar meses elegidos sin motivo.

**H1:** existen meses que perjudican: sacarlos da más ganancia que toda la historia y que los placebos.

Los **placebos** sacan meses sin ningún defecto encontrado, del mismo tamaño que los experimentos. Miden cuánto se mueve la ganancia por sacar meses, sin que haya un motivo.

## Experimentos

![Qué meses saca cada experimento](figuras_md/meses_que_perjudican_comp02_01.png)

### 1. Meses sin bajas por la cuarentena

**Hipótesis:** 202002 y 202003 perjudican porque casi no tienen bajas, y le enseñan al modelo que esos perfiles se quedan.

**Estrategias:** `drop_cuarentena` (202002–03), `drop_cuarentena3` (+202004). Control: `sincovid` (202003–06).

**Evidencia:** cada baja entra a dos meses de train: como BAJA+2 dos meses antes y como BAJA+1 un mes antes. Las bajas de abril 2020 (213 contra ~600 habituales) caen en 202002 y 202003. Sus positivos están a la mitad de 2019; 202001 está solo un 20% abajo. `sincovid` conserva 202002 y saca 202004–06, cuyas bajas ya se recuperaban.

![Cuarentena](figuras_md/meses_que_perjudican_comp02_02.png)

### 2. Regla falsa de saldo cero

**Hipótesis:** 201905 y 201910 perjudican porque enseñan una regla que solo existe en esos meses.

**Estrategias:** `drop_saldo0` (los dos meses), `drop_saldo0_lags` (más los dos meses siguientes a cada uno, que heredan el dato por los lags).

**Evidencia:** en esos meses, `mcuentas_saldo = 0` es 22 y 13 veces más frecuente en las bajas que en los que se quedan; en los meses vecinos, 3 a 4 veces. Afecta a 165 y 126 positivos. Barriendo cero y NA en las 152 variables, es la única regla de este tipo. Coinciden con dos de los meses con variables rotas.

![Regla de saldo cero](figuras_md/meses_que_perjudican_comp02_03.png)

### 3. El mes roto y sus lags

**Hipótesis:** el daño de 202006 no está en sus 47 variables en cero, sino en que deja lags muertos en 202007 y 202008.

**Estrategias:** `drop_202006`, `drop_202006_lags` (202006–08).

**Evidencia:** en lo que le queda vivo, 202006 se parece a 2021 tanto como sus vecinos (0,94). El 0,52 que se había reportado era un artefacto de contar las variables muertas. Por eso se espera poca ganancia de `drop_202006`. Las 52 variables muertas (47 en cero más las que ya estaban vacías) reaparecen como lag1 en 202007 y lag2 en 202008.

![Parecido con 2021](figuras_md/meses_que_perjudican_comp02_04.png)

### 4. 202012: una variable que ese mes es otra cosa

**Hipótesis:** 202012 perjudica porque `Visa_mpagado`, una variable predictiva, ese mes no significa lo mismo.

**Estrategia:** `drop_202012`.

**Evidencia:** 67% de los clientes tiene dato, contra 8–26% cualquier otro mes. Cada cliente correlaciona −0,22 con su mes anterior (lo normal: +0,5 a +0,8). Ninguna revisión de ceros o promedios lo marca como roto.

![Mes 202012](figuras_md/meses_que_perjudican_comp02_05.png)

### 5. El inicio de 2019

**Hipótesis:** los primeros meses perjudican porque tienen variables que todavía no funcionan.

**Estrategias:** `drop_sin_historia` (201901–02), `desde_201908`.

**Evidencia:** 201901 no tiene lags y 201902 no tiene lag2, así que todos sus clientes parecen nuevos. `transferencias_recibidas` no sirve hasta 201905: AUC 0,500 y correlación −0,01 contra 201906. `tmobile_app` no existe hasta 201906. `desde_201908` saca también los meses que heredan esos datos por los lags.

### 6. ¿Hay que sacar todo lo anterior a 202004?

Es el experimento con más para ganar o perder, y hay dos hipótesis opuestas.

**Hipótesis A:** los meses hasta 202003 perjudican porque enseñan otra forma de irse.

**Hipótesis B:** esos meses ayudan, porque en agosto 2021 vuelve a pasar lo mismo que en 2019.

**Estrategias:** `desde_202004`, `drop_2019`.

**Evidencia a favor de A:** hasta 202003, entre 4 y 9 variables tienen la señal debilitada frente a 2021; desde 202004, casi ninguna. Un moroso persistente pasa de 170–260‰ de baja a 0–50‰. Las salidas con préstamo pasan de 24% a 8%.

**Evidencia a favor de B:** tener un préstamo protegía mucho desde 202004 (razón de salida 0,20–0,38), pero en 202107 esa razón salta a **0,75**, el nivel de 2019. Son 186 salidas con préstamo en agosto 2021, contra 57–76 en los meses previos. Sus transacciones venían cayendo de 12 a 3 desde enero y su comisión subiendo. Es un solo mes.

**Cómo se distinguen:** si B es cierta, sacar 2019 perjudica sobre todo en el test 202106, el único que mira agosto. Coincide con la corrida pesada: `expansiva` le gana a `v24` por 15,8M en ese fold y por 0,7M y 2,8M en los otros. Por eso este experimento se lee **mes por mes**, no en promedio.

![Préstamos en agosto](figuras_md/meses_que_perjudican_comp02_06.png)

### 7. Meses de la campaña de cierres

**Hipótesis:** los meses cuyas bajas caen cuando el banco frenó los cierres de cuentas inactivas perjudican.

**Estrategias:** `drop_202103`, `drop_salida_mayo` (202103–04), `drop_202105` (solo actúa en el fold gap0), `drop_zombi` (202011–202102).

**Evidencia:** es la más débil. Es cierto que los inactivos tienen menos bajas en esos meses. Pero con la etiqueta del baseline 202103 y 202105 se parecen a 2021 tanto como sus vecinos (0,996 y 0,997). Se prueban porque Denicolay los señaló, y no se espera un efecto grande.

### 8. Todo junto

**Hipótesis:** si los defectos se suman, sacar todos los meses con defecto de datos o de bajas da más que cada experimento por separado.

**Estrategia:** `limpieza_total` (14 meses). Riesgo: pierde la mitad de la historia.

## Cómo se decide

Se compara la ganancia contra `expansiva` en el mismo mes de validación, promediada entre 9.000 y 14.000 envíos. Una estrategia es candidata si cumple las tres condiciones:
1. Le gana a `expansiva` en al menos 2 de los 3 meses de validación.
2. Su ventaja supera a la de los placebos.
3. Su ventaja supera al ruido de semillas (`ruido_dif_vent_M`).

Las candidatas se confirman después con 10 semillas y la configuración del baseline.

```bash
NTHREAD=8 DMEYF_CRUDO="$HOME/competencia_02_crudo.csv" NSEEDS=5 nohup Rscript run_comp02_meses_perjudican.R > comp02_perjudican.log 2>&1 & disown
```

Sacar cada mes de a uno (29 estrategias más) es opcional, con `GRUPOS=lomo`.

## Limitaciones

- Toda la evidencia es descriptiva: ningún experimento se corrió todavía.
- Las causas (por qué el banco hizo cada cosa) son interpretación. Los números no dicen el motivo.
- El parecido con 2021 mira variables de a una; no captura combinaciones.
- Son 3 meses de validación (4 con gap0). 202105 no entra en el train de los folds normales y 202106 no se puede sacar en ninguno.
- La vuelta de los préstamos se apoya en un solo mes.
