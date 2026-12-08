#!/usr/bin/env Rscript
# =====================================================================================
#  run_comp02_adversarial.R  —  Comp02, angulo "MESES DE ENTRENAMIENTO".
#  Seleccion de meses por DISTANCIA DE POBLACION (adversarial validation), dentro del angulo.
#
#  Idea: en vez de elegir que meses sacar por hallazgos forenses, se mide objetivamente
#  cuan distinta es la poblacion (features X) de cada mes respecto del MES DE TEST del fold.
#  Un clasificador intenta distinguir "filas del mes M" vs "filas del mes de test T";
#  AUC alta = M poblacionalmente lejano al objetivo. (Solo usa X, nunca la clase -> no hay
#  leakage de la etiqueta de churn; en prediccion tenes la X del mes de test.)
#
#  Se puntua cada mes por DOS criterios y de cada uno salen estrategias de SELECCION DE MESES
#  (no toca features ni etiquetas):
#   (A) ADVERSARIAL - distancia de poblacion P(X): AUC de "mes M vs test T". Mide covariate shift.
#   (B) LABEL-AWARE  - transferencia P(Y|X): entrena SOLO con el mes M y mide su GANANCIA sobre T.
#       Un mes que transfiere poco tiene la relacion X->Y corrida -> es lo que REALMENTE perjudica.
#  Estrategias (por cada criterio, prefijo adv_ / lab_):
#    - *_dropK         : saca los K meses PEORES, por RANKING (adv: mas foraneos / lab: peor transferencia)
#    - *_desde_salto   : entrena desde el quiebre (corte "desde X", si hay acantilado)
#    - *_drop_bottomK  : CONTROL NEGATIVO, saca los K MEJORES
#    - expansiva       : referencia (toda la historia <= T-h)
#  No hay umbral absoluto inventado: los criterios solo ORDENAN; cuantos sacar lo decide la GANANCIA
#  del walk-forward. El piso (AUC test vs T-2) se reporta para leer la distancia adversarial relativa.
#  (NO hay estrategias de ventana/"ultimos N" -> eso no pertenece a este angulo.)
#
#  Validacion: walk-forward gap1 (test 202106/202105/202104, train <= T-2) + gap0 (202106, <= T-1).
#  Se compara cada estrategia vs expansiva EN EL MISMO FOLD. Baseline comun fijo (DQ, FE 762,
#  undersampling 0.1, config, ganancia). Config liviana de screening por defecto.
#
#  Uso:
#    NTHREAD=8 DMEYF_CRUDO=~/competencia_02_crudo.csv NSEEDS=5 \
#    nohup Rscript run_comp02_adversarial.R > comp02_adversarial.log 2>&1 & disown
# =====================================================================================
suppressMessages({ library(data.table); library(lightgbm) })
options(scipen = 999, width = 250)
set_env     <- function(name, def){ v <- Sys.getenv(name); if (nzchar(v)) v else def }
set_env_int <- function(name, def){ v <- Sys.getenv(name); if (nzchar(v)) as.integer(v) else as.integer(def) }
set_env_num <- function(name, def){ v <- Sys.getenv(name); if (nzchar(v)) as.numeric(v) else as.numeric(def) }

PRM <- list()
PRM$primigenia <- 100193L
PRM$crudo      <- set_env("DMEYF_CRUDO", "competencia_02_crudo.csv")
PRM$salida     <- set_env("DMEYF_EXP",   "exp_comp02_adversarial")
PRM$bucket     <- set_env("GCS_BUCKET",  "gs://agustin_lovrich_buckito2026")
PRM$nthread    <- set_env_int("NTHREAD", parallel::detectCores())
PRM$nseeds     <- set_env_int("NSEEDS", 5L)
PRM$us         <- set_env_num("US", 0.1)
PRM$folds      <- as.integer(strsplit(set_env("FOLDS", "202106,202105,202104"), ",")[[1]])
PRM$folds_gap0 <- suppressWarnings(as.integer(strsplit(set_env("FOLDS_GAP0", "202106"), ",")[[1]]))
PRM$dq_excluir <- c("numero_de_cliente", "foto_mes", "clase_ternaria")
PRM$corte_fijo <- set_env_int("CORTE_FIJO", 10000L)
# parametros adversarial
PRM$adv_cap    <- set_env_int("ADV_CAP", 20000L)     # filas maximas por mes (balanceado)
PRM$adv_iter   <- set_env_int("ADV_ITER", 200L)
PRM$adv_leaves <- set_env_int("ADV_LEAVES", 31L)
PRM$adv_lr     <- set_env_num("ADV_LR", 0.05)
PRM$lab_seeds  <- set_env_int("LAB_SEEDS", 1L)      # semillas para el scan label-aware por mes (barato)
# derivadas (solo "sacar meses", sin ventanas ni umbral absoluto)
PRM$dropK      <- as.integer(strsplit(set_env("DROPK", "1,2,3"), ",")[[1]])

