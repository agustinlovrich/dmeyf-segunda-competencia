#!/usr/bin/env Rscript
# =====================================================================================
#  run_comp02_curva_dano.R  —  Comp02, angulo "MESES DE ENTRENAMIENTO".
#  CURVA DE ORDEN FIJO "por dano": saca meses del train de a uno, en un orden
#  PRE-ESPECIFICADO por la forense (NO por la ganancia del fold -> no es circular).
#  Mide ganancia vs nro de meses sacados. Es una VISUALIZACION, no un optimizador.
#
#  Orden de dano (peor -> mejor), de la tabla de meses rotos verificada:
#    202006(47 vars rotas) 201910(14) 201905(9) 202002(6) 202009(6) 202010(6)
#    202102(6) 201904(4) 202105(1) 202103(etiqueta atipica)
#  Override con DANO_ORDER="202006,201910,..."  y K con DANO_K=<n>.
#
#  Mismo pipeline/baseline que meses_todo (DQ, FE 762, undersampling 0.1, fijos, config liviana).
#  La UNICA perilla sigue siendo que meses entran al train.
#
#  Uso (config liviana):
#     NTHREAD=8 DMEYF_CRUDO=~/competencia_02_crudo.csv NSEEDS=5 \
#     nohup Rscript run_comp02_curva_dano.R > comp02_curva_dano.log 2>&1 & disown
#  Salida: curva_dano_folds.csv + curva_dano_resumen.csv (para graficar).
#  Tiempo: ~(K+1) puntos x 4 folds con config liviana ~ 10-14h. OJO MEMORIA ~28GB.
# =====================================================================================
suppressMessages({ library(data.table); library(lightgbm) })
options(scipen = 999, width = 250)
set_env     <- function(name, def){ v <- Sys.getenv(name); if (nzchar(v)) v else def }
set_env_int <- function(name, def){ v <- Sys.getenv(name); if (nzchar(v)) as.integer(v) else as.integer(def) }
set_env_num <- function(name, def){ v <- Sys.getenv(name); if (nzchar(v)) as.numeric(v) else as.numeric(def) }

PRM <- list()
PRM$primigenia <- set_env_int("PRIMIGENIA", 100193L)
PRM$crudo      <- set_env("DMEYF_CRUDO", "competencia_02_crudo.csv")
PRM$salida     <- set_env("DMEYF_EXP",   "exp_comp02_curva_dano")
PRM$bucket     <- set_env("GCS_BUCKET",  "gs://agustin_lovrich_buckito2026")
PRM$nthread    <- set_env_int("NTHREAD", parallel::detectCores())
PRM$nseeds     <- set_env_int("NSEEDS", 5L)
PRM$us         <- set_env_num("US", 0.1)
PRM$folds      <- as.integer(strsplit(set_env("FOLDS", "202106,202105,202104"), ",")[[1]])
PRM$folds_gap0 <- suppressWarnings(as.integer(strsplit(set_env("FOLDS_GAP0", "202106"), ",")[[1]]))
PRM$dq_excluir <- c("numero_de_cliente", "foto_mes", "clase_ternaria")
PRM$corte_fijo <- set_env_int("CORTE_FIJO", 10000L)

# --- orden de dano PRE-ESPECIFICADO (peor -> mejor). Externo a la ganancia del fold. ---
DANO_ORDER <- as.integer(strsplit(set_env("DANO_ORDER",
  "202006,201910,201905,202002,202009,202010,202102,201904,202105,202103"), ",")[[1]])
DANO_K     <- set_env_int("DANO_K", length(DANO_ORDER))   # cuantos meses sacar como maximo

GANA_B2 <- 1072500; GANA_NO <- -27500
PRM$fijos <- list(objective = "binary", metric = "auc", boosting = "gbdt",
  boost_from_average = TRUE, feature_pre_filter = FALSE, force_row_wise = TRUE,
  deterministic = TRUE, num_threads = PRM$nthread, verbosity = -100L,
  max_bin = 31L, min_data_in_leaf = 0L,
  feature_fraction = 0.50, feature_fraction_bynode = 0.20, learning_rate = 0.005)
