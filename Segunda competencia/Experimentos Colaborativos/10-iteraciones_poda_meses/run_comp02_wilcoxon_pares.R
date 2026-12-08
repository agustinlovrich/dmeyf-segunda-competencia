#!/usr/bin/env Rscript
# =====================================================================================
#  run_comp02_wilcoxon_pares.R -- Wilcoxon signed-rank pareado por semilla (10 semillas) y
#  bootstrap pareado sobre clientes en el fold gap0 (test 202106) entre tres conjuntos de train:
#    A = vigente: toda la historia menos 202105 (train <= 202104)
#    B = sin todo 2021 (train <= 202012)
#    C = sin 202103-202105 (train <= 202102)
#  Comparaciones: B vs A, C vs A y B vs C. Metricas: ganancia a corte 10.000 y ganancia meseta.
# =====================================================================================
suppressMessages(library(data.table))
options(scipen = 999, width = 250)
GANA_B2 <- 1072500; GANA_NO <- -27500; CORTE <- 10000L; N <- 2001L; B <- 1000L
curva <- function(p, cl){ o <- order(-p); cumsum(ifelse(cl[o] == "BAJA+2", GANA_B2, GANA_NO)) / 1e6 }
gfijo <- function(p, cl){ g <- curva(p, cl); g[min(CORTE, length(g))] }
gmes  <- function(p, cl){ g <- curva(p, cl); max(frollmean(g, N, align = "center", na.rm = TRUE, hasNA = TRUE), na.rm = TRUE) }
leer <- function(f){ d <- fread(f); list(cl = d$clase_ternaria, P = as.matrix(d[, grep("^p_", names(d)), with = FALSE])) }
sets <- list(A_sin202105 = "resultados/cache/202106_h256_i1500_hasta202104_sin_ninguno_n10.csv",
             B_sin2021   = "resultados/cache/202106_h256_i1500_hasta202012_sin_ninguno_n10.csv",
             C_sin202103_05 = "resultados/cache/202106_h256_i1500_hasta202102_sin_ninguno_n10.csv")
D <- lapply(sets, leer); cl <- D[[1]]$cl
pares <- list(c("B_sin2021", "A_sin202105"), c("C_sin202103_05", "A_sin202105"), c("B_sin2021", "C_sin202103_05"))
out <- rbindlist(lapply(pares, function(pp){
  x <- D[[pp[1]]]$P; y <- D[[pp[2]]]$P; k <- ncol(x)
  gfx <- apply(x, 2, gfijo, cl = cl); gfy <- apply(y, 2, gfijo, cl = cl)
  gmx <- apply(x, 2, gmes, cl = cl);  gmy <- apply(y, 2, gmes, cl = cl)
  pf <- suppressWarnings(wilcox.test(gfx, gfy, paired = TRUE)$p.value); pm <- suppressWarnings(wilcox.test(gmx, gmy, paired = TRUE)$p.value)
  px <- rowMeans(x); py <- rowMeans(y); n <- length(cl); set.seed(100193L)
  dm <- replicate(B, { id <- sample.int(n, n, TRUE); gmes(px[id], cl[id]) - gmes(py[id], cl[id]) })
  ci <- quantile(dm, c(.025, .975))
  data.table(comparacion = paste(pp[1], "vs", pp[2]), n_seeds = k,
             dif_fijo_media_M = round(mean(gfx - gfy), 2), p_wilcox_fijo = round(pf, 4),
             dif_meseta_media_M = round(mean(gmx - gmy), 2), p_wilcox_meseta = round(pm, 4),
             dif_meseta_ensemble_M = round(gmes(px, cl) - gmes(py, cl), 2), ci95_boot_meseta = sprintf("[%.1f, %.1f]", ci[1], ci[2]),
             semillas_x = paste(round(gmx, 1), collapse = " "), semillas_y = paste(round(gmy, 1), collapse = " "))
}))
print(out[, 1:8]); fwrite(out, "resultados/signif/wilcoxon_8_vs_9.csv"); cat("DONE_WILCOXON_PARES\n")
