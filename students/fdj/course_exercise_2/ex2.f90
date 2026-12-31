! Serial Barnes-Hut N-body simulation (course exercise 2).
!
! Reads the simulation setup from the file given as the first command-line
! argument:
!
!   dt                  time step
!   dt_out              time between outputs
!   t_end               end time of the simulation
!   n                   number of particles
!   m x y z vx vy vz    mass, position, and velocity (one line per particle)
!
! and writes the positions of all the particles to output.dat every dt_out.
! Each line has the form
!
!   t  p1a p1b p1c  p2a p2b p2c  ...  pna pnb pnc
!
! and the first line is the initial state (t = 0). The units are chosen so
! that the gravitational constant G = 1.
!
!   make
!   ./ex2 input.dat
!
! The particles move with the leapfrog (kick-drift-kick) integrator, as in
! exercise 1, but the accelerations are approximated with an octree
! (Lecture 11). After every drift:
!
!   1. All the particles are put into an octree. The root node is a cube
!      that contains all the particles, and a node that would contain more
!      than one particle is divided into eight child nodes.
!   2. The total mass and the centre of mass of every node are computed,
!      starting from the leaves and moving up the tree.
!   3. The acceleration of each particle is found by walking down the tree
!      from the root. A node of size s whose centre of mass is at distance
!      d from the particle is treated as a single point mass if
!      s / d < theta. Otherwise, its children are visited.
!   4. The tree is deleted.
!
! A smaller opening angle theta gives more accurate accelerations but takes
! longer. With theta = 0, every node is opened and the result is the same
! as the direct sum of exercise 1.
!
! The accelerations are softened, a = m r / (|r|^2 + eps^2)^(3/2), so that
! close encounters between two particles do not give huge accelerations.
program ex2
  use iso_fortran_env, only: error_unit, int64
  use particle
  use barnes_hut
  implicit none
  
  ! For reading and writing
  integer :: u_in, u_out, ios              ! file unit and I/O status
  integer(int64) :: count0, count1, count_rate  ! for time study
  character(len=256) :: fname       ! name of the input file
  character(len=200) :: msg         ! error message
  character(len=*), parameter :: fmt_row = '(*(es15.7e2,1x))'


  integer :: i, n, step, n_steps, out_every
  real(dp) :: dt, dt_out, t_end, t
  type(particle3d), allocatable :: part(:)   ! the particles
  type(vector3d), allocatable :: a(:)        ! their accelerations

  if (command_argument_count() < 1) then
    write(error_unit, '(a)') 'Usage: ./ex2 <input_file.dat>'
    stop 1
  end if
  call get_command_argument(1, fname)

  ! Open input file:
  open(newunit=u_in, file=trim(fname), status='old', action='read', iostat=ios, iomsg=msg)
  if (ios /= 0) then
    write(error_unit, '(a)') trim(fname) // ': ' // trim(msg)
    stop 1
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

  ! Open output file:
  open(newunit=u_out, file='output.dat', status='replace', action='write', iostat=ios, iomsg=msg)
  if (ios /= 0) then
    write(error_unit, '(a)') 'output.dat: '// trim(msg)
    stop 1
  end if

  write(u_out, fmt_row) 0.0_dp, &
     (part(i)%p%a, part(i)%p%b, part(i)%p%c, i = 1, n)

  call system_clock(count0, count_rate)    ! Start counting time
  call compute_accelerations(part, 1, n, a)

  do step = 1, n_steps
    part%v = part%v + (a * (dt/2.0_dp))      ! half kick
    part%p = part%p + (part%v * dt)          ! drift
    call compute_accelerations(part, 1, n, a)
    part%v = part%v + (a * (dt/2.0_dp))      ! half kick

    if (mod(step, out_every) == 0) then
      t = step * dt
      write(u_out, fmt_row) t, &
         (part(i)%p%a, part(i)%p%b, part(i)%p%c, i = 1, n)
    end if
  end do

  call system_clock(count1)
  write(error_unit, '(a, f0.3, a)') 'Time: ', real(count1 - count0, dp) / count_rate, ' s'
  
  close(u_out)

  deallocate(part, a)
end program ex2