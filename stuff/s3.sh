cat <<EOF >tmp.f
             module world_info
             integer  (kind=4), save :: niter
        common/task_where/
     1 cnames_tasks(0:98192),ntasks,nnodes,n2task(0:98192),
     1 cna2(0:98192)
        parameter( iclen=48)
        character*(ICLEN) cnames_tasks
        character*(ICLEN) cna2
             integer ktasks,knodes
             save ktasks,knodes
             end module world_info
             module stuff
             use world_info
             end module stuff
             program atest
c   Test several metrics of node performance.
c      
c   1.  Test memory allocate performance and balance
c   2.  Test memory stream performance   and balance
c   3.  Test matrix multiply performance and balance
c       tests 1-3 issue a summary for every task that
c       is slow or a message that all tasks performed
c       about the same.
c 
c   4.  Test switch interface performance.   This
c       comprises most of the code. 
c   test performance of all nodes in MPI_COMM_WORLD.   
c   replace mpi-alltoall with an instrumented point to
c   point implementeation which measures the performance
c   of every point to point receive  for a total of ntasks**2
c   permutations.  The operation is done 40 times and
c   incremental and average point to point statistics are
c   collected and written to output files for later analysis.
c   For odd <-> even node exchanges, the sends and receives
c   are blocking giving more precise times.
c   for even <-> even and odd <-> odd transfers,
c   the sends are nonblocking and the receives are blocking.
c   these are not as precise because of variable send
c   activity while the recieve is progressing.  
c
c   rates with the blocking send <-> receive transfers
c   are measured at the receive only.    rates with
c   the nonblocking send blocking receive are measured

c
c   to clear ambiguity,  the ntasks,ntasks node pair arrays
c   are all (nfrom,nto).   Summing across the first index
c   indicates receive  rates on one node from all other nodes.
c   Summing across the second index indicates receive 
c   rates on all nodes from the send originating on one node.
                use stuff
              include "mpif.h"
               character*24 whatami,what_are_you
             real , allocatable :: buf(:),buf2(:)
               integer(kind=8) imem_check_size
              real(kind=8) wrtc,t1,t2,ta,tb,tc,tbarr_time,tw
              real(kind=8), allocatable :: tbarr_times(:),work_times(:)
              real thresh_alloc,thresh_stream,thresh_mult
             call mpi_init(ier)
c  set domain size.  The numerator is the number
c  of bytes exchanged between each node and
c  all others.  The denominator is set to eight
c  to divide this into two arrays of four byte words.
              thresh_alloc=1.3
              thresh_stream=1.3
              thresh_mult=1.1
              idomain=131072000/8
              idomain=131072000/8
              idomain=10485760/8
c  initialize the mapping of task number to remote node name.
              call mhosts(ktasks,knodes)
                 print *,' THERE ARE ',knodes, ' NODES'
                ratio_nodes=knodes/(ktasks+0.00)
              imem_check_size=2048576000*ratio_nodes
c  check MEMORY INITIALIZE  RATE
             ta=wrtc()
             call memgrab(imem_check_size)
             rmbytes=imem_check_size/1048576.
             t1=wrtc()
             call mpi_barrier(mpi_comm_world,ier)
             t2=wrtc()
             tbarr_time=t2-t1 
             tc=t2-ta
             tw=t1-ta
             allocate(tbarr_times(ktasks),work_times(ktasks))
             call mpi_gather
     1 (tbarr_time,1,mpi_real8,
     1 tbarr_times,1,mpi_real8,
     1 0,mpi_comm_world,ier)
             call mpi_gather
     1 (tw,1,mpi_real8,
     1 work_times,1,mpi_real8,
     1 0,mpi_comm_world,ier)
cgwv new code to print stream rates
              if(mype()  .eq. 0) write(9010)tbarr_times
c  check for significant barrier time
        
        if(mype() .eq. 0.) then
