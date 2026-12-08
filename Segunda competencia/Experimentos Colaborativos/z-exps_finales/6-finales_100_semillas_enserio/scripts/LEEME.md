# 100 semillas = 10 primigenias x 10 semillas

**Diseño:** 6 experimentos (expansiva, rotos_todos y rotos conservando 202102, en fold 1 y fold 3), HP fijos en los 6: `num_iterations` 1557, `num_leaves` 632, `min_sum_hessian_in_leaf` 0.02906785. Cada primigenia fija su undersampling y sortea sus 10 primos.

| Grupo | Primigenias |
|---|---|
| Lovrich | 100193, 238591, 472103, 619477, 815539 |
| Matayoshi | 765461, 765487, 765497, 765503, 765521 |

**100193 no se corre:** sus 6 corridas ya existen con 10 semillas y los mismos HP (`wf10_agus/` y los dos `control202102*_res/`). Quedan 9 primigenias x 6 = **54 corridas (540 modelos)**.

**Duración estimada en una VM:** unos 3,5 a 4 días (unas 9,5 a 11 h por primigenia), a partir de los tiempos de las corridas anteriores.

Cada experimento tiene su `BF_prim_<nombre>.R` y su `config_prim_<nombre>.yaml` (`exp_f1`, `rotos_f1`, `rotos7_f1`, `exp_f3`, `rotos_f3`, `rotos7_f3`; `rotos7` = rotos conservando 202102). La primigenia se pasa por argumento. **No hay que editar nada.**

Todos los comandos van en la terminal de la VM.

## 0. PC → bucket

Subir `comp02_primigenias.zip` desde https://console.cloud.google.com/storage/browser/agustin_lovrich_buckito2026

## 1. Bucket → VM

```bash
cd ~ && gcloud storage cp 'gs://agustin_lovrich_buckito2026/comp02_primigenias.zip' ~/ && mkdir -p ~/primigenias && unzip -o ~/comp02_primigenias.zip -d ~/primigenias
```

## 2. Chequear que no quede R corriendo, y el disco

```bash
pgrep -fa Rscript
```

```bash
df -h ~
```

`pgrep` no tiene que mostrar nada. Hacen falta unos 8 GB libres (el lanzador lo chequea).

## 3. Lanzar

```bash
cd ~/primigenias && setsid nohup bash correr_primigenias.sh >/dev/null 2>&1 &
```

## 4. Ver dónde va

```bash
tail -n 20 ~/primigenias/correr_primigenias.log
```

```bash
bash ~/primigenias/correr_primigenias.sh --avance
```

Tiene que decir `LANZADOR: arranco`; con `ERROR PREVIO` no corre nada. Mirar hasta que `--avance` muestre la primera semilla.

## 5. Resultados parciales

Corre una primigenia completa (las 6) antes de pasar a la siguiente y sube `primigenia_<p>.zip` al bucket. Ejemplo:

https://storage.cloud.google.com/agustin_lovrich_buckito2026/primigenia_238591.zip

## 6. Al terminar

Quedan 9 zips en el bucket, el log termina con `RESUMEN | OK: 54 de 54` y **la VM se apaga sola**. El log también queda en https://storage.cloud.google.com/agustin_lovrich_buckito2026/correr_primigenias.log

Si falta un zip en el bucket, prender la VM y subirlo:

```bash
gcloud storage cp ~/primigenia_*.zip gs://agustin_lovrich_buckito2026/
```

## Cómo se comporta el lanzador

| Mecanismo | Qué hace |
|---|---|
| Checkpoints | Guarda cada semilla. Lo que estaba a medias se repite. Las corridas terminadas no se repiten. |
| Reinicio | Si la VM se interrumpe y se vuelve a prender, sigue sola. No se prende sola. |
| Timeout por corrida | 360 min por intento, hasta 3 intentos. |
| Timeout total | 10080 min (7 días) desde cada arranque, con un apagado de respaldo 30 min después. |
| Fallas | Si una corrida falla 3 veces, sigue con la próxima. Si fallan 3 corridas seguidas, corta. |
| Apagado | Al terminar o al cortar, haya salido bien o mal. |

Si la VM es Spot, tiene que **detenerse** al ser interrumpida, no borrarse. Para volver a intentar lo que faltó, lanzar de nuevo (paso 3).

**Cancelar** (la VM queda prendida):

```bash
bash ~/primigenias/correr_primigenias.sh --cancelar
```

## Opcional: repartir entre dos VMs (cerca de la mitad del tiempo)

Cada VM corre primigenias completas. VM de Agustín:

```bash
cd ~/primigenias && PRIMIGENIAS=238591,472103,619477,815539 setsid nohup bash correr_primigenias.sh >/dev/null 2>&1 &
```

VM de Nicolás (después de los pasos 1 y 2 con el ZIP en su bucket):

```bash
cd ~/primigenias && PRIMIGENIAS=765461,765487,765497,765503,765521 GCS_BUCKET=gs://nicolas_matayoshi_buckito2026 setsid nohup bash correr_primigenias.sh >/dev/null 2>&1 &
```

En ese caso el paso 1 usa el bucket de Nicolás en el `gcloud storage cp`.

## Para el análisis

- Comparar cada variante contra la expansiva **de la misma primigenia y fold**.
- Las 10 semillas de una primigenia comparten undersampling: las réplicas de la comparación entre primigenias son las 10 primigenias, no 100 muestras independientes.
- El lanzador se probó con comandos simulados; estos 6 `.R` todavía no se ejecutaron en la VM.
