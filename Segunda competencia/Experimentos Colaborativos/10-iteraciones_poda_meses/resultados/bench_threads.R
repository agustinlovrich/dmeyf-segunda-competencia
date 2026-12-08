suppressMessages({library(data.table); library(lightgbm)})
pars <- list(max_bin=31L, min_data_in_leaf=0L, feature_pre_filter=FALSE, verbosity=-100L)
d <- lgb.Dataset("C:/Users/agust/Downloads/comp02_fe762/pool_train.bin", params=pars); lgb.Dataset.construct(d)
for (nt in c(8L, 16L, 12L)) {
  p <- list(objective="binary", boosting="gbdt", boost_from_average=TRUE, feature_pre_filter=FALSE, force_row_wise=TRUE,
            deterministic=TRUE, num_threads=nt, verbosity=-100L, max_bin=31L, min_data_in_leaf=0L, feature_fraction=0.5,
            feature_fraction_bynode=0.2, learning_rate=0.005, num_leaves=256L, min_sum_hessian_in_leaf=0.04692781, seed=467473L)
  t0 <- Sys.time(); m <- lgb.train(params=p, data=d, nrounds=100L, verbose=-1L)
  cat(sprintf("threads %d: %.1f s / 100 arboles\n", nt, as.numeric(difftime(Sys.time(), t0, units="secs"))))
}
