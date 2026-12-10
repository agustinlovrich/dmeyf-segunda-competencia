# Scripts de Patricio (primigenias 123457, 400009, 849991)

Son los archivos con los que se generaron sus predicciones de 202108, sin modificar.

| Carpeta | Qué contiene |
|---|---|
| `h64/` | `wf-epic.R` y los 3 yaml de H64 de producción, con `hp_fijos`. El script es el mismo `wf-epic.R` del equipo, salvo cómo maneja un mes sin clase: `get_ganancia` devuelve NA en lugar de usar `sin_etiqueta`, no tiene los controles previos sobre 202108 y además graba `prob_202108_por_cliente.csv`. El entrenamiento y la predicción son los mismos. |
| `rare64/` | `rare64_prod.R` (idéntico al de `scripts-agustin`) y `config_rare64_prod.yaml` con los `hp_fijos` de sus primigenias. También incluye 345643 y 750019: se corrieron, pero no entraron al ensamble (ver el README de la entrega). |
| `bo_logs/` | `BO_log.txt` de la bayesiana de rare64 en 202106 de las 5 primigenias. La fila de mayor `metrica` es el `hp_fijos` del yaml. |

Comandos: ver el [README de la entrega](../README.md#paso-2-producción-202108-sin-bayesiana).
