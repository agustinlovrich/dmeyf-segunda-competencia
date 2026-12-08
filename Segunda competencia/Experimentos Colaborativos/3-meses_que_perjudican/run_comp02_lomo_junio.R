#!/usr/bin/env Rscript
# =====================================================================================
#  run_comp02_lomo_junio.R  --  Competencia 02. Angulo: MESES QUE PERJUDICAN LA PREDICCION.
#  Saca de a UN mes del train y mide en junio. Train hasta 202104, gap 202105, test 202106.
#  Modelos: expansiva (28 meses) + 28 modelos sacando un mes cada uno = 29 modelos.
#  Lo unico que cambia es que mes se saca: etiquetas, DQ, FE, undersampling y semillas = baseline.
#  Config liviana fija 256/1500 (screening). 10 semillas por defecto, como el baseline.
#
#  LECTURA (tabla final, ordenada de mas a menos ganancia al sacar el mes):
#    dif_vent_M  : ganancia sacando el mes - ganancia de expansiva (semillerio, media 9000-14000 envios)
#    dif_max_M   : lo mismo con la ganancia maxima
#    dif_par_M   : promedio de la diferencia semilla contra semilla (misma semilla con y sin el mes)
#    ee_par_M    : error estandar de esa diferencia
#    t_par       : dif_par_M / ee_par_M. Con |t| < 2 no se distingue del azar de las semillas.
#    dif > 0     : sacar el mes ayuda en junio (el mes perjudicaba)
#  Un solo mes de validacion: es una pista, no un veredicto. Confirmar en otros folds.
#
#  Uso:  NTHREAD=8 DMEYF_CRUDO=~/competencia_02_crudo.csv \
#        nohup Rscript run_comp02_lomo_junio.R > comp02_lomo_junio.log 2>&1 & disown
#  OJO MEMORIA: ~28GB. No correr en paralelo con otra corrida en la misma VM.
# =====================================================================================
suppressMessages({ library(data.table); library(lightgbm) })
options(scipen = 999, width = 200)
set_env     <- function(name, def){ v <- Sys.getenv(name); if (nzchar(v)) v else def }
set_env_int <- function(name, def){ v <- Sys.getenv(name); if (nzchar(v)) as.integer(v) else as.integer(def) }
set_env_num <- function(name, def){ v <- Sys.getenv(name); if (nzchar(v)) as.numeric(v) else as.numeric(def) }

PRM <- list()
PRM$primigenia <- 100193L
PRM$crudo      <- set_env("DMEYF_CRUDO", "competencia_02_crudo.csv")
PRM$salida     <- set_env("DMEYF_EXP",   "exp_comp02_lomo_junio")
PRM$bucket     <- set_env("GCS_BUCKET",  "gs://agustin_lovrich_buckito2026")
PRM$nthread    <- set_env_int("NTHREAD", parallel::detectCores())
PRM$nseeds     <- set_env_int("NSEEDS", 10L)
PRM$us         <- set_env_num("US", 0.1)
PRM$test       <- set_env_int("TEST", 202106L)
PRM$horizonte  <- 2L
PRM$envios_min <- set_env_int("ENVIOS_MIN", 9000L)
PRM$envios_max <- set_env_int("ENVIOS_MAX", 14000L)
PRM$dq_excluir <- c("numero_de_cliente", "foto_mes", "clase_ternaria")

GANA_B2 <- 1072500; GANA_NO <- -27500
PRM$fijos <- list(objective = "binary", metric = "auc", boosting = "gbdt",
  boost_from_average = TRUE, feature_pre_filter = FALSE, force_row_wise = TRUE,
  deterministic = TRUE, num_threads = PRM$nthread, verbosity = -100L,
  max_bin = 31L, min_data_in_leaf = 0L,
  feature_fraction = 0.50, feature_fraction_bynode = 0.20, learning_rate = 0.005)
HIP <- list(num_leaves = set_env_int("NUM_LEAVES", 256L),
            min_sum_hessian_in_leaf = set_env_num("HESS", 0.04692781),
            num_iterations = set_env_int("NUM_ITER", 1500L))
cat(sprintf("== LOMO test=%d | nthread=%d | nseeds=%d | envios %d-%d ==\n", PRM$test, PRM$nthread, PRM$nseeds, PRM$envios_min, PRM$envios_max))
cat(sprintf("CONFIG FIJA: hojas %d | hess %.8f | arboles %d\n", HIP$num_leaves, HIP$min_sum_hessian_in_leaf, HIP$num_iterations))
dir.create(PRM$salida, showWarnings = FALSE, recursive = TRUE)
PRM$log <- set_env("LOGFILE", "comp02_lomo_junio.log")              # el .log del nohup, para subirlo al bucket
subir <- function(f) if (nzchar(PRM$bucket) && file.exists(f))
  system(sprintf("gcloud storage cp %s %s/dmeyf_comp02/lomo_junio/%s >/dev/null 2>&1", f, PRM$bucket, basename(f)))
