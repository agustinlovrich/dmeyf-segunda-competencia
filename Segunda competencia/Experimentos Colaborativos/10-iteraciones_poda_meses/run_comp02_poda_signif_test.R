#!/usr/bin/env Rscript
# =====================================================================================
#  run_comp02_poda_signif_test.R  --  Tests fehacientes para las iteraciones de poda, calcados
#  de 4-meses_todo_segunda_vuelta_estadisticos/run_comp02_meses_signif_test.R:
#    (A) WILCOXON signed-rank pareado por semilla (candidata vs vigente), por escenario.
#        OJO: con 3 semillas el p minimo es 0,25 (sin potencia); con 10 (iter 5/5b/5c) si discrimina.
#    (B) BOOTSTRAP pareado sobre clientes del fold (B remuestreos, mismos clientes para ambas)
#        -> IC 95% de la diferencia de ganancia a corte fijo 10.000 y de la ganancia meseta.
#  No entrena: lee resultados/iterNNN/poda_folds.csv + poda_parametros.csv y las predicciones por
#  semilla del cache (resultados/cache/<T>_<config>_hasta<mes>_sin_<meses>_n<k>.csv).
#  Uso:  ITERS=001,002,003 BOOT_B=2000 Rscript run_comp02_poda_signif_test.R
#  Salida: resultados/signif/test_wilcoxon.csv, test_bootstrap.csv
# =====================================================================================
suppressMessages(library(data.table))
options(scipen = 999, width = 250)
ITERS <- strsplit(Sys.getenv("ITERS", "001,002,003"), ",")[[1]]
B     <- as.integer(Sys.getenv("BOOT_B", "2000"))
CORTE <- 10000L; MESETA_N <- 2001L
GANA_B2 <- 1072500; GANA_NO <- -27500
dir.create("resultados/signif", showWarnings = FALSE)
meses_disp <- c(201901:201912, 202001:202012, 202101:202106)
yyyymm_a_idx <- function(m) as.integer(m %/% 100L) * 12L + (m %% 100L)
mes_menos    <- function(m, k){ i <- yyyymm_a_idx(m) - k; y <- (i - 1L) %/% 12L; mm <- i - 12L*y; y*100L + mm }
curva <- function(prob, clase){ o <- order(-prob); cumsum(ifelse(clase[o] == "BAJA+2", GANA_B2, GANA_NO)) / 1e6 }
gan_fijo   <- function(prob, clase){ g <- curva(prob, clase); g[min(CORTE, length(g))] }
gan_meseta <- function(prob, clase){ g <- curva(prob, clase); max(frollmean(g, MESETA_N, align = "center", na.rm = TRUE, hasNA = TRUE), na.rm = TRUE) }

clave_de <- function(drop, T, tipo, tag, nseeds){
  h <- if (tipo == "gap0") 1L else if (tipo == "gap1") 2L else 0L
  base <- if (tipo == "future") meses_disp else meses_disp[meses_disp <= mes_menos(T, h)]
  mtr <- setdiff(base, drop); hasta <- max(mtr); sac <- setdiff(meses_disp[meses_disp <= hasta], mtr)
  f <- sprintf("resultados/cache/%d_%s_hasta%d_sin_%s_n%d.csv", T, tag, hasta, if (length(sac)) paste(sac, collapse = "-") else "ninguno", nseeds)
  if (!file.exists(f)) {   # la config de confirmacion lleva sufijo _lr<valor> en la clave; poda_parametros no guarda el lr
    alt <- list.files("resultados/cache", pattern = sprintf("^%d_%s_lr[0-9.]+_hasta%d_sin_%s_n%d[.]csv$", T, tag, hasta,
                      if (length(sac)) paste(sac, collapse = "-") else "ninguno", nseeds), full.names = TRUE)
    if (length(alt) == 1L) f <- alt[1] }
  f
}
leer <- function(f){ d <- fread(f); list(cl = d$clase_ternaria, P = as.matrix(d[, grep("^p_", names(d)), with = FALSE])) }

