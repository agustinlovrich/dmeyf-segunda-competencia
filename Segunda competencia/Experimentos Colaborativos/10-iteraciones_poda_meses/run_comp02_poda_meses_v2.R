#!/usr/bin/env Rscript
# =====================================================================================
#  run_comp02_poda_meses_v2.R (= poda_meses + tolera correr sin folds, solo futuro)  --  Comp02, angulo "MESES DE ENTRENAMIENTO" (iteraciones de poda).
#  UNA iteracion = UNA estrategia (toda la historia menos los meses de DROP) comparada contra
#  el modelo VIGENTE (DROP_VIGENTE) en walk-forward, con el MISMO pipeline/baseline que
#  run_comp02_meses_todo.R / run_comp02_curva_dano.R:
#    clase01 = BAJA+1 + BAJA+2 | DQ | FE 762 | undersampling 0.1 fijo | fijos LightGBM |
#    config liviana 256/1500 (screening) o config BO (NUM_LEAVES/NUM_ITER/HESS) | semillerio
#    de primos desde la primigenia 100193 | folds gap1 202106/202105/202104 + gap0 202106.
#  La UNICA perilla es que meses entran al train.
#
#  Diferencia operativa con los scripts previos (la VM de 28 GB ya no esta; aca hay 7 GB):
#    el bloque "lectura + clase_ternaria + DQ + FE" esta MATERIALIZADO por
#    run_comp02_materializar_fe.py (DuckDB, fuera de memoria). Este script lee el pool
#    undersampleado como lgb.Dataset desde archivo (binned, ~0.4 GB) y lo recorta por meses con
#    lgb.slice.Dataset; el test se predice por bloques de filas. Nada del baseline cambia.
#
#  Metricas (test = mes T completo, clase positiva BAJA+2):
#    auc | gan_max + envios (argmax) | gan_fijo (corte 10.000) | gan_vent (media 9.000-14.000)
#    gan_meseta + envios_meseta: maximo de la curva de ganancia suavizada (media movil centrada
#    de 2.001 envios, criterio de la catedra) -> es la "ganancia_meseta" de resultados.csv.
#  Cache: las predicciones de cada (fold, conjunto de meses) se guardan en CACHE_DIR y se reusan
#  entre iteraciones (expansiva se entrena una sola vez; drop_202105 en gap1 = expansiva).
#
#  Uso:  ITER=001 ESTRATEGIA=drop_202105 DROP=202105 DROP_VIGENTE="" NSEEDS=5 \
#        Rscript run_comp02_poda_meses.R > resultados/iter001.log 2>&1
#        FUTURE=1 ademas entrena en toda la historia etiquetada (<=202106) menos DROP y predice 202108.
# =====================================================================================
suppressMessages({ library(data.table); library(lightgbm) })
options(scipen = 999, width = 250)
set_env     <- function(name, def){ v <- Sys.getenv(name); if (nzchar(v)) v else def }
set_env_int <- function(name, def){ v <- Sys.getenv(name); if (nzchar(v)) as.integer(v) else as.integer(def) }
set_env_num <- function(name, def){ v <- Sys.getenv(name); if (nzchar(v)) as.numeric(v) else as.numeric(def) }
meses_env   <- function(name){ v <- Sys.getenv(name); if (nzchar(v)) sort(as.integer(strsplit(v, ",")[[1]])) else integer(0) }

PRM <- list()
PRM$primigenia <- 100193L
PRM$data       <- set_env("DMEYF_FE", "C:/Users/agust/Downloads/comp02_fe762")
PRM$iter       <- set_env("ITER", "000")
PRM$estrategia <- set_env("ESTRATEGIA", "expansiva")
PRM$drop       <- meses_env("DROP")             # meses que saca la estrategia de esta iteracion
PRM$drop_vig   <- meses_env("DROP_VIGENTE")     # meses que saca el modelo vigente (referencia)
PRM$salida     <- set_env("DMEYF_EXP", file.path("resultados", paste0("iter", PRM$iter)))
PRM$cache      <- set_env("CACHE_DIR", "resultados/cache")
PRM$nthread    <- set_env_int("NTHREAD", 16L)
PRM$nseeds     <- set_env_int("NSEEDS", 5L)
PRM$folds      <- suppressWarnings(as.integer(strsplit(set_env("FOLDS", "202106,202105,202104"), ",")[[1]]))
PRM$folds_gap0 <- suppressWarnings(as.integer(strsplit(set_env("FOLDS_GAP0", "202106"), ",")[[1]]))
PRM$future     <- set_env_int("FUTURE", 1L)     # 1 = tambien predice 202108 (train <= 202106 menos DROP)
PRM$mes_futuro <- 202108L
PRM$corte_fijo <- set_env_int("CORTE_FIJO", 10000L)
PRM$envios_min <- 9000L; PRM$envios_max <- 14000L
PRM$meseta_n   <- 2001L
PRM$chunk      <- set_env_int("CHUNK", 40000L)

