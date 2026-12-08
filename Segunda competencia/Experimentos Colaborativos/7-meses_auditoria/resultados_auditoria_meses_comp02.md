# Auditoría de meses (comp02) — perfil, cambios de esquema y health-score

Salidas de `run_comp02_auditoria_meses.R`: una auditoría **intrínseca** de los 32 meses, **sin drift y sin modelo** (sobre el crudo). Separa dos ejes —**datos** (apagones de carga) y **etiqueta** (composición de baja anómala)— más la continuidad del panel, y arma un **health-score** para priorizar qué meses mirar en el screening sin cherry-pickear.

---

## 1. `perfil_meses.csv` — la foto cruda, 1 fila por mes

| Columna | Qué es |
|---|---|
| `n_filas` | clientes ese mes (tamaño del panel) |
| `altas` | clientes nuevos (no estaban el mes anterior) |
| `con_lag1_pct` / `con_lag2_pct` | % de filas con historia disponible para los lags |
| `n_baja1` / `n_baja2` | cantidad de BAJA+1 / BAJA+2 |
| `tasa_baja2_permil` | BAJA+2 por mil (la tasa de baja que "cobra") |
| `ratio_b1_b2` | relación BAJA+1 / BAJA+2 |
| `vars_rotas` | variables todo-0-sin-NA ese mes (apagón de carga) |

| mes | n_filas | altas | lag2% | n_baja2 | tasa‰ | ratio | vars_rotas |
|---|---|---|---|---|---|---|---|
| 201901 | 123.916 | 123.916 | 0.0 | 697 | 5.62 | 0.93 | 0 |
| 201902 | 125.020 | 1.751 | 0.0 | 696 | 5.57 | 1.01 | 0 |
| 201903 | 125.622 | 1.302 | 97.6 | 774 | 6.16 | 0.90 | 0 |
| 201904 | 126.116 | 1.194 | 98.0 | 575 | 4.56 | 1.35 | 2 |
| 201905 | 126.763 | 1.423 | 97.9 | 658 | 5.19 | 0.88 | 7 |
| 201906 | 128.370 | 2.183 | 97.2 | 589 | 4.59 | 1.13 | 0 |
| 201907 | 129.853 | 2.148 | 96.7 | 656 | 5.05 | 0.91 | 0 |
| 201908 | 131.775 | 2.517 | 96.5 | 543 | 4.12 | 1.21 | 0 |
| 201909 | 133.419 | 2.303 | 96.4 | 615 | 4.61 | 0.89 | 0 |
| 201910 | 135.633 | 2.762 | 96.3 | 632 | 4.66 | 0.98 | **14** |
| 201911 | 137.523 | 2.511 | 96.2 | 791 | 5.75 | 0.80 | 0 |
| 201912 | 139.555 | 2.666 | 96.3 | 601 | 4.31 | 1.33 | 0 |
| 202001 | 142.929 | 4.172 | 95.2 | 521 | 3.65 | 1.17 | 0 |
| 202002 | 146.184 | 3.863 | 94.5 | 213 | **1.46** | **2.46** | 6 |
| 202003 | 148.313 | 2.653 | 95.6 | 398 | 2.68 | **0.54** | 0 |
| 202004 | 148.831 | 731 | 97.7 | 524 | 3.52 | 0.76 | 0 |
| 202005 | 150.267 | 1.835 | 98.3 | 566 | 3.77 | 0.93 | 0 |
| 202006 | 152.712 | 2.972 | 96.9 | 610 | 3.99 | 0.96 | **45** |
| 202007 | 154.772 | 2.644 | 96.4 | 541 | 3.50 | 1.14 | 0 |
| 202008 | 156.234 | 2.077 | 97.0 | 434 | 2.78 | 1.26 | 0 |
| 202009 | 157.519 | 1.831 | 97.5 | 531 | 3.37 | 0.82 | 6 |
| 202010 | 158.941 | 1.857 | 97.7 | 519 | 3.27 | 1.03 | 6 |
| 202011 | 160.072 | 1.663 | 97.8 | 675 | 4.22 | 0.77 | 0 |
| 202012 | 160.834 | 1.283 | 98.2 | 661 | 4.11 | 1.03 | 0 |
| 202101 | 161.342 | 1.188 | 98.5 | 850 | 5.27 | 0.78 | 0 |
| 202102 | 161.919 | 1.241 | 98.5 | 1.018 | 6.29 | 0.84 | 6 |
| 202103 | 162.900 | 1.835 | 98.1 | 960 | 5.89 | 1.06 | 0 |
| 202104 | 163.284 | 1.403 | 98.0 | 1.139 | 6.98 | 0.85 | 0 |
| 202105 | 163.768 | 1.448 | 98.3 | 870 | 5.31 | 1.31 | 1 |
| 202106 | 164.114 | 1.489 | 98.2 | 1.098 | 6.69 | 0.80 | 0 |
| 202107 | 164.348 | 1.108 | 98.4 | 0 | — | — | 0 |
| 202108 | 164.647 | 1.402 | 98.5 | 0 | — | — | 0 |