# defecto que encontro la exploracion en cada mes (meses_que_perjudican_comp02.md), para leer el resultado
DEFECTO <- c(`201901` = "sin historia (lags NA)", `201902` = "sin lag2", `201903` = "transferencias muertas",
  `201904` = "transferencias muertas", `201905` = "regla falsa saldo=0 + vars rotas", `201906` = "lags de 201905",
  `201907` = "lags de 201905", `201910` = "regla falsa saldo=0 + vars rotas", `201911` = "lags de 201910",
  `201912` = "lags de 201910", `202002` = "cuarentena: pocos positivos", `202003` = "cuarentena: pocos positivos",
  `202004` = "cuarentena (parcial)", `202006` = "52 vars rotas", `202007` = "lags de 202006", `202008` = "lags de 202006",
  `202011` = "zombi", `202012` = "Visa_mpagado distinto + zombi", `202101` = "zombi", `202102` = "zombi",
  `202103` = "campana de cierres (mayo)", `202104` = "campana de cierres (mayo, via BAJA+1)")

primos_en_rango <- function(a, b){ x <- rep(TRUE, b); x[1] <- FALSE
  for (i in 2:floor(sqrt(b))) if (x[i]) x[seq(i*i, b, by = i)] <- FALSE
  p <- which(x); p[p >= a] }
set.seed(PRM$primigenia)
SEMILLAS <- sample(primos_en_rango(100000L, 1000000L), 50L)[seq_len(PRM$nseeds)]
cat("semillas:", paste(SEMILLAS, collapse = " "), "\n")

yyyymm_a_idx <- function(m) as.integer(m %/% 100L) * 12L + (m %% 100L)
mes_menos    <- function(m, k){ i <- yyyymm_a_idx(m) - k; y <- (i - 1L) %/% 12L; mm <- i - 12L*y; y*100L + mm }
gan_max_envios <- function(prob, clase){ o <- order(-prob)
  g <- cumsum(ifelse(clase[o] == "BAJA+2", GANA_B2, GANA_NO)); k <- which.max(g); list(gan = g[k] / 1e6, envios = k) }
gan_ventana <- function(prob, clase){ o <- order(-prob)      # ganancia media entre ENVIOS_MIN y ENVIOS_MAX envios
  g <- cumsum(ifelse(clase[o] == "BAJA+2", GANA_B2, GANA_NO)); hi <- min(PRM$envios_max, length(g))
  mean(g[PRM$envios_min:hi]) / 1e6 }
auc_mw <- function(p, y){ rr <- frank(p, ties.method = "average"); n1 <- sum(y == 1L); n0 <- length(y) - n1
  (sum(rr[y == 1L]) - n1*(n1+1)/2) / (n1*n0) }

# ---------------------- LECTURA + clase_ternaria + DQ + FE (identico al baseline) ----------------------
if (!file.exists(PRM$crudo)) stop("no encuentro el crudo en: ", PRM$crudo)
ds <- fread(PRM$crudo, integer64 = "double")
cat("filas:", nrow(ds), "| columnas:", ncol(ds), "\n")
meses_disp <- sort(unique(ds$foto_mes))
if (!"clase_ternaria" %in% names(ds)) {
  ds[, .per := yyyymm_a_idx(foto_mes)]
  cm <- as.numeric(ds$numero_de_cliente) * 1e5 + ds$.per
  if (anyDuplicated(cm) > 0) stop("hay mas de una fila por cliente y mes")
  tiene1 <- (cm + 1) %in% cm; tiene2 <- (cm + 2) %in% cm; pmax_ <- max(ds$.per)
  ds[, clase_ternaria := NA_character_]
  obs <- ds$.per <= (pmax_ - 2L)
  ds[obs &  tiene1 &  tiene2, clase_ternaria := "CONTINUA"]
  ds[obs &  tiene1 & !tiene2, clase_ternaria := "BAJA+2"]
  ds[obs & !tiene1,           clase_ternaria := "BAJA+1"]
  ds[, .per := NULL]; rm(cm, tiene1, tiene2); gc()
}
ds[, clase01 := as.integer(clase_ternaria %in% c("BAJA+1", "BAJA+2"))]
vars_dq <- setdiff(names(ds), c(PRM$dq_excluir, "clase01"))
ds[, (vars_dq) := lapply(.SD, function(x){ if (!anyNA(x) && all(x == 0)) NA_real_ else x }), by = foto_mes, .SDcols = vars_dq]
setorder(ds, numero_de_cliente, foto_mes)
cols_l1 <- paste0(vars_dq, "_lag1"); cols_l2 <- paste0(vars_dq, "_lag2")
cols_d1 <- paste0(vars_dq, "_delta1"); cols_d2 <- paste0(vars_dq, "_delta2")
invisible(data.table::setalloccol(ds, ncol(ds) + 4L * length(vars_dq) + 16L))
ds[, (cols_l1) := shift(.SD, 1L, type = "lag"), by = numero_de_cliente, .SDcols = vars_dq]
ds[, (cols_l2) := shift(.SD, 2L, type = "lag"), by = numero_de_cliente, .SDcols = vars_dq]
for (k in seq_along(vars_dq)) {
  set(ds, j = cols_d1[k], value = ds[[vars_dq[k]]] - ds[[cols_l1[k]]])
  set(ds, j = cols_d2[k], value = ds[[vars_dq[k]]] - ds[[cols_l2[k]]])
  if (k %% 50L == 0L) invisible(gc(verbose = FALSE))
}
gc()
campos <- setdiff(names(ds), c("clase_ternaria", "clase01"))
cat("features para entrenar:", length(campos), "\n")

