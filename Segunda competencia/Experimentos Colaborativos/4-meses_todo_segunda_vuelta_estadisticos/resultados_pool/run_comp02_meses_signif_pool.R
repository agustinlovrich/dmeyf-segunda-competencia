#!/usr/bin/env Rscript
# =====================================================================================
#  run_comp02_meses_signif_pool.R  —  Tests fehacientes POOLEANDO varias corridas.
#  Junta las salidas de run_comp02_meses_signif_run.R de 2+ personas (semillas distintas)
#  y corre:
#    (A) WILCOXON signed-rank pareado, cada estrategia vs expansiva, sobre los pares de
#        TODAS las fuentes juntas (8 de agus + 8 de nico = 16 pares). Pareo por
#        (fuente, seed_idx) -> nunca cruza semillas de personas distintas. BH multiple.
#    (B) BOOTSTRAP pareado sobre clientes. Para cada fold promedia la probabilidad por
#        cliente entre fuentes (ensemble de 16 semillas) y remuestrea clientes.
#  Metrica: ganancia a corte fijo (honesta). No entrena nada.
#
#  Uso:
#    Rscript run_comp02_meses_signif_pool.R agus=/ruta/agus nico=/ruta/nico
#  (cada carpeta tiene signif_semillas.csv + probs_<T>_<tipo>.csv + signif_meta.csv)
#  Salida (en SIGNIF_OUT, default = cwd): test_wilcoxon_pool.csv, test_bootstrap_pool.csv
# =====================================================================================
suppressMessages(library(data.table))
options(scipen = 999, width = 220)

args <- commandArgs(trailingOnly = TRUE)
sources <- list()
for (a in args) { kv <- strsplit(a, "=", fixed = TRUE)[[1]]
  if (length(kv) == 2) sources[[kv[1]]] <- kv[2] }
if (length(sources) < 1) stop("Pasá al menos una fuente:  fuente=/ruta  (ej: agus=/p/agus nico=/p/nico)")
dir_out <- Sys.getenv("SIGNIF_OUT", ".")
B       <- as.integer(Sys.getenv("BOOT_B", "2000"))
REF     <- "expansiva"
GANA_B2 <- 1072500; GANA_NO <- -27500

# corte fijo desde el primer meta que aparezca
meta1 <- tryCatch(fread(file.path(sources[[1]], "signif_meta.csv")), error = function(e) NULL)
CORTE <- if (!is.null(meta1)) as.integer(meta1$corte_fijo[1]) else 10000L
cat("fuentes:", paste(sprintf("%s(%s)", names(sources), basename(unlist(sources))), collapse = " | "),
    "\ncorte fijo:", CORTE, "| bootstrap B:", B, "| referencia:", REF, "\n\n")

gan_a_corte <- function(prob, clase, k){ o <- order(-prob); k <- min(k, length(o))
  sum(ifelse(clase[o][seq_len(k)] == "BAJA+2", GANA_B2, GANA_NO)) / 1e6 }

# =====================================================================================
#  (A) WILCOXON pareado, pooleando fuentes (pareo por fuente+seed_idx)
# =====================================================================================
sem <- rbindlist(lapply(names(sources), function(f){
  d <- fread(file.path(sources[[f]], "signif_semillas.csv")); d[, fuente := f][] }))

escenarios <- list(
  "gap1_sin202105" = sem[tipo == "gap1" & test != 202105L],
  "gap1_3folds"    = sem[tipo == "gap1"],
  "gap0_submit"    = sem[tipo == "gap0"])

