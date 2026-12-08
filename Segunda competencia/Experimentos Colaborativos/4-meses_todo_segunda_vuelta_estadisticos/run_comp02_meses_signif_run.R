#!/usr/bin/env Rscript
# =====================================================================================
#  run_comp02_meses_signif_run.R  —  Comp02, angulo "MESES DE ENTRENAMIENTO".
#  RE-CORRIDA para tests estadisticos fehacientes (Wilcoxon / bootstrap).
#
#  Es run_comp02_meses_todo.R con el MISMO pipeline y baseline (clase_ternaria, DQ, FE 762,
#  undersampling 0.1, fijos, config), pero cambia SOLO lo que se guarda:
#    - ganancia POR SEMILLA  -> signif_semillas.csv   (para Wilcoxon signed-rank pareado)
#    - probabilidad POR CLIENTE del fold de test -> probs_<T>_<tipo>.csv (para bootstrap pareado)
#  No cambia ninguna decision de modelado; solo persiste lo que antes se descartaba.
#
#  Por defecto corre TODAS las estrategias (24), config liviana (256/1500). Override con
#  ESTRATEGIAS=... o GRUPOS=...  (expansiva se agrega siempre, es la referencia).
#
#  Uso (todas, config liviana):
#     NTHREAD=8 DMEYF_CRUDO=~/competencia_02_crudo.csv NSEEDS=8 \
#     nohup Rscript run_comp02_meses_signif_run.R > comp02_meses_signif.log 2>&1 & disown
#  Despues: run_comp02_meses_signif_test.R  (corre Wilcoxon + bootstrap sobre estos CSV).
#  Tiempo (las 24, liviana): ~86 entrenamientos distintos x NSEEDS. NSEEDS=8 ~ 37-42h.
#  OJO MEMORIA ~28GB. NSEEDS>=8 para que el Wilcoxon tenga sentido (con 5 el min p es 0.0625).
# =====================================================================================
suppressMessages({ library(data.table); library(lightgbm) })
options(scipen = 999, width = 250)
set_env     <- function(name, def){ v <- Sys.getenv(name); if (nzchar(v)) v else def }
set_env_int <- function(name, def){ v <- Sys.getenv(name); if (nzchar(v)) as.integer(v) else as.integer(def) }
set_env_num <- function(name, def){ v <- Sys.getenv(name); if (nzchar(v)) as.numeric(v) else as.numeric(def) }

PRM <- list()
PRM$primigenia <- 100193L
PRM$crudo      <- set_env("DMEYF_CRUDO", "competencia_02_crudo.csv")
PRM$salida     <- set_env("DMEYF_EXP",   "exp_comp02_meses_signif")
PRM$bucket     <- set_env("GCS_BUCKET",  "gs://agustin_lovrich_buckito2026")
PRM$nthread    <- set_env_int("NTHREAD", parallel::detectCores())
PRM$nseeds     <- set_env_int("NSEEDS", 8L)   # >=8 para que el Wilcoxon pueda dar p<0.05 (con 5 el minimo posible es 0.0625)
PRM$us         <- set_env_num("US", 0.1)
PRM$folds      <- as.integer(strsplit(set_env("FOLDS", "202106,202105,202104"), ",")[[1]])
PRM$folds_gap0 <- suppressWarnings(as.integer(strsplit(set_env("FOLDS_GAP0", "202106"), ",")[[1]]))
PRM$dq_excluir <- c("numero_de_cliente", "foto_mes", "clase_ternaria")
PRM$corte_fijo <- set_env_int("CORTE_FIJO", 10000L)

GRUPOS <- list(
  ventanas   = c("expansiva", "v6", "v12", "v18", "v24"),
  desde      = c("desde_202003", "desde_201906", "desde_202010", "desde_202101"),
  aspo       = c("sincovid", "sin2020", "drop_etiqueta_aspo"),
  roturas    = c("drop_202006", "drop_202006_lags"),
  campana    = c("drop_202103", "drop_202105", "drop_202103_202105", "sin_etiquetas_atipicas"),
  zombis     = c("drop_meses_zombi", "sin_meses_fantasma"),
  combinadas = c("desde_202003_limpio", "desde_202003_estricto"),
  controles  = c("estacional", "mismo_trim"))
# por defecto: TODAS las estrategias (igual que meses_todo). Override con ESTRATEGIAS=... o GRUPOS=...
grupos_sel <- strsplit(set_env("GRUPOS", paste(names(GRUPOS), collapse = ",")), ",")[[1]]
PRM$estrategias <- if (nzchar(Sys.getenv("ESTRATEGIAS"))) strsplit(Sys.getenv("ESTRATEGIAS"), ",")[[1]] else
                   unlist(GRUPOS[grupos_sel])
PRM$estrategias <- unique(c("expansiva", PRM$estrategias))   # expansiva siempre (referencia)