# ---------------------- ENTRENAMIENTO ----------------------
sel_undersample <- function(filas, seed){ set.seed(seed)
  es_pos <- ds$clase_ternaria[filas] %in% c("BAJA+1", "BAJA+2"); filas[es_pos | runif(length(filas)) <= PRM$us] }
r_te  <- which(ds$foto_mes == PRM$test)
mat_te <- as.matrix(ds[r_te, ..campos]); cl_te <- ds$clase_ternaria[r_te]
entrena_predice <- function(meses_train){
  r_tr <- sel_undersample(which(ds$foto_mes %in% meses_train & !is.na(ds$clase_ternaria)), PRM$primigenia)
  dtr <- lgb.Dataset(as.matrix(ds[r_tr, ..campos]), label = ds$clase01[r_tr], free_raw_data = FALSE,
    params = list(max_bin = PRM$fijos$max_bin, min_data_in_leaf = 0L, feature_pre_filter = FALSE, verbosity = -100L))
  P <- matrix(0, length(r_te), length(SEMILLAS)); gs <- numeric(length(SEMILLAS))
  for (j in seq_along(SEMILLAS)) {
    pr <- c(PRM$fijos, list(num_leaves = HIP$num_leaves, min_sum_hessian_in_leaf = HIP$min_sum_hessian_in_leaf, seed = SEMILLAS[j]))
    m <- lgb.train(params = pr, data = dtr, nrounds = HIP$num_iterations, verbose = -1L)
    P[, j] <- predict(m, mat_te); rm(m); invisible(gc(verbose = FALSE))
    gs[j] <- gan_ventana(P[, j], cl_te)
  }
  prob <- rowMeans(P); g <- gan_max_envios(prob, cl_te)
  gg <- cumsum(ifelse(cl_te[order(-prob)] == "BAJA+2", GANA_B2, GANA_NO)) / 1e6   # curva de ganancia del semillerio
  cortes <- seq(5000L, 15000L, 1000L)
  list(auc = auc_mw(prob, as.integer(cl_te == "BAJA+2")), gan = g$gan, envios = g$envios,
       gan_vent = gan_ventana(prob, cl_te), gs = gs, n_train = length(r_tr), n_pos = sum(ds$clase01[r_tr]),
       curva = setNames(gg[pmin(cortes, length(gg))], paste0("gan_", cortes / 1000, "k")))
}

base <- sort(meses_disp[meses_disp <= mes_menos(PRM$test, PRM$horizonte)])
cat("meses del train:", length(base), "(", min(base), "..", max(base), ")\n")
fwrite(data.table(parametro = c("crudo", "test", "meses_train", "nthread", "nseeds", "semillas", "us", "envios_min", "envios_max",
                                "num_leaves", "min_sum_hessian", "num_iterations", "learning_rate", "R", "lightgbm", "inicio"),
                  valor = c(PRM$crudo, PRM$test, paste(base, collapse = " "), PRM$nthread, PRM$nseeds, paste(SEMILLAS, collapse = " "),
                            PRM$us, PRM$envios_min, PRM$envios_max, HIP$num_leaves, HIP$min_sum_hessian_in_leaf,
                            HIP$num_iterations, PRM$fijos$learning_rate, R.version.string,
                            as.character(packageVersion("lightgbm")), format(Sys.time()))),
       file.path(PRM$salida, "lomo_parametros.csv"))
t0 <- Sys.time()
ref <- entrena_predice(base); min_ref <- round(as.numeric(difftime(Sys.time(), t0, units = "mins")), 1)
cat(sprintf("expansiva -> AUC %.5f | gan_max %.1f M (k=%d) | gan_vent %.1f M | sd semilla %.2f M | %.1f min\n",
            ref$auc, ref$gan, ref$envios, ref$gan_vent, sd(ref$gs), min_ref))