GANA_B2 <- 1072500; GANA_NO <- -27500
PRM$fijos <- list(objective = "binary", metric = "auc", boosting = "gbdt",
  boost_from_average = TRUE, feature_pre_filter = FALSE, force_row_wise = TRUE,
  deterministic = TRUE, num_threads = PRM$nthread, verbosity = -100L,
  max_bin = 31L, min_data_in_leaf = 0L,
  feature_fraction = 0.50, feature_fraction_bynode = 0.20, learning_rate = 0.005)
HIP <- list(num_leaves = set_env_int("NUM_LEAVES", 256L),
            min_sum_hessian_in_leaf = set_env_num("HESS", 0.04692781),
            num_iterations = set_env_int("NUM_ITER", 1500L))

cat(sprintf("== comp02 ADVERSARIAL == nthread=%d | nseeds=%d | corte_fijo=%d ==\n", PRM$nthread, PRM$nseeds, PRM$corte_fijo))
cat(sprintf("CONFIG FIJA: hojas %d | hess %.8f | arboles %d | adv(cap=%d,iter=%d,leaves=%d)\n",
            HIP$num_leaves, HIP$min_sum_hessian_in_leaf, HIP$num_iterations, PRM$adv_cap, PRM$adv_iter, PRM$adv_leaves))
dir.create(PRM$salida, showWarnings = FALSE, recursive = TRUE)

primos_en_rango <- function(a, b){ x <- rep(TRUE, b); x[1] <- FALSE
  for (i in 2:floor(sqrt(b))) if (x[i]) x[seq(i*i, b, by = i)] <- FALSE
  p <- which(x); p[p >= a] }
set.seed(PRM$primigenia)
SEMILLAS_POOL <- sample(primos_en_rango(100000L, 1000000L), 50L)
if (PRM$nseeds > 50L || PRM$lab_seeds > 50L) stop("NSEEDS y LAB_SEEDS deben ser <= 50")
SEMILLAS     <- SEMILLAS_POOL[seq_len(PRM$nseeds)]
SEMILLAS_LAB <- SEMILLAS_POOL[seq_len(PRM$lab_seeds)]
cat("semillas:", paste(SEMILLAS, collapse = " "), "| lab:", paste(SEMILLAS_LAB, collapse = " "), "\n")

yyyymm_a_idx <- function(m) as.integer(m %/% 100L) * 12L + (m %% 100L)
mes_menos    <- function(m, k){ i <- yyyymm_a_idx(m) - k; y <- (i - 1L) %/% 12L; mm <- i - 12L*y; y*100L + mm }

gan_max_envios <- function(prob, clase){ o <- order(-prob)
  g <- cumsum(ifelse(clase[o] == "BAJA+2", GANA_B2, GANA_NO)); k <- which.max(g); list(gan = g[k] / 1e6, envios = k) }
gan_a_corte <- function(prob, clase, k){ o <- order(-prob); k <- min(k, length(o))
  sum(ifelse(clase[o][seq_len(k)] == "BAJA+2", GANA_B2, GANA_NO)) / 1e6 }
auc_mw <- function(p, y){ rr <- frank(p, ties.method = "average"); n1 <- sum(y == 1L); n0 <- length(y) - n1
  (sum(rr[y == 1L]) - n1*(n1+1)/2) / (n1*n0) }