GANA_B2 <- 1072500; GANA_NO <- -27500
PRM$fijos <- list(objective = "binary", metric = "auc", boosting = "gbdt",
  boost_from_average = TRUE, feature_pre_filter = FALSE, force_row_wise = TRUE,
  deterministic = TRUE, num_threads = PRM$nthread, verbosity = -100L,
  max_bin = 31L, min_data_in_leaf = 0L,
  feature_fraction = 0.50, feature_fraction_bynode = 0.20, learning_rate = set_env_num("LR", 0.005))   # LR solo se pisa en la confirmacion pedida
HIP <- list(num_leaves = set_env_int("NUM_LEAVES", 256L),
            min_sum_hessian_in_leaf = set_env_num("HESS", 0.04692781),
            num_iterations = set_env_int("NUM_ITER", 1500L))
PRM$config_tag <- sprintf("h%d_i%d%s", HIP$num_leaves, HIP$num_iterations, if (PRM$fijos$learning_rate == 0.005) "" else paste0("_lr", PRM$fijos$learning_rate))

cat(sprintf("== comp02 PODA MESES | iter %s | estrategia %s | drop {%s} | vigente drop {%s} | nseeds %d | nthread %d ==\n",
            PRM$iter, PRM$estrategia, paste(PRM$drop, collapse = " "), paste(PRM$drop_vig, collapse = " "), PRM$nseeds, PRM$nthread))
cat(sprintf("CONFIG: hojas %d | hess %.8f | arboles %d\n", HIP$num_leaves, HIP$min_sum_hessian_in_leaf, HIP$num_iterations))
cat("R:", R.version.string, "| lightgbm", as.character(packageVersion("lightgbm")), "| inicio", format(Sys.time()), "\n")
dir.create(PRM$salida, showWarnings = FALSE, recursive = TRUE); dir.create(PRM$cache, showWarnings = FALSE, recursive = TRUE)

primos_en_rango <- function(a, b){ x <- rep(TRUE, b); x[1] <- FALSE
  for (i in 2:floor(sqrt(b))) if (x[i]) x[seq(i*i, b, by = i)] <- FALSE
  p <- which(x); p[p >= a] }
set.seed(PRM$primigenia)
SEMILLAS <- sample(primos_en_rango(100000L, 1000000L), 50L)[seq_len(PRM$nseeds)]
cat("semillas:", paste(SEMILLAS, collapse = " "), "\n")

yyyymm_a_idx <- function(m) as.integer(m %/% 100L) * 12L + (m %% 100L)
mes_menos    <- function(m, k){ i <- yyyymm_a_idx(m) - k; y <- (i - 1L) %/% 12L; mm <- i - 12L*y; y*100L + mm }
curva_gan <- function(prob, clase){ o <- order(-prob); cumsum(ifelse(clase[o] == "BAJA+2", GANA_B2, GANA_NO)) / 1e6 }
gan_max_envios <- function(g){ k <- which.max(g); list(gan = g[k], envios = k) }
gan_a_corte    <- function(g, k) g[min(k, length(g))]
gan_ventana    <- function(g) mean(g[PRM$envios_min:min(PRM$envios_max, length(g))])
gan_meseta     <- function(g){ s <- frollmean(g, n = PRM$meseta_n, align = "center", na.rm = TRUE, hasNA = TRUE)
  k <- which.max(s); list(gan = s[k], envios = k) }
auc_mw <- function(p, y){ rr <- frank(p, ties.method = "average"); n1 <- sum(y == 1L); n0 <- length(y) - n1
  (sum(rr[y == 1L]) - n1*(n1+1)/2) / (n1*n0) }