*(202107/202108 no tienen etiqueta: son los meses a predecir, sin futuro para ver.)*

---

## 2. `cambios_esquema.csv` — los apagones, 1 fila por (variable, mes)

Cada vez que una variable **se apaga (→0)** o **se enciende** entre dos meses consecutivos. Mostró que los "meses rotos" son **apagones transitorios** (la variable vuelve al mes siguiente), no cambios de régimen.

| mes | se apagan | vuelven (enciende) |
|---|---|---|
| 201904 | 2 | — |
| 201905 | 7 | 2 |
| 201906 | — | 7 |
| 201910 | **14** | — |
| 201911 | — | 14 |
| 202002 | 6 | — |
| 202003 | — | 6 |
| **202006** | **45** | — |
| 202007 | — | 45 |
| 202009 | 6 | — |
| 202011 | — | 6 (apagón de 2 meses: 202009-202010) |
| 202102 | 6 | — |
| 202103 | — | 6 |
| 202105 | 1 | — |
| 202106 | — | 1 (`ccajas_depositos`) |

---

## 3. `health_meses.csv` — el veredicto con score, 1 fila por mes

El filtro a priori que cruza los dos ejes y rankea. Marca (`|z| ≥ 3.5` para etiqueta, `≥ 6` vars para datos, `lag2 < 90%` para historia).

| Columna | Qué es |
|---|---|
| `vars_rotas` | eje **datos** (apagón) |
| `z_etiqueta` | eje **etiqueta**: cuán lejos está la tasa de baja de su vecindad local |
| `con_lag2_pct` | historia disponible |
| `flag_datos` / `flag_etiqueta` / `flag_sin_historia` | marcas por eje |
| `score` + `motivo` | ranking combinado y por qué |

**Meses marcados (ordenados por score):**

| mes | vars_rotas | z_etiqueta | score | motivo |
|---|---|---|---|---|
| **202006** | 45 | 1.79 | 9.29 | datos (45 vars) |
| **202002** | 6 | −7.98 | 8.98 | **datos (6) + etiqueta** ← único fuerte en los dos ejes |
| 201911 | 0 | +5.25 | 5.25 | etiqueta (baja alta) |
| 202102 | 6 | +3.57 | 4.57 | datos (6) + etiqueta |
| 202105 | 1 | −3.57 | 3.74 | etiqueta |
| 202003 | 0 | −3.54 | 3.54 | etiqueta |
| 201901 | 0 | — | 3.09 | sin historia (lag2) |
| 201902 | 0 | — | 3.00 | sin historia (lag2) |
| 201910 | 14 | 0.18 | 2.51 | datos (14 vars) |
| 202010 | 6 | −0.84 | 1.84 | datos (6 vars) |
| 201905 | 7 | 0.51 | 1.68 | datos (7 vars) |
| 202009 | 6 | −0.47 | 1.47 | datos (6 vars) |

---

## En una frase
- **`perfil_meses`** = los datos crudos por mes.
- **`cambios_esquema`** = qué variable se apaga/enciende y cuándo (los apagones transitorios).
- **`health_meses`** = el veredicto resumido: qué meses son sospechosos y por qué, para elegir cuáles probar en el screening **sin cherry-pickear**.

**Lo nuevo que deja servido:** separar el eje **datos** del eje **etiqueta**, y que **202002** aparece como candidato fuerte en ambos (mitad de BAJA+2 que su vecindad + 6 variables apagadas) — nunca se había aislado. Es lo que prueba `run_comp02_meses_etiqueta.R`.