# =====================================================================================
#  1) PIPELINE BASELINE (identico al comun: clase_ternaria, DQ, FE 762)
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
campos     <- setdiff(names(ds), c("clase_ternaria", "clase01"))                 # features del modelo (incluye nro_cliente, foto_mes)
campos_adv <- vars_dq                                                            # adversarial: SOLO variables base (sin lags/deltas/id/mes) -> evita el artefacto de NA en meses viejos
cat("features modelo:", length(campos), "| features adversarial (base):", length(campos_adv), "\n")

# =====================================================================================
#  2) ADVERSARIAL: AUC de "mes M vs mes de test T" (solo X)
# =====================================================================================
adv_auc <- function(M, Tm){
  rM <- which(ds$foto_mes == M); rT <- which(ds$foto_mes == Tm)
  cap <- min(length(rM), length(rT), PRM$adv_cap)
  set.seed(PRM$primigenia)
  rM <- rM[sample.int(length(rM), cap)]; rT <- rT[sample.int(length(rT), cap)]   # sin el gotcha de sample(escalar)
  idx <- c(rM, rT); y <- c(rep(0L, cap), rep(1L, cap))
  set.seed(PRM$primigenia); tr <- runif(length(idx)) <= 0.70
  dtr <- lgb.Dataset(as.matrix(ds[idx[tr], ..campos_adv]), label = y[tr], free_raw_data = FALSE,
    params = list(max_bin = 63L, min_data_in_leaf = 20L, feature_pre_filter = FALSE, verbosity = -100L))
  pr <- list(objective = "binary", metric = "auc", boosting = "gbdt", verbosity = -100L,
             num_threads = PRM$nthread, num_leaves = PRM$adv_leaves, learning_rate = PRM$adv_lr,
             feature_fraction = 0.5, bagging_fraction = 0.7, bagging_freq = 1L, seed = SEMILLAS[1])
  m <- lgb.train(params = pr, data = dtr, nrounds = PRM$adv_iter, verbose = -1L)
  a <- auc_mw(predict(m, as.matrix(ds[idx[!tr], ..campos_adv])), y[!tr])
  rm(m, dtr); invisible(gc(verbose = FALSE)); max(a, 1 - a)   # orientacion garantizada >= 0.5
}

# =====================================================================================
#  3) ENTRENA baseline sobre un conjunto de meses y predice el fold T
# =====================================================================================
sel_undersample <- function(filas, seed){ set.seed(seed)
  es_pos <- ds$clase_ternaria[filas] %in% c("BAJA+1", "BAJA+2"); filas[es_pos | runif(length(filas)) <= PRM$us] }
entrena_predice <- function(meses_train, Tm, semillas = SEMILLAS){
  r_tr <- sel_undersample(which(ds$foto_mes %in% meses_train & !is.na(ds$clase_ternaria)), PRM$primigenia)
  r_te <- which(ds$foto_mes == Tm)
  dtr <- lgb.Dataset(as.matrix(ds[r_tr, ..campos]), label = ds$clase01[r_tr], free_raw_data = FALSE,
    params = list(max_bin = PRM$fijos$max_bin, min_data_in_leaf = 0L, feature_pre_filter = FALSE, verbosity = -100L))
  mat_te <- as.matrix(ds[r_te, ..campos]); cl_te <- ds$clase_ternaria[r_te]
  P <- matrix(0, length(r_te), length(semillas))
  for (j in seq_along(semillas)) {
    pr <- c(PRM$fijos, list(num_leaves = HIP$num_leaves, min_sum_hessian_in_leaf = HIP$min_sum_hessian_in_leaf, seed = semillas[j]))
    m <- lgb.train(params = pr, data = dtr, nrounds = HIP$num_iterations, verbose = -1L)
    P[, j] <- predict(m, mat_te); rm(m); invisible(gc(verbose = FALSE))
  }
  prob <- rowMeans(P); g <- gan_max_envios(prob, cl_te)
  list(auc = auc_mw(prob, as.integer(cl_te == "BAJA+2")), gan = g$gan, envios = g$envios,
       gan_fijo = gan_a_corte(prob, cl_te, PRM$corte_fijo), n_train = length(r_tr), n_b2 = sum(cl_te == "BAJA+2"))
}

