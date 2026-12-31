FC      = gfortran
MPIFC   = mpif90
FCFLAGS = -Wall -O2

# Modules used by both programs
MODULES = geometry.o particle.o barnes_hut.o

all: ex2 ex2_mpi

# Linking: join the object files into the executables
ex2: $(MODULES) ex2.o
	$(FC) $(FCFLAGS) -o $@ $^

ex2_mpi: $(MODULES) ex2_mpi.o
	$(MPIFC) $(FCFLAGS) -o $@ $^

# The MPI program needs the MPI compiler
ex2_mpi.o: ex2_mpi.f90
	$(MPIFC) $(FCFLAGS) -c $<

# Compilation of the other files
%.o: %.f90
	$(FC) $(FCFLAGS) -c $<

# Module dependencies
particle.o: geometry.o
barnes_hut.o: particle.o
ex2.o: particle.o barnes_hut.o
ex2_mpi.o: particle.o barnes_hut.o

.PHONY: all clean
clean:
	rm -f *.o *.mod ex2 ex2_mpi