c   test 1
               work_max=maxval(work_times)
               work_min=minval(work_times)
               ratio=work_max/work_min
               rmin=rmbytes/work_max
               rmax=rmbytes/work_min
               
               summ=0
              do k=1,ktasks
              summ=summ+tbarr_times(k)
              end do
              time_mean_barr=summ/ktasks
c  look for individual slow tasks.
              tbarr_max=maxval(tbarr_times)
                   print *,tbarr_max,'  MAX ALLOC     BARRIER'
               if (work_max/work_min  .lt. thresh_alloc) then
       print 751,work_max,work_min,ratio,rmin,rmax
 751   format('GOOD ALLOC BALANCE maxtime = ',f10.5,' mintme = ', f10.5,
     1 ' ratio = ',f8.2,' min and max rates are ',2f10.2,' mb/sec')
           print *,' ALL ALLOCATE TASKS WERE WITHIN 30% RUNTIME '
              else
              print 752, work_max,work_min,ratio,rmin,rmax
 752   format('BAD  ALLOC BALANCE maxtime = ',f10.5,' mintme = ', f10.5,
     1 ' ratio = ',f8.2,' min and max rates are ',2f10.2,' mb/sec')
              do k=1,ktasks
              if(tbarr_times(k) .gt. tc/10. ) then
c              print 707,tbarr_times(k),what_are_you(k-1),
c     1work_times(K),k-1
c     1 ,tbarr_times(k)/work_times(k)
 707   format(' SIGNIFIANT ALLOC    BARRIER TIME OF ',f10.5 ,
     1  '  ON ',a24,2x, 'ALLOC TIME IS ',f10.5,' TASK ',I5,
     1 ' barrier/work = ',f9.5)
                continue
              else
             print 709,tbarr_times(k),what_are_you(k-1),
     1 work_times(k),k-1
 709   format(' SLOW   ALLOC   ,  BARRIER TIME OF ',f10.5 ,
     1  '  ON ',a24,2x, 'ALLOC TIME IS ',f10.5,' TASK ',I5)
               endif
              end do
              endif
              endif
          if
     1 (time_mean_barr .gt. (tc/10. ) .and. mype() .eq. 0
     1 .and. work_max/work_min  .gt. thresh_alloc  ) then
             do k=1,ktasks
              if( tbarr_times(k) .lt. ( time_mean_barr*0.5  ) )  then
           print *, ' SLOW ALLOC   TASK ',k-1,' on ',what_are_you(k-1)
                print 1018,time_mean_barr,tbarr_times(k),tc,
     1 rmbytes/(tc-tbarr_times(k)),'MB/sec.'
              endif
              end do
                 print 1019,tbarr_times 
              else
      if(mype() .eq. 0)print 1087,
     1' ALL TASKS ALLOCATED  MEM AT ABOUT SAME RATE ',
     1 ' barrier time and total time =',time_mean_barr,tc,' rate =',
     1 rmbytes/tc ,'MB/sec.' 
              endif
c END CHECK OF MEMORY INITIALIZE
c  check MEMORY STREAM  RATE
             if(mype() .eq. 0) print *
             if(mype() .eq. 0) print *,' END  INITIAL ALLOCATE CHECK'
             if(mype() .eq. 0) print *
             do iter=1,3
          if(mype() .eq. 0)
     1   print *,' BEGINNING STREAM TEST ITERATION, ',iter
             ta=wrtc()
             call memgrab(imem_check_size)
             t1=wrtc()
             tw=t1-ta
             call mpi_barrier(mpi_comm_world,ier)
             t2=wrtc()
             tbarr_time=t2-t1
             tc=t2-ta
             call mpi_gather
     1 (tbarr_time,1,mpi_real8,
     1 tbarr_times,1,mpi_real8,
     1 0,mpi_comm_world,ier)
             call mpi_gather
     1 (tw,1,mpi_real8,
     1 work_times,1,mpi_real8,
     1 0,mpi_comm_world,ier)

              if(mype()  .eq. 0) write(9011)tbarr_times
c  check for significant barrier time
        if(mype() .eq. 0.) then