# =====================================================================================
#  1) POOL materializado (762 features + clase01) -> lgb.Dataset binned desde archivo
# =====================================================================================
campos <- readLines(file.path(PRM$data, "campos.txt"))
stopifnot(length(campos) == 762L)
meta <- fread(file.path(PRM$data, "pool_train_meta.csv"))
cat("pool:", nrow(meta), "filas |", sum(meta$clase_ternaria != "CONTINUA"), "BAJA | meses", min(meta$foto_mes), "..", max(meta$foto_mes), "\n")
meses_disp <- sort(unique(meta$foto_mes))
pars_ds <- list(max_bin = PRM$fijos$max_bin, min_data_in_leaf = 0L, feature_pre_filter = FALSE, verbosity = -100L)
f_bin <- file.path(PRM$data, "pool_train.bin")
t0 <- Sys.time()
if (!file.exists(f_bin)) {
  dpool <- lgb.Dataset(file.path(PRM$data, "pool_train.csv"),
                       params = c(pars_ds, list(header = TRUE, label_column = "name:clase01")))
  lgb.Dataset.construct(dpool); lgb.Dataset.save(dpool, f_bin)
  cat("pool binned desde CSV y guardado en", f_bin, "\n")
} else {
  dpool <- lgb.Dataset(f_bin, params = pars_ds); lgb.Dataset.construct(dpool)
}
stopifnot(all(dim(dpool) == c(nrow(meta), 762L)))
stopifnot(identical(colnames(dpool), campos))
lab <- get_field(dpool, "label"); stopifnot(all(lab == as.integer(meta$clase_ternaria != "CONTINUA")))
cat(sprintf("lgb.Dataset listo: %d x %d en %.1f min\n", dim(dpool)[1], dim(dpool)[2], as.numeric(difftime(Sys.time(), t0, units = "mins"))))

# =====================================================================================
#  2) entrenar (semillerio) y predecir el mes T por bloques de filas
# =====================================================================================
predecir_mes <- function(modelos, T){
  f <- file.path(PRM$data, sprintf("test_%d.csv", T))
  n <- nrow(fread(file.path(PRM$data, sprintf("test_%d_meta.csv", T)), select = 1L))
  P <- matrix(0, n, length(modelos)); ini <- 1L
  while (ini <= n) {
    nr <- min(PRM$chunk, n - ini + 1L)
    m <- as.matrix(fread(f, skip = ini, nrows = nr, header = FALSE, col.names = campos))
    stopifnot(ncol(m) == 762L)
    for (j in seq_along(modelos)) P[ini:(ini + nr - 1L), j] <- predict(modelos[[j]], m)
    rm(m); invisible(gc(verbose = FALSE)); ini <- ini + nr
  }
  P
}
entrena <- function(meses_train, tag){
  idx <- which(meta$foto_mes %in% meses_train)
  dtr <- lgb.slice.Dataset(dpool, idx)
  modelos <- vector("list", length(SEMILLAS))
  for (j in seq_along(SEMILLAS)) {
    t1 <- Sys.time()
    pr <- c(PRM$fijos, list(num_leaves = HIP$num_leaves, min_sum_hessian_in_leaf = HIP$min_sum_hessian_in_leaf, seed = SEMILLAS[j]))
    modelos[[j]] <- lgb.train(params = pr, data = dtr, nrounds = HIP$num_iterations, verbose = -1L)
    cat(sprintf("   [%s] semilla %d/%d (%d) | %.1f min\n", tag, j, length(SEMILLAS), SEMILLAS[j], as.numeric(difftime(Sys.time(), t1, units = "mins"))))
  }
  list(modelos = modelos, n_train = length(idx), n_pos = sum(meta$clase_ternaria[idx] != "CONTINUA"))
}
# clave = mes a predecir + conjunto de meses de train (hasta el ultimo mes y los que faltan en el medio):
# dos folds con el MISMO conjunto de meses (p.ej. gap1 202106 = train <= 202104; gap0 202106 sin 202105) comparten el fit.
clave_de <- function(meses_train, T, tipo){
  hasta <- max(meses_train); base <- meses_disp[meses_disp <= hasta]
  sac <- setdiff(base, meses_train)
  sprintf("%d_%s_hasta%d_sin_%s_n%d", T, PRM$config_tag, hasta, if (length(sac)) paste(sac, collapse = "-") else "ninguno", PRM$nseeds)
}
# devuelve las probabilidades por semilla del mes T (usa cache en disco)
probs_fold <- function(meses_train, T, tipo){
  clave <- clave_de(meses_train, T, tipo); f <- file.path(PRM$cache, paste0(clave, ".csv"))
  if (file.exists(f)) { cat("   (cache:", clave, ")\n"); return(fread(f)) }
  t0 <- Sys.time(); e <- entrena(meses_train, clave)
  P <- predecir_mes(e$modelos, T); rm(e); invisible(gc(verbose = FALSE))
  mt <- fread(file.path(PRM$data, sprintf("test_%d_meta.csv", T)))
  out <- data.table(numero_de_cliente = mt$numero_de_cliente, clase_ternaria = mt$clase_ternaria)
  for (j in seq_along(SEMILLAS)) out[[paste0("p_", SEMILLAS[j])]] <- P[, j]
  fwrite(out, f); cat(sprintf("   %s | train %d | %.1f min\n", clave, length(which(meta$foto_mes %in% meses_train)), as.numeric(difftime(Sys.time(), t0, units = "mins"))))
  out
}
evaluar <- function(out){
  cl <- out$clase_ternaria; pcols <- grep("^p_", names(out), value = TRUE)
  prob <- rowMeans(as.matrix(out[, ..pcols]))
  g <- curva_gan(prob, cl); gm <- gan_max_envios(g); gs <- gan_meseta(g)
  gsem <- sapply(pcols, function(p) gan_meseta(curva_gan(out[[p]], cl))$gan)
  list(prob = prob, auc = auc_mw(prob, as.integer(cl == "BAJA+2")), gan_max = gm$gan, envios = gm$envios,
       gan_meseta = gs$gan, envios_meseta = gs$envios, gan_fijo = gan_a_corte(g, PRM$corte_fijo), gan_vent = gan_ventana(g),
       sd_sem_meseta = sd(gsem), gan_sem_meseta = gsem, n_b2 = sum(cl == "BAJA+2"))
}

