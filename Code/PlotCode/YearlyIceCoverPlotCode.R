if (export_plots_to_plots_folder) {
  plotname=   file.path(plot_dir,"yearly_ice_cover.pdf")
  pdf(file=plotname, height = 1.2 * ceiling((last_year - first_year + 1) / 10), width = 9, paper = "special") # 5 rows (height 6) for 1973-2022
}
  par(mfrow = c(ceiling((last_year - first_year + 1) / 10), 10)) # 5 x 10 for 1973-2022; a row per extra 10 winters
  par(oma = c(6,5,1,4))
  par(mar = c(0,0,0,0))
  for (i in first_year:last_year){ #TU
    yr.index=array(NA)
    count=1
    for (j in 1:length(daily.ice$day_number)){
      if(daily.ice$year[j]==i){
        yr.index[count]=j
        count=count+1
      }
    }
    plot(daily.ice$day_number[yr.index],daily.ice$ice[yr.index], type = "l",xlim = c(0, 210),ylim = c(0, 120), axes=FALSE, xlab=''); box()
    lines(daily.ice$day_number[yr.index],daily.ice$avg10day_ice[yr.index], col = "red")
    abline(h = 90, col = "blue")
    text(x=175,y=110,i, cex = 0.9)
    if((i-1983)%%20==0){
      axis(2,at=c(0,20,40,60,80,100),labels=c(0,20,40,60,80,100))
    }
    if((i-1982)%%20==0){
      axis(4,at=c(0,20,40,60,80,100),labels=c(0,20,40,60,80,100))
    }
    if(i > last_year - 10 && (last_year - i) %% 2 == 1){ # bottom panel of every other column (2013, 2015, ... 2021 for 2022)
      axis(1, at = seq(2, 180, 30), labels = c("D","J","F","M","A","M"))
    }
    if(i==1993){
      mtext("Ice cover area (%)",2,line=3.5)
    }
  }
  
  if (export_plots_to_plots_folder) {
    dev.off() 
    
  }