c   test 1
               work_max=maxval(work_times)
               work_min=minval(work_times)
               ratio=work_max/work_min
               rmin=rmbytes/work_max
               rmax=rmbytes/work_min

               summ=0
              do k=1,ktasks
              summ=summ+tbarr_times(k)
              end do
              time_mean_barr=summ/ktasks
c  look for individual slow tasks.
              tbarr_max=maxval(tbarr_times)
                   print *,tbarr_max,'  MAX STREAM    BARRIER'
               if (work_max/work_min  .lt. thresh_stream) then
       print 753,work_max,work_min,ratio,rmin,rmax
 753  format
     1 ('GOOD STREAM BALANCE maxtime = ',f10.5,' mintme = ', f10.5,
     1 ' ratio = ',f8.2,' min and max rates are ',2f10.2,' mb/sec')
           print *,' ALL STREAM   TASKS WERE WITHIN 30% RUNTIME '
              else
              print 754, work_max,work_min,ratio,rmin,rmax
 754   format
     1 ('BAD  STREAM BALANCE maxtime = ',f10.5,' mintme = ', f10.5,
     1 ' ratio = ',f8.2,' min and max rates are ',2f10.2,' mb/sec')

              do k=1,ktasks
              if(tbarr_times(k) .gt. tc/10. ) then
c              print 807,tbarr_times(k),what_are_you(k-1),
c     1work_times(K),k-1
c     1 ,tbarr_times(k)/work_times(k),rmbytes/work_times(k)
 807   format(' SIGNIFIANT STREAM   BARRIER TIME OF ',f10.5 ,
     1 '  ON ',a24,2x, 'STREAM TIME IS ',f10.5,' TASK ',I5,
     1 ' barrier/work = ',f9.5,' STREAM RATE =',f10.3,' MB/SEC')
              continue
              else
             print 809,tbarr_times(k),what_are_you(k-1),
     1 work_times(k),k-1,rmbytes/work_times(k)
 809   format(' SLOW   STREAM  ,  BARRIER TIME OF ',f10.5 ,
     1  '  ON ',a24,2x, ' STREAM TIME IS ',f10.5,' TASK ',I5,
     1 ' STREAM RATE = ',f10.3,' MB/SEC')
               endif
              end do
              endif
              endif

               summ=0
              do k=1,ktasks
              summ=summ+tbarr_times(k)
              end do
              time_mean_barr=summ/ktasks
        if
     1 (time_mean_barr .gt. (tc/10. ) .and. mype() .eq. 0  
     1  .and. work_max/work_min  .gt. thresh_stream) then
             do k=1,ktasks
              if( tbarr_times(k) .lt. ( time_mean_barr*0.5  ) )  then
           print *, ' SLOW STREAM  TASK ',k-1,' on ',what_are_you(k-1)
                print 1018,time_mean_barr,tbarr_times(k),tc,
     1 rmbytes/(tc-tbarr_times(k))
              endif
              end do
                 print 1019,tbarr_times
              else
      if(mype() .eq. 0)print 1087,
     1' ALL TASKS STREAMED  MEM AT ABOUT SAME RATE ',
     1 ' barrier time and total time =',time_mean_barr,tc,
     1 ' rate = ',rmbytes/(tc-tbarr_times(1)),' MB/sec.'
 1087    format(a50,a35,2(f7.2,1x),a8,f7.2,a8)
              endif
            if(mype() .eq. 0)
     1 print *,' END MEMORY STREAM TEST INTERATION ',iter
             end do
             if(mype() .eq. 0) print *
             if(mype() .eq. 0) print *,' END MEMORY STREAM TEST'
             if(mype() .eq. 0) print *
             if(mype() .eq. 0) print *,' BEGIN MULTIPLY TEST'