wilcox_scn <- function(d, nombre){
  if (!nrow(d)) return(NULL)
  # promedio por (fuente,semilla) sobre los folds del escenario
  ps <- d[, .(gan = mean(gan_fijo_M)), by = .(estrategia, fuente, seed_idx)]
  base <- ps[estrategia == REF, .(fuente, seed_idx, g0 = gan)]
  estr <- setdiff(unique(ps$estrategia), REF)
  out <- rbindlist(lapply(estr, function(e){
    m <- merge(ps[estrategia == e, .(fuente, seed_idx, g = gan)], base, by = c("fuente", "seed_idx"))
    dif <- m$g - m$g0
    p <- suppressWarnings(wilcox.test(m$g, m$g0, paired = TRUE)$p.value)
    data.table(escenario = nombre, estrategia = e, n_pares = nrow(m),
               dif_media_M = round(mean(dif), 2), dif_mediana_M = round(median(dif), 2),
               p_wilcox = round(p, 4))
  }))
  out[, p_ajust := round(p.adjust(p_wilcox, "BH"), 4)]
  out[, veredicto := fifelse(p_ajust < 0.05, fifelse(dif_media_M > 0, "GANA", "PIERDE"), "empate")]
  out[order(-dif_media_M)]
}
wil <- rbindlist(lapply(names(escenarios), function(n) wilcox_scn(escenarios[[n]], n)))
fwrite(wil, file.path(dir_out, "test_wilcoxon_pool.csv"))

# =====================================================================================
#  (B) BOOTSTRAP pareado sobre clientes, con ensemble pooleado (promedio de probs)
# =====================================================================================
folds_fk <- unique(sub("probs_(.*)\\.csv$", "\\1",
                       list.files(sources[[1]], pattern = "^probs_.*\\.csv$")))
probs_pooled <- function(fk){
  dts <- lapply(sources, function(s){ d <- fread(file.path(s, sprintf("probs_%s.csv", fk)))
    setkey(d, numero_de_cliente); d })
  ref <- dts[[1]]; pcols <- grep("^prob_", names(ref), value = TRUE)
  for (d in dts[-1]) if (!identical(d$numero_de_cliente, ref$numero_de_cliente))
    stop("clientes distintos entre fuentes en ", fk)
  M <- Reduce(`+`, lapply(dts, function(d) as.matrix(d[, ..pcols]))) / length(dts)
  out <- data.table(numero_de_cliente = ref$numero_de_cliente, clase_ternaria = ref$clase_ternaria)
  out[, (pcols) := as.data.table(M)]; out[]
}
boot_fold <- function(fk){
  dtp <- probs_pooled(fk); clase <- dtp$clase_ternaria; n <- nrow(dtp)
  pcols <- grep("^prob_", names(dtp), value = TRUE)
  if (!(paste0("prob_", REF) %in% pcols)) return(NULL)
  pref <- dtp[[paste0("prob_", REF)]]; estr <- setdiff(sub("^prob_", "", pcols), REF)
  set.seed(100193L); idxs <- lapply(seq_len(B), function(b) sample.int(n, n, replace = TRUE))
  rbindlist(lapply(estr, function(e){
    pe <- dtp[[paste0("prob_", e)]]
    dif_obs <- gan_a_corte(pe, clase, CORTE) - gan_a_corte(pref, clase, CORTE)
    difs <- vapply(idxs, function(id) gan_a_corte(pe[id], clase[id], CORTE) - gan_a_corte(pref[id], clase[id], CORTE), numeric(1))
    ci <- quantile(difs, c(.025, .975))
    data.table(fold = fk, estrategia = e, dif_obs_M = round(dif_obs, 2),
               ci95_lo_M = round(ci[1], 2), ci95_hi_M = round(ci[2], 2),
               p_boot = round(2 * min(mean(difs <= 0), mean(difs >= 0)), 4),
               veredicto = fifelse(ci[1] > 0, "GANA", fifelse(ci[2] < 0, "PIERDE", "empate")))
  }))
}
boot <- rbindlist(lapply(folds_fk, boot_fold))
if (!is.null(boot) && nrow(boot)) { setorder(boot, fold, -dif_obs_M); fwrite(boot, file.path(dir_out, "test_bootstrap_pool.csv")) }

# =====================================================================================
cat("=================== (A) WILCOXON pareado pooleado (", sum(wil$n_pares[1]), "pares) ===================\n")
for (n in names(escenarios)) { cat("\n---", n, "---\n")
  print(wil[escenario == n, .(estrategia, n_pares, dif_media_M, p_wilcox, p_ajust, veredicto)]) }
cat("\n=================== (B) BOOTSTRAP pooleado (ensemble de todas las fuentes) ===================\n")
if (!is.null(boot) && nrow(boot)) print(boot)
cat("\nListo. test_wilcoxon_pool.csv, test_bootstrap_pool.csv en", dir_out, "\n")
