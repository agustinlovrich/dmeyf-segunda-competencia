#!/usr/bin/env bash
# =====================================================================================
#  correr_primigenias.sh -- 6 experimentos x primigenia, 10 semillas cada uno, HP fijos
#  (num_iterations 1557, num_leaves 632, min_sum_hessian_in_leaf 0.02906785)
#
#  ORDEN: se completa una primigenia (las 6 corridas) antes de pasar a la siguiente, y al
#         completarla se sube primigenia_<p>.zip al bucket. Un corte deja bloques comparables.
#  CHECKPOINTS: cada semilla entrenada se guarda; al reintentar se retoma. Corridas terminadas no se repiten.
#  TIMEOUT:     por intento de cada corrida y un limite total, mas un apagado de respaldo en el sistema.
#  REINICIO:    si la VM se reinicia (preemption + encendido), retoma sola (cron @reboot).
#  AL TERMINAR: APAGA la VM, bien o mal. Si 3 corridas seguidas fallan, corta y apaga.
#
#  Lanzar (en la carpeta de estos archivos):  setsid nohup bash correr_primigenias.sh >/dev/null 2>&1 &
#  Seguir:      tail -n 20 correr_primigenias.log      |  bash correr_primigenias.sh --avance
#  Cancelar:    bash correr_primigenias.sh --cancelar
#
#  Variables opcionales (van delante de setsid):
#     PRIMIGENIAS          separadas por coma. Default: las 9 sin 100193 (ya corrida)
#     APAGAR               1 = apagar la VM al terminar (default)
#     TIMEOUT_CORRIDA_MIN  360    minutos por intento de cada corrida
#     TIMEOUT_TOTAL_MIN    10080  limite total (7 dias) desde cada arranque
#     MAX_INTENTOS         3
#     GCS_BUCKET           default gs://agustin_lovrich_buckito2026
# =====================================================================================
set -u
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; cd "$DIR" || exit 1
export PATH="${PATH:-}:/usr/local/bin:/usr/bin:/bin:/snap/bin:/usr/lib/google-cloud-sdk/bin"
# librerias de R del usuario (como en las corridas anteriores: R_LIBS_USER=~/R/libs)
if [ -z "${R_LIBS_USER:-}" ] && [ -d "$HOME/R/libs" ]; then export R_LIBS_USER="$HOME/R/libs"; fi

PRIMIGENIAS="${PRIMIGENIAS:-238591,472103,619477,815539,765461,765487,765497,765503,765521}"
EXPERIMENTOS="exp_f1 rotos_f1 rotos7_f1 exp_f3 rotos_f3 rotos7_f3"
LISTA="${PRIMIGENIAS//,/ }"
APAGAR="${APAGAR:-1}"
TIMEOUT_CORRIDA_MIN="${TIMEOUT_CORRIDA_MIN:-360}"
TIMEOUT_TOTAL_MIN="${TIMEOUT_TOTAL_MIN:-10080}"
MAX_INTENTOS="${MAX_INTENTOS:-3}"
GCS_BUCKET="${GCS_BUCKET-gs://agustin_lovrich_buckito2026}"
SEG="${SEG_POR_MIN:-60}"          # solo para pruebas
ESPERA="${ESPERA_REINTENTO:-30}"

LOG="$DIR/correr_primigenias.log"
EXP="$HOME/exp"
ahora(){ date '+%Y-%m-%d %H:%M:%S'; }
sacar_cron(){ (crontab -l 2>/dev/null | grep -v 'correr_primigenias.sh') | crontab - ; }
listo(){ [ -f "$EXP/PRIM_$1_p$2/.final_ok" ]; }

if [ "${1:-}" = "--avance" ]; then
  total=0; hechas=0
  for p in $LISTA; do
    linea="$p:"; n=0
    for e in $EXPERIMENTOS; do
      total=$((total + 1))
      if listo "$e" "$p"; then n=$((n + 1)); hechas=$((hechas + 1))
      elif [ -f "$EXP/PRIM_${e}_p$p/bitacora.txt" ]; then
        linea="$linea  [en curso $e: semillas $(ls "$EXP/PRIM_${e}_p$p/checkpoints" 2>/dev/null | wc -l | tr -d ' ')/10]"
      fi
    done
    echo "$linea  corridas terminadas $n/6"
  done
  echo "TOTAL: $hechas/$total corridas"
  exit 0
fi