c  CHECK MATRIX MULTIPLY TIMES
             ta=wrtc()
             call multiply()
             call multiply()
             call multiply()
             call multiply()
             t1=wrtc()
             call mpi_barrier(mpi_comm_world,ier)
             t2=wrtc()
             tbarr_time=t2-t1
             tc=t2-ta
             tw=t1-ta
             call mpi_gather
     1 (tbarr_time,1,mpi_real8,
     1 tbarr_times,1,mpi_real8,
     1 0,mpi_comm_world,ier)
             call mpi_gather
     1 (tw,1,mpi_real8,
     1 work_times,1,mpi_real8,
     1 0,mpi_comm_world,ier)

              if(mype() .eq. 0) write(9012)tbarr_times
c  check for significant barrier time
               summ=0
        if(mype() .eq. 0.) then
c   test 1
               work_max=maxval(work_times)
               work_min=minval(work_times)
               ratio=work_max/work_min
               rmin=rmbytes/work_max
               rmax=rmbytes/work_min


              do k=1,ktasks
              summ=summ+tbarr_times(k)
              end do
              time_mean_barr=summ/ktasks
c  look for individual slow tasks.
              tbarr_max=maxval(tbarr_times)
                   print *,tbarr_max,'  MAX MULTIPLY  BARRIER'
               if (work_max/work_min  .lt. thresh_mult) then
       print 755,work_max,work_min,ratio
 755  format
     1 ('GOOD MULT   BALANCE maxtime = ',f10.5,' mintme = ', f10.5,
     1 ' ratio = ',f8.2)
          else
cdccc              if (tbarr_max .lt. tc/10. ) then
           print *,' ALL MULT     TASKS WERE WITHIN 10% RUNTIME '
!              else
              print 756, work_max,work_min,ratio
 756   format
     1 ('BAD  MULT   BALANCE maxtime = ',f10.5,' mintme = ', f10.5,
     1 ' ratio = ',f8.2)


c              if (tbarr_max .lt. tc/10. ) then
           print *,' ALL MULTIPLY TASKS WERE WITHIN 10% RUNTIME '
c              else
              do k=1,ktasks
              if(tbarr_times(k) .gt. tc/10. ) then
c              print 907,tbarr_times(k),what_are_you(k-1),
c     1work_times(K),k-1
c     1 ,tbarr_times(k)/work_times(k)
                continue
 907   format(' SIGNIFIANT MULTIPLY BARRIER TIME OF ',f10.5 ,
     1  '  ON ',a24,2x, 'MULT TIME IS ',f10.5,' TASK ',I5,
     1 ' barrier/work = ',f9.5)
              else
             print 909,tbarr_times(k),what_are_you(k-1),
     1 work_times(k),k-1
 909   format(' SLOW   MULTIPLY,  BARRIER TIME OF ',f10.5 ,
     1  '  ON ',a24,2x, 'MULT TIME IS ',f10.5,' TASK ',I5)
               endif
              end do
              endif
              endif
        if
     1 (time_mean_barr .gt. (tc/10. ) .and. mype() .eq. 0
     1  .and. work_max/work_min  .gt. thresh_mult ) then
              do k=1,ktasks
              if( tbarr_times(k) .lt. (time_mean_barr*0.5) )  then
           print *, ' SLOW MULTIPLYING TASK ',k-1,' on ',
     1what_are_you(k-1)
                print 1018,time_mean_barr,tbarr_times(k),tc
 1018    format( ' mean and this task  barrier time',2f10.3,
     1 ' total time = ',f8.3,' rate = ',f8.3,a8)
 1019     format(' all tasks barrier times ',20f5.2)
              endif
              end do
                 print 1019,tbarr_times
              else
      if(mype() .eq. 0)print 1087,
     1' ALL TASKS MULTIPLIED  AT ABOUT SAME RATE ',
     1 ' barrier time and total time =',time_mean_barr,tc 
              endif
c
c CHECK SWITCH INTERFACE BANDWIDTHS
             nrank=mype()
             ntasks=ktasks
             len=idomain/ntasks
             rlen=len
             allocate(buf(len*ntasks),buf2(len*ntasks) )
      if(nrank .eq. 0) print 187,
     1'  SIZE OF BUF and bufsa in MB ',rlen*ntasks*8/1048576., 
     1 rlen*ntasks*(ntasks/knodes)*8/1048576.,
     1 ntasks,knodes 
 187  format(a,x,2f10.1,6i14)
              do k=1,len*ntasks
             buf(k)=k
              end do
                 if(nrank .eq. 0) write(9013,901) 4*len
