! Distributed Barnes-Hut N-body simulation with MPI (course exercise 2).
!
! Reads the simulation setup from the file given as the first command-line
! argument, and writes the positions of all the particles to output.dat.
! The formats of both files are the same as in ex2.f90. The units are
! chosen so that the gravitational constant G = 1.
!
!   make
!   mpirun -np 4 ./ex2_mpi input.dat
!
! Every rank reads the input and keeps all the particles, which are divided
! into blocks of consecutive particles, one block for each rank. In every
! time step, each rank:
!
!   1. kicks and drifts the particles of its own block,
!   2. gathers the new positions of all the particles with mpi_allgatherv,
!   3. builds the whole tree, and computes the accelerations of its own
!      particles only,
!   4. kicks the particles of its own block.
!
! The velocities and the accelerations are correct only for the particles
! of the own block, as the other ranks do not need them. Only rank 0 writes
! the output.
program ex2_mpi
  use iso_fortran_env, only: error_unit
  use mpi_f08
  use particle
  use barnes_hut
  implicit none

  ! For reading and writing
  integer :: u_in, u_out, ios       ! file units and I/O status
  character(len=256) :: fname       ! name of the input file
  character(len=200) :: msg         ! error message
  character(len=*), parameter :: fmt_row = '(*(es15.7e2,1x))'

  integer :: i, n, step, n_steps, out_every
  real(dp) :: dt, dt_out, t_end, t
  type(particle3d), allocatable :: part(:)   ! all the particles
  type(vector3d), allocatable :: a(:)        ! their accelerations
  
  ! For time control
  real(dp) :: t0, t1 

  ! For MPI
  integer :: rank, n_ranks, k
  integer :: i1, i2                      ! first and last particle of this rank
  integer, allocatable :: counts(:)      ! number of reals sent by each rank
  integer, allocatable :: displs(:)      ! where the block of each rank starts
  real(dp), allocatable :: r_block(:,:)  ! positions of the particles of this rank
  real(dp), allocatable :: r_all(:,:)    ! positions of all the particles

  call mpi_init()
  call mpi_comm_rank(MPI_COMM_WORLD, rank)
  call mpi_comm_size(MPI_COMM_WORLD, n_ranks)

  if (command_argument_count() < 1) then
    if (rank == 0) write(error_unit, '(a)') 'Usage: mpirun -np <ranks> ./ex2_mpi <input_file.dat>'
    call mpi_finalize()
    stop 1
  end if
  call get_command_argument(1, fname)

  ! Every rank reads the whole input file. mpi_abort stops all the ranks.
  open(newunit=u_in, file=trim(fname), status='old', action='read', iostat=ios, iomsg=msg)
  if (ios /= 0) then
    write(error_unit, '(a)') trim(fname) // ': ' // trim(msg)
    call mpi_abort(MPI_COMM_WORLD, 1)
  end if

  read(u_in, *) dt
  read(u_in, *) dt_out
  read(u_in, *) t_end
  read(u_in, *) n

  allocate(part(n), a(n))
  do i = 1, n
    read(u_in, *) part(i)%m, part(i)%p, part(i)%v
  end do

  close(u_in)

  n_steps = nint(t_end / dt)
  out_every = max(1, nint(dt_out / dt))

  ! The block of consecutive particles of this rank
  i1 = rank * n / n_ranks + 1
  i2 = (rank + 1) * n / n_ranks

  ! The size and the start of the blocks of all the ranks, in reals (three
  ! for each particle). Every rank needs them for mpi_allgatherv.
  allocate(counts(0:n_ranks-1), displs(0:n_ranks-1))
  do k = 0, n_ranks - 1
    displs(k) = 3 * (k * n / n_ranks)
    counts(k) = 3 * ((k + 1) * n / n_ranks) - displs(k)
  end do
  allocate(r_block(3, i1:i2), r_all(3, n))

  ! Only rank 0 opens and writes the output file
  if (rank == 0) then
    open(newunit=u_out, file='output.dat', status='replace', action='write', &
         iostat=ios, iomsg=msg)
    if (ios /= 0) then
      write(error_unit, '(a)') 'output.dat: ' // trim(msg)
      call mpi_abort(MPI_COMM_WORLD, 1)
    end if
    write(u_out, fmt_row) 0.0_dp, &
       (part(i)%p%a, part(i)%p%b, part(i)%p%c, i = 1, n)
  end if

  call mpi_barrier(MPI_COMM_WORLD)
  t0 = mpi_wtime()
  call compute_accelerations(part, i1, i2, a)

  do step = 1, n_steps
    ! Half kick and drift of the particles of this rank
    part(i1:i2)%v = part(i1:i2)%v + (a(i1:i2) * (dt/2.0_dp))
    part(i1:i2)%p = part(i1:i2)%p + (part(i1:i2)%v * dt)

    ! Gather the new positions of all the particles from all the ranks. They
    ! are copied into arrays of reals, because MPI does not know point3d.
    do i = i1, i2
      r_block(:, i) = [part(i)%p%a, part(i)%p%b, part(i)%p%c]
    end do
    call mpi_allgatherv(r_block, counts(rank), MPI_DOUBLE_PRECISION, &
                        r_all, counts, displs, MPI_DOUBLE_PRECISION, &
                        MPI_COMM_WORLD)
    do i = 1, n
      part(i)%p = point3d(r_all(1, i), r_all(2, i), r_all(3, i))
    end do

    ! Accelerations and half kick of the particles of this rank
    call compute_accelerations(part, i1, i2, a)
    part(i1:i2)%v = part(i1:i2)%v + (a(i1:i2) * (dt/2.0_dp))

    if (rank == 0 .and. mod(step, out_every) == 0) then
      t = step * dt
      write(u_out, fmt_row) t, &
         (part(i)%p%a, part(i)%p%b, part(i)%p%c, i = 1, n)
    end if
  end do

  call mpi_barrier(MPI_COMM_WORLD)
  t1 = mpi_wtime()
  
  if (rank == 0) then 
    write(error_unit, '(a, f0.3, a)') 'Time: ', t1 - t0, ' s'
    close(u_out)
  end if

  deallocate(part, a, counts, displs, r_block, r_all)
  call mpi_finalize()
end program ex2_mpi