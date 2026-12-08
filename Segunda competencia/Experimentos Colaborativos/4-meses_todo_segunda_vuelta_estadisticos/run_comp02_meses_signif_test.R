#!/usr/bin/env Rscript
# =====================================================================================
#  run_comp02_meses_signif_test.R  —  Tests estadisticos fehacientes.
#  Lee las salidas de run_comp02_meses_signif_run.R y corre:
#    (A) WILCOXON signed-rank pareado por semilla, cada estrategia vs expansiva,
#        + correccion por comparaciones multiples (Holm y Benjamini-Hochberg).
#    (B) BOOTSTRAP pareado sobre clientes del fold de test (remuestreo con reemplazo,
#        mismos clientes para ambas estrategias) -> IC 95% de la diferencia de ganancia.
#  No entrena nada. Metrica: ganancia a corte fijo (honesta, no oraculo).
#
#  Uso:  SIGNIF_DIR=~/exp_comp02_meses_signif Rscript run_comp02_meses_signif_test.R
#        (local)  SIGNIF_DIR="C:/Users/agust/Downloads" ...
#  Salida: test_wilcoxon.csv, test_bootstrap.csv en SIGNIF_OUT (default = SIGNIF_DIR).
# =====================================================================================
suppressMessages(library(data.table))
options(scipen = 999, width = 250)
dir_in  <- Sys.getenv("SIGNIF_DIR", ".")
dir_out <- Sys.getenv("SIGNIF_OUT", dir_in)
B       <- as.integer(Sys.getenv("BOOT_B", "2000"))   # remuestreos bootstrap
GANA_B2 <- 1072500; GANA_NO <- -27500
REF     <- "expansiva"

find1 <- function(pat){ f <- list.files(dir_in, pattern = pat, full.names = TRUE, recursive = TRUE)
  if (!length(f)) stop(sprintf("No encuentro '%s' bajo %s", pat, dir_in)); f[1] }
meta  <- tryCatch(fread(find1("signif_meta\\.csv$")), error = function(e) NULL)
CORTE <- if (!is.null(meta)) as.integer(meta$corte_fijo[1]) else 10000L
cat("corte fijo:", CORTE, "| bootstrap B:", B, "| referencia:", REF, "\n")

gan_a_corte <- function(prob, clase, k){ o <- order(-prob); k <- min(k, length(o))
  sum(ifelse(clase[o][seq_len(k)] == "BAJA+2", GANA_B2, GANA_NO)) / 1e6 }

# =====================================================================================
#  (A) WILCOXON signed-rank pareado por semilla
# =====================================================================================
sem <- fread(find1("signif_semillas\\.csv$"))
# escenarios: conjuntos de folds que se promedian por semilla antes de testear
escenarios <- list(
  "gap1_sin202105" = sem[tipo == "gap1" & test != 202105L],
  "gap1_3folds"    = sem[tipo == "gap1"],
  "gap0_submit"    = sem[tipo == "gap0"])

wilcox_scn <- function(d, nombre){
  if (!nrow(d)) return(NULL)
  # promedio por semilla sobre los folds del escenario (pareado por seed_idx)
  ps <- d[, .(gan = mean(gan_fijo_M)), by = .(estrategia, seed_idx)]
  base <- ps[estrategia == REF][order(seed_idx)]
  estr <- setdiff(unique(ps$estrategia), REF)
  out <- rbindlist(lapply(estr, function(e){
    x <- ps[estrategia == e][order(seed_idx)]
    m <- merge(x[, .(seed_idx, g = gan)], base[, .(seed_idx, g0 = gan)], by = "seed_idx")
    dif <- m$g - m$g0
    p <- suppressWarnings(wilcox.test(m$g, m$g0, paired = TRUE)$p.value)
    data.table(escenario = nombre, estrategia = e, n_seeds = nrow(m),
               dif_media_M = round(mean(dif), 2), p_wilcox = round(p, 4))
  }))
  out[, p_ajust := round(p.adjust(p_wilcox, "BH"), 4)]   # BH: controla FDR sobre las 23 comparaciones
  out[, veredicto := fifelse(p_ajust < 0.05, fifelse(dif_media_M > 0, "GANA", "PIERDE"), "empate")]
  out[order(-dif_media_M)]
}
wil <- rbindlist(lapply(names(escenarios), function(n) wilcox_scn(escenarios[[n]], n)))
fwrite(wil, file.path(dir_out, "test_wilcoxon.csv"))

# =====================================================================================
#  (B) BOOTSTRAP pareado sobre clientes (por fold)
# =====================================================================================
prob_files <- list.files(dir_in, pattern = "^probs_.*\\.csv$|probs_[0-9]+_gap[01]\\.csv$",
                         full.names = TRUE, recursive = TRUE)
prob_files <- unique(prob_files)
boot_fold <- function(f){
  dtp <- fread(f)
  fk  <- sub("\\.csv$", "", sub(".*probs_", "", basename(f)))     # ej "202106_gap0"
  clase <- dtp$clase_ternaria; n <- nrow(dtp)
  pcols <- grep("^prob_", names(dtp), value = TRUE)
  if (!(paste0("prob_", REF) %in% pcols)) return(NULL)
  pref <- dtp[[paste0("prob_", REF)]]
  estr <- setdiff(sub("^prob_", "", pcols), REF)
  set.seed(100193L)
  idxs <- lapply(seq_len(B), function(b) sample.int(n, n, replace = TRUE))
  rbindlist(lapply(estr, function(e){
    pe <- dtp[[paste0("prob_", e)]]
    dif_obs <- gan_a_corte(pe, clase, CORTE) - gan_a_corte(pref, clase, CORTE)
    difs <- vapply(idxs, function(id) gan_a_corte(pe[id], clase[id], CORTE) - gan_a_corte(pref[id], clase[id], CORTE), numeric(1))
    pb <- 2 * min(mean(difs <= 0), mean(difs >= 0))
    ci <- quantile(difs, c(.025, .975))
    data.table(fold = fk, estrategia = e, dif_obs_M = round(dif_obs, 2),
               ci95_lo_M = round(ci[1], 2), ci95_hi_M = round(ci[2], 2),
               p_boot = round(pb, 4),
               veredicto = fifelse(ci[1] > 0, "GANA", fifelse(ci[2] < 0, "PIERDE", "empate")))
  }))
}
boot <- rbindlist(lapply(prob_files, boot_fold))
if (!is.null(boot) && nrow(boot)) { setorder(boot, fold, -dif_obs_M); fwrite(boot, file.path(dir_out, "test_bootstrap.csv")) }

# =====================================================================================
#  Imprimir
# =====================================================================================
cat("\n=================== (A) WILCOXON signed-rank pareado por semilla ===================\n")
cat("Pareado por semilla vs", REF, "| p_ajust = BH (controla FDR sobre las comparaciones)\n")
if (!is.null(wil) && nrow(wil)) for (n in names(escenarios)) {
  cat("\n---", n, "---\n"); print(wil[escenario == n, .(estrategia, n_seeds, dif_media_M, p_wilcox, p_ajust, veredicto)])
}
cat("\n=================== (B) BOOTSTRAP pareado sobre clientes ===================\n")
cat("IC 95% de la diferencia de ganancia a corte", CORTE, "| GANA/PIERDE si el IC excluye 0\n")
if (!is.null(boot) && nrow(boot)) print(boot)
cat("\nListo. CSVs: test_wilcoxon.csv, test_bootstrap.csv en", dir_out, "\n")