901    format(i9, ' MESSAGE LENGTH ')
              close(9013)
                 call mpi_barrier(mpi_comm_world,ier)
             t1=wrtc()
             
             call mpi_alltoall(buf,len,mpi_real,
     1 buf2,len,mpi_real,
     1 mpi_comm_world,ier)
             t2=wrtc()
             if(mype() .eq. 0) print 501,t2-t1
 501      format(' STARTUP CHECK FOR MPI_ALLTOALL ',f10.3,' SECONDS')
           do k=1,4
              niter=k
              if(mype()  .eq. 0) print 876,k
 876    format(' CALLING ALLTOALL ITERATION ', i5)
             call alltoallx(buf,len,mpi_real,
     1 buf2,len,mpi_real,
     1 mpi_comm_world,ier)            
c                call system(' sleep 50')
                end do
               if(mype() .eq. 0)  print *,' ENDING '
              call mpi_finalize(ier)
               stop
                  end
c******************************************************************************
        SUBROUTINE alltoallx
     1      (buf,len,itype,buf2,len2,itype2,idud,ier)
              use stuff
              include "mpif.h"
              real(kind=8) wrtc,t1,t2,ta,tb,tisend,gwvtime,real_time
              common/junkpp/pad(10000),t1,pad2(10000)
             dimension buf(1)
             dimension nstatus(MPI_STATUS_SIZE),nstat2(MPI_STATUS_SIZE)
             character*24 what_are_you
             dimension buf2(1)
             save icount
c local stats
             real, allocatable :: rrateb(:),rrate(:)
c all stats

             real, allocatable :: rrate_all(:,:),rrates_all(:,:)
             real, allocatable :: rrateb_all(:,:),rratesb_all(:,:)
             save rratesb_all rrates_all
c allocate sum arrays
              if(allocated(rrates_all)) then
                 continue
               else
               allocate (rrates_all(0:ntasks-1,0:ntasks-1))
               allocate (rratesb_all(0:ntasks-1,0:ntasks-1))
               rtasks=ntasks
               rrates_all=0
               rratesb_all=0
               endif
                rtime=0
             call mpi_comm_rank(mpi_comm_world,nrank,ier)
             call mpi_comm_size(mpi_comm_world,ntasks,ier)
              if(rtasks*rtasks*8*knodes/1048576112 .gt. 230 ) then
               print *,' ALLTOALL BUFS TOO LARGE.. EXITING'
               call system (' sleep 20 ')
               return
              endif
        if(nrank .eq. 0) 
     1 print *,rtasks*rtasks*8*knodes/1048576112,
     1 ' ALLTOALL STATBUF GB EACH NODE'
             if (mod(ntasks,2) .ne. 0)  then
             print *,' TASK COUNT OF ',ntasks,'  NOT EVEN,  STOPPING'
                call mpi_finalize(ier)
                stop 240
                endif
              allocate( rrate(0:ntasks-1) )
              allocate( rrateb(0:ntasks-1) )
              allocate( rrate_all(0:ntasks-1,0:ntasks-1))
              allocate(rrateb_all(0:ntasks-1,0:ntasks-1))
                   icount=0
               rrateb=0
               rrate=0
               rrate=0
 101    format(f10.1)
                t1=wrtc()
c  loop over tasks
              ebsum=0
              ttsum=0
              do n_shft=0,ntasks-1
              nfrom=nrank-n_shft
              nto=nrank+n_shft
              if(nto .gt. ntasks-1) nto=nto-ntasks
              if(nfrom .lt.  0) nfrom=nfrom+ntasks
               nt_shift=nto*len+1
               nf_shift=nfrom*len+1
               call mpi_barrier(mpi_comm_world,ier)
c   EVEN <-> ODD TASK PAIRS
            IF (mod(n_shft,2) .gt. 9999) THEN  ! odd even comms
