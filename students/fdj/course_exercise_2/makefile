FC      = gfortran
FCFLAGS = -Wall -O2

all: ex2

# Enlazado: une los .o en el ejecutable
ex2: barnes_hut.o ex2.o
	$(FC) $(FCFLAGS) -o $@ $^

# Compilación: cualquier .o a partir de su .f90
%.o: %.f90
	$(FC) $(FCFLAGS) -c $<

# Dependencias entre módulos
ex2.o: barnes_hut.o

.PHONY: all clean
clean:
	rm -f *.o *.mod ex2