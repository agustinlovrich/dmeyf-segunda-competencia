#!/usr/bin/env Rscript
# =====================================================================================
#  run_comp02_auditoria_meses.R  —  Auditoria INTRINSECA de los meses (sin drift, sin modelo).
#  Explora el crudo por mes y arma un health-score a priori para priorizar que meses mirar
#  en el screening (anti cherry-picking). NO entrena nada. Es sobre el CRUDO (sin lags).
#
#  Mide dos ejes separados + continuidad del panel:
#   - EJE DATOS   : variables todo-0-sin-NA por mes (apagones de carga) y si apagan/encienden
#                   entre meses consecutivos (transitorio vs cambio de esquema).
#   - EJE ETIQUETA: tasa de BAJA+2 y ratio BAJA+1/BAJA+2 por mes, vs su ventana local.
#   - PANEL       : cobertura de lag1/lag2 (meses sin historia) y altas del panel.
#
#  Uso:  DMEYF_CRUDO=~/competencia_02_crudo.csv Rscript run_comp02_auditoria_meses.R
#  Salidas: perfil_meses.csv, cambios_esquema.csv, health_meses.csv
# =====================================================================================
suppressMessages(library(data.table))
options(scipen = 999, width = 250)
set_env <- function(n,d){ v<-Sys.getenv(n); if(nzchar(v)) v else d }
CRUDO <- set_env("DMEYF_CRUDO", "competencia_02_crudo.csv")
OUT   <- set_env("DMEYF_OUT", ".")
UMBRAL_Z <- as.numeric(set_env("Z_UMBRAL", "3.5"))   # |z| para marcar anomalia de etiqueta (selectivo)
dir.create(OUT, showWarnings = FALSE, recursive = TRUE)

yyyymm_a_idx <- function(m) as.integer(m %/% 100L)*12L + (m %% 100L)

if (!file.exists(CRUDO)) stop("no encuentro el crudo en: ", CRUDO)
ds <- fread(CRUDO, integer64 = "double")
cat("filas:", nrow(ds), "| columnas:", ncol(ds), "\n")
feats <- setdiff(names(ds), c("numero_de_cliente","foto_mes","clase_ternaria"))
feats <- feats[sapply(ds[, ..feats], is.numeric)]

# ---- panel + etiqueta (por presencia del cliente en per, per+-1, per+-2) ----
ds[, per := yyyymm_a_idx(foto_mes)]
cm <- as.numeric(ds$numero_de_cliente)*1e5 + ds$per
pmax_ <- max(ds$per)
tiene1 <- (cm+1) %in% cm; tiene2 <- (cm+2) %in% cm
prev   <- (cm-1) %in% cm; prev2  <- (cm-2) %in% cm
ds[, `:=`(
  baja1 = per <= (pmax_-1L) & !tiene1,
  baja2 = per <= (pmax_-2L) & tiene1 & !tiene2,
  c_lag1 = prev, c_lag2 = prev2, alta = !prev)]
perfil <- ds[, .(
  n_filas = .N,
  n_baja1 = sum(baja1), n_baja2 = sum(baja2),
  con_lag1_pct = round(100*mean(c_lag1),1), con_lag2_pct = round(100*mean(c_lag2),1),
  altas = sum(alta)), by = foto_mes][order(foto_mes)]
perfil[, tasa_baja2_permil := round(1000*n_baja2/n_filas, 2)]
perfil[, ratio_b1_b2 := round(n_baja1/pmax(n_baja2,1), 2)]
ds[, c("per","baja1","baja2","c_lag1","c_lag2","alta") := NULL]; rm(cm,tiene1,tiene2,prev,prev2); gc()

# ---- eje datos: vars todo-0-sin-NA por mes (matriz meses x feats) ----
Z <- ds[, lapply(.SD, function(x) (!anyNA(x)) && all(x == 0)), by = foto_mes, .SDcols = feats][order(foto_mes)]
meses <- Z$foto_mes
Zm <- as.matrix(Z[, ..feats])                           # logico: TRUE = roto (todo 0)
perfil <- merge(perfil, data.table(foto_mes = meses, vars_rotas = rowSums(Zm)), by = "foto_mes")

# cambios de esquema: col que apaga/enciende entre meses consecutivos
ev <- list()
for (j in seq_along(feats)) for (i in 2:length(meses)) {
  if ( Zm[i,j] && !Zm[i-1,j]) ev[[length(ev)+1]] <- list(foto_mes=meses[i], variable=feats[j], tipo="apaga")
  if (!Zm[i,j] &&  Zm[i-1,j]) ev[[length(ev)+1]] <- list(foto_mes=meses[i], variable=feats[j], tipo="enciende")
}
ev <- rbindlist(ev)
fwrite(ev, file.path(OUT, "cambios_esquema.csv"))
fwrite(perfil, file.path(OUT, "perfil_meses.csv"))

# ---- HEALTH-SCORE (filtro a priori) ----
h <- copy(perfil)
etiq <- h$n_baja2 > 0                                    # excluye 202107/202108 (sin futuro -> sin etiqueta)
t <- ifelse(etiq, h$tasa_baja2_permil, NA_real_)
locmed <- sapply(seq_along(t), function(i){ w <- t[max(1,i-3):min(length(t),i+3)]; w <- w[-(min(i,4))]; median(w, na.rm=TRUE) })
mad <- median(abs(t - locmed), na.rm = TRUE)
h[, tasa_local := round(locmed, 2)]
h[, z_etiqueta := round((t - locmed)/(1.4826*mad), 2)]
h[, flag_datos := vars_rotas >= 6]
h[, flag_etiqueta := etiq & abs(z_etiqueta) >= UMBRAL_Z]
h[, flag_sin_historia := con_lag2_pct < 90]
h[, score := round(vars_rotas/6 + ifelse(is.na(z_etiqueta),0,abs(z_etiqueta)) + 3*(con_lag2_pct<90), 2)]
h[, motivo := {
  m <- character(.N)
  m <- ifelse(flag_datos, paste0("datos(", vars_rotas, " vars)"), "")
  m <- ifelse(flag_etiqueta, ifelse(nzchar(m), paste0(m," + etiqueta(z=",z_etiqueta,")"), paste0("etiqueta(z=",z_etiqueta,")")), m)
  m <- ifelse(flag_sin_historia, ifelse(nzchar(m), paste0(m," + sin historia"), "sin historia (lag2)"), m)
  m }]
health <- h[, .(foto_mes, n_filas, vars_rotas, tasa_baja2_permil, tasa_local, z_etiqueta, ratio_b1_b2,
                con_lag2_pct, flag_datos, flag_etiqueta, flag_sin_historia, score, motivo)]
fwrite(health, file.path(OUT, "health_meses.csv"))

cat("\n=== HEALTH-SCORE POR MES (ordenado por score) ===\n")
print(health[order(-score)])
cat("\nMeses marcados:\n")
for (i in which(health$flag_datos | health$flag_etiqueta | health$flag_sin_historia))
  cat(sprintf("  %d: %s\n", health$foto_mes[i], health$motivo[i]))
