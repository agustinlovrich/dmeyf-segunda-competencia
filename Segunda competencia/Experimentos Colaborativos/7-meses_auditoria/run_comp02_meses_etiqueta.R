#!/usr/bin/env Rscript
# =====================================================================================
#  run_comp02_meses_etiqueta.R  —  Comp02, EJE ETIQUETA (idea nueva de la auditoria).
#  Screening de drops dirigidos a meses con composicion de baja ANOMALA, que las corridas
#  previas (todas basadas en ganancia / ablacion) no aislaron. Mismo pipeline/baseline que
#  meses_todo: lo UNICO que cambia entre estrategias es que meses entran al train.
#
#  Meses candidatos (de run_comp02_auditoria_meses.py -> health_meses.csv):
#    202002 : tasa BAJA+2 = 1.46 permil (mitad de su vecindad, z=-7.98) + 6 vars apagadas  <- el mas fuerte
#    202003 : ratio BAJA+1/BAJA+2 = 0.54 (z=-3.54)
#
#  Estrategias:
#    expansiva          (referencia, toda la historia)
#    drop_202002        (saca solo 202002)
#    sin_etiqueta_rara  (saca 202002 + 202003)
#    drop_202002_lags   (saca 202002 y su onda de lags: 202003, 202004)  <- 202002 apaga 6 vars
#
#  Uso (config liviana de screening):
#    NTHREAD=8 DMEYF_CRUDO=~/competencia_02_crudo.csv NSEEDS=5 \
#    nohup Rscript run_comp02_meses_etiqueta.R > comp02_meses_etiqueta.log 2>&1 & disown
# =====================================================================================
suppressMessages({ library(data.table); library(lightgbm) })
options(scipen = 999, width = 250)
set_env     <- function(n,d){ v<-Sys.getenv(n); if(nzchar(v)) v else d }
set_env_int <- function(n,d){ v<-Sys.getenv(n); if(nzchar(v)) as.integer(v) else as.integer(d) }
set_env_num <- function(n,d){ v<-Sys.getenv(n); if(nzchar(v)) as.numeric(v) else as.numeric(d) }

PRM <- list()
PRM$primigenia <- 100193L
PRM$crudo      <- set_env("DMEYF_CRUDO", "competencia_02_crudo.csv")
PRM$salida     <- set_env("DMEYF_EXP",   "exp_comp02_meses_etiqueta")
PRM$bucket     <- set_env("GCS_BUCKET",  "gs://agustin_lovrich_buckito2026")
PRM$nthread    <- set_env_int("NTHREAD", parallel::detectCores())
PRM$nseeds     <- set_env_int("NSEEDS", 5L)
PRM$us         <- set_env_num("US", 0.1)
PRM$folds      <- as.integer(strsplit(set_env("FOLDS", "202106,202105,202104"), ",")[[1]])
PRM$folds_gap0 <- suppressWarnings(as.integer(strsplit(set_env("FOLDS_GAP0", "202106"), ",")[[1]]))
PRM$dq_excluir <- c("numero_de_cliente", "foto_mes", "clase_ternaria")
PRM$corte_fijo <- set_env_int("CORTE_FIJO", 10000L)

M <- list(etq_rara = c(202002L, 202003L), etq_rara_lags = c(202002L, 202003L, 202004L))
PRM$estrategias <- if (nzchar(Sys.getenv("ESTRATEGIAS"))) strsplit(Sys.getenv("ESTRATEGIAS"), ",")[[1]] else
                   c("expansiva", "drop_202002", "sin_etiqueta_rara", "drop_202002_lags")

GANA_B2 <- 1072500; GANA_NO <- -27500
PRM$fijos <- list(objective="binary", metric="auc", boosting="gbdt", boost_from_average=TRUE,
  feature_pre_filter=FALSE, force_row_wise=TRUE, deterministic=TRUE, num_threads=PRM$nthread,
  verbosity=-100L, max_bin=31L, min_data_in_leaf=0L, feature_fraction=0.50,
  feature_fraction_bynode=0.20, learning_rate=0.005)
