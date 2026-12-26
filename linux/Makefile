CXXFLAGS += -std=c++17 -O3 -fPIC -Wall -Wextra -ffp-contract=fast
QT = $(shell pkg-config --cflags --libs Qt5Widgets Qt5Concurrent Qt5DBus libpulse-simple)
arcveil: main.cpp audio.h dsp.h kernels.h ui.h controls.h tunings.h spatial.o
	$(CXX) $(CXXFLAGS) main.cpp spatial.o -o $@ $(QT)
kernels.h: ../Sources/EarData.swift kernels.py
	python3 kernels.py > $@.tmp && mv $@.tmp $@
route-test: tests/route.cpp audio.h dsp.h kernels.h spatial.o
	$(CXX) $(CXXFLAGS) $< spatial.o -o $@ $(QT)
utility-test: tests/utility.cpp main.cpp audio.h dsp.h kernels.h ui.h controls.h tunings.h spatial.o
	$(CXX) $(CXXFLAGS) $< spatial.o -o $@ $(QT)
test: route-test utility-test
	$(CXX) $(CXXFLAGS) -I. tests/dsp.cpp spatial.o -o dsp-test
	./dsp-test

spatial.o: ../Core/Spatial.c ../Core/model.h ../Core/Spatial.h ../Core/defaults.h ../Core/Upstream/surround_signal.h
	$(CC) -std=c11 -D_DEFAULT_SOURCE -O3 -fPIC -fopenmp-simd -ffp-contract=fast -c ../Core/Spatial.c -o $@

multichannel-test: tests/multichannel.cpp audio.h dsp.h spatial.o
	$(CXX) $(CXXFLAGS) $< spatial.o -pthread -o $@ $(QT)

tuning-test: tests/tunings.cpp tunings.h dsp.h kernels.h
	$(CXX) $(CXXFLAGS) $< -o $@ $(QT)
	./tuning-test