HIP <- list(num_leaves = set_env_int("NUM_LEAVES", 256L),
            min_sum_hessian_in_leaf = set_env_num("HESS", 0.04692781),
            num_iterations = set_env_int("NUM_ITER", 1500L))

cat(sprintf("== comp02 CURVA DANO == K=%d | nthread=%d | nseeds=%d | corte_fijo=%d ==\n",
            DANO_K, PRM$nthread, PRM$nseeds, PRM$corte_fijo))
cat("orden de dano (peor->mejor):", paste(DANO_ORDER, collapse = " "), "\n")
cat(sprintf("CONFIG FIJA: hojas %d | hess %.8f | arboles %d\n", HIP$num_leaves, HIP$min_sum_hessian_in_leaf, HIP$num_iterations))
dir.create(PRM$salida, showWarnings = FALSE, recursive = TRUE)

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
gan_a_corte <- function(prob, clase, k){ o <- order(-prob); k <- min(k, length(o))
  sum(ifelse(clase[o][seq_len(k)] == "BAJA+2", GANA_B2, GANA_NO)) / 1e6 }
auc_mw <- function(p, y){ rr <- frank(p, ties.method = "average"); n1 <- sum(y == 1L); n0 <- length(y) - n1
  (sum(rr[y == 1L]) - n1*(n1+1)/2) / (n1*n0) }

# =====================================================================================
#  1) LECTURA + clase_ternaria + DQ + FE  (IDENTICO al baseline / meses_todo)
# =====================================================================================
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

# =====================================================================================
#  2) WALK-FORWARD sobre la curva de dano (sacar top-k meses mas danados)
# =====================================================================================
sel_undersample <- function(filas, seed){ set.seed(seed)
  es_pos <- ds$clase_ternaria[filas] %in% c("BAJA+1", "BAJA+2"); filas[es_pos | runif(length(filas)) <= PRM$us] }
entrena_predice <- function(meses_train, T){
  r_tr <- sel_undersample(which(ds$foto_mes %in% meses_train & !is.na(ds$clase_ternaria)), PRM$primigenia)
  r_te <- which(ds$foto_mes == T)
  dtr <- lgb.Dataset(as.matrix(ds[r_tr, ..campos]), label = ds$clase01[r_tr], free_raw_data = FALSE,
    params = list(max_bin = PRM$fijos$max_bin, min_data_in_leaf = 0L, feature_pre_filter = FALSE, verbosity = -100L))
  mat_te <- as.matrix(ds[r_te, ..campos]); cl_te <- ds$clase_ternaria[r_te]
  P <- matrix(0, length(r_te), length(SEMILLAS)); gs_fijo <- numeric(length(SEMILLAS))
  for (j in seq_along(SEMILLAS)) {
    pr <- c(PRM$fijos, list(num_leaves = HIP$num_leaves, min_sum_hessian_in_leaf = HIP$min_sum_hessian_in_leaf, seed = SEMILLAS[j]))
    m <- lgb.train(params = pr, data = dtr, nrounds = HIP$num_iterations, verbose = -1L)
    P[, j] <- predict(m, mat_te); rm(m); invisible(gc(verbose = FALSE))
    gs_fijo[j] <- gan_a_corte(P[, j], cl_te, PRM$corte_fijo)
  }
  prob <- rowMeans(P); g <- gan_max_envios(prob, cl_te)
  list(auc = auc_mw(prob, as.integer(cl_te == "BAJA+2")), gan = g$gan, envios = g$envios,
       gan_fijo = gan_a_corte(prob, cl_te, PRM$corte_fijo), sd_sem_fijo = sd(gs_fijo),
       n_train = length(r_tr), n_pos = sum(ds$clase01[r_tr]), n_b2 = sum(cl_te == "BAJA+2"))
}

FOLDS <- rbind(data.table(T = PRM$folds, h = 2L, tipo = "gap1"),
               data.table(T = PRM$folds_gap0[!is.na(PRM$folds_gap0)], h = 1L, tipo = "gap0"))
