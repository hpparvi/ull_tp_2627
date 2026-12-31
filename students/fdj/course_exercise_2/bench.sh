#!/bin/bash
# Timing study of course exercise 2. Writes the tables to timings.md.
#
#   Table 1: exercise 1 (one thread) against the serial Barnes-Hut program
#   Table 2: the MPI program with different numbers of ranks
#
# Each time is the median of REPS runs of 10 steps, with dt_out = t_end.
export LC_ALL=C                    # decimal point, whatever the locale

REPS=3
SEED=42
NS_SERIAL=(1000 2000 5000 10000)
NS_MPI=(10000 100000)
RANKS=(1 2 4 8)
OUT=timings.md

# Runs a command REPS times, and prints the median of the times it reports
median_time() {
  for r in $(seq $REPS); do
    "$@" 2>&1 >/dev/null | awk '/Time:/ {print $2}'
  done | sort -n | awk '{t[NR] = $1} END {print t[int((NR + 1) / 2)]}'
}

# Build everything. Exercise 1 is compiled here, without changing its directory.
make || exit 1
mkdir -p build inputs
gfortran -O2 -o random_sphere.out random_sphere.f90 || exit 1
gfortran -O2 -fopenmp -Jbuild -o ex1_omp.out \
  ../course_exercise_1/{geometry,particle,ex1}.f90 || exit 1

# Create the inputs: 10 steps, and output only at the end
for n in $(printf '%s\n' "${NS_SERIAL[@]}" "${NS_MPI[@]}" | sort -nu); do
  { echo 0.001; echo 0.01; echo 0.01; ./random_sphere.out $n $SEED | tail -n +4; } > inputs/input_$n.dat
done

{
  echo "### Direct sum and Barnes-Hut, one process (seconds)"
  echo
  echo "| N | Exercise 1 | Barnes-Hut | Ratio |"
  echo "|---|---|---|---|"
  for n in "${NS_SERIAL[@]}"; do
    echo "N = $n, serial" >&2
    t1=$(OMP_NUM_THREADS=1 median_time ./ex1_omp.out inputs/input_$n.dat)
    t2=$(median_time ./ex2 inputs/input_$n.dat)
    echo "$n $t1 $t2" | awk '{printf "| %d | %.3f | %.3f | %.2f |\n", $1, $2, $3, $2 / $3}'
  done

  for n in "${NS_MPI[@]}"; do
    echo
    echo "### MPI, N = $n"
    echo
    echo "| Ranks | Time (s) | Speed-up | Efficiency |"
    echo "|---|---|---|---|"
    for p in "${RANKS[@]}"; do
      echo "N = $n, $p ranks" >&2
      t=$(median_time mpirun --oversubscribe -np $p ./ex2_mpi inputs/input_$n.dat)
      if [ $p -eq 1 ]; then tref=$t; fi
      echo "$p $t $tref" | awk '{printf "| %d | %.3f | %.2f | %.0f %% |\n", $1, $2, $3 / $2, 100 * $3 / $2 / $1}'
    done
  done
} > $OUT

cat $OUT