c            IF (mod(n_shft,2) .gt. 0) THEN  ! odd even comms
c    odd tasks send first
                  if(mod(nrank,2) .gt. 0) then   ! odd task
              call mpi_ssend
     1 (buf(nt_shift),len,itype   ,nto,nrank,
     1 mpi_comm_world,ier)
               ta=wrtc()
              call mpi_recv
     1( buf2(nf_shift),len,itype   , nfrom,nfrom,mpi_comm_world,
     1nstatus,
     1 ier)
               tb=wrtc()
                ELSE                           ! even task
c  even tasks. receive first
               ta=wrtc()
              call mpi_recv
     1( buf2(nf_shift),len,itype   , nfrom,nfrom,mpi_comm_world,
     1nstatus,
     1 ier)
               tb=wrtc()
              call mpi_ssend
     1 (buf(nt_shift),len,itype   ,nto,nrank,
     1 mpi_comm_world,ier)

                endif       !  end odd even branch.
                  brate=len*4/(tb-ta)
                  rate_mbytes=brate/1048576
                  if(rate_mbytes .lt. 1.) then
      print 198, rate_mbytes,nfrom,mype() ,what_are_you(nfrom),
     1 what_are_you(mype()),niter
 198    format(' SLOW TRANSFER OF ',f10.2,' MB/sec BETWEEN ',i5,' and '
     1 ,i5,2x 
     1 ,2a24,' ITERATION ',i10)
       endif
                 rrate(nfrom)=rate_mbytes
                 rrateb(nfrom)=rate_mbytes
c  end odd<-->even pairing.   Even below just does noblocking sends
c  and blocking receives.                      
c *************************************************************
c *************************************************************
c *************************************************************
c *************************************************************
c *************************************************************
c  even <->even tasks,  nonblocking send, blocking receive
c
          ELSE   !  even even and odd odd comms.  Just use nonblocking: blocking coupling
              tisend=wrtc()
              call mpi_isend
     1 (buf(nt_shift),len,itype   ,nto,nrank,
     1 mpi_comm_world,ireq,ier)
               ta=wrtc()
                brate=len*4/(ta-tisend)
              call mpi_recv
     1( buf2(nf_shift),len,itype   , nfrom,nfrom,mpi_comm_world,
     1nstatus,
     1 ier)
c   wait here maximizes the impact of another transfer
c   on the remote task
cgwvnew              call mpi_wait(ireq,istat,ier)
               tb=wrtc()
                  brate=len*8/(tb-tisend)
                  ttsum=ttsum+(tb-tisend)
                  etime=tb-tisend
                  rate_mbytes=brate/1048576
                  if(rate_mbytes .lt. 10.) then
      print 198, rate_mbytes,nfrom,mype() ,what_are_you(nfrom),
     1 what_are_you(mype()),niter
           endif
                 rrate(nfrom)=rate_mbytes
                      call mpi_wait(ireq,nstat2,ier)
c  wait here minimizes the impact of another transfer on the
c  remote task on the timing on this task 
          ENDIF 
c  end of this exchange pair whether even:odd or  
c  even:even and odd:odd
               ta=wrtc()
               call mpi_barrier(mpi_comm_world,ier)
               tb=wrtc()
               exchange_barrier_time=tb-ta
               ebsum=ebsum+exchange_barrier_time
c         if (exchange_barrier_time .gt. 10*etime .and. mype() .eq. 1 )
c     1print 875,'SIGNIFICANT BARRIER WAIT ',exchange_barrier_time,etime
c                if (exchange_barrier_time .le. 10*etime)
c     1 print 875,'ISIGNIFICANT BARRIER WAIT '
c     1 ,exchange_barrier_time,etime
875    format(a25,1x,f12.7,f12.7)
         
              end do
              if(mype() .eq. 1) print 877,ebsum,ttsum,ebsum/ttsum
 877  format(' ITERATION BARRIER AND TRANSFER TIMES ',2f10.3,f10.3)
