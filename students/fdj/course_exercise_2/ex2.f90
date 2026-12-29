! Serial Barnes-Hut N-body simulation: the starting code for course
! exercise 2.
!
! Reads the simulation setup from standard input, in the same format as
! the leapfrog.f90 code of exercise 1:
!
!   dt                  time step
!   dt_out              time between outputs
!   t_end               end time of the simulation
!   n                   number of particles
!   m x y z vx vy vz    mass, position, and velocity (one line per particle)
!
! and prints the positions of all the particles every dt_out. The units
! are chosen so that the gravitational constant G = 1.
!
!   gfortran -O2 -o barnes_hut barnes_hut.f90
!   ./barnes_hut < input.dat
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
  use barnes_hut
  implicit none
  
  integer :: i, n, step, n_steps, out_every
  real(dp) :: dt, dt_out, t_end
  ! Positions, velocities, and accelerations are stored as (3, n) arrays.
  ! Fortran stores arrays column by column, so the coordinates of one
  ! particle, r(:,i), are next to each other in memory.
  real(dp), allocatable :: m(:), r(:,:), v(:,:), a(:,:)

  read *, dt
  read *, dt_out
  read *, t_end
  read *, n

  allocate(m(n), r(3,n), v(3,n), a(3,n))
  do i = 1, n
    read *, m(i), r(:,i), v(:,i)
  end do

  n_steps = nint(t_end / dt)
  out_every = max(1, nint(dt_out / dt))

  call compute_accelerations(m, r, a)

  do step = 1, n_steps
    v = v + a * dt / 2
    r = r + v * dt
    call compute_accelerations(m, r, a)
    v = v + a * dt / 2

    if (mod(step, out_every) == 0) then
      do i = 1, n
        print *, r(:,i)
      end do
    end if
  end do

  deallocate(m, r, v, a)


end program ex2
