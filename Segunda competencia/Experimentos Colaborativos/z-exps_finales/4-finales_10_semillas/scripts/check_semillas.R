# ============================================================================
# Verificacion RAPIDA (2 seg, NO entrena nada) del sorteo de semillas del
# semillerio de 100 que usan los 4 finales (celda 42 de BF_wf_final.R).
# Confirma, ANTES de la corrida larga, que:
#   (1) son 100 semillas DISTINTAS,
#   (2) sorteadas desde la primigenia 100193 (NO son las 10 hardcodeadas del yaml),
#   (3) IDENTICAS en una 2da corrida -> los 4 experimentos comparten semillas
#       (requisito del Wilcoxon pareado).
#
# Uso:  Rscript check_semillas.R
# ============================================================================
suppressMessages(library(primes))
RNGkind("L'Ecuyer-CMRG")

primigenia         <- 100193
n_lotes            <- 10
semillas_finales_n <- 10   # del yaml (NO se toca)

# las 10 semillas HARDCODEADAS del yaml (campo training$semillas) -> NO se usan en el final
semillas_yaml <- c(100193, 230059, 230063, 230077, 230081, 137363, 284309, 417563, 638417, 873457)

# --- replica EXACTA de la celda 42 del motor final ---
primos <- generate_primes(min = 100000, max = 1000000)
set.seed(primigenia, kind = "L'Ecuyer-CMRG")
semillas_final <- sample(primos, n_lotes * semillas_finales_n)

# --- 2da corrida identica (como la haria otro de los 4 experimentos) ---
set.seed(primigenia, kind = "L'Ecuyer-CMRG")
semillas_final_2 <- sample(primos, n_lotes * semillas_finales_n)

cat("R version:", R.version.string, "\n")
cat("sample.kind:", RNGkind()[3], "\n\n")
cat("Cantidad total:            ", length(semillas_final), "(se espera 100)\n")
cat("Distintas:                 ", length(unique(semillas_final)), "(se espera 100)\n")
cat("Identicas en 2da corrida:  ", identical(semillas_final, semillas_final_2),
    "(se espera TRUE -> los 4 exp comparten semillas)\n")
cat("Alguna == las 10 del yaml?:", any(semillas_final %in% semillas_yaml),
    "(se espera FALSE -> NO son las hardcodeadas)\n\n")

cat("Las 100 semillas, en 10 lotes de 10:\n")
print(matrix(semillas_final, ncol = 10, byrow = TRUE,
             dimnames = list(paste0("lote", 1:10), paste0("s", 1:10))))

# chequeos duros: si algo no da, corta con error visible
stopifnot(length(semillas_final) == 100)
stopifnot(length(unique(semillas_final)) == 100)
stopifnot(identical(semillas_final, semillas_final_2))
stopifnot(!any(semillas_final %in% semillas_yaml))
cat("\nOK: 100 semillas distintas, deterministas y sorteadas desde la primigenia.\n")