# =====================================================================================
#  3) WALK-FORWARD: vigente vs estrategia de la iteracion, fold por fold
# =====================================================================================
FOLDS <- rbind(data.table(T = PRM$folds[!is.na(PRM$folds)], h = 2L, tipo = "gap1"),
               data.table(T = PRM$folds_gap0[!is.na(PRM$folds_gap0)], h = 1L, tipo = "gap0"))
ESTR <- list(vigente = PRM$drop_vig); ESTR[[PRM$estrategia]] <- PRM$drop
if (nrow(FOLDS) == 0L) cat('
(sin folds de validacion: solo futuro)
')
res <- if (nrow(FOLDS) == 0L) NULL else rbindlist(lapply(names(ESTR), function(nm){
  cat(sprintf("\n########## %s (saca {%s}) ##########\n", nm, paste(ESTR[[nm]], collapse = " ")))
  rbindlist(lapply(seq_len(nrow(FOLDS)), function(i){
    T <- FOLDS$T[i]; tipo <- FOLDS$tipo[i]
    base <- meses_disp[meses_disp <= mes_menos(T, FOLDS$h[i])]
    mtr <- setdiff(base, ESTR[[nm]])
    cat(sprintf("-- %s | fold test=%d (%s) | %d meses | saca efectivamente {%s} --\n", nm, T, tipo, length(mtr),
                paste(setdiff(base, mtr), collapse = " ")))
    out <- probs_fold(mtr, T, tipo); ev <- evaluar(out)
    if (nm != "vigente") fwrite(data.table(numero_de_cliente = out$numero_de_cliente, probabilidad = round(ev$prob, 6)),
                                file.path(PRM$salida, sprintf("pred_%d_%s.csv", T, tipo)))
    cat(sprintf("   B2 %d -> AUC %.5f | gan_meseta %.1f M (k=%d) | gan_max %.1f M (k=%d) | gan@%d %.1f | gan_vent %.1f | sd_sem_meseta %.2f\n",
                ev$n_b2, ev$auc, ev$gan_meseta, ev$envios_meseta, ev$gan_max, ev$envios, PRM$corte_fijo, ev$gan_fijo, ev$gan_vent, ev$sd_sem_meseta))
    data.table(iter = PRM$iter, estrategia = nm, drop = paste(ESTR[[nm]], collapse = " "), test = T, tipo = tipo,
               meses_train = length(mtr), auc = round(ev$auc, 5),
               gan_meseta_M = round(ev$gan_meseta, 1), envios_meseta = ev$envios_meseta,
               gan_max_M = round(ev$gan_max, 1), envios = ev$envios, gan_fijo_M = round(ev$gan_fijo, 1), gan_vent_M = round(ev$gan_vent, 1),
               sd_semilla_meseta_M = round(ev$sd_sem_meseta, 2),
               gan_sem = paste(round(ev$gan_sem_meseta, 1), collapse = " "))
  }))
}))
if (!is.null(res)) {
ref <- res[estrategia == "vigente", .(test, tipo, ref_meseta = gan_meseta_M, ref_max = gan_max_M, ref_fijo = gan_fijo_M, ref_vent = gan_vent_M, ref_auc = auc, ref_sem = gan_sem)]
res <- merge(res, ref, by = c("test", "tipo"))
res[, `:=`(dif_meseta_M = round(gan_meseta_M - ref_meseta, 1), dif_max_M = round(gan_max_M - ref_max, 1),
           dif_fijo_M = round(gan_fijo_M - ref_fijo, 1), dif_vent_M = round(gan_vent_M - ref_vent, 1), dif_auc = round(auc - ref_auc, 5))]
# diferencia pareada semilla contra semilla (ganancia meseta) y su t
res[, c("dif_par_M", "t_par") := {
  a <- as.numeric(strsplit(gan_sem, " ")[[1]]); b <- as.numeric(strsplit(ref_sem, " ")[[1]]); d <- a - b
  list(round(mean(d), 2), if (length(d) > 1 && sd(d) > 0) round(mean(d) / (sd(d) / sqrt(length(d))), 2) else NA_real_) }, by = seq_len(nrow(res))]
res[, c("ref_sem", "gan_sem") := NULL]
setorder(res, estrategia, tipo, -test)
cat("\n=== RESULTADO POR FOLD (diferencias contra el vigente en el mismo fold, millones) ===\n")
print(res[, .(estrategia, test, tipo, meses_train, auc, gan_meseta_M, envios_meseta, gan_max_M, gan_fijo_M, dif_meseta_M, dif_max_M, dif_fijo_M, dif_par_M, t_par, sd_semilla_meseta_M)])
fwrite(res, file.path(PRM$salida, "poda_folds.csv"))
resumen <- res[estrategia != "vigente", .(folds = .N, folds_gana = sum(dif_meseta_M > 0),
  dif_meseta_media_M = round(mean(dif_meseta_M), 1), dif_max_media_M = round(mean(dif_max_M), 1),
  gan_meseta_media_M = round(mean(gan_meseta_M), 1), auc_media = round(mean(auc), 5)), by = .(estrategia, tipo)]
cat("\n=== RESUMEN por tipo de fold ===\n"); print(resumen)
fwrite(resumen, file.path(PRM$salida, "poda_resumen.csv"))
}

# =====================================================================================
#  4) FUTURO (submit): train <= 202106 menos DROP, predice 202108 (sin etiqueta)
# =====================================================================================
if (PRM$future == 1L) {
  mtr <- setdiff(meses_disp, PRM$drop)
  clave <- clave_de(mtr, PRM$mes_futuro, "future")
  f <- file.path(PRM$cache, paste0(clave, ".csv"))
  cat(sprintf("\n########## FUTURO %d | train %d..%d (%d meses) menos {%s} ##########\n", PRM$mes_futuro, min(mtr), max(mtr), length(mtr), paste(PRM$drop, collapse = " ")))
  if (file.exists(f)) { cat("   (cache:", clave, ")\n"); out <- fread(f) } else {
    t0 <- Sys.time(); e <- entrena(mtr, clave); P <- predecir_mes(e$modelos, PRM$mes_futuro); rm(e); invisible(gc(verbose = FALSE))
    mt <- fread(file.path(PRM$data, sprintf("test_%d_meta.csv", PRM$mes_futuro)))
    out <- data.table(numero_de_cliente = mt$numero_de_cliente)
    for (j in seq_along(SEMILLAS)) out[[paste0("p_", SEMILLAS[j])]] <- P[, j]
    fwrite(out, f); cat(sprintf("   futuro listo en %.1f min\n", as.numeric(difftime(Sys.time(), t0, units = "mins"))))
  }
  pcols <- grep("^p_", names(out), value = TRUE)
  fwrite(data.table(numero_de_cliente = out$numero_de_cliente, probabilidad = round(rowMeans(as.matrix(out[, ..pcols])), 6)),
         file.path(PRM$salida, sprintf("pred_%d_future.csv", PRM$mes_futuro)))
}
fwrite(data.table(parametro = c("iter", "estrategia", "drop", "drop_vigente", "nseeds", "semillas", "num_leaves", "num_iterations", "hess",
                                "folds", "folds_gap0", "meseta_n", "R", "lightgbm", "fin"),
                  valor = c(PRM$iter, PRM$estrategia, paste(PRM$drop, collapse = " "), paste(PRM$drop_vig, collapse = " "), PRM$nseeds,
                            paste(SEMILLAS, collapse = " "), HIP$num_leaves, HIP$num_iterations, HIP$min_sum_hessian_in_leaf,
                            paste(PRM$folds, collapse = " "), paste(PRM$folds_gap0, collapse = " "), PRM$meseta_n,
                            R.version.string, as.character(packageVersion("lightgbm")), format(Sys.time()))),
       file.path(PRM$salida, "poda_parametros.csv"))
cat("DONE_COMP02_PODA_MESES", format(Sys.time()), "\n")