# generico: score por mes.  worse_is_high=TRUE -> peor = score alto (adversarial: mas distinto).
#                            worse_is_high=FALSE -> peor = score bajo (label-aware: peor transferencia).
derivar <- function(meses_cand, score, prefix, worse_is_high){
  ok <- is.finite(score); meses_cand <- meses_cand[ok]; score <- score[ok]      # descarto meses sin score (fallaron)
  if (length(meses_cand) < 3L) return(list())
  s <- if (worse_is_high) score else -score                        # s alto = "peor", siempre
  o_peor  <- meses_cand[order(-s)]                                  # peores primero
  o_mejor <- meses_cand[order(s)]                                   # mejores primero
  est <- list()
  for (k in PRM$dropK) if (k < length(meses_cand)) est[[paste0(prefix,"drop",k)]] <- sort(setdiff(meses_cand, head(o_peor, k)))
  # desde_salto: SOLO si hay un acantilado real (un salto outlier), no una pendiente suave
  mm <- sort(meses_cand); sv <- s[match(mm, meses_cand)]
  jumps <- if (length(sv) > 1L) abs(diff(sv)) else 0
  hay_cliff <- length(jumps) > 0L && max(jumps) > 3 * (median(jumps) + 1e-12)
  if (hay_cliff) {
    thr <- min(sv) + 0.5 * (max(sv) - min(sv))
    keep <- rep(TRUE, length(mm))
    for (i in length(mm):1) { if (sv[i] >= thr) { keep[seq_len(i)] <- FALSE; break } }
    if (sum(keep) >= 2L && sum(keep) < length(mm)) est[[paste0(prefix,"desde_salto")]] <- mm[keep]
  }
  for (k in PRM$dropK[PRM$dropK <= 2]) if (k < length(meses_cand)) est[[paste0(prefix,"drop_bottom",k)]] <- sort(setdiff(meses_cand, head(o_mejor, k)))
  est
}

# =====================================================================================
#  4) WALK-FORWARD: por fold calcula adv, deriva estrategias, entrena y compara vs expansiva
# =====================================================================================
FOLDS <- rbind(data.table(T = PRM$folds, h = 2L, tipo = "gap1"),
               data.table(T = PRM$folds_gap0[!is.na(PRM$folds_gap0)], h = 1L, tipo = "gap0"))
adv_rows <- list(); res_rows <- list()
for (i in seq_len(nrow(FOLDS))) {
  Tm <- FOLDS$T[i]; h <- FOLDS$h[i]; tipo <- FOLDS$tipo[i]
  meses_cand <- sort(meses_disp[meses_disp <= mes_menos(Tm, h)])
  cat(sprintf("\n########## FOLD test=%d (%s) | %d meses candidatos ##########\n", Tm, tipo, length(meses_cand)))
  # (A) adversarial: distancia de poblacion P(X) de cada mes al test
  adv <- sapply(meses_cand, function(M){
    a <- tryCatch(adv_auc(M, Tm), error = function(e){ cat("   ADV FALLO mes", M, ":", conditionMessage(e), "\n"); NA_real_ })
    cat(sprintf("   adv %d vs %d -> AUC %.4f\n", M, Tm, a)); a })
  piso <- adv[length(meses_cand)]   # mes mas reciente (T-h) = piso de distinguibilidad
  cat(sprintf("   piso adv (vs %d) = %.4f\n", meses_cand[length(meses_cand)], piso))
  # (B) label-aware: entreno SOLO con el mes M y mido su ganancia sobre el test (transferencia P(Y|X))
  lab <- sapply(meses_cand, function(M){
    r <- tryCatch(entrena_predice(c(M), Tm, SEMILLAS_LAB), error = function(e){ cat("   LAB FALLO mes", M, ":", conditionMessage(e), "\n"); NULL })
    if (is.null(r)) return(NA_real_)
    cat(sprintf("   lab %d -> test %d | gan_max %.1f M | AUC %.4f\n", M, Tm, r$gan, r$auc)); r$gan })
  for (j in seq_along(meses_cand))
    adv_rows[[length(adv_rows)+1L]] <- data.table(test = Tm, tipo = tipo, mes = meses_cand[j],
      adv_auc = round(adv[j], 4), adv_vs_piso = round(adv[j] - piso, 4), lab_gan_M = round(lab[j], 1))
  est <- c(list(expansiva = sort(meses_cand)),
           derivar(meses_cand, adv, "adv_", worse_is_high = TRUE),    # foraneo = AUC alta
           derivar(meses_cand, lab, "lab_", worse_is_high = FALSE))   # danino = transfiere poco
  cache <- list()
  for (nm in names(est)) {
    mtr <- est[[nm]]; clave <- paste(mtr, collapse = "-")
    if (is.null(cache[[clave]]))
      cache[[clave]] <- tryCatch(entrena_predice(mtr, Tm), error = function(e){ cat("   ENTRENA FALLO", nm, ":", conditionMessage(e), "\n"); NULL })
    r <- cache[[clave]]
    if (is.null(r)) next
    cat(sprintf("-- %-18s | %2d meses | AUC %.5f | gan_max %.1f M | gan@%d %.1f M\n",
                nm, length(mtr), r$auc, r$gan, PRM$corte_fijo, r$gan_fijo))
    res_rows[[length(res_rows)+1L]] <- data.table(test = Tm, tipo = tipo, estrategia = nm, meses_train = length(mtr),
      auc = round(r$auc,5), gan_max_M = round(r$gan,1), envios = r$envios, gan_fijo_M = round(r$gan_fijo,1))
  }
}