HIP <- list(num_leaves=set_env_int("NUM_LEAVES",256L), min_sum_hessian_in_leaf=set_env_num("HESS",0.04692781),
            num_iterations=set_env_int("NUM_ITER",1500L))

cat(sprintf("== comp02 MESES ETIQUETA == %d estrategias | nthread=%d | nseeds=%d ==\n",
            length(PRM$estrategias), PRM$nthread, PRM$nseeds))
cat("estrategias:", paste(PRM$estrategias, collapse=" "), "\n")
dir.create(PRM$salida, showWarnings=FALSE, recursive=TRUE)

primos_en_rango <- function(a,b){ x<-rep(TRUE,b); x[1]<-FALSE
  for(i in 2:floor(sqrt(b))) if(x[i]) x[seq(i*i,b,by=i)]<-FALSE
  p<-which(x); p[p>=a] }
set.seed(PRM$primigenia)
SEMILLAS <- sample(primos_en_rango(100000L,1000000L),50L)[seq_len(PRM$nseeds)]
cat("semillas:", paste(SEMILLAS, collapse=" "), "\n")

yyyymm_a_idx <- function(m) as.integer(m%/%100L)*12L + (m%%100L)
mes_menos <- function(m,k){ i<-yyyymm_a_idx(m)-k; y<-(i-1L)%/%12L; mm<-i-12L*y; y*100L+mm }

meses_de_estrategia <- function(e,T,meses_disp,h){
  base <- sort(meses_disp[meses_disp <= mes_menos(T,h)])
  switch(e,
    expansiva          = base,
    drop_202002        = setdiff(base, 202002L),
    sin_etiqueta_rara  = setdiff(base, M$etq_rara),
    drop_202002_lags   = setdiff(base, M$etq_rara_lags),
    stop("estrategia desconocida: ", e))
}

gan_max_envios <- function(prob,clase){ o<-order(-prob)
  g<-cumsum(ifelse(clase[o]=="BAJA+2",GANA_B2,GANA_NO)); k<-which.max(g); list(gan=g[k]/1e6, envios=k) }
gan_a_corte <- function(prob,clase,k){ o<-order(-prob); k<-min(k,length(o))
  sum(ifelse(clase[o][seq_len(k)]=="BAJA+2",GANA_B2,GANA_NO))/1e6 }
auc_mw <- function(p,y){ rr<-frank(p,ties.method="average"); n1<-sum(y==1L); n0<-length(y)-n1
  (sum(rr[y==1L])-n1*(n1+1)/2)/(n1*n0) }