cache <- list()
res <- rbindlist(lapply(0:DANO_K, function(k){
  sacar <- if (k == 0L) integer(0) else DANO_ORDER[seq_len(k)]
  mes_k <- if (k == 0L) "(ninguno)" else DANO_ORDER[k]   # el mes que se agrega a sacar en este paso
  cat(sprintf("\n########## k=%d | saca: %s ##########\n", k, if (length(sacar)) paste(sacar, collapse = " ") else "(ninguno)"))
  rbindlist(lapply(seq_len(nrow(FOLDS)), function(i){
    T <- FOLDS$T[i]; h <- FOLDS$h[i]; tipo <- FOLDS$tipo[i]
    base <- sort(meses_disp[meses_disp <= mes_menos(T, h)])
    mtr  <- setdiff(base, sacar)
    if (length(mtr) == 0L) { cat(sprintf("-- k=%d | fold %d %s | SIN MESES\n", k, T, tipo)); return(NULL) }
    clave <- paste(T, tipo, paste(mtr, collapse = "-"))
    cat(sprintf("-- k=%d | fold test=%d (%s) | %d meses --\n", k, T, tipo, length(mtr)))
    t0 <- Sys.time()
    if (is.null(cache[[clave]])) cache[[clave]] <<- entrena_predice(mtr, T) else cat("   (mismos meses: reuso)\n")
    r <- cache[[clave]]
    cat(sprintf("   train %d (%d pos) | B2 %d -> AUC %.5f | gan_max %.1f M | gan@%d %.1f M | %.1f min\n",
                r$n_train, r$n_pos, r$n_b2, r$auc, r$gan, PRM$corte_fijo, r$gan_fijo,
                as.numeric(difftime(Sys.time(), t0, units = "mins"))))
    data.table(k = k, mes_sacado = mes_k, n_sacados = length(sacar), test = T, tipo = tipo,
               meses_train = length(mtr), auc = round(r$auc, 5), gan_max_M = round(r$gan, 1),
               envios = r$envios, gan_fijo_M = round(r$gan_fijo, 1), sd_semilla_fijo_M = round(r$sd_sem_fijo, 2),
               n_train = r$n_train, n_pos = r$n_pos)
  }))
}))
fwrite(res, file.path(PRM$salida, "curva_dano_folds.csv"))

# resumen: promedio sobre folds gap1 (sin el fold atipico 202105) por cada k
resumir <- function(x) x[, .(gan_fijo_media_M = round(mean(gan_fijo_M), 1),
  gan_max_media_M = round(mean(gan_max_M), 1), auc_media = round(mean(auc), 5),
  sd_semilla_media_M = round(mean(sd_semilla_fijo_M), 2)), by = .(k, mes_sacado, n_sacados)][order(k)]
cur_g1  <- resumir(res[tipo == "gap1"])
cur_g1s <- resumir(res[tipo == "gap1" & test != 202105L])
cur_g0  <- if (any(res$tipo == "gap0")) resumir(res[tipo == "gap0"]) else NULL
cat("\n=== CURVA gap1 (sin 202105) ===\n"); print(cur_g1s)
fwrite(cur_g1,  file.path(PRM$salida, "curva_dano_resumen_gap1.csv"))
fwrite(cur_g1s, file.path(PRM$salida, "curva_dano_resumen_gap1_sin202105.csv"))
if (!is.null(cur_g0)) { cat("\n=== CURVA gap0 (submit) ===\n"); print(cur_g0)
  fwrite(cur_g0, file.path(PRM$salida, "curva_dano_resumen_gap0.csv")) }

if (nzchar(PRM$bucket)) for (f in list.files(PRM$salida, pattern = "\\.csv$"))
  system(sprintf("gcloud storage cp %s %s/dmeyf_comp02/curva_dano/%s >/dev/null 2>&1", file.path(PRM$salida, f), PRM$bucket, f))
cat("DONE_COMP02_CURVA_DANO\n")
