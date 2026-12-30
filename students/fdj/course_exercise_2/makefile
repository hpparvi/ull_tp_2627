FC      = gfortran
FCFLAGS = -Wall -O2

all: ex2

ex2: geometry.o particle.o barnes_hut.o ex2.o
	$(FC) $(FCFLAGS) -o $@ $^

%.o: %.f90
	$(FC) $(FCFLAGS) -c $<

particle.o: geometry.o
barnes_hut.o: particle.o
ex2.o: particle.o barnes_hut.o

.PHONY: all clean
clean:
	rm -f *.o *.mod ex2