M <- list(
  covid        = c(202003L, 202004L, 202005L, 202006L),
  etq_aspo     = c(202001L, 202002L),
  rot_lags     = c(202006L, 202007L, 202008L),
  etq_atipicas = c(202001L, 202002L, 202005L, 202006L, 202103L, 202105L),
  zombi        = c(202011L, 202012L, 202101L, 202102L),
  fantasma     = c(202006L, 202011L, 202012L))

GANA_B2 <- 1072500; GANA_NO <- -27500
PRM$fijos <- list(objective = "binary", metric = "auc", boosting = "gbdt",
  boost_from_average = TRUE, feature_pre_filter = FALSE, force_row_wise = TRUE,
  deterministic = TRUE, num_threads = PRM$nthread, verbosity = -100L,
  max_bin = 31L, min_data_in_leaf = 0L,
  feature_fraction = 0.50, feature_fraction_bynode = 0.20, learning_rate = 0.005)
HIP <- list(num_leaves = set_env_int("NUM_LEAVES", 256L),
            min_sum_hessian_in_leaf = set_env_num("HESS", 0.04692781),
            num_iterations = set_env_int("NUM_ITER", 1500L))

cat(sprintf("== comp02 MESES SIGNIF RUN == %d estrategias | nthread=%d | nseeds=%d | corte_fijo=%d ==\n",
            length(PRM$estrategias), PRM$nthread, PRM$nseeds, PRM$corte_fijo))
cat("estrategias:", paste(PRM$estrategias, collapse = " "), "\n")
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
trim_de      <- function(m) ((m %% 100L) - 1L) %/% 3L

meses_de_estrategia <- function(e, T, meses_disp, h){
  base <- sort(meses_disp[meses_disp <= mes_menos(T, h)])
  d03  <- base[base >= 202003L]
  switch(e,
    expansiva              = base,
    v6 = tail(base, 6L), v12 = tail(base, 12L), v18 = tail(base, 18L), v24 = tail(base, 24L),
    desde_202003           = d03,
    desde_201906           = base[base >= 201906L],
    desde_202010           = base[base >= 202010L],
    desde_202101           = base[base >= 202101L],
    sincovid               = setdiff(base, M$covid),
    sin2020                = base[base %/% 100L != 2020L],
    drop_etiqueta_aspo     = setdiff(base, M$etq_aspo),
    drop_202006            = setdiff(base, 202006L),
    drop_202006_lags       = setdiff(base, M$rot_lags),
    drop_202103            = setdiff(base, 202103L),
    drop_202105            = setdiff(base, 202105L),
    drop_202103_202105     = setdiff(base, c(202103L, 202105L)),
    sin_etiquetas_atipicas = setdiff(base, M$etq_atipicas),
    drop_meses_zombi       = setdiff(base, M$zombi),
    sin_meses_fantasma     = setdiff(base, M$fantasma),
    desde_202003_limpio    = setdiff(d03, M$etq_atipicas),
    desde_202003_estricto  = setdiff(d03, c(M$etq_atipicas, M$zombi, M$rot_lags)),
    estacional             = base[base %% 100L == (T %% 100L)],
    mismo_trim             = base[trim_de(base) == trim_de(T)],
    stop("estrategia desconocida: ", e))
}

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
#  2) WALK-FORWARD guardando ganancia POR SEMILLA y probabilidad POR CLIENTE
# =====================================================================================
sel_undersample <- function(filas, seed){ set.seed(seed)
  es_pos <- ds$clase_ternaria[filas] %in% c("BAJA+1", "BAJA+2"); filas[es_pos | runif(length(filas)) <= PRM$us] }
entrena_predice <- function(meses_train, T){
  r_tr <- sel_undersample(which(ds$foto_mes %in% meses_train & !is.na(ds$clase_ternaria)), PRM$primigenia)
  r_te <- which(ds$foto_mes == T)
  dtr <- lgb.Dataset(as.matrix(ds[r_tr, ..campos]), label = ds$clase01[r_tr], free_raw_data = FALSE,
    params = list(max_bin = PRM$fijos$max_bin, min_data_in_leaf = 0L, feature_pre_filter = FALSE, verbosity = -100L))
  mat_te <- as.matrix(ds[r_te, ..campos]); cl_te <- ds$clase_ternaria[r_te]
  P <- matrix(0, length(r_te), length(SEMILLAS))
  gs_max <- gs_fijo <- numeric(length(SEMILLAS))
  for (j in seq_along(SEMILLAS)) {
    pr <- c(PRM$fijos, list(num_leaves = HIP$num_leaves, min_sum_hessian_in_leaf = HIP$min_sum_hessian_in_leaf, seed = SEMILLAS[j]))
    m <- lgb.train(params = pr, data = dtr, nrounds = HIP$num_iterations, verbose = -1L)
    P[, j] <- predict(m, mat_te); rm(m); invisible(gc(verbose = FALSE))
    gs_max[j]  <- gan_max_envios(P[, j], cl_te)$gan
    gs_fijo[j] <- gan_a_corte(P[, j], cl_te, PRM$corte_fijo)
  }
  prob <- rowMeans(P); g <- gan_max_envios(prob, cl_te)
  list(auc = auc_mw(prob, as.integer(cl_te == "BAJA+2")), gan = g$gan, envios = g$envios,
       gan_fijo = gan_a_corte(prob, cl_te, PRM$corte_fijo),
       gs_max = gs_max, gs_fijo = gs_fijo,                        # <-- ganancia por semilla (Wilcoxon)
       prob = prob, cli = ds$numero_de_cliente[r_te], clase = cl_te,  # <-- prob por cliente (bootstrap)
       n_train = length(r_tr), n_pos = sum(ds$clase01[r_tr]), n_b2 = sum(cl_te == "BAJA+2"))
}