c***************************************************************************
c  end of  all exchanges.  all2all operation complete.  below 
c  is  stats collection
                t2=wrtc()
                    gwvtime=t2-t1
                 call mpi_allgather(rrate,ntasks,mpi_real,
     1  rrate_all,ntasks,mpi_real,mpi_comm_world,ier)
                 call mpi_allgather(rrateb,ntasks,mpi_real,
     1  rrateb_all,ntasks,mpi_real,mpi_comm_world,ier)
                   rrates_all=rrates_all+rrate_all
                   rratesb_all=rratesb_all+rrateb_all
                   if(nrank .eq. 0) then
                   write(9001) ntasks,rrate_all
                   write(9002) ntasks,rrates_all
                   write(9003) ntasks,rrateb_all
                   write(9004) ntasks,rratesb_all
                   endif
                   icount=icount+1
              deallocate(rrate_all)
              deallocate (rrateb_all)
               deallocate(rrate)
               deallocate(rrateb)
 118    format(80f8.1,2x,a24)
c  call REAL m 21687976pi_alltoall below to compare time with the
c   point to point implementation above.
               t1=wrtc()
               call mpi_alltoall
     1(buf,len,itype,buf2,len,itype,mpi_comm_world,ier)
               t2=wrtc()
               real_time=t2-t1
               arate=(len*8*ntasks/1048576.)/(t2-t1)
               tasks_per_node=(ntasks/(knodes+0.0))
               print  *,'   KNODES 2 check ',knodes,tasks_per_node
       if(nrank .eq. 0) then
       print 1099,
     1 arate,arate*tasks_per_node,arate*ntasks*0.5,real_time,gwvtime
 1099   format('REAL METRICS TASK RATE = '
     1 ,f10.1,'mb/sec  NODE RATE =',f8.1,
     1  ' mb/sec BISECTION RATE =',f12.2,
     1 ' mb/sec, all2all & gwvall2all took ',2f8.1,' SEC')
                endif
               return
              end 
      function mype()
       use mpi
      call MPI_COMM_RANK(MPI_COMM_WORLD,NRANK,IERR)
      IF (IERR .NE. 0) PRINT *,' ERROR IN MYPE stat is',ierr
      IF (IERR .NE. 0) write(0,*) ' ERROR IN MYPE stat is ', ierr
      mype=NRANK
      return
      end
        subroutine mhosts(kktasks,kknodes)
        use stuff
        include "mpif.h"
         character*48  where_are_you, what_are_you,carg,whatami,
     1 carg0,what_node_are_you,cnames
        character*256 cname256
        cna2='xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx'
        call MPI_COMM_RANK(MPI_COMM_WORLD,nrank,ier)
        call MPI_COMM_SIZE(MPI_COMM_WORLD,ntasks,ier)
        call MPI_GET_PROCESSOR_NAME(cname256,ilen,ier)
        cnames=cname256(1:ICLEN)
        call MPI_ALLGATHER(cnames,iclen,MPI_CHAR,
     1  cnames_tasks,iclen,MPI_CHAR,MPI_COMM_WORLD,ier)
        call MPI_COMM_SIZE(MPI_COMM_WORLD,ntasks,ier)
         if(nrank .eq. 0) write(9000) cnames_tasks
        nnodes=0
        do k=0,ntasks-1
        
        cnames=cnames_tasks(k)
        if(nrank .eq. 0) print *,' ---------- NEXT ITER ',k,nnodes
        if(nrank .eq. 0) print 167, '>',cnames,'< ',k
        if(nrank .eq. 0) print 167, '>>',trim(cnames),'<< ',k
 167    format(3a,i10)
        do l=0,ntasks-1
        if(cnames .eq. cna2(l))then
        if(nrank .eq. 0)   print 177,cnames, ' CNAME TEST',l,k
 177    format(a,a,i10,i10) 
         go to 19
        endif
        if(cna2(l)(1:24) .eq.  'xxxxxxxxxxxxxxxxxxxxxxxx') then
         if(nrank .eq. 0) print 198,nnodes,l,k,
     1 '>', cnames,'< CNAME TEST>',cna2(nnodes)(1:48),'<'
 198   format(3i5,a,a,a,a,a,a,a,a)
        cna2(nnodes)=cnames
        nnodes=nnodes+1
        go to 19
        endif
        end do
 19     continue
        end do
        ktasks=ntasks
        knodes=nnodes
          print *,' NNODES IS ',knodes
        kknodes=nnodes
        kktasks=ntasks
               n2task=0
         do l=0,ntasks-1
         do k=0,knodes-1
             cnames=cnames_tasks(l)
            if (cnames .eq. cna2(k )) then
         n2task(l)=k
             go to 29
               endif
         end do
 29      continue
         end do
          print *,' KKNODES IS ',kknodes
        return
        end
        function what_are_you(itask)
            use stuff
        character*24 what_are_you
        what_are_you=cnames_tasks(itask)
        return
        end
        function what_node_are_you(ktask)
        use stuff
        character*24 what_node_are_you
        what_node_are_you=cna2(ktask)
        return
        end
        function nodenum(itask)
          use stuff
          integer nodenum
          nodenum=n2task(itask)
        return
        end
        function whatami()
        use stuff
        character*24 whatami
        call MPI_COMM_RANK(MPI_COMM_WORLD,nrank,ier)
        whatami=cnames_tasks(nrank)
        return
        end
           function std(a,n)
           dimension a(n)
           real(kind=8) sum,ssum,sumr,a
           sumr=0
            num=0
           do k=1,n
           if(a(k) .gt. 0) then
           sumr=sumr+a(k)
                num=num+1
            endif
            end do
            e_mean=sumr/num
           sum=0
           ssum=0
           num=0
           if(n .lt. 2) then
            std=0
            print *,'n= ',n,
     1 ' std deviation not defined for less than two values '
            return
           endif
           do k=1,n