adv_tab <- rbindlist(adv_rows); res <- rbindlist(res_rows)
ref <- res[estrategia == "expansiva", .(test, tipo, gfijo_ref = gan_fijo_M, gmax_ref = gan_max_M)]
res <- merge(res, ref, by = c("test","tipo"), all.x = TRUE)
res[, `:=`(dif_fijo_M = round(gan_fijo_M - gfijo_ref,1), dif_max_M = round(gan_max_M - gmax_ref,1))][, c("gfijo_ref","gmax_ref") := NULL]
resumir <- function(x) x[, .(folds = .N, meses_medio = round(mean(meses_train)),
  gan_fijo_media_M = round(mean(gan_fijo_M),1), dif_fijo_vs_exp_M = round(mean(dif_fijo_M),1),
  gan_max_media_M = round(mean(gan_max_M),1), auc_media = round(mean(auc),5)), by = estrategia][order(-dif_fijo_vs_exp_M)]
r1 <- resumir(res[tipo == "gap1"]); r1s <- resumir(res[tipo == "gap1" & test != 202105L])
cat("\n=== ADVERSARIAL por mes (AUC distancia de poblacion al test) ===\n"); print(dcast(adv_tab, mes ~ paste0(tipo,"_",test), value.var = "adv_auc"))
cat("\n=== LABEL-AWARE por mes (ganancia de un modelo de 1 mes sobre el test, M) ===\n"); print(dcast(adv_tab, mes ~ paste0(tipo,"_",test), value.var = "lab_gan_M"))
cat("\n=== RESUMEN gap1 (dif vs expansiva) ===\n"); print(r1)
cat("\n=== RESUMEN gap1 sin 202105 ===\n"); print(r1s)
fwrite(adv_tab, file.path(PRM$salida, "adv_distancias.csv"))
fwrite(res,     file.path(PRM$salida, "adv_folds.csv"))
fwrite(r1,      file.path(PRM$salida, "adv_resumen_gap1.csv"))
fwrite(r1s,     file.path(PRM$salida, "adv_resumen_gap1_sin202105.csv"))
if (any(res$tipo == "gap0")) { r0 <- resumir(res[tipo == "gap0"]); cat("\n=== RESUMEN gap0 ===\n"); print(r0); fwrite(r0, file.path(PRM$salida, "adv_resumen_gap0.csv")) }
if (nzchar(PRM$bucket)) for (f in list.files(PRM$salida, pattern = "\\.csv$"))
  system(sprintf("gcloud storage cp %s %s/dmeyf_comp02/adversarial/%s >/dev/null 2>&1", file.path(PRM$salida, f), PRM$bucket, f))
cat("DONE_COMP02_ADVERSARIAL\n")
