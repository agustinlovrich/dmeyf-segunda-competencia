# Comp02 — `meses_todo` con dos semillas: **Agus** vs **Nico**

El mismo experimento (24 estrategias de "meses de entrenamiento", walk-forward, config liviana 256/1500, 5 semillas, mismo baseline) corrido con **dos primigenias distintas**: Agus (100193) y Nico (la suya). Correrlo con otra semilla es, de hecho, una **réplica independiente**: lo que aparece en las dos es señal; lo que cambia es ruido.

---

## 1. Walk-forward honesto (gap1, sin el fold atípico 202105)
Diferencia de ganancia vs **toda la historia** (expansiva), corte fijo. Banda de ruido ≈ **±4 M** en ambos.

| Estrategia | Agus | Nico | Lectura |
|---|---|---|---|
| drop_202103 / drop_202103_202105 | +0.6 | +5.5 | empate (ambos dentro del ruido) |
| v24 | 0.0 | +4.4 | empate |
| sin_meses_fantasma | +2.8 | +4.4 | empate |
| drop_202006 | −1.6 | +1.7 | empate |
| sin_etiquetas_atipicas | −1.1 | +1.1 | empate |
| **expansiva (toda la historia)** | **0** | **0** | **referencia** |
| drop_202105 | 0.0 | 0.0 | = expansiva (mismos meses) |
| sincovid | −5.0 | −2.8 | empate / leve pérdida |
| sin2020 | −13.2 | −7.2 | pierde |
| v12 | −14.8 | −18.7 | pierde |
| **desde_202003** | **−15.4** | **−18.1** | **pierde en ambos** |
| desde_202003_limpio | −25.3 | −19.8 | pierde |
| v6 | −35.8 | −28.6 | pierde |
| mismo_trim | −32.5 | −28.6 | pierde |
| desde_202010 | −40.2 | −27.0 | pierde |
| desde_202101 | −36.8 | −34.1 | pierde |
| desde_202003_estricto | −44.5 | −40.1 | pierde |
| estacional | −53.3 | −50.6 | pierde feo (control negativo) |

**Lo clave:** el **grupo de arriba es idéntico** (expansiva, v24, drop_202103, sin_meses_fantasma, drop_202105, drop_202006, sin_etiquetas_atipicas), pero **el orden adentro se baraja** entre semillas: en Agus puntea `sin_meses_fantasma`, en Nico `drop_202103`. Es la demostración más limpia de que **elegir "el ganador" del walk-forward es perseguir ruido** — cambiás la semilla y cambia quién va primero, pero nadie se despega de toda-la-historia.

---

## 2. Escenario del SUBMIT (gap0, train llega hasta 202105)
Único fold donde los meses atípicos de campaña **entran al train**. Diferencia vs expansiva:

| Estrategia | Agus | Nico |
|---|---|---|
| **drop_202103_202105** | **+22.0** | **+50.6** |
| **sin_etiquetas_atipicas** | **+28.6** | **+40.7** |
| **drop_202105** | **+20.9** | **+39.6** |
| drop_202006 | +5.5 | +12.1 |
| expansiva | 0 | 0 |
| sin_meses_fantasma | −11.0 | −3.3 |
| **desde_202003** | **−30.8** | **−19.8** |

**Lo clave:** en las dos semillas, **el podio de gap0 es el mismo y gana por lejos**: sacar `202103`+`202105` del train. En Nico el efecto es **más del doble** (+50 vs +22), porque su expansiva en gap0 rindió más bajo (447.7 vs 467.5 de Agus) — pero la **dirección y las ganadoras son idénticas**. El ruido de gap0 es chico en ambos (Agus 3.7 M, Nico 1.0 M), así que esto es señal dura: en Nico son **~49 desvíos** de diferencia.

---

## 3. Qué es robusto y qué no (lo importante)

**Robusto en las dos semillas (= conclusión sólida):**
1. **Toda la historia no se puede batir** en el walk-forward. Ningún recorte le gana fuera del ruido.
2. **`desde_202003` pierde** (la apuesta forense de "tirar lo pre-pandemia"): −15 a −18 M. Más datos > pureza de régimen.
3. **Ventanas cortas y estacionalidad pierden** feo (v6, desde_202010/202101, estacional, mismo_trim).
4. **Sacar los meses atípicos de campaña (202103, 202105) gana claro en el escenario del submit.**

**Ruido (cambia entre semillas, no concluir nada):**
- El orden exacto dentro del cluster de arriba del walk-forward.
- La magnitud del efecto de campaña en gap0 (+22 vs +50), aunque no su signo ni sus ganadoras.
- El nivel absoluto de expansiva en gap0 (un solo fold, más ruidoso).

---

## 4. Conclusión
Las dos corridas **cuentan la misma historia**: para el walk-forward, da igual qué meses saques (toda la historia es tan buena como lo mejor); lo único accionable es, **para el submit 202108, entrenar con toda la historia menos {202103, 202105}**. Tener la réplica de Nico lo vuelve mucho más creíble que una sola corrida — es, en los hechos, duplicar las semillas y ver que el resultado no se cae.

*Fuentes: `todo_resumen_gap1_sin202105.csv`, `todo_resumen_gap0.csv`, `todo_ruido_semillas.csv` de cada corrida (Agus y Nico).*