c           if(a(k) .gt. 0  .and. a(k) .lt. e_mean*99.5) then
           if(a(k) .gt. 0) then
           sum=sum+a(k)
             num=num+1
           endif
           end do
           rmean=sum/num
           do k=1,n
c           if(a(k) .gt. 0  .and. a(k) .lt. e_mean*99.5) then
           if(a(k) .gt. 0) then
           ssum=ssum+((a(k)-rmean)**2)
           endif
           end do
           std=sqrt(ssum/(num-1))
           return
           end
        subroutine multiply()
       parameter(k=2000,m=2000,n=2000)
       dimension a(m,k),b(k,n),c(m,n)
       real(kind=8) a,b,c,alpha,beta
       alpha=1.0
       beta=1.0
       lda=m
       ldb=k
       ldc=n
       a=5
       b=4
       c=1
       do nn=1,2
       t1=timef()
!       print *,'call DGEMM('n','n',m,n,k,alpha,a,lda,b,ldb,beta,c,ldc)'
       call DGEMM('n','n',m,n,k,alpha,a,lda,b,ldb,beta,c,ldc)
       t2=timef()
       end do
       return
       end
       subroutine memgrab(ix)
       real, allocatable :: v(:)
        integer(kind=8) ix
        real(kind=8) wrtc,t1,t2
          t1=wrtc()
       ix4=ix/4 
       allocate (v(ix4))
       v=5
         t2=rtc()
         if(mype() .eq. 0) print 101,ix/1048576,t2-t1
 101    format(' grabbed ',i5,' mbytes in ',f7.4, ' seconds')
       call sub(v,ix4)
       deallocate (v)
       return
          end
         subroutine sub(a,ix)
         dimension a(ix)
c           if(mype() .eq. 3) call system (' sleep 1 ')
          return 
             end 
               function wrtc
              use mpi
             real*8 wrtc
             wrtc=mpi_wtime()
             return
               end
EOF
ftn     -mkl  -traceback -g   tmp.f -o ../bin/s3.x  
#mpif  tmp.f -L /usrx/local/mpi_trace/lib -qsmp=noauto  -lmpitrace_smp -o ../bin/sbind.x