# ---- pipeline baseline (identico a meses_todo) ----
if (!file.exists(PRM$crudo)) stop("no encuentro el crudo en: ", PRM$crudo)
ds <- fread(PRM$crudo, integer64="double")
cat("filas:", nrow(ds), "| columnas:", ncol(ds), "\n")
meses_disp <- sort(unique(ds$foto_mes))
if (!"clase_ternaria" %in% names(ds)) {
  ds[, .per := yyyymm_a_idx(foto_mes)]
  cm <- as.numeric(ds$numero_de_cliente)*1e5 + ds$.per
  if (anyDuplicated(cm) > 0) stop("hay mas de una fila por cliente y mes")
  tiene1 <- (cm+1) %in% cm; tiene2 <- (cm+2) %in% cm; pmax_ <- max(ds$.per)
  ds[, clase_ternaria := NA_character_]; obs <- ds$.per <= (pmax_-2L)
  ds[obs & tiene1 & tiene2, clase_ternaria := "CONTINUA"]
  ds[obs & tiene1 & !tiene2, clase_ternaria := "BAJA+2"]
  ds[obs & !tiene1, clase_ternaria := "BAJA+1"]
  ds[, .per := NULL]; rm(cm,tiene1,tiene2); gc()
}
ds[, clase01 := as.integer(clase_ternaria %in% c("BAJA+1","BAJA+2"))]
vars_dq <- setdiff(names(ds), c(PRM$dq_excluir,"clase01"))
ds[, (vars_dq) := lapply(.SD, function(x){ if(!anyNA(x) && all(x==0)) NA_real_ else x }), by=foto_mes, .SDcols=vars_dq]
setorder(ds, numero_de_cliente, foto_mes)
cl1<-paste0(vars_dq,"_lag1"); cl2<-paste0(vars_dq,"_lag2"); cd1<-paste0(vars_dq,"_delta1"); cd2<-paste0(vars_dq,"_delta2")
invisible(data.table::setalloccol(ds, ncol(ds)+4L*length(vars_dq)+16L))
ds[, (cl1) := shift(.SD,1L,type="lag"), by=numero_de_cliente, .SDcols=vars_dq]
ds[, (cl2) := shift(.SD,2L,type="lag"), by=numero_de_cliente, .SDcols=vars_dq]
for (k in seq_along(vars_dq)) { set(ds,j=cd1[k],value=ds[[vars_dq[k]]]-ds[[cl1[k]]])
  set(ds,j=cd2[k],value=ds[[vars_dq[k]]]-ds[[cl2[k]]]); if(k%%50L==0L) invisible(gc(verbose=FALSE)) }
gc()
campos <- setdiff(names(ds), c("clase_ternaria","clase01"))
cat("features para entrenar:", length(campos), "\n")

sel_undersample <- function(filas,seed){ set.seed(seed)
  es_pos <- ds$clase_ternaria[filas] %in% c("BAJA+1","BAJA+2"); filas[es_pos | runif(length(filas))<=PRM$us] }
entrena_predice <- function(meses_train,T){
  r_tr <- sel_undersample(which(ds$foto_mes %in% meses_train & !is.na(ds$clase_ternaria)), PRM$primigenia)
  r_te <- which(ds$foto_mes==T)
  dtr <- lgb.Dataset(as.matrix(ds[r_tr, ..campos]), label=ds$clase01[r_tr], free_raw_data=FALSE,
    params=list(max_bin=PRM$fijos$max_bin, min_data_in_leaf=0L, feature_pre_filter=FALSE, verbosity=-100L))
  mat_te <- as.matrix(ds[r_te, ..campos]); cl_te <- ds$clase_ternaria[r_te]
  P <- matrix(0,length(r_te),length(SEMILLAS)); gs_max<-gs_fijo<-numeric(length(SEMILLAS))
  for (j in seq_along(SEMILLAS)) {
    pr <- c(PRM$fijos, list(num_leaves=HIP$num_leaves, min_sum_hessian_in_leaf=HIP$min_sum_hessian_in_leaf, seed=SEMILLAS[j]))
    m <- lgb.train(params=pr, data=dtr, nrounds=HIP$num_iterations, verbose=-1L)
    P[,j] <- predict(m, mat_te); rm(m); invisible(gc(verbose=FALSE))
    gs_max[j] <- gan_max_envios(P[,j],cl_te)$gan; gs_fijo[j] <- gan_a_corte(P[,j],cl_te,PRM$corte_fijo)
  }
  prob <- rowMeans(P); g <- gan_max_envios(prob,cl_te)
  list(auc=auc_mw(prob,as.integer(cl_te=="BAJA+2")), gan=g$gan, envios=g$envios,
       gan_fijo=gan_a_corte(prob,cl_te,PRM$corte_fijo), sd_sem_max=sd(gs_max), sd_sem_fijo=sd(gs_fijo),
       n_train=length(r_tr), n_pos=sum(ds$clase01[r_tr]), n_b2=sum(cl_te=="BAJA+2"))
}

