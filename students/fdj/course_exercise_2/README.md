# Course exercise 2: Barnes-Hut simulation with MPI

An N-body simulation in which the accelerations are approximated with the
Barnes-Hut algorithm. There are two programs that use the same modules:

- `ex2`: the serial program,
- `ex2_mpi`: the distributed version with MPI.

## Files

| **File** | **Contents** |
| `geometry.f90` | Module `geometry`: the types `vector3d` and `point3d`, and their operators (from exercise 1) |
| `particle.f90` | Module `particle`: the type `particle3d` (from exercise 1) |
| `barnes_hut.f90` | Module `barnes_hut`: the octree and the accelerations |
| `ex2.f90` | The serial program |
| `ex2_mpi.f90` | The MPI program |
| `random_sphere.f90` | Creates random initial conditions |
| `makefile` | Builds the two programs |
| `bench.sh` | Runs the timing study |

## Usage

### Build

Requires `gfortran` and an MPI library with `mpif90` (for example Open MPI).

```bash
make            # builds both programs
make ex2        # serial program only
make ex2_mpi    # MPI program only
make clean      # removes the executables, *.o, and *.mod
```

### Input

A text file whose name is given as the command-line argument, in the same
format as in exercise 1 (G = 1):

```
dt                  time step
dt_out              time between outputs
t_end               end time of the simulation
n                   number of particles
m x y z vx vy vz    mass, position, and velocity (one line per particle)
```

`random_sphere` creates one with N particles at rest inside a sphere. The
second argument is a seed, so the same particles are obtained every time:

```bash
gfortran -O2 -o random_sphere.out random_sphere.f90
./random_sphere.out 1000 42 > input.dat
```

### Run

```bash
./ex2 input.dat
mpirun -np 4 ./ex2_mpi input.dat
```

Both programs print the wall-clock time of the simulation loop to standard
error. To use more ranks than cores, add `--oversubscribe` to `mpirun`.

### Output

The positions are written to `output.dat`, which is replaced in every run.
The first line is the initial state, and there is a new line every `dt_out`:

```
t  p1a p1b p1c  p2a p2b p2c  ...  pna pnb pnc
```

## How the code works

### Time integration

The particles move with the leapfrog method, as in exercise 1: a half kick, a
drift, the new accelerations, and another half kick.

### The Barnes-Hut algorithm

The direct sum of exercise 1 takes a time proportional to N^2. Barnes-Hut
treats a distant group of particles as a single point mass, and takes a time
proportional to N log N. `compute_accelerations` does it in four steps:

1. **Build the tree** (`build_tree`). The root node is a cube that contains
   all the particles. They are inserted one by one, and a node that would hold
   two particles is divided into eight children.
2. **Compute the masses** (`compute_masses`). The total mass and the centre of
   mass of every node are computed from the leaves up.
3. **Walk the tree** (`add_acceleration`). For each particle, the tree is
   walked down from the root. A node of size s whose centre of mass is at
   distance d is treated as a point mass if s / d < theta. Otherwise, its
   children are visited.
4. **Delete the tree** (`delete_children`), because the particles move in the
   next step.

The two parameters are constants of the module `barnes_hut`: the opening angle
`theta = 0.5` and the softening length `eps = 0.01`. The softened acceleration
m r / (|r|^2 + eps^2)^(3/2) avoids huge values in close encounters.

### The centre of mass

The module `geometry` has no sum of two points, because it has no geometrical
meaning. Instead of adding m x and dividing by the total mass at the end, the
centre of mass c of a node with mass M is moved towards each child, of mass m
and centre of mass x:

```
c_new = c + m / (M + m) * (x - c)
```

This is the same weighted mean, written with a point, a number, and a vector.
Children without mass are skipped, as they could give 0/0.

### The MPI version

Every rank reads the input, keeps all the particles, and builds the whole
tree. The particles are divided into blocks of consecutive particles, one for
each rank. In every step, each rank:

1. kicks and drifts the particles of its own block,
2. gathers the new positions of all the particles with `mpi_allgatherv`,
3. builds the whole tree, and computes the accelerations of its own particles,
4. kicks the particles of its own block.

- Only the positions are exchanged. The masses do not change, and the velocity
  of a particle is used only by the rank that moves it.
- N does not need to be divisible by the number of ranks. `counts` and `displs`
  give the size and the start of each block to `mpi_allgatherv`.
- The positions are copied into arrays of reals before they are sent, because
  MPI does not know the type `point3d`.
- Only rank 0 writes `output.dat`.

## Tests

The tests used 1000 particles (seed 42), 100 steps, and 10 outputs.

- **Against exercise 1.** With `theta = 0` every node is opened, and with
  `eps = 0` there is no softening, so Barnes-Hut is the same as the direct sum.
  The two `output.dat` files are identical (8 significant digits).
- **MPI against serial.** The output of `ex2_mpi` with 1, 2, 3, and 4 ranks is
  identical to that of `ex2`. With 3 ranks, the blocks have different sizes.

## Timing study

```bash
./bench.sh      # creates inputs/ and timings.md
```

Each run has 10 steps, with `dt_out = t_end` and seed 42. The times are the
median of 3 runs, and do not include reading the input.

Computer: TODO (processor, number of cores and threads).

### Direct sum and Barnes-Hut

TODO: table of timings.md

TODO: for which N is Barnes-Hut faster? How do the times grow with N?

### MPI

TODO: tables of timings.md

The speed-up is S(p) = T(1) / T(p), and the efficiency is S(p) / p.