FOLDS <- rbind(data.table(T = PRM$folds, h = 2L, tipo = "gap1"),
               data.table(T = PRM$folds_gap0[!is.na(PRM$folds_gap0)], h = 1L, tipo = "gap0"))
grupo_de <- function(e){ g <- names(GRUPOS)[sapply(GRUPOS, function(x) e %in% x)]; if (length(g)) g[1] else "otro" }

cache <- list(); semillas_rows <- list(); prob_por_fold <- list(); meta_por_fold <- list()
for (est in PRM$estrategias) {
  cat(sprintf("\n########## ESTRATEGIA: %s (%s) ##########\n", est, grupo_de(est)))
  for (i in seq_len(nrow(FOLDS))) {
    T <- FOLDS$T[i]; h <- FOLDS$h[i]; tipo <- FOLDS$tipo[i]
    mtr <- meses_de_estrategia(est, T, meses_disp, h)
    if (length(mtr) == 0L) { cat(sprintf("-- %s | fold %d %s | SIN MESES\n", est, T, tipo)); next }
    clave <- paste(T, tipo, paste(mtr, collapse = "-"))
    cat(sprintf("-- %s | fold test=%d (%s) | %d meses --\n", est, T, tipo, length(mtr)))
    t0 <- Sys.time()
    if (is.null(cache[[clave]])) cache[[clave]] <- entrena_predice(mtr, T) else cat("   (mismos meses: reuso)\n")
    r <- cache[[clave]]
    cat(sprintf("   train %d (%d pos) | B2 %d -> AUC %.5f | gan_max %.1f M | gan@%d %.1f M | %.1f min\n",
                r$n_train, r$n_pos, r$n_b2, r$auc, r$gan, PRM$corte_fijo, r$gan_fijo,
                as.numeric(difftime(Sys.time(), t0, units = "mins"))))
    fk <- paste(T, tipo, sep = "_")
    # ganancia por semilla (long)
    semillas_rows[[length(semillas_rows) + 1L]] <- data.table(
      test = T, tipo = tipo, grupo = grupo_de(est), estrategia = est,
      seed_idx = seq_along(SEMILLAS), seed = SEMILLAS, gan_max_M = r$gs_max, gan_fijo_M = r$gs_fijo)
    # probabilidad por cliente (una columna por estrategia, por fold)
    prob_por_fold[[fk]][[est]] <- r$prob
    if (is.null(meta_por_fold[[fk]])) meta_por_fold[[fk]] <- data.table(numero_de_cliente = r$cli, clase_ternaria = r$clase)
  }
}

# ---- guardar ganancia por semilla --------------------------------------------------
sem <- rbindlist(semillas_rows)
fwrite(sem, file.path(PRM$salida, "signif_semillas.csv"))
cat("\nguardado signif_semillas.csv:", nrow(sem), "filas\n")

# ---- guardar probabilidad por cliente (un archivo por fold) ------------------------
for (fk in names(prob_por_fold)) {
  dtp <- copy(meta_por_fold[[fk]])
  for (est in names(prob_por_fold[[fk]])) dtp[, (paste0("prob_", est)) := prob_por_fold[[fk]][[est]]]
  fwrite(dtp, file.path(PRM$salida, sprintf("probs_%s.csv", fk)))
  cat("guardado probs_", fk, ".csv: ", nrow(dtp), " clientes x ", length(prob_por_fold[[fk]]), " estrategias\n", sep = "")
}

# ---- metadatos de la corrida -------------------------------------------------------
fwrite(data.table(
  primigenia = PRM$primigenia, nseeds = PRM$nseeds, corte_fijo = PRM$corte_fijo,
  num_leaves = HIP$num_leaves, num_iterations = HIP$num_iterations, hess = HIP$min_sum_hessian_in_leaf,
  estrategias = paste(PRM$estrategias, collapse = " "), semillas = paste(SEMILLAS, collapse = " ")),
  file.path(PRM$salida, "signif_meta.csv"))

if (nzchar(PRM$bucket)) for (f in list.files(PRM$salida, pattern = "\\.csv$"))
  system(sprintf("gcloud storage cp %s %s/dmeyf_comp02/meses_signif/%s >/dev/null 2>&1", file.path(PRM$salida, f), PRM$bucket, f))
cat("DONE_COMP02_MESES_SIGNIF_RUN\n")