wil <- list(); boot <- list()
for (it in ITERS) {
  prm <- fread(sprintf("resultados/iter%s/poda_parametros.csv", it)); pv <- function(k) prm$valor[prm$parametro == k]
  fl  <- fread(sprintf("resultados/iter%s/poda_folds.csv", it))
  nseeds <- as.integer(pv("nseeds"))
  lr  <- if ("lr" %in% prm$parametro) as.numeric(pv("lr")) else 0.005
  tag <- sprintf("h%s_i%s%s", pv("num_leaves"), pv("num_iterations"), if (lr == 0.005) "" else paste0("_lr", lr))
  tomes <- function(s){ s <- as.character(s); if (is.na(s) || !nzchar(s)) integer(0) else as.integer(strsplit(s, " ")[[1]]) }
  cand <- fl[estrategia != "vigente"]; est <- cand$estrategia[1]
  d_c <- tomes(cand$drop[1]); d_v <- tomes(fl[estrategia == "vigente"]$drop[1])
  gs <- list()
  for (i in seq_len(nrow(cand))) {
    T <- cand$test[i]; tipo <- cand$tipo[i]
    fc <- clave_de(d_c, T, tipo, tag, nseeds); fv <- clave_de(d_v, T, tipo, tag, nseeds)
    if (!file.exists(fc) || !file.exists(fv)) { cat("falta cache:", fc, "|", fv, "\n"); next }
    c1 <- leer(fc); v1 <- leer(fv); cl <- c1$cl; n <- length(cl)
    # ganancia por semilla (para Wilcoxon)
    gs[[length(gs) + 1]] <- data.table(iter = it, estrategia = est, test = T, tipo = tipo, seed_idx = seq_len(ncol(c1$P)),
      g_cand = apply(c1$P, 2, gan_fijo, clase = cl), g_vig = apply(v1$P, 2, gan_fijo, clase = cl))
    # bootstrap sobre clientes con el ensemble (misma semilla de remuestreo que la carpeta 4)
    pc <- rowMeans(c1$P); pvg <- rowMeans(v1$P)
    if (identical(fc, fv)) { cat(sprintf("iter %s | %d %s: mismos meses que el vigente (sin test)\n", it, T, tipo)); next }
    set.seed(100193L)
    difs_f <- numeric(B); difs_m <- numeric(B)
    for (b in seq_len(B)) { id <- sample.int(n, n, replace = TRUE)
      difs_f[b] <- gan_fijo(pc[id], cl[id]) - gan_fijo(pvg[id], cl[id])
      difs_m[b] <- gan_meseta(pc[id], cl[id]) - gan_meseta(pvg[id], cl[id]) }
    ver <- function(ci) fifelse(ci[1] > 0, "GANA", fifelse(ci[2] < 0, "PIERDE", "empate"))
    cif <- quantile(difs_f, c(.025, .975)); cim <- quantile(difs_m, c(.025, .975))
    boot[[length(boot) + 1]] <- data.table(iter = it, estrategia = est, fold = paste0(T, "_", tipo), n_seeds = nseeds,
      dif_fijo_obs_M = round(gan_fijo(pc, cl) - gan_fijo(pvg, cl), 2), ci95_fijo = sprintf("[%.1f, %.1f]", cif[1], cif[2]),
      p_boot_fijo = round(2 * min(mean(difs_f <= 0), mean(difs_f >= 0)), 4), veredicto_fijo = ver(cif),
      dif_meseta_obs_M = round(gan_meseta(pc, cl) - gan_meseta(pvg, cl), 2), ci95_meseta = sprintf("[%.1f, %.1f]", cim[1], cim[2]),
      veredicto_meseta = ver(cim))
    cat(sprintf("iter %s | %d %s | fijo %+.1f %s %s | meseta %+.1f %s %s\n", it, T, tipo, boot[[length(boot)]]$dif_fijo_obs_M,
                boot[[length(boot)]]$ci95_fijo, ver(cif), boot[[length(boot)]]$dif_meseta_obs_M, boot[[length(boot)]]$ci95_meseta, ver(cim)))
  }
  gs <- rbindlist(gs); if (!nrow(gs)) next
  esc <- list(gap1_sin202105 = gs[tipo == "gap1" & test != 202105L], gap1_3folds = gs[tipo == "gap1"], gap0_submit = gs[tipo == "gap0"])
  for (nm in names(esc)) { d <- esc[[nm]]; if (!nrow(d)) next
    ps <- d[, .(gc = mean(g_cand), gv = mean(g_vig)), by = seed_idx]
    if (all(ps$gc == ps$gv)) next
    p <- suppressWarnings(wilcox.test(ps$gc, ps$gv, paired = TRUE)$p.value)
    wil[[length(wil) + 1]] <- data.table(iter = it, estrategia = est, escenario = nm, n_seeds = nrow(ps),
      dif_media_M = round(mean(ps$gc - ps$gv), 2), p_wilcox = round(p, 4),
      nota = if (nrow(ps) < 6) "sin potencia (p minimo 0.25 con 3 semillas)" else "") }
}
wil <- rbindlist(wil); boot <- rbindlist(boot)
if (nrow(wil)) { wil[, p_ajust := round(p.adjust(p_wilcox, "BH"), 4)]
  wil[, veredicto := fifelse(p_ajust < 0.05, fifelse(dif_media_M > 0, "GANA", "PIERDE"), "empate")] }
cat("\n=== (A) WILCOXON pareado por semilla (ganancia a corte 10.000) ===\n"); print(wil)
cat("\n=== (B) BOOTSTRAP pareado sobre clientes (IC 95%) ===\n"); print(boot)
fwrite(wil, "resultados/signif/test_wilcoxon.csv"); fwrite(boot, "resultados/signif/test_bootstrap.csv")
cat("DONE_SIGNIF\n")