FOLDS <- rbind(data.table(T=PRM$folds,h=2L,tipo="gap1"),
               data.table(T=PRM$folds_gap0[!is.na(PRM$folds_gap0)],h=1L,tipo="gap0"))
cache <- list()
res_wf <- rbindlist(lapply(PRM$estrategias, function(est){
  cat(sprintf("\n########## ESTRATEGIA: %s ##########\n", est))
  rbindlist(lapply(seq_len(nrow(FOLDS)), function(i){
    T<-FOLDS$T[i]; h<-FOLDS$h[i]; tipo<-FOLDS$tipo[i]
    mtr <- meses_de_estrategia(est,T,meses_disp,h)
    clave <- paste(T,tipo,paste(mtr,collapse="-"))
    cat(sprintf("-- %s | fold test=%d (%s) | %d meses --\n", est, T, tipo, length(mtr)))
    t0<-Sys.time()
    if (is.null(cache[[clave]])) cache[[clave]]<<-entrena_predice(mtr,T) else cat("   (mismos meses: reuso)\n")
    r <- cache[[clave]]
    cat(sprintf("   train %d (%d pos) | B2 %d -> AUC %.5f | gan_max %.1f M | gan@%d %.1f M | %.1f min\n",
                r$n_train,r$n_pos,r$n_b2,r$auc,r$gan,PRM$corte_fijo,r$gan_fijo,
                as.numeric(difftime(Sys.time(),t0,units="mins"))))
    data.table(estrategia=est, test=T, tipo=tipo, meses_train=length(mtr), auc=round(r$auc,5),
               gan_max_M=round(r$gan,1), envios=r$envios, gan_fijo_M=round(r$gan_fijo,1),
               n_train=r$n_train, n_pos=r$n_pos, sd_semilla_fijo_M=round(r$sd_sem_fijo,2))
  }))
}))

ref <- res_wf[estrategia=="expansiva", .(test,tipo,gfijo_ref=gan_fijo_M)]
res_wf <- merge(res_wf, ref, by=c("test","tipo"), all.x=TRUE)
res_wf[, dif_fijo_M := round(gan_fijo_M-gfijo_ref,1)][, gfijo_ref:=NULL]
cat("\n=== RESULTADO POR FOLD ===\n"); print(res_wf)
resumir <- function(x) x[, .(folds=.N, gan_fijo_media_M=round(mean(gan_fijo_M),1),
  dif_fijo_vs_exp_M=round(mean(dif_fijo_M),1), folds_gana_a_exp=sum(dif_fijo_M>0),
  auc_media=round(mean(auc),5), envios_medio=round(mean(envios))), by=estrategia][order(-dif_fijo_vs_exp_M)]
r1<-resumir(res_wf[tipo=="gap1"]); r2<-resumir(res_wf[tipo=="gap1" & test!=202105L])
cat("\n=== RESUMEN gap1 ===\n"); print(r1)
cat("\n=== RESUMEN gap1 sin 202105 ===\n"); print(r2)
fwrite(res_wf, file.path(PRM$salida,"etiqueta_folds.csv"))
fwrite(r1, file.path(PRM$salida,"etiqueta_resumen_gap1.csv"))
fwrite(r2, file.path(PRM$salida,"etiqueta_resumen_gap1_sin202105.csv"))
if (any(res_wf$tipo=="gap0")) { r0<-resumir(res_wf[tipo=="gap0"])
  cat("\n=== RESUMEN gap0 ===\n"); print(r0); fwrite(r0, file.path(PRM$salida,"etiqueta_resumen_gap0.csv")) }
if (nzchar(PRM$bucket)) for (f in list.files(PRM$salida, pattern="\\.csv$"))
  system(sprintf("gcloud storage cp %s %s/dmeyf_comp02/meses_etiqueta/%s >/dev/null 2>&1", file.path(PRM$salida,f), PRM$bucket, f))
cat("DONE_COMP02_MESES_ETIQUETA\n")