cat(sprintf("tiempo estimado total: ~%.0f min (%d modelos mas)\n", min_ref * length(base), length(base)))
fwrite(data.table(mes_sacado = NA_integer_, defecto = "expansiva (referencia)", auc = round(ref$auc, 5), gan_max_M = round(ref$gan, 1),
                  envios = ref$envios, gan_vent_M = round(ref$gan_vent, 1), minutos = min_ref),
       file.path(PRM$salida, "lomo_expansiva.csv"))
subir(file.path(PRM$salida, "lomo_expansiva.csv")); subir(PRM$log)

curvas <- list()
res <- rbindlist(lapply(base, function(m){
  t1 <- Sys.time()
  r <- entrena_predice(setdiff(base, m))
  dif <- r$gs - ref$gs
  fila <- data.table(mes_sacado = m, defecto = unname(ifelse(is.na(DEFECTO[as.character(m)]), "", DEFECTO[as.character(m)])),
    auc = round(r$auc, 5), gan_max_M = round(r$gan, 1), envios = r$envios,
    gan_vent_M = round(r$gan_vent, 1), dif_vent_M = round(r$gan_vent - ref$gan_vent, 1),
    dif_max_M = round(r$gan - ref$gan, 1), dif_par_M = round(mean(dif), 2),
    ee_par_M = round(sd(dif) / sqrt(length(dif)), 2), n_train = r$n_train, n_pos = r$n_pos,
    minutos = round(as.numeric(difftime(Sys.time(), t1, units = "mins")), 1))
  fila[, t_par := round(dif_par_M / ee_par_M, 1)]
  curvas[[length(curvas) + 1L]] <<- data.table(mes_sacado = m, as.list(round(r$curva - ref$curva, 1)))
  cat(sprintf("sin %d -> gan_vent %.1f M | dif %+.1f M | par %+.2f (ee %.2f) | %.1f min\n", m,
              r$gan_vent, fila$dif_vent_M, fila$dif_par_M, fila$ee_par_M, fila$minutos))
  # guardado parcial: si la corrida se corta, lo hecho queda en el bucket junto con el log
  fwrite(fila, file.path(PRM$salida, "lomo_parcial.csv"), append = TRUE)
  subir(file.path(PRM$salida, "lomo_parcial.csv")); subir(PRM$log)
  fila
}))
setorder(res, -dif_par_M)
cat(sprintf("\n=== EXPANSIVA: gan_max %.1f M | gan_vent %.1f M | AUC %.5f ===\n", ref$gan, ref$gan_vent, ref$auc))
cat("\n=== SACAR DE A UN MES, test", PRM$test, "(dif > 0: el mes perjudicaba) ===\n"); print(res)

# veredicto por mes: perjudica / ayuda / no se distingue del azar de las semillas
res[, veredicto := fifelse(t_par >= 2 & dif_vent_M > 0, "perjudica", fifelse(t_par <= -2 & dif_vent_M < 0, "ayuda", "no se distingue"))]
ver <- res[, .(mes_sacado, defecto, veredicto, dif_vent_M, dif_par_M, t_par)]
cat("\n=== VEREDICTO POR MES (|t_par| >= 2 y la diferencia del semillerio en el mismo sentido) ===\n"); print(ver)
cat(sprintf("\nperjudican: %d | ayudan: %d | no se distinguen: %d (de %d meses)\n",
            ver[veredicto == "perjudica", .N], ver[veredicto == "ayuda", .N], ver[veredicto == "no se distingue", .N], nrow(ver)))
cat(sprintf("por azar se esperan ~%.1f meses con |t| >= 2 entre %d probados: un mes aislado no alcanza\n", 0.046 * nrow(ver), nrow(ver)))
cat("\n=== meses con defecto encontrado en la exploracion vs sin defecto ===\n")
print(res[, .(meses = .N, dif_vent_media_M = round(mean(dif_vent_M), 1), perjudican = sum(veredicto == "perjudica"),
              ayudan = sum(veredicto == "ayuda")), by = .(con_defecto = defecto != "")])
fwrite(ver, file.path(PRM$salida, "lomo_veredicto.csv"))
fwrite(res, file.path(PRM$salida, "lomo_resultado.csv"))
fwrite(rbindlist(curvas), file.path(PRM$salida, "lomo_curvas_vs_expansiva.csv"))
fwrite(data.table(semilla = SEMILLAS, gan_vent_M = round(ref$gs, 2)), file.path(PRM$salida, "lomo_expansiva_semillas.csv"))
cat(sprintf("\nminutos totales: %.0f\n", min_ref + sum(res$minutos)))
for (f in list.files(PRM$salida, pattern = "\\.csv$", full.names = TRUE)) subir(f)
cat("DONE_COMP02_LOMO_JUNIO\n")
subir(PRM$log)