if [ "${1:-}" = "--cancelar" ]; then
  sacar_cron
  sudo -n shutdown -c 2>/dev/null
  if [ -f "$DIR/.pid" ]; then kill -TERM -- "-$(cat "$DIR/.pid")" 2>/dev/null; fi
  pkill -f 'BF_prim_' 2>/dev/null   # timeout usa su propio grupo de procesos
  echo "Cancelado: sin cron, sin apagado programado y sin proceso. La VM queda PRENDIDA."
  exit 0
fi

exec >> "$LOG" 2>&1

exec 9> "$DIR/.primigenias.lock"
if ! flock -n 9; then echo "[$(ahora)] ya hay un lanzador activo, salgo"; exit 0; fi
ps -o pgid= $$ 2>/dev/null | tr -d ' ' > "$DIR/.pid"

# ---------- chequeos previos: si fallan se sale SIN apagar, para poder corregir ----------
error_previo(){ echo "[$(ahora)] ERROR PREVIO: $1. No se corrio nada y la VM queda prendida."; exit 2; }
for c in Rscript timeout flock crontab zip df; do command -v "$c" >/dev/null || error_previo "falta el comando $c"; done
[ -f "$HOME/datasets/competencia_02_crudo.csv" ] || [ -f "$HOME/datasets/competencia_02.csv" ] \
  || error_previo "no encuentro el dataset en $HOME/datasets"
for e in $EXPERIMENTOS; do
  for f in "BF_prim_$e.R" "config_prim_$e.yaml"; do [ -f "$f" ] || error_previo "falta $f en $DIR"; done
  for p in $LISTA; do
    grep -E '^  primigenias:' "config_prim_$e.yaml" | grep -qw "$p" || error_previo "la primigenia '$p' no esta en config_prim_$e.yaml"
  done
done
pendientes=0
for p in $LISTA; do for e in $EXPERIMENTOS; do listo "$e" "$p" || pendientes=$((pendientes + 1)); done; done
libre_gb=$(( $(df -Pk "$HOME" | awk 'NR==2 {print $4}') / 1024 / 1024 ))
necesito_gb=$(( 2 + pendientes * 110 / 1024 ))   # ~110 MB por corrida entre salidas y zips
(( libre_gb >= necesito_gb )) || error_previo "disco libre ${libre_gb} GB, hacen falta unos ${necesito_gb} GB"
if [ "$APAGAR" = "1" ]; then sudo -n true 2>/dev/null || error_previo "sudo pide clave: no podria apagar la VM"; fi
Rscript -e 'p <- c("data.table","R.utils","rlist","rlang","primes","bbotk","mlr3","mlr3mbo","mlr3learners","DiceKriging","lightgbm","yaml","paradox"); f <- p[!sapply(p, requireNamespace, quietly = TRUE)]; if (length(f)) { cat("faltan paquetes de R:", f, "\n"); quit(status = 1) }' \
  || error_previo "faltan paquetes de R"
mkdir -p "$EXP"

(crontab -l 2>/dev/null | grep -v 'correr_primigenias.sh'
 echo "@reboot sleep 60 && PRIMIGENIAS=$PRIMIGENIAS APAGAR=$APAGAR TIMEOUT_CORRIDA_MIN=$TIMEOUT_CORRIDA_MIN TIMEOUT_TOTAL_MIN=$TIMEOUT_TOTAL_MIN MAX_INTENTOS=$MAX_INTENTOS GCS_BUCKET=$GCS_BUCKET setsid /bin/bash $DIR/correr_primigenias.sh >/dev/null 2>&1") | crontab -

if [ "$APAGAR" = "1" ]; then
  sudo -n shutdown -c 2>/dev/null
  sudo -n shutdown -P +$((TIMEOUT_TOTAL_MIN + 30)) && echo "[$(ahora)] apagado de respaldo en $((TIMEOUT_TOTAL_MIN + 30)) min"
fi

LIMITE=$(( $(date +%s) + TIMEOUT_TOTAL_MIN * SEG ))
echo "[$(ahora)] LANZADOR: arranco | primigenias=$PRIMIGENIAS | pendientes=$pendientes corridas | apagar=$APAGAR | timeout corrida=${TIMEOUT_CORRIDA_MIN}m total=${TIMEOUT_TOTAL_MIN}m | intentos=$MAX_INTENTOS"

