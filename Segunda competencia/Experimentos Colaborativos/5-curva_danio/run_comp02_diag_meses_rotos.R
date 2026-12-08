#!/usr/bin/env Rscript
# =====================================================================================
#  run_comp02_diag_meses_rotos.R  —  Comp02. DIAGNOSTICO LIVIANO (sin modelos).
#  Regenera, de forma REPRODUCIBLE, el ranking de "meses danados" que usa curva_dano.
#  Criterio ESTRUCTURAL (externo a la ganancia / a los folds):
#    (1) VARIABLES ROTAS: una variable esta "rota" en un mes si ese mes esta toda en 0/NA
#        mientras que normalmente (en el resto de los meses) tiene actividad. Se cuentan
#        por mes. Ese conteo es el score de dano primario.
#    (2) ETIQUETA ATIPICA: tasa de BAJA+2 del mes vs sus vecinos (criterio secundario,
#        para marcar meses como 202103/202105 que estan sanos en variables pero su etiqueta
#        se desvia por la pausa de campana de jul-2021).
#  Solo agregaciones (contar ceros/NA y bajas por mes). No entrena nada, no hace FE.
#
#  Uso:  DMEYF_CRUDO=~/competencia_02_crudo.csv Rscript run_comp02_diag_meses_rotos.R
#  Salida: diag_meses_rotos.csv  + imprime el DANO_ORDER listo para pegar en curva_dano.
#  Liviano pero lee el crudo (2.3 GB) -> correr en la VM (o maquina con RAM suficiente).
# =====================================================================================
suppressMessages(library(data.table))
options(scipen = 999, width = 250)
set_env <- function(name, def){ v <- Sys.getenv(name); if (nzchar(v)) v else def }
crudo   <- set_env("DMEYF_CRUDO", "competencia_02_crudo.csv")
salida  <- set_env("DMEYF_EXP",   "exp_comp02_diag")
bucket  <- set_env("GCS_BUCKET",  "gs://agustin_lovrich_buckito2026")
THR_ACT <- as.numeric(set_env("THR_ACTIVIDAD", "0.01"))   # var "normalmente activa" si tiene actividad > 1% en su mes mediano
dir.create(salida, showWarnings = FALSE, recursive = TRUE)

if (!file.exists(crudo)) stop("no encuentro el crudo en: ", crudo)
ds <- fread(crudo, integer64 = "double")
cat("filas:", nrow(ds), "| columnas:", ncol(ds), "\n")
meses <- sort(unique(ds$foto_mes))
vars  <- setdiff(names(ds), c("numero_de_cliente", "foto_mes", "clase_ternaria"))

# ---- (1) VARIABLES ROTAS -----------------------------------------------------------
# fraccion de valores no-cero y no-NA por mes y variable
act <- ds[, lapply(.SD, function(x) mean(x != 0 & !is.na(x))), by = foto_mes, .SDcols = vars]
setkey(act, foto_mes)
A   <- as.matrix(act[, ..vars]); rownames(A) <- as.character(act$foto_mes)
med_act  <- apply(A, 2, median, na.rm = TRUE)          # actividad tipica de cada variable
activas  <- med_act > THR_ACT                          # variables que normalmente tienen datos
# "rota" en el mes m = toda en 0/NA (actividad 0) ESE mes, pese a ser normalmente activa
roto_mat <- (A == 0) & matrix(activas, nrow(A), ncol(A), byrow = TRUE)
vars_rotas <- rowSums(roto_mat)
rotas_nombres <- apply(roto_mat, 1, function(fila){ nn <- colnames(roto_mat)[fila]
  if (!length(nn)) "" else paste(head(nn, 12), collapse = ";") })   # primeras 12 por mes

# ---- (2) ETIQUETA ATIPICA (tasa de BAJA+2 por mes) ---------------------------------
yyyymm_a_idx <- function(m) as.integer(m %/% 100L) * 12L + (m %% 100L)
ds[, .per := yyyymm_a_idx(foto_mes)]
cm <- as.numeric(ds$numero_de_cliente) * 1e5 + ds$.per
tiene1 <- (cm + 1) %in% cm; tiene2 <- (cm + 2) %in% cm; pmax_ <- max(ds$.per)
ds[, .b2 := as.integer(.per <= (pmax_ - 2L) & tiene1 & !tiene2)]   # BAJA+2
tasa <- ds[.per <= (pmax_ - 2L), .(tasa_b2_permil = round(1000 * mean(.b2), 2), n = .N), by = foto_mes]
setkey(tasa, foto_mes)
# desvio de la tasa vs el promedio de los meses vecinos (m-1, m+1)
tv <- tasa$tasa_b2_permil; names(tv) <- as.character(tasa$foto_mes)
idx_de <- setNames(seq_along(meses), as.character(meses))
vecino <- sapply(as.character(tasa$foto_mes), function(mm){
  i <- idx_de[mm]; vs <- c()
  if (i > 1) vs <- c(vs, tv[as.character(meses[i-1])])
  if (i < length(meses)) vs <- c(vs, tv[as.character(meses[i+1])])
  if (length(vs)) mean(vs, na.rm = TRUE) else NA_real_ })
tasa[, tasa_vecinos := round(vecino, 2)]
tasa[, desvio_rel := round((tasa_b2_permil - tasa_vecinos) / tasa_vecinos, 2)]
tasa[, etq_atipica := !is.na(desvio_rel) & abs(desvio_rel) >= 0.30]   # +-30% vs vecinos

# ---- unir y ordenar por dano -------------------------------------------------------
diag <- data.table(foto_mes = as.integer(rownames(A)), vars_rotas = vars_rotas, rotas = rotas_nombres)
diag <- merge(diag, tasa[, .(foto_mes, tasa_b2_permil, tasa_vecinos, desvio_rel, etq_atipica)], by = "foto_mes", all.x = TRUE)
# orden de dano: primero por variables rotas (desc), despues por etiqueta mas atipica (desc)
diag[, score_etq := ifelse(is.na(desvio_rel), 0, abs(desvio_rel))]
setorder(diag, -vars_rotas, -score_etq, foto_mes)
diag[, rank_dano := .I]

cat("\n=== RANKING DE DANO (peor -> mejor) ===\n")
print(diag[, .(rank_dano, foto_mes, vars_rotas, tasa_b2_permil, desvio_rel, etq_atipica)])
cat("\nDANO_ORDER (meses con dano > 0; listo para pegar en curva_dano):\n")
danados <- diag[vars_rotas > 0 | etq_atipica == TRUE, foto_mes]
cat(paste(danados, collapse = ","), "\n")

fwrite(diag, file.path(salida, "diag_meses_rotos.csv"))
if (nzchar(bucket))
  system(sprintf("gcloud storage cp %s %s/dmeyf_comp02/diag/diag_meses_rotos.csv >/dev/null 2>&1",
                 file.path(salida, "diag_meses_rotos.csv"), bucket))
cat("\nguardado diag_meses_rotos.csv\n")
cat("DONE_COMP02_DIAG_MESES_ROTOS\n")
