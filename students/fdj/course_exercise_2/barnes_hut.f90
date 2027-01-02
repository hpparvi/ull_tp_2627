module barnes_hut
  use particle
  implicit none
  private   
  public :: compute_accelerations

  real(dp), parameter :: theta = 0.5_dp     ! opening angle
  real(dp), parameter :: eps = 0.01_dp      ! softening length
  integer, parameter :: max_depth = 50      ! limit for the tree depth

  ! A node of the octree: a cube in space.
  type :: node
    type(point3d) :: centre                 ! centre of the cube
    real(dp) :: size                        ! side length of the cube
    integer :: n_particles = 0              ! number of particles in the cube
    integer :: particle = 0                 ! the particle in a leaf (index)
    real(dp) :: mass = 0.0_dp               ! total mass of the particles
    type(point3d) :: com = point3d(0.0_dp, 0.0_dp, 0.0_dp)  ! centre of mass
    type(node), pointer :: parent => null()
    type(node), pointer :: children(:,:,:) => null()   ! 2x2x2, or null in a leaf
  end type node 

contains

  ! Computes the accelerations a of the particles from i1 to i2. The tree
  ! contains all the particles in part, but it is walked only for the ones
  ! in this range. The other elements of a are not changed.
  subroutine compute_accelerations(part, i1, i2, a)
    type(particle3d), intent(in) :: part(:)
    integer, intent(in) :: i1, i2
    type(vector3d), intent(inout) :: a(:)
    type(node), pointer :: root
    integer :: i

    call build_tree(root, part)
    call compute_masses(root, part)
    do i = i1, i2
      a(i) = vector3d(0.0_dp, 0.0_dp, 0.0_dp)
      call add_acceleration(root, i, part, a(i))
    end do
    call delete_children(root)
    deallocate(root)
  end subroutine compute_accelerations


  ! Creates a root node that contains all the particles, and inserts the
  ! particles into the tree one at a time.
  subroutine build_tree(root, part)
    type(node), pointer, intent(out) :: root
    type(particle3d), intent(in) :: part(:)
    type(point3d) :: lower, upper
    type(vector3d) :: diagonal
    integer :: i

    lower = point3d(minval(part%p%a), minval(part%p%b), minval(part%p%c))
    upper = point3d(maxval(part%p%a), maxval(part%p%b), maxval(part%p%c))
    diagonal = upper - lower

    allocate(root)
    root%centre = lower + diagonal / 2.0_dp
    ! Make the cube a little larger than needed, so that no particle lies
    ! exactly on its surface. The max() handles the case of one particle.
    root%size = max(1.001_dp * max(diagonal%x, diagonal%y, diagonal%z), tiny(1.0_dp))

    do i = 1, size(part)
      call insert_particle(root, i, part, 0)
    end do
  end subroutine build_tree


  ! Inserts particle i into the subtree that starts from node nd.
  ! - An empty node gets the particle.
  ! - A leaf that already has a particle is divided into eight children.
  !   The old particle moves to one of them, and the new particle is
  !   inserted into the child that contains it.
  ! - A node with children passes the particle on to the right child.
  recursive subroutine insert_particle(nd, i, part, depth)
    type(node), target, intent(inout) :: nd
    integer, intent(in) :: i, depth
    type(particle3d), intent(in) :: part(:)
    integer :: k(3)

    if (nd%n_particles == 0) then
      nd%particle = i
    else
      if (.not. associated(nd%children)) then
        ! Two particles at (almost) the same position would be divided
        ! forever, so stop at a maximum depth.
        if (depth >= max_depth) error stop 'Two particles are too close to each other.'
        call subdivide(nd)
        k = child_index(nd, part(nd%particle)%p)
        call insert_particle(nd%children(k(1), k(2), k(3)), nd%particle, part, depth + 1)
        nd%particle = 0
      end if
      k = child_index(nd, part(i)%p)
      call insert_particle(nd%children(k(1), k(2), k(3)), i, part, depth + 1)
    end if
    nd%n_particles = nd%n_particles + 1
  end subroutine insert_particle


  ! Divides node nd into eight child nodes with half its size.
  subroutine subdivide(nd)
    type(node), target, intent(inout) :: nd
    integer :: ix, iy, iz

    allocate(nd%children(2,2,2))
    do iz = 1, 2
      do iy = 1, 2
        do ix = 1, 2
          nd%children(ix, iy, iz)%size = nd%size / 2
          nd%children(ix, iy, iz)%centre = nd%centre + &
            vector3d(ix - 1.5_dp, iy - 1.5_dp, iz - 1.5_dp) * nd%size / 2.0_dp
          nd%children(ix, iy, iz)%parent => nd
        end do
      end do
    end do
  end subroutine subdivide


  ! Returns the indices (each 1 or 2) of the child of nd that contains the
  ! point x.
  pure function child_index(nd, x) result(k)
    type(node), intent(in) :: nd
    type(point3d), intent(in) :: x
    integer :: k(3)

    k(1) = merge(2, 1, x%a > nd%centre%a)
    k(2) = merge(2, 1, x%b > nd%centre%b)
    k(3) = merge(2, 1, x%c > nd%centre%c)
  end function child_index


  ! Computes the total mass and the centre of mass of every node, starting
  ! from the leaves.
  recursive subroutine compute_masses(nd, part)
    type(node), intent(inout) :: nd
    type(particle3d), intent(in) :: part(:)
    integer :: ix, iy, iz

    if (nd%n_particles == 0) return

    if (.not. associated(nd%children)) then
      nd%mass = part(nd%particle)%m
      nd%com = part(nd%particle)%p
    else
      nd%mass = 0.0_dp
      do iz = 1, 2
        do iy = 1, 2
          do ix = 1, 2
            associate (child => nd%children(ix, iy, iz))
              call compute_masses(child, part)
              ! Move the centre of mass towards the child. Children without
              ! mass are skipped, as they would give 0/0.
              if (child%mass > 0.0_dp) then
                nd%mass = nd%mass + child%mass
                nd%com = nd%com + (child%mass / nd%mass) * (child%com - nd%com)
              end if
            end associate
          end do
        end do
      end do
    end if
  end subroutine compute_masses


  ! Adds the acceleration that the particles in node nd cause on particle
  ! i to acc.
  recursive subroutine add_acceleration(nd, i, part, acc)
    type(node), intent(in) :: nd
    integer, intent(in) :: i
    type(particle3d), intent(in) :: part(:)
    type(vector3d), intent(inout) :: acc
    integer :: ix, iy, iz

    if (nd%n_particles == 0) return

    if (.not. associated(nd%children)) then
      ! A leaf: one particle, which may be particle i itself
      if (nd%particle /= i) acc = acc + point_mass_acceleration(nd%mass, nd%com - part(i)%p)
    else if (nd%size < theta * dist(nd%com, part(i)%p)) then
      ! A node that is far enough away: treat it as a point mass
      acc = acc + point_mass_acceleration(nd%mass, nd%com - part(i)%p)
    else
      ! A node that is too close: visit its children
      do iz = 1, 2
        do iy = 1, 2
          do ix = 1, 2
            call add_acceleration(nd%children(ix, iy, iz), i, part, acc)
          end do
        end do
      end do
    end if
  end subroutine add_acceleration


  ! The softened acceleration caused by a point mass at relative position d.
  pure function point_mass_acceleration(mass, d) result(acc)
    real(dp), intent(in) :: mass
    type(vector3d), intent(in) :: d
    type(vector3d) :: acc

    acc = mass * d / (d%x**2 + d%y**2 + d%z**2 + eps**2)**1.5_dp
  end function point_mass_acceleration


  ! Frees the memory of all the descendants of node nd.
  recursive subroutine delete_children(nd)
    type(node), intent(inout) :: nd
    integer :: ix, iy, iz

    if (.not. associated(nd%children)) return
    do iz = 1, 2
      do iy = 1, 2
        do ix = 1, 2
          call delete_children(nd%children(ix, iy, iz))
        end do
      end do
    end do
    deallocate(nd%children)
  end subroutine delete_children

end module barnes_hut