correr(){
  local tope=$(( $1 * SEG )); shift
  local queda=$(( LIMITE - $(date +%s) ))
  if (( queda <= 0 )); then echo "[$(ahora)] limite total alcanzado"; return 125; fi
  (( queda < tope )) && tope=$queda
  timeout --kill-after=60 "${tope}s" "$@" 9>&-
  local rc=$?
  if (( rc == 124 || rc == 137 )); then echo "[$(ahora)] TIMEOUT o proceso matado (codigo $rc, tope ${tope}s)"; fi
  return $rc
}

subir(){ # archivo
  if [ -d "$HOME/buckets/b1" ]; then timeout 10m cp "$1" "$HOME/buckets/b1/" 9>&- ; fi
  [ -n "$GCS_BUCKET" ] || return 0
  local cmd
  if command -v gcloud >/dev/null; then cmd=(gcloud storage cp); else cmd=(gsutil cp); fi
  timeout 20m "${cmd[@]}" "$1" "$GCS_BUCKET/" 9>&-
}

empaquetar(){ # primigenia
  local paquete="$HOME/primigenia_$1.zip" carpetas
  carpetas=$(cd "$EXP" && ls -d PRIM_*_p"$1" 2>/dev/null)
  [ -n "$carpetas" ] || return 0
  cp "$LOG" "$EXP/correr_primigenias.log"
  rm -f "$paquete"
  # shellcheck disable=SC2086
  if ( cd "$EXP" && timeout 20m zip -rq "$paquete" $carpetas correr_primigenias.log -x '*checkpoints*' '*.rds' '*.RDATA' '*modelito.txt' ); then
    if subir "$paquete"; then echo "[$(ahora)] subido primigenia_$1.zip"; else echo "[$(ahora)] FALLO la subida de primigenia_$1.zip: queda en $paquete"; fi
  else
    echo "[$(ahora)] no se pudo empaquetar la primigenia $1; las salidas siguen en $EXP"
  fi
  subir "$LOG" >/dev/null 2>&1
}

ok=0; fail=(); seguidas=0
for p in $LISTA; do
  nuevas=0
  for e in $EXPERIMENTOS; do
    if listo "$e" "$p"; then ok=$((ok + 1)); continue; fi
    (( seguidas < 3 )) && (( $(date +%s) < LIMITE )) || { fail+=("${e}_p$p"); continue; }
    salida="$EXP/PRIM_${e}_p$p"
    for (( i = 1; i <= MAX_INTENTOS; i++ )); do
      (( $(date +%s) < LIMITE )) || break
      echo "[$(ahora)] ===== $e | primigenia $p (intento $i de $MAX_INTENTOS; retoma por semilla) ====="
      rm -f "$salida/PRIM_${e}_p${p}_recursos.csv"
      if correr "$TIMEOUT_CORRIDA_MIN" Rscript "BF_prim_$e.R" "$p" && [ -f "$salida/PRIM_${e}_p${p}_recursos.csv" ]; then
        touch "$salida/.final_ok"; cp "config_prim_$e.yaml" "$salida/"; break
      fi
      echo "[$(ahora)] FALLO $e p$p (intento $i)"; sleep "$ESPERA"
    done
    if listo "$e" "$p"; then ok=$((ok + 1)); nuevas=$((nuevas + 1)); seguidas=0; echo "[$(ahora)] OK $e p$p"
    else
      fail+=("${e}_p$p"); seguidas=$((seguidas + 1))
      (( seguidas == 3 )) && echo "[$(ahora)] CORTE: 3 corridas seguidas fallaron; no se intenta el resto"
    fi
  done
  # al cerrar el bloque se sube (tambien incompleto, para poder diagnosticar)
  empaquetar "$p"
  (( seguidas < 3 )) && (( $(date +%s) < LIMITE )) || break
done
total=$(( $(echo $LISTA | wc -w) * 6 ))
echo "[$(ahora)] RESUMEN | OK: $ok de $total | FALLO o pendientes: $(( total - ok )) ${fail[*]:-}"
subir "$LOG" >/dev/null 2>&1

sacar_cron
rm -f "$DIR/.pid"
codigo=$(( ok == total ? 0 : 1 ))
if [ "$APAGAR" = "1" ]; then
  echo "[$(ahora)] FIN. Apago la VM"; sync
  sudo -n shutdown -c 2>/dev/null
  sudo -n shutdown -h now
else
  echo "[$(ahora)] FIN. APAGAR=0, la VM queda prendida"
fi
exit "$